class_name Squad
extends RefCounted
## Koordineli dalgadaki goblin takımı (issue #147): bir lider (Şef ya da Gazi) ve çevresindekiler. Kısa mesafede
## toplanır, birlikte saldırır, liderin hedefine yüklenir. Vurulan ya da dibine kahraman gelen takım beklemez.
## Lider ölünce takım kısa süre dağılır, sonra herkes kendi başına (kaotik) dövüşür.
##
## Lider hedefini kendi kuralıyla seçer. Meydan okuma ve kışkırtma takım hedefinden önce gelir
## (EnemyBehavior.update_target): lidere gelirse bütün takım döner, üyeye gelirse sadece o üye.
## Kim hangi takımda, arrange dalga gönderilirken bir kez karar verir. Sayılar SquadTuning'dedir.
##
## Ağ notu: sadece sunucuda vardır. İstemci lideri Enemy.net_status'ten görür.

enum State { GATHER, ATTACK, SCATTER, DONE }

const COLOR := Color(0.86, 0.52, 1.0)
## Toplanma yerine bu kadar yaklaşan gelmiş sayılır.
const ARRIVE_DISTANCE: float = 1.6
## Kimse toplanma yerine varamazsa bekleme süresi bundan sonra yine de işler.
const MAX_WALK_SECONDS: float = 8.0
const SLOT_RADIUS: float = 2.2
## Yan yana iki kalkanlının takımın ortasından görülen açısı (radyan).
const SHIELD_SPREAD: float = 0.6
## Büyücünün takımın tam arkasından açısı.
const MAGE_ANGLE: float = 0.7
## Takımlara önce bunlar dağıtılır, bu sırayla: yer yetmezse sondakiler takımsız kalır.
const SPECIALISTS: Array[StringName] = [
	BehaviorCatalog.HEALER, BehaviorCatalog.AREA_MAGE, BehaviorCatalog.SHIELDBEARER, BehaviorCatalog.CHARGER,
]
## Aynı yönden gelen takımlar yan yana toplanır, üst üste değil.
const SIDE_STEP: float = 6.0
## Hazırlanan goblin bu aralıkta bir silahını sallar (en az, en çok).
const TAUNT_INTERVAL: Vector2 = Vector2(1.3, 2.6)
## Hazırlanan takımın çevresinde bu aralıkla halka parlar.
const PULSE_INTERVAL: float = 0.8
const PULSE_RADIUS: float = 3.4


class Member:
	var enemy: Enemy
	var point: Vector3
	var has_arrived: bool = false
	var taunt_timer: float = 0.0


var state: State = State.GATHER
## Henüz doğmadıysa ya da öldüyse null.
var leader: Enemy
## Takımdan daha doğmamış olanlar.
var pending: int = 0

var _tuning: SquadTuning = SquadTuning.get_tuning()
var _members: Array[Member] = []
## Aynı yönden gelen kaçıncı takım.
var _lane: int = 0
var _rally: Vector3 = Vector3.INF
## Toplanma yerinden kahramana doğru. Kalkanlılar bu yanda, iyileştirici arkada bekler (issue #160).
var _forward: Vector3 = Vector3.ZERO
var _shield_count: int = 0
var _charger_count: int = 0
var _mage_count: int = 0
var _age: float = 0.0
var _waited: float = -1.0
var _pulse_timer: float = 0.0
var _scatter_left: float = 0.0


# --- Dalgayı takımlara bölme ---

