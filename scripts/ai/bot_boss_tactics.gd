class_name BotBossTactics
extends RefCounted
## Test botunun boss dövüşü (issue #159): işaretten kaçar, tank değilse sırta geçer, büyüyü bozmaya çalışır.
## İnsan gibi biraz geç fark eder ve bazen kaçırır; iki ayar da boss dosyasındadır (BossProfile, "Test botları").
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


func _init(bot: AllyBot, player: Player) -> void:
	_bot = bot
	_player = player


static func find_boss(enemies: Array[Enemy]) -> Enemy:
	for enemy: Enemy in enemies:
		if enemy.behavior is VaelorBehavior:
			return enemy
	return null


## Boss'a özel bir iş yaptıysa true; o zaman normal bot davranışı bu adımda çalışmaz.
func think(delta: float, enemies: Array[Enemy]) -> bool:
	_clock += delta
	var boss: Enemy = find_boss(enemies)
	if boss == null:
		_noticed_at.clear()
		return false
	var vaelor := boss.behavior as VaelorBehavior
	if _dodge(boss, vaelor.profile):
		return true
	if _interrupt(boss, vaelor):
		return true
	return _go_behind(boss, vaelor, enemies)


# --- İşaretten kaçma ---

func _dodge(boss: Enemy, profile: BossProfile) -> bool:
	var is_blocked: bool = false
	for node: Node in _bot.get_tree().get_nodes_in_group(Telegraph.GROUP):
		var telegraph := node as Telegraph
		if telegraph.has_struck() or not _has_noticed(telegraph.get_instance_id(), profile):
			continue
		if telegraph.contains(_player.global_position, EDGE_MARGIN):
			_leave(telegraph)
			return true
		# Dışarıda: boss'a yürürken içine girmesin.
		if telegraph.contains(boss.global_position, EDGE_MARGIN):
			is_blocked = true
	if not is_blocked or _player._attack.is_in_range(_player, boss):
		return false
	if not _player.is_idle():
		_player.halt()
	return true


## Yürüyerek yetişemezse kaçınma atar.
func _leave(telegraph: Telegraph) -> void:
	var exit: Vector3 = _get_exit(telegraph)
	var distance: float = _bot._distance_to_point(exit) - EXIT_DISTANCE
	if distance > telegraph.get_seconds_left() * _player.move_speed and _player.evade_charges > 0 and _player.trigger_evade(exit):
		return
	_bot._move_to(exit)


## Dairede dışa, çizgide yakın yana. O taraf duvarsa öbür yana.
func _get_exit(telegraph: Telegraph) -> Vector3:
	var position: Vector3 = _player.global_position
	var local: Vector3 = telegraph.global_transform.affine_inverse() * position
	var half: float = telegraph.size.x * 0.5 + EDGE_MARGIN + EXIT_DISTANCE
	if telegraph.shape == Telegraph.Shape.CIRCLE:
		var outward := Vector3(local.x, 0.0, local.z)
		if outward.length_squared() < 0.01:
			outward = Vector3.BACK
		return _to_ground(telegraph.global_transform * (outward.normalized() * half))
	var side: float = 1.0 if local.x >= 0.0 else -1.0
	var wanted: Vector3 = telegraph.global_transform * Vector3(side * half, 0.0, local.z)
	var exit: Vector3 = _to_ground(wanted)
	if telegraph.contains(exit):
		exit = _to_ground(telegraph.global_transform * Vector3(-side * half, 0.0, local.z))
	return exit


# --- Büyüyü bozma ---

func _interrupt(boss: Enemy, vaelor: VaelorBehavior) -> bool:
	var key: int = boss.get_instance_id()
	if not vaelor.is_casting():
		if _was_casting:
			_was_casting = false
			_noticed_at.erase(key)
		return false
	_was_casting = true
	if boss.status.is_immobilized() or not _has_noticed(key, vaelor.profile):
		return false
	for slot: int in [1, 2, 3, 4]:
		if not _player.abilities.can_cast(slot) or not _can_control(slot):
			continue
		var skill: ArpgSkillData = _player.abilities.get_skill(slot)
		var reach: float = skill.radius if skill.target_type == ArpgSkillData.TargetType.SELF_INSTANT else maxf(skill.cast_range, skill.radius)
		if _bot._distance_to(boss) <= reach * 0.9:
			_player._request_cast_skill(slot, boss.global_position)
		else:
			_bot._move_to(boss.global_position)
		return true
	return false


## Yetenek tek başına sersemletir ya da dondurur mu? Kitin sayı tablosundan okunur.
func _can_control(slot: int) -> bool:
	var numbers: Dictionary = _player.abilities.get_skill_numbers(_player.abilities.get_skill(slot).id)
	return numbers.has("stun") or numbers.has("freeze") or int(numbers.get("chill", 0)) >= 2


# --- Sırt ---

## Boss'un hedefi değilse ve tank değilse arkasına geçer. Sersemken her yön aynıdır.
func _go_behind(boss: Enemy, vaelor: VaelorBehavior, enemies: Array[Enemy]) -> bool:
	if _is_tank() or boss._target == _player or vaelor.is_staggered():
		return false
	var reach: float = _player._attack.attack_range
	var distance: float = reach * RANGED_DISTANCE if _player.arpg_hero_data.is_ranged else reach * 0.8
	var behind: Vector3 = _to_ground(boss.global_position + boss.global_basis.z.normalized() * distance)
	if vaelor.get_side(_player.global_position) != VaelorBehavior.Facing.BACK and _bot._distance_to_point(behind) > BACK_TOLERANCE:
		_bot._move_to(_go_around(boss, behind))
		return true
	if not _bot._try_cast(boss, enemies):
		_bot._attack(boss)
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
	return _to_ground(boss.global_position + from.normalized().rotated(Vector3.UP, signf(angle) * PI / 3.0) * maxf(to.length(), 2.5))


func _is_tank() -> bool:
	return _player.arpg_hero_data.main_role == ArpgHeroData.Role.FRONTLINE


# --- Yardımcılar ---

## İlk görüşte gecikmeyi ve hata zarını belirler.
func _has_noticed(key: int, profile: BossProfile) -> bool:
	if not _noticed_at.has(key):
		_noticed_at[key] = INF if randf() < profile.bot_mistake_chance else _clock + profile.bot_reaction_seconds
	return _clock >= _noticed_at[key]


func _to_ground(point: Vector3) -> Vector3:
	return HordeSpawner.get_ground_point(_player.get_world_3d().navigation_map, point)
