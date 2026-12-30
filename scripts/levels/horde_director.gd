class_name HordeDirector
extends Node
## Horde testinin yöneticisi (issue #86): hazır dalgaları gönderir, düşman seviyesini, oyuncu sayısını ve
## çarpanları uygular, davranış profillerini takar. CombatTestMap haritaya ekler, F2 > Horde sekmesi yönetir.
## Başka haritada yoktur; bu yüzden oralarda düşmanlar eskisi gibi davranır.
##
## Ayar değişince yaşayan düşmanlar da hemen güncellenir (bir sonraki fizik karesinde, toplu).
## F2 > Genel'den doğurulan düşmanlar da aynı ayarları kullanır (create_archetype).
##
## Hayatta kalma modunun akışı SurvivalRun'dadır (issue #146), burası sadece istediği dalgayı doğurur
## (send_survival_wave). O dalganın düşmanları F2 ayarlarını değil, kendi SurvivalWave'ini kullanır.
##
## Ağ notu: bütün kararlar sadece sunucuda verilir (multiplayer.is_server()). Doğan düşmanlar istemciye
## CoopMap'in EnemySpawner'ı ile gider. Düğüm istemcide de vardır ama bir şey yapmaz.

## Yeni dalga yola çıktı.
signal wave_started(number: int, wave_name: String, enemy_count: int)
## Dalganın bütün düşmanları öldü. seconds: gönderilmesinden son ölüme kadar.
signal wave_cleared(number: int, seconds: float)
## end_run çağrıldı: görev bitti ya da parti dizilişi değişti. Süren hayatta kalma denemesi de biter.
signal run_ended
## Dalganın bir düşmanı doğdu.
signal enemy_spawned(enemy: Enemy, wave_number: int)

enum LevelMode { EQUAL, FIXED, OFFSET }

const GROUP: StringName = &"horde_director"
const MAX_LEVEL: int = 40
const MAX_VIRTUAL_PLAYERS: int = 5
## Dalga partiden bu kadar uzakta doğar. Yer uygun değilse sıradaki mesafe denenir.
const SPAWN_DISTANCES: PackedFloat32Array = [19.0, 16.0, 13.0]
## Doğma noktası bir oyuncuya bundan yakın olamaz.
const MIN_PLAYER_DISTANCE: float = 9.0
const SPAWN_JITTER: float = 1.8
## Elit düşmanın can ve hasar çarpanı (kampanyayla aynı).
const ELITE_HEALTH: float = 1.65
const ELITE_DAMAGE: float = 1.3
const ELITE_AFFIXES: PackedStringArray = ["molten", "frost", "vampiric", "hasted"]
## Hayatta kalma düşmanının bağlı olduğu SurvivalWave.
const SURVIVAL_META: StringName = &"survival_wave"
## Kuşatma sayımı ve takımlar (Squad) bu aralıkla yürür, her karede değil (issue #147).
const CROWD_INTERVAL: float = 0.2

# --- Ayarlar (F2 > Horde). Değiştirdikten sonra apply_settings() çağır. ---
var speed_multiplier: float = 1.0
var health_multiplier: float = 1.0
var damage_multiplier: float = 1.0
var wave_interval: float = 35.0
var wave_size: int = 12
var max_alive: int = 40
## 1, 2 ya da 4 yön.
var direction_count: int = 2
var level_mode: LevelMode = LevelMode.EQUAL
var fixed_level: int = 1
var level_offset: int = 0
var virtual_players: int = 1
## Kapalıyken bütün düşmanlar aynı taraftadır. Açıkken goblinler ve güneş yaratıkları birbirine saldırır.
var faction_war: bool = false
## Kuşatma (issue #147): kahramanın dibindeki kalabalık daha isabetli vurur. Hayatta kalmada survival_siege geçerlidir.
var siege_enabled: bool = true
## Tip -> profil. Yoksa BehaviorCatalog.DEFAULTS geçerlidir.
var behavior_overrides: Dictionary[String, StringName] = {}
var selected_wave: HordeWave
## Elle gönderilen dalganın tarzı (HordeWave.Style). -1: dalganın kendi tarzı. Hayatta kalmayı etkilemez.
var style_override: int = -1
## Tip -> boss ayarları (issue #159). Harita doldurur; boşsa tip sabit değerleriyle kalır.
var boss_profiles: Dictionary[String, BossProfile] = {}
## Tip -> normal düşmanın karakter kâğıdı (issue #168). Harita sunucuda da istemcide de doldurur; haritayla
## birlikte silinir, başka haritaya geçmez.
var minion_sheets: Dictionary[String, MinionSheet] = {}

