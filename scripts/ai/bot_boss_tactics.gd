class_name BotBossTactics
extends RefCounted
## Test botunun boss dövüşü (issue #159): işaretten kaçar, tank değilse sırta geçer, büyüyü bozmaya çalışır.
## İnsan gibi biraz geç fark eder ve bazen kaçırır; iki ayar da boss dosyasındadır (BossProfile, "Test botları").
##
## Şef'in dairesinden de kaçar (issue #147), ayarı BotTuning'dedir. Sırta geçme ve büyü bozma sadece boss'tadır.
##
## Hangi adımın ne zaman çalıştığını AllyBot._think belirler (issue #148).
##
## Ağ notu: AllyBot gibi sadece sunucuda çalışır ve emirleri oyuncununkiyle aynı yoldan verir.

## İşaretin kenarına bırakılan pay (m).
const EDGE_MARGIN: float = 0.5
const EXIT_DISTANCE: float = 1.2
## Sırttaki yeri bundan çok kaydıysa yeniden yürür (m).
const BACK_TOLERANCE: float = 1.2
## Uzak menzilli bot, menzilinin bu oranında durur.
const RANGED_DISTANCE: float = 0.65

var _bot: AllyBot
var _player: Player
## Görülen işaret ya da büyü -> fark edeceği an (sn). INF: kaçırdı.
var _noticed_at: Dictionary[int, float] = {}
var _clock: float = 0.0
## Büyüler sayılır, her büyü ayrı fark edilir.
var _was_casting: bool = false
## Çevredeki boss. Yoksa null.
var _boss: Enemy
## Önceki düşünmede de işaretten kaçıyordu.
var _was_leaving: bool = false
var _vaelor: VaelorBehavior


func _init(bot: AllyBot, player: Player) -> void:
	_bot = bot
	_player = player


static func find_boss(enemies: Array[Enemy]) -> Enemy:
	for enemy: Enemy in enemies:
		if enemy.behavior is VaelorBehavior:
			return enemy
	return null


## Her düşünmede ilk çağrılır: boss çevrede mi? Aşağıdaki adımlar boss yoksa false döner.
func observe(delta: float, enemies: Array[Enemy]) -> void:
	_clock += delta
	_boss = find_boss(enemies)
	_vaelor = _boss.behavior as VaelorBehavior if _boss != null else null
	if _boss == null and _bot.get_tree().get_first_node_in_group(Telegraph.GROUP) == null:
		_noticed_at.clear()


func is_boss_target() -> bool:
	return is_instance_valid(_boss) and _boss._target == _player


# --- İşaretten kaçma ---

## Fark ettiği işaretin içindeyse çıkar.
func dodge() -> bool:
	for telegraph: Telegraph in _get_noticed_telegraphs():
		if telegraph.contains(_player.global_position, EDGE_MARGIN):
			_leave(telegraph)
			_was_leaving = true
			return true
	_was_leaving = false
	return false


## Nokta, fark ettiği bir işaretin içinde mi?
func is_in_danger(point: Vector3) -> bool:
	return _get_noticed_telegraphs().any(func(telegraph: Telegraph) -> bool: return telegraph.contains(point, EDGE_MARGIN))


func _get_noticed_telegraphs() -> Array[Telegraph]:
	var result: Array[Telegraph] = []
	for node: Node in _bot.get_tree().get_nodes_in_group(Telegraph.GROUP):
		var telegraph := node as Telegraph
		if telegraph.has_struck():
			continue
		var enemy := telegraph.get_parent() as Enemy  # Zehirci öldüyse null.
		var is_from_boss: bool = enemy != null and enemy.behavior is VaelorBehavior
		if is_from_boss and _boss == null:
			continue  # Boss çevrede değil.
		var reaction: float = _vaelor.profile.bot_reaction_seconds if is_from_boss else _bot._tuning.telegraph_reaction_seconds
		var mistake: float = _vaelor.profile.bot_mistake_chance if is_from_boss else _bot._tuning.telegraph_mistake_chance
		if _has_noticed(telegraph.get_instance_id(), reaction, mistake):
			result.append(telegraph)
	return result