## Dalganın doğma sırasını takımlara göre kurar: önce takımsızlar, sonra zayıf liderden güçlüye takımlar.
## Dönen satır: {"entry": HordeWaveEntry, "squad": Squad ya da null, "is_leader": bool}
static func arrange(list: Array[HordeWaveEntry], sheets: Dictionary[String, MinionSheet]) -> Array[Dictionary]:
	var leaders: Array[HordeWaveEntry] = []
	var others: Array[HordeWaveEntry] = []
	for entry: HordeWaveEntry in list:
		var is_able: bool = sheets.has(entry.archetype_id) and sheets[entry.archetype_id].can_lead
		(leaders if is_able else others).append(entry)
	leaders.sort_custom(func(a: HordeWaveEntry, b: HordeWaveEntry) -> bool:
		return sheets[a.archetype_id].threat_points > sheets[b.archetype_id].threat_points)
	var size: int = SquadTuning.get_tuning().squad_size
	var squad_count: int = mini(leaders.size(), maxi(roundi(float(list.size()) / float(size)), 1))
	# Fazla liderler üye olur. Başa eklenir ki takımsız kalmasınlar.
	for i: int in range(leaders.size() - 1, squad_count - 1, -1):
		others.push_front(leaders[i])
	# Özel görevliler takımsız kalmasın (issue #160).
	var specials: Array[HordeWaveEntry] = []
	for behavior_id: StringName in SPECIALISTS:
		specials.append_array(others.filter(func(entry: HordeWaveEntry) -> bool: return _has_behavior(entry, sheets, behavior_id)))
	if not specials.is_empty():
		others = specials + others.filter(func(entry: HordeWaveEntry) -> bool: return entry not in specials)
	var groups: Array[Array] = []
	for i: int in squad_count:
		groups.append([])
	var next: int = 0
	while next < mini(others.size(), squad_count * (size - 1)):
		groups[next % squad_count].append(others[next])
		next += 1
	_pair_healers(groups, sheets)

	var is_chief := func(entry: HordeWaveEntry) -> bool:
		return sheets.has(entry.archetype_id) and sheets[entry.archetype_id].is_chief
	var result: Array[Dictionary] = []
	for i: int in range(next, others.size()):
		result.append({"entry": others[i], "squad": null, "is_leader": false})
	for i: int in range(squad_count - 1, -1, -1):
		var squad := Squad.new()
		var group: Array = groups[i]
		group.sort_custom(func(a: HordeWaveEntry, b: HordeWaveEntry) -> bool: return not is_chief.call(a) and is_chief.call(b))
		for entry: HordeWaveEntry in group:
			result.append({"entry": entry, "squad": squad, "is_leader": false})
		# Lider takımın ortasında doğar, ilk gelenler onu toplanma yerinde bekler.
		result.insert(result.size() - group.size() / 2, {"entry": leaders[i], "squad": squad, "is_leader": true})
	_delay_chiefs(result, is_chief)

	for row: Dictionary in result:
		if row["squad"] != null:
			(row["squad"] as Squad).pending += 1
	for row: Dictionary in result:
		if row["squad"] != null and (row["squad"] as Squad).pending < 2:
			row["squad"] = null  # Tek başına kalan lider takım sayılmaz.
	return result


static func _has_behavior(entry: HordeWaveEntry, sheets: Dictionary[String, MinionSheet], behavior_id: StringName) -> bool:
	return sheets.has(entry.archetype_id) and sheets[entry.archetype_id].behavior == behavior_id


## Kalkanlısı olmayan takımdaki iyileştirici, kalkanlısı olan takımın sıradan bir üyesiyle yer değiştirir.
static func _pair_healers(groups: Array[Array], sheets: Dictionary[String, MinionSheet]) -> void:
	var is_shield := func(entry: HordeWaveEntry) -> bool: return _has_behavior(entry, sheets, BehaviorCatalog.SHIELDBEARER)
	var is_healer := func(entry: HordeWaveEntry) -> bool: return _has_behavior(entry, sheets, BehaviorCatalog.HEALER)
	for group: Array in groups:
		if group.any(is_shield):
			continue
		for i: int in group.size():
			if not is_healer.call(group[i]):
				continue
			for other: Array in groups:
				var slot: int = other.find_custom(func(entry: HordeWaveEntry) -> bool: return not is_shield.call(entry) and not is_healer.call(entry))
				if slot >= 0 and other.any(is_shield) and not other.any(is_healer):
					var healer: HordeWaveEntry = group[i]
					group[i] = other[slot]
					other[slot] = healer
					break


## Şef dalganın ilk üçte birinde gelmez (ThreatBudget'taki kural): önüne sondaki takımlardan takımsız goblin alınır.
static func _delay_chiefs(rows: Array[Dictionary], is_chief: Callable) -> void:
	var first_index: int = ceili(float(rows.size()) / 3.0)
	while true:
		var chief_index: int = -1
		for i: int in rows.size():
			if is_chief.call(rows[i]["entry"]):
				chief_index = i
				break
		if chief_index < 0 or chief_index >= first_index:
			return
		var sizes: Dictionary = {}
		for row: Dictionary in rows:
			sizes[row["squad"]] = int(sizes.get(row["squad"], 0)) + 1
		var taken: int = -1
		for i: int in range(chief_index + 1, rows.size()):
			var is_free: bool = not rows[i]["is_leader"] and not is_chief.call(rows[i]["entry"])
			if is_free and (taken < 0 or sizes[rows[i]["squad"]] >= sizes[rows[taken]["squad"]]):
				taken = i
		if taken < 0:
			return
		var moved: Dictionary = rows.pop_at(taken)
		moved["squad"] = null
		rows.push_front(moved)


# --- Takım (HordeDirector çağırır) ---

func set_lane(lane: int) -> void:
	_lane = lane