# --- Durum (sadece sunucuda dolar) ---
## Dalgalar wave_interval'da bir kendiliğinden geliyor mu?
var is_running: bool = false
## Hayatta kalma denemesi sürüyor (SurvivalRun açar). Elle dalga gönderme ve otomatik akış kapalıdır.
var is_survival: bool = false
## Hayatta kalmada kuşatma (SurvivalRun yazar): eski eğride kapalı, tehdit bütçesinde açık.
var survival_siege: bool = false
## Son gönderilen hayatta kalma dalgası. Deneme yoksa null.
var survival_wave: SurvivalWave
var wave_number: int = 0

var _map: CoopMap
var _enemies: Node3D
var _spawner: HordeSpawner
var _is_dirty: bool = false
var _wave_timer: float = 0.0
var _spawn_timer: float = 0.0
var _is_queue_paused: bool = false
var _crowd_timer: float = 0.0
## Bitmemiş takımlar (koordineli dalgalar).
var _squads: Array[Squad] = []
## Doğmayı bekleyenler: {"entry": HordeWaveEntry, "is_elite": bool, "gate": Dictionary, "wave": int,
## "survival": SurvivalWave ya da null, "delay": float, "squad": Squad ya da null, "is_leader": bool,
## "is_chaotic": bool}. delay: bundan sonrakinin kaç saniye bekleyeceği.
var _queue: Array[Dictionary] = []
## Bitmemiş dalgalar: numara -> {"remaining": int, "time": float, "is_valid": bool}.
var _waves: Dictionary[int, Dictionary] = {}


func setup(map: CoopMap, enemies: Node3D) -> void:
	_map = map
	_enemies = enemies


func _ready() -> void:
	add_to_group(GROUP)
	_spawner = HordeSpawner.new()
	_spawner.name = "WaveSpawner"
	_spawner.auto_fill = false
	_spawner.enemies_container = _enemies
	add_child(_spawner)
	if multiplayer.is_server():
		_enemies.child_entered_tree.connect(_on_enemy_entered)


## Sunucuda çalışır: kuyruktaki düşmanları doğurur, süresi gelince yeni dalga gönderir.
func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	if _is_dirty:
		_is_dirty = false
		_retune_enemies()
	for number: int in _waves:
		_waves[number]["time"] += delta
	_crowd_timer -= delta
	if _crowd_timer <= 0.0:
		_crowd_timer = CROWD_INTERVAL
		_update_siege()
		_update_squads()
	# Parti ölüyken dalga beklesin (Arena'daki gibi).
	if _get_targets().is_empty():
		return
	_process_queue(delta)
	if not is_running:
		return
	_wave_timer -= delta
	# Önceki dalga daha doğamadıysa (en fazla düşman sınırı) yenisi üstüne binmesin.
	if _wave_timer <= 0.0 and _queue.is_empty():
		send_wave()


## Bu düğümün içinde olduğu haritanın yöneticisi. Harita HordeDirector kullanmıyorsa null.
## Gruptaki ilk düğüm yetmez: harita değişirken eskisi henüz silinmemiş olabilir.
static func find_for(node: Node) -> HordeDirector:
	for candidate: Node in node.get_tree().get_nodes_in_group(GROUP):
		if candidate.get_parent().is_ancestor_of(node):
			return candidate as HordeDirector
	return null


# --- Dalga kontrolü (sunucu) ---

## Seçili dalgayı hemen gönderir. Otomatik akış açıksa süre baştan başlar.
func send_wave() -> void:
	if not multiplayer.is_server() or selected_wave == null or is_survival:
		return
	wave_number += 1
	_wave_timer = wave_interval
	_queue_wave(selected_wave, wave_size, direction_count, null)


## Hayatta kalma dalgasını gönderir (SurvivalRun çağırır). F2 kaydırıcıları kullanılmaz.
func send_survival_wave(survival: SurvivalWave) -> void:
	if not multiplayer.is_server():
		return
	wave_number = survival.number
	survival_wave = survival
	_queue_wave(survival.wave, survival.enemy_count, survival.direction_count, survival)