## Hedef, sönmemiş bir dairenin içinde ve buradan vurulamıyor: bot içeri girip çıkmasın, dışarıda beklesin.
## Boss dövüşünde çalışmaz, orada aynı işi fight() yapar.
func must_wait_for_circle(enemy: Enemy) -> bool:
	return _boss == null and is_in_danger(enemy.global_position) and not _player._attack.is_in_range(_player, enemy)


## Yürüyerek yetişemezse ya da yolda takıldıysa kaçınma atar.
func _leave(telegraph: Telegraph) -> void:
	var exit: Vector3 = _get_exit(telegraph)
	var distance: float = _bot._distance_to_point(exit) - EXIT_DISTANCE
	var is_stuck: bool = _was_leaving and _player.velocity.length() < 1.0
	if (is_stuck or distance > telegraph.get_seconds_left() * _player.move_speed) and _player.evade_charges > 0 and _player.trigger_evade(exit):
		return
	_bot._walk_to(exit)


## Dairede dışa, çizgide yakın yana. O taraf duvarsa başka yana.
func _get_exit(telegraph: Telegraph) -> Vector3:
	var position: Vector3 = _player.global_position
	var local: Vector3 = telegraph.global_transform.affine_inverse() * position
	var half: float = telegraph.size.x * 0.5 + EDGE_MARGIN + EXIT_DISTANCE
	if telegraph.shape == Telegraph.Shape.CIRCLE:
		var outward := Vector3(local.x, 0.0, local.z)
		if outward.length_squared() < 0.01:
			outward = Vector3.BACK
		var nearest: Vector3 = _bot._to_ground(telegraph.global_transform * (outward.normalized() * half))
		for turn: float in [0.0, PI / 3.0, -PI / 3.0, TAU / 3.0, -TAU / 3.0]:
			var point: Vector3 = _bot._to_ground(telegraph.global_transform * (outward.normalized().rotated(Vector3.UP, turn) * half))
			if not telegraph.contains(point) and not _bot._puddles.is_covered(point):
				return point
		return nearest
	var side: float = 1.0 if local.x >= 0.0 else -1.0
	var wanted: Vector3 = telegraph.global_transform * Vector3(side * half, 0.0, local.z)
	var exit: Vector3 = _bot._to_ground(wanted)
	if telegraph.contains(exit):
		exit = _bot._to_ground(telegraph.global_transform * Vector3(-side * half, 0.0, local.z))
	return exit


# --- Büyüyü bozma ---

## Menzildeki ilk uygun yeteneği atar. Hiçbiri yetişmiyorsa yaklaşır.
func interrupt() -> bool:
	if _boss == null:
		return false
	var key: int = _boss.get_instance_id()
	if not _vaelor.is_casting():
		if _was_casting:
			_was_casting = false
			_noticed_at.erase(key)
		return false
	_was_casting = true
	if _boss.status.is_immobilized() or not _has_noticed(key, _vaelor.profile.bot_reaction_seconds, _vaelor.profile.bot_mistake_chance):
		return false
	var can_approach: bool = false
	for slot: int in [1, 2, 3, 4]:
		if not _player.abilities.can_cast(slot) or not _can_control(slot):
			continue
		can_approach = true
		if _bot._distance_to(_boss) <= _get_control_reach(slot) * 0.9:
			_player._request_cast_skill(slot, _get_control_point(slot))
			return true
	if can_approach:
		_bot._move_to(_boss.global_position)
	return can_approach


## Donduran atılma (ör. Veyra E) tuzağını kalktığı yere bırakır: boss'un dibinde, ondan uzağa doğru kullanılır.
func _is_trap_dash(slot: int) -> bool:
	var skill: ArpgSkillData = _player.abilities.get_skill(slot)
	return skill.target_type == ArpgSkillData.TargetType.DASH and _player.abilities.get_skill_numbers(skill.id).has("freeze")