## Doğan düşman takıma katılır. Takım o sırada dağılmışsa kendi başına dövüşür.
func join(enemy: Enemy, is_leader: bool, heroes: Array[Player]) -> void:
	pending -= 1
	if enemy.behavior == null:
		return
	if state == State.SCATTER or state == State.DONE:
		enemy.behavior.is_chaotic = true
		return
	if _rally == Vector3.INF:
		_find_rally(enemy, heroes)
	var member := Member.new()
	member.enemy = enemy
	member.taunt_timer = randf_range(0.1, 0.8)
	member.point = _rally
	if is_leader:
		leader = enemy
	else:
		# Lider ortada, diğerleri çevresinde.
		var angle: float = TAU * float(_members.size()) / float(maxi(_tuning.squad_size - 1, 1))
		member.point = HordeSpawner.get_ground_point(enemy.get_world_3d().navigation_map,
			_rally + _get_slot(enemy, Vector3(sin(angle), 0.0, cos(angle))) * SLOT_RADIUS)
	_members.append(member)
	enemy.behavior.squad = self
	enemy.health.damaged.connect(_on_member_damaged)
	enemy.health.died.connect(_on_member_gone.bind(enemy), CONNECT_ONE_SHOT)
	enemy.tree_exiting.connect(_on_member_gone.bind(enemy), CONNECT_ONE_SHOT)


## Takımdaki yerin yönü: kalkanlılar önde yan yana, iyileştirici arkada, büyücü onun yanında, hücumcular iki
## yanda, diğerleri sırayla çevrede (around).
func _get_slot(enemy: Enemy, around: Vector3) -> Vector3:
	if enemy.behavior is AreaMageBehavior and _forward != Vector3.ZERO:
		_mage_count += 1
		return (-_forward).rotated(Vector3.UP, MAGE_ANGLE * (1.0 if _mage_count % 2 == 1 else -1.0))
	if enemy.behavior is ChargerBehavior and _forward != Vector3.ZERO:
		_charger_count += 1
		return _forward.rotated(Vector3.UP, PI * 0.5 * (1.0 if _charger_count % 2 == 1 else -1.0))
	if enemy.behavior is HealerBehavior and _forward != Vector3.ZERO:
		return -_forward
	if enemy.behavior is ShieldbearerBehavior and _forward != Vector3.ZERO:
		_shield_count += 1
		# 1. ortada, sonrakiler sırayla sağında ve solunda.
		var side: float = float(_shield_count / 2) * (1.0 if _shield_count % 2 == 0 else -1.0)
		return _forward.rotated(Vector3.UP, side * SHIELD_SPREAD)
	return around


## Arada bir çağrılır (HordeDirector.CROWD_INTERVAL), her karede değil.
func tick(delta: float, heroes: Array[Player]) -> void:
	match state:
		State.GATHER:
			_tick_gather(delta, heroes)
		State.ATTACK:
			if pending <= 0 and _members.size() < 2:
				finish(false)
		State.SCATTER:
			_scatter_left -= delta
			if _scatter_left <= 0.0:
				finish(true)


## Takımı bitirir. is_chaotic: kalanlar bundan sonra kaotik dövüşür.
func finish(is_chaotic: bool) -> void:
	state = State.DONE
	leader = null
	for member: Member in _members:
		member.enemy.health.damaged.disconnect(_on_member_damaged)
		if member.enemy.behavior != null:
			member.enemy.behavior.squad = null
			member.enemy.behavior.is_chaotic = is_chaotic
			member.enemy._repath_timer = 0.0
	_members.clear()


# --- Üyenin sorduğu kararlar (EnemyBehavior) ---

## Üye saldırmak yerine takımın gösterdiği yere mi gider?
func has_order() -> bool:
	return state == State.GATHER or state == State.SCATTER


func is_gathering() -> bool:
	return state == State.GATHER


func get_order_point(enemy: Enemy) -> Vector3:
	for member: Member in _members:
		if member.enemy == enemy:
			return member.point
	return enemy.global_position


## Liderin hedefi. Üye kendi seçecekse (lider kendisi, lider yok, hedef geçersiz) null.
func get_shared_target(enemy: Enemy) -> Node3D:
	if state != State.ATTACK or leader == null or leader == enemy or not is_instance_valid(leader._target):
		return null
	return leader._target if enemy._is_target_valid(leader._target) else null


# --- Toplanma, saldırı, dağılma ---