func _queue_wave(wave: HordeWave, count: int, directions: int, survival: SurvivalWave) -> void:
	_is_queue_paused = false
	var list: Array[HordeWaveEntry] = wave.build_list(count)
	if list.is_empty():
		return
	var gates: Array[Dictionary] = []
	var first_angle: float = randf() * TAU
	for i: int in directions:
		gates.append({"angle": first_angle + TAU * float(i) / float(directions), "point": Vector3.INF})
	var style: int = style_override if survival == null and style_override >= 0 else int(wave.style)
	var rows: Array[Dictionary] = []
	if style == HordeWave.Style.COORDINATED:
		rows = Squad.arrange(list, minion_sheets)
		list.assign(rows.map(func(row: Dictionary) -> HordeWaveEntry: return row["entry"]))
	var elites_left: int = survival.elite_count if survival != null else 0
	var new_squads: Array[Squad] = []
	for i: int in list.size():
		# Liste karışık geldiği için ilk uygunlar rastgeledir. Sabit sayılı satırlar (mini boss) elit yapılmaz.
		var is_elite: bool = list[i].is_elite
		if elites_left > 0 and not is_elite and list[i].fixed_count == 0:
			is_elite = true
			elites_left -= 1
		var squad: Squad = rows[i]["squad"] if not rows.is_empty() else null
		var gate_index: int = i
		if squad != null:
			# Takımın hepsi aynı yönden gelir, takımlar sırayla yön değiştirir.
			if squad not in new_squads:
				squad.set_lane(new_squads.size() / gates.size())
				new_squads.append(squad)
			gate_index = new_squads.find(squad)
		_queue.append({"entry": list[i], "is_elite": is_elite, "gate": gates[gate_index % gates.size()], "wave": wave_number,
			"survival": survival, "delay": wave.spawn_seconds / float(list.size()), "squad": squad,
			"is_leader": squad != null and rows[i]["is_leader"], "is_chaotic": style != HordeWave.Style.NONE and squad == null})
	_squads.append_array(new_squads)
	_waves[wave_number] = {"remaining": list.size(), "time": 0.0, "is_valid": true}
	wave_started.emit(wave_number, wave.display_name, list.size())


## Otomatik akışı başlatır ya da durdurur. Durunca yarım kalan dalganın doğması da bekler.
func set_running(value: bool) -> void:
	if not multiplayer.is_server() or value == is_running or is_survival:
		return
	is_running = value
	_is_queue_paused = not value
	if value and _queue.is_empty() and _wave_timer <= 0.0:
		send_wave()


## Deneme bitti: parti öldü ya da görev bitirildi (MissionState.mission_ended). Düşmanları MissionState siler.
func end_run() -> void:
	if not multiplayer.is_server():
		return
	run_ended.emit()
	reset_run()


## Bekleyen düşmanlar doğmaz (F2 > "Hepsini sil").
func clear_queue() -> void:
	for item: Dictionary in _queue:
		_waves.erase(item["wave"])
	_queue.clear()
	for squad: Squad in _squads:
		squad.pending = 0


func get_queue_size() -> int:
	return _queue.size()


func get_alive_count() -> int:
	return _get_enemies().size()


## Dalganın doğmayı bekleyenler dahil kalan düşmanı.
func get_wave_remaining(number: int) -> int:
	return _waves[number]["remaining"] if _waves.has(number) else 0


## Dalga artık beklenmiyor (takılan düşman). Kalanlar yaşar, temizleme süresi yazılmaz.
func abandon_wave(number: int) -> void:
	_waves.erase(number)


## Yaşayan hayatta kalma düşmanları.
func get_survival_enemies() -> Array[Enemy]:
	return _get_enemies().filter(func(enemy: Enemy) -> bool: return enemy.has_meta(SURVIVAL_META))


func get_seconds_to_next_wave() -> float:
	return maxf(_wave_timer, 0.0) if is_running else 0.0


static func format_time(seconds: float) -> String:
	return "%d dk %02d sn" % [floori(seconds / 60.0), int(seconds) % 60]


## Bütün sayaçları ve bekleyen düşmanları sıfırlar. Yaşayan düşmanlara dokunmaz.
func reset_run() -> void:
	is_running = false
	is_survival = false
	survival_siege = false
	survival_wave = null
	wave_number = 0
	_wave_timer = 0.0
	_is_queue_paused = false
	_queue.clear()
	_waves.clear()
	for squad: Squad in _squads:
		squad.finish(false)
	_squads.clear()


# --- Seviye, çarpanlar ve davranış (sunucu) ---

## Ayar değişti: yaşayan düşmanlar bir sonraki fizik karesinde güncellenir.
func apply_settings() -> void:
	_is_dirty = true