func _get_control_reach(slot: int) -> float:
	var skill: ArpgSkillData = _player.abilities.get_skill(slot)
	if skill.target_type == ArpgSkillData.TargetType.SELF_INSTANT or _is_trap_dash(slot):
		return skill.radius
	return maxf(skill.cast_range, skill.radius)


func _get_control_point(slot: int) -> Vector3:
	return _player.global_position * 2.0 - _boss.global_position if _is_trap_dash(slot) else _boss.global_position


## Yetenek tek başına sersemletir ya da dondurur mu? Kitin sayı tablosundan okunur.
func _can_control(slot: int) -> bool:
	var numbers: Dictionary = _player.abilities.get_skill_numbers(_player.abilities.get_skill(slot).id)
	return numbers.has("stun") or numbers.has("freeze") or int(numbers.get("chill", 0)) >= 2


# --- Savaş ---

## Boss dövüşünde botun dibine gelen normal düşmanlar: önce onlar temizlenir. Tank ve boss'un hedefi boss'ta kalır.
func get_near_adds(enemies: Array[Enemy]) -> Array[Enemy]:
	if _boss == null or _is_tank() or is_boss_target():
		return []
	return enemies.filter(func(enemy: Enemy) -> bool:
		return enemy != _boss and _bot._distance_to(enemy) <= _bot._tuning.add_radius)


## Boss'un hedefi değilse ve tank değilse arkasına geçip vurur. Sersemken her yön aynıdır.
func fight(enemies: Array[Enemy]) -> bool:
	if _boss == null:
		return false
	if is_in_danger(_boss.global_position) and not _player._attack.is_in_range(_player, _boss):
		# Boss'a yürürken işaretin içine girmesin.
		_bot.intent = "İşaretin sönmesini bekliyor"
		if not _player.is_idle():
			_player.halt()
		return true
	if _is_tank() or is_boss_target() or _vaelor.is_staggered():
		return false
	if not get_near_adds(enemies).is_empty():
		return false
	_bot.intent = "Boss'un arkasına geçiyor"
	var reach: float = _player._attack.attack_range
	var distance: float = reach * RANGED_DISTANCE if _player.arpg_hero_data.is_ranged else reach * 0.8
	var behind: Vector3 = _bot._to_ground(_boss.global_position + _boss.global_basis.z.normalized() * distance)
	if _vaelor.get_side(_player.global_position) != VaelorBehavior.Facing.BACK and _bot._distance_to_point(behind) > BACK_TOLERANCE:
		_bot._move_to(_go_around(_boss, behind))
		return true
	_bot.intent = "Boss'a arkadan vuruyor"
	if not _bot._skills.try_attack(_boss, enemies):
		_bot._attack(_boss)
	return true


## Hedef boss'un öbür yanındaysa içinden değil, çevresinden dolaşır.
func _go_around(boss: Enemy, point: Vector3) -> Vector3:
	var from: Vector3 = _player.global_position - boss.global_position
	var to: Vector3 = point - boss.global_position
	from.y = 0.0
	to.y = 0.0
	var angle: float = from.signed_angle_to(to, Vector3.UP)
	if absf(angle) <= PI / 3.0:
		return point
	return _bot._to_ground(boss.global_position + from.normalized().rotated(Vector3.UP, signf(angle) * PI / 3.0) * maxf(to.length(), 2.5))


func _is_tank() -> bool:
	return _player.arpg_hero_data.main_role == ArpgHeroData.Role.FRONTLINE


# --- Yardımcılar ---

## İlk görüşte gecikmeyi ve hata zarını belirler.
func _has_noticed(key: int, reaction_seconds: float, mistake_chance: float) -> bool:
	if not _noticed_at.has(key):
		_noticed_at[key] = INF if randf() < mistake_chance else _clock + reaction_seconds
	return _clock >= _noticed_at[key]