func _tick_gather(delta: float, heroes: Array[Player]) -> void:
	if _members.is_empty():
		return
	_age += delta
	var is_complete: bool = pending <= 0
	for member: Member in _members:
		if _is_disturbed(member.enemy, heroes):
			_attack()
			return
		if not member.has_arrived:
			member.has_arrived = _get_flat_distance(member.enemy.global_position, member.point) <= ARRIVE_DISTANCE
			is_complete = is_complete and member.has_arrived
			continue
		member.taunt_timer -= delta
		if member.taunt_timer <= 0.0 and member.enemy._rig != null and not member.enemy.status.is_immobilized():
			member.taunt_timer = randf_range(TAUNT_INTERVAL.x, TAUNT_INTERVAL.y)
			member.enemy._rig.trigger_taunt_anim()
	if _waited >= 0.0:
		_waited += delta
	elif _age >= MAX_WALK_SECONDS or _members.any(func(member: Member) -> bool: return member.has_arrived):
		_waited = 0.0
	if _waited >= 0.0:
		_pulse_timer -= delta
		if _pulse_timer <= 0.0:
			_pulse_timer = PULSE_INTERVAL
			VfxHelper.spawn_ring(_members[0].enemy.get_parent(), _rally, PULSE_RADIUS, COLOR, 0.6)
	if _waited >= _tuning.gather_max_seconds or (is_complete and _waited >= _tuning.gather_min_seconds):
		_attack()


func _is_disturbed(enemy: Enemy, heroes: Array[Player]) -> bool:
	if enemy.behavior != null and enemy.behavior.is_pulled():
		return true
	return heroes.any(func(hero: Player) -> bool:
		return _get_flat_distance(enemy.global_position, hero.global_position) <= _tuning.alert_distance)


func _attack() -> void:
	state = State.ATTACK
	for member: Member in _members:
		member.enemy._repath_timer = 0.0
	if leader != null:
		VfxHelper.spawn_floating_text(leader.get_parent(), leader.global_position + Vector3.UP * 1.6, "HÜCUM!", COLOR, true)


func _on_member_damaged(_amount: int, _is_critical: bool) -> void:
	if state == State.GATHER:
		_attack()


## Üye öldü ya da ölmeden silindi. Ölen için iki kez çağrılır, ikincisi bir şey yapmaz.
func _on_member_gone(enemy: Enemy) -> void:
	if state == State.DONE:
		return
	_members.assign(_members.filter(func(member: Member) -> bool: return member.enemy != enemy))
	if enemy != leader:
		return
	leader = null
	if enemy.health.is_dead() and not _members.is_empty():
		_scatter(enemy)
	else:
		finish(false)


func _scatter(dead_leader: Enemy) -> void:
	state = State.SCATTER
	_scatter_left = _tuning.scatter_seconds
	for member: Member in _members:
		var enemy: Enemy = member.enemy
		# Hedefi yoksa ölen liderden uzağa.
		var from: Vector3 = enemy._target.global_position if is_instance_valid(enemy._target) else dead_leader.global_position
		var away: Vector3 = enemy.global_position - from
		away.y = 0.0
		away = away.normalized() if away.length_squared() > 0.01 else Vector3.BACK
		member.point = HordeSpawner.get_ground_point(enemy.get_world_3d().navigation_map,
			enemy.global_position + away.rotated(Vector3.UP, randf_range(-0.6, 0.6)) * _tuning.scatter_distance)
		enemy._repath_timer = 0.0
	VfxHelper.spawn_floating_text(dead_leader.get_parent(), dead_leader.global_position + Vector3.UP * 1.6, "LİDER DÜŞTÜ!", COLOR, true)


## Doğma yerinden en yakın kahramana giden yolda, kahramana gather_distance kala.
func _find_rally(enemy: Enemy, heroes: Array[Player]) -> void:
	_rally = enemy.global_position
	var hero: Player = null
	for candidate: Player in heroes:
		if hero == null or _get_flat_distance(_rally, candidate.global_position) < _get_flat_distance(_rally, hero.global_position):
			hero = candidate
	if hero == null:
		return
	var nav_map: RID = enemy.get_world_3d().navigation_map
	var path: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, _rally, hero.global_position, true)
	var left: float = _tuning.gather_distance
	for i: int in range(path.size() - 1, 0, -1):
		var step: float = path[i].distance_to(path[i - 1])
		if step >= left:
			_rally = path[i].move_toward(path[i - 1], left)
			break
		left -= step
	var side: Vector3 = (hero.global_position - _rally).cross(Vector3.UP).normalized()
	_rally = HordeSpawner.get_ground_point(nav_map, _rally + side * SIDE_STEP * [0.0, 1.0, -1.0][_lane % 3])
	_forward = hero.global_position - _rally
	_forward.y = 0.0
	_forward = _forward.normalized()


static func _get_flat_distance(from: Vector3, to: Vector3) -> float:
	return Vector2(to.x - from.x, to.z - from.z).length()