## Düşman seviyesi. Co-op'ta oyuncu seviyesi partinin ortalamasıdır.
func get_enemy_level() -> int:
	if level_mode == LevelMode.FIXED:
		return clampi(fixed_level, 1, MAX_LEVEL)
	var total: int = 0
	var players: Array[Player] = _map.get_all_players()
	for player: Player in players:
		total += player.level
	var level: int = roundi(float(total) / float(maxi(players.size(), 1)))
	if level_mode == LevelMode.OFFSET:
		level += level_offset
	return clampi(level, 1, MAX_LEVEL)


## Son gönderilen dalganın düşman seviyesi.
func get_wave_enemy_level() -> int:
	return survival_wave.enemy_level if survival_wave != null else get_enemy_level()


## Sanal oyuncu sayısı ile partinin (gerçek oyuncular + botlar) büyük olanı. İkisi toplanmaz.
func get_player_count() -> int:
	return maxi(virtual_players, _map.get_all_players().size())


## Ölçüm kutusu için: hangi sayı kullanılıyor (issue #87).
func describe_player_count() -> String:
	var bots: int = _map.get_all_players().size() - _map.get_real_players().size()
	return "%d kişilik (sanal %d, oyuncu %d + bot %d)" % [
		get_player_count(), virtual_players, _map.get_real_players().size(), bots]


## Verilen tipin değerleri. survival null ise şu anki F2 ayarlarıyla (seviye, oyuncu sayısı, çarpanlar,
## taraf). Doluysa o dalganın sabit değerleriyle: oyuncu seviye atlayınca yaşayan düşman güçlenmez.
## Kâğıtlı düşmana (minion_sheets) seviye, oyuncu sayısı ve hayatta kalma çarpanı uygulanmaz.
func create_archetype(archetype_id: String, affix: String = "", survival: SurvivalWave = null) -> EnemyArchetype:
	var sheet: MinionSheet = minion_sheets.get(archetype_id)
	var a: EnemyArchetype = EnemyArchetype.create_from_sheet(sheet) if sheet != null else EnemyArchetype.create(archetype_id, 1)
	if boss_profiles.has(archetype_id):
		a.apply_boss_profile(boss_profiles[archetype_id])
	var health: float = float(a.max_health)
	var damage: float = float(a.damage)
	if survival != null and sheet == null:
		# Parti büyüklüğü bu çarpanların içindedir (SurvivalCurve.get_wave).
		health = float(a.max_health) * (survival.boss_health_multiplier if a.is_miniboss else survival.health_multiplier)
		damage = float(a.damage) * survival.damage_multiplier
		# Zırh sınıfı, isabet ve kurtarmalar. Buradan gelen can ve hasar kullanılmaz.
		a.apply_level(survival.enemy_level, 1)
	elif survival == null:
		if sheet == null:
			a.apply_level(get_enemy_level(), get_player_count())
		a.move_speed *= speed_multiplier
		health = float(a.max_health) * health_multiplier
		damage = float(a.damage) * damage_multiplier
	if not affix.is_empty():
		health *= ELITE_HEALTH
		damage *= ELITE_DAMAGE
		if affix == "hasted":
			a.move_speed *= Enemy.HASTED_MULTIPLIER
			a.attack_speed *= Enemy.HASTED_MULTIPLIER
	a.max_health = maxi(roundi(health), 1)
	a.damage = maxi(roundi(damage), 1)
	if not faction_war or survival != null:
		a.faction = Faction.Id.SUN_CREATURES
	return a


## Boss dosyası olan tip, F2'den başka profil seçilmediyse boss davranışını alır.
func _create_behavior(archetype_id: String, profile_id: StringName) -> EnemyBehavior:
	if profile_id.is_empty() and boss_profiles.has(archetype_id):
		return VaelorBehavior.new(boss_profiles[archetype_id])
	return BehaviorCatalog.create(profile_id)


func get_behavior_id(archetype_id: String) -> StringName:
	return behavior_overrides.get(archetype_id, get_default_behavior_id(archetype_id))


## F2'den değiştirilmemiş profil: varsa karakter kâğıdındaki, yoksa BehaviorCatalog.DEFAULTS.
func get_default_behavior_id(archetype_id: String) -> StringName:
	if minion_sheets.has(archetype_id):
		return minion_sheets[archetype_id].behavior
	return BehaviorCatalog.DEFAULTS.get(archetype_id, &"")


## profile_id boşsa tipin varsayılan profili geri gelir. Yaşayan düşmanlar da hemen değişir.
func set_behavior_override(archetype_id: String, profile_id: StringName) -> void:
	if not multiplayer.is_server():
		return
	if profile_id.is_empty():
		behavior_overrides.erase(archetype_id)
	else:
		behavior_overrides[archetype_id] = profile_id
	for enemy: Enemy in _get_enemies():
		if enemy.archetype_id == archetype_id and not enemy.has_meta(SURVIVAL_META):
			enemy.set_behavior(_create_behavior(archetype_id, get_behavior_id(archetype_id)))


func _retune_enemies() -> void:
	for enemy: Enemy in _get_enemies():
		# get_meta'nın varsayılanı null olunca Godot yine hata yazar, bu yüzden önce has_meta.
		var survival: SurvivalWave = enemy.get_meta(SURVIVAL_META) if enemy.has_meta(SURVIVAL_META) else null
		enemy.retune(create_archetype(enemy.archetype_id, enemy.elite_affix, survival))


## Haritaya giren her düşman (dalga ya da F2 > Genel) hazır olunca profilini alır.
func _on_enemy_entered(node: Node) -> void:
	var enemy := node as Enemy
	if enemy == null:
		return
	enemy.ready.connect(func() -> void:
		enemy.set_behavior(_create_behavior(enemy.archetype_id, get_behavior_id(enemy.archetype_id))), CONNECT_ONE_SHOT)


func _get_enemies() -> Array[Enemy]:
	var result: Array[Enemy] = []
	for node: Node in _enemies.get_children():
		var enemy := node as Enemy
		if enemy != null and not enemy.is_queued_for_deletion() and not enemy.health.is_dead():
			result.append(enemy)
	return result


# --- Kuşatma (sunucu, issue #147) ---

func is_siege_active() -> bool:
	return survival_siege if is_survival else siege_enabled


## Her kahramanın dibindeki düşmanları sayar ve bonusu kahramana yazar, yerdekine 0. Vuruşta CombatStats okur.
func _update_siege() -> void:
	var points := PackedVector2Array()
	if is_siege_active():
		for enemy: Enemy in _get_enemies():
			if _can_besiege(enemy):
				points.append(Vector2(enemy.global_position.x, enemy.global_position.z))
	var radius_squared: float = pow(StatRules.get_rules().siege_radius, 2.0)
	for player: Player in _map.get_all_players():
		var center := Vector2(player.global_position.x, player.global_position.z)
		var count: int = 0
		for point: Vector2 in points:
			if point.distance_squared_to(center) <= radius_squared:
				count += 1
		player.net_siege = 0 if not player.health.can_be_hit() else StatRules.siege_bonus(count, _get_class_armor(player))


## Takımları yürütür. Yerdeki kahraman yakında sayılmaz.
func _update_squads() -> void:
	if _squads.is_empty():
		return
	var heroes: Array[Player] = _get_targets().filter(func(player: Player) -> bool: return player.health.can_be_hit())
	for squad: Squad in _squads:
		squad.tick(CROWD_INTERVAL, heroes)
	_squads.assign(_squads.filter(func(squad: Squad) -> bool: return squad.state != Squad.State.DONE))


func _get_class_armor(player: Player) -> int:
	return player.stat_block.class_data.ac_armor if player.stat_block != null else 0


## Sadece yakın dövüşe girebilen düşman kuşatır. can_process: F2 > "Dondur" ile durdurulan sayılmaz.
func _can_besiege(enemy: Enemy) -> bool:
	if enemy.is_ranged or enemy.net_hidden or enemy.is_held or enemy is TrainingDummy:
		return false
	if enemy.status.is_immobilized() or not enemy.can_process():
		return false
	if enemy.behavior != null and enemy.behavior.is_ordered():
		return false  # Toplanan ya da dağılan takım.
	var retreater := enemy.behavior as RetreaterBehavior
	return retreater == null or not retreater.is_retreating()


# --- Doğurma (sunucu) ---

func _process_queue(delta: float) -> void:
	_spawn_timer -= delta
	if _queue.is_empty() or _is_queue_paused or _spawn_timer > 0.0:
		return
	var survival: SurvivalWave = _queue[0]["survival"]
	if get_alive_count() >= (survival.max_alive if survival != null else max_alive):
		return
	var item: Dictionary = _queue.pop_front()
	_spawn_timer = item["delay"]
	var entry: HordeWaveEntry = item["entry"]
	var affix: String = ELITE_AFFIXES[randi() % ELITE_AFFIXES.size()] if item["is_elite"] else ""
	var archetype: EnemyArchetype = create_archetype(entry.archetype_id, affix, survival)
	var jitter := Vector3(randf_range(-SPAWN_JITTER, SPAWN_JITTER), 0.0, randf_range(-SPAWN_JITTER, SPAWN_JITTER))
	var point: Vector3 = HordeSpawner.get_ground_point(_get_nav_map(), _get_gate_point(item["gate"]) + jitter)
	var enemy: Enemy = _spawner.spawn_at(archetype, point, affix)
	if survival != null:
		enemy.set_meta(SURVIVAL_META, survival)
		# Doğarken F2'deki profili aldı: denemede tipin varsayılanı geçerlidir.
		enemy.set_behavior(_create_behavior(entry.archetype_id, get_default_behavior_id(entry.archetype_id)))
	if item["squad"] != null:
		(item["squad"] as Squad).join(enemy, item["is_leader"], _get_targets())
	elif item["is_chaotic"] and enemy.behavior != null and not enemy.is_miniboss:
		enemy.behavior.is_chaotic = true
	enemy.tree_exiting.connect(_on_wave_enemy_gone.bind(enemy, item["wave"]))
	enemy_spawned.emit(enemy, item["wave"])


## Dalganın bir düşmanı gitti. Ölmeden silindiyse dalganın temizleme süresi sayılmaz.
func _on_wave_enemy_gone(enemy: Enemy, number: int) -> void:
	if not _waves.has(number):
		return
	var wave: Dictionary = _waves[number]
	wave["remaining"] -= 1
	if not enemy.health.is_dead():
		wave["is_valid"] = false
	if wave["remaining"] > 0:
		return
	_waves.erase(number)
	if wave["is_valid"]:
		wave_cleared.emit(number, wave["time"])


## Kapının doğma noktası. Oyuncular yaklaştıysa ya da çok uzaklaştıysa yeniden bulunur.
func _get_gate_point(gate: Dictionary) -> Vector3:
	var point: Vector3 = gate["point"]
	if point == Vector3.INF or not _is_good_distance(point):
		point = _find_gate_point(gate["angle"])
		gate["point"] = point
		VfxHelper.spawn_ring(_enemies, point, 2.2, Color(1.0, 0.4, 0.15), 0.6)
	return point


func _is_good_distance(point: Vector3) -> bool:
	var nearest: float = INF
	for player: Player in _get_targets():
		nearest = minf(nearest, player.global_position.distance_to(point))
	return nearest >= MIN_PLAYER_DISTANCE and nearest <= SPAWN_DISTANCES[0] * 1.6


## Partinin çevresinde, istenen yöne en yakın, partiyle aynı yükseklikte ve partiye yürünebilen nokta.
func _find_gate_point(angle: float) -> Vector3:
	var nav_map: RID = _get_nav_map()
	var players: Array[Player] = _get_targets()
	var center := Vector3.ZERO
	for player: Player in players:
		center += player.global_position / float(players.size())
	# Parti dağınıksa orta nokta duvarın içine düşebilir: en yakın oyuncuya yürünebilsin yeter.
	var goal: Vector3 = players[0].global_position
	for turn: float in [0.0, 0.35, -0.35, 0.7, -0.7, 1.1, -1.1, 1.6, -1.6, 2.2, -2.2, PI]:
		var direction := Vector3(sin(angle + turn), 0.0, cos(angle + turn))
		for distance: float in SPAWN_DISTANCES:
			var wanted: Vector3 = center + direction * distance
			var point: Vector3 = HordeSpawner.get_ground_point(nav_map, wanted)
			if absf(point.y - goal.y) > 0.6 or Vector2(point.x - wanted.x, point.z - wanted.z).length() > 2.0:
				continue
			if not _is_good_distance(point):
				continue
			var path: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, point, goal, true)
			if not path.is_empty() and path[path.size() - 1].distance_to(goal) <= 2.0:
				return point
	return HordeSpawner.get_ground_point(nav_map, center + Vector3(sin(angle), 0.0, cos(angle)) * SPAWN_DISTANCES[0])


## Yaşayan oyuncular ("players" grubundan ölünce çıkarlar).
func _get_targets() -> Array[Player]:
	var result: Array[Player] = []
	for node: Node in get_tree().get_nodes_in_group(&"players"):
		var player := node as Player
		if player != null and not player.health.is_dead():
			result.append(player)
	return result


func _get_nav_map() -> RID:
	return _enemies.get_world_3d().navigation_map
