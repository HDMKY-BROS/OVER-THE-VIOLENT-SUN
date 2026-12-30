class_name ShieldbearerBehavior
extends EnemyBehavior
## Kalkanlı (issue #160): önden gelen hasarın çoğunu engeller, yavaş döner. Yandan ve arkadan tam hasar alır.
## Kalkanı donmuş ya da sersemken iner, vurmak için gerilirken açılır. Sayılar ShieldbearerTuning'dedir.
##
## Hasarın yönü CombatLog.hit_origin'den, o yoksa vuran kahramanın yerinden okunur.
##
## Ağ notu: sadece sunucuda çalışır. İstemci yönü Enemy.rotation, kalkanın açılmasını net_status
## (Flag.SHIELD_OPEN) ile görür.

const COLOR_BLOCK := Color(0.8, 0.88, 1.0)
## Hedef bundan daha yandaysa yürümez, önce döner.
const WALK_ARC_DEGREES: float = 70.0
## Kaçınmada diğer goblinler ona yol versin.
const SHIELD_AVOIDANCE_PRIORITY: float = 0.8

var _tuning: ShieldbearerTuning = ShieldbearerTuning.get_tuning()
## Vuruş için gerilmenin kalanı. 0: gerilmiyor.
var _windup: float = 0.0
## Gerilme bitti, vuruş bu karede.
var _is_striking: bool = false
var _rest: float = 0.0
## Doğunca ilk hedefine bir kez hemen döner, sırtı dönük başlamasın.
var _has_faced: bool = false
var _was_controlled: bool = false
## Kalkan bu fizik karesine kadar açık.
var _open_until: int = 0
var _has_blocked: bool = false
var _last_text: int = -1000000
var _last_spark: int = -1000000


func setup(enemy: Enemy) -> void:
	super(enemy)
	_enemy._nav_agent.avoidance_priority = SHIELD_AVOIDANCE_PRIORITY
	_enemy.status.status_changed.connect(_on_status_changed)


func removed() -> void:
	_enemy.status.status_changed.disconnect(_on_status_changed)
	super()


func controls_facing() -> bool:
	return true


func can_attack(_target: Node3D) -> bool:
	return _is_striking


func attacked() -> void:
	_is_striking = false


func get_speed_multiplier() -> float:
	if _windup > 0.0 or _is_striking or _enemy._target == null:
		return 0.0
	return 1.0 if _angle_to(_enemy._target.global_position) <= WALK_ARC_DEGREES else 0.0


func tick(delta: float) -> void:
	_rest = maxf(_rest - delta, 0.0)
	if _is_striking:
		# Hedef gerilirken uzaklaştı, vuruş boşa gitti.
		_is_striking = false
		_rest = _tuning.whiff_seconds
	if _windup > 0.0:
		_windup -= delta
		_is_striking = _windup <= 0.0
		return
	var target: Node3D = _enemy._target
	if target == null:
		return
	_turn_to(_flat_offset(_enemy.global_position, target.global_position), delta if _has_faced else INF)
	_has_faced = true
	if _rest <= 0.0 and _enemy._attack_delay <= 0.0 and _enemy._attack.get_cooldown() <= 0.0 \
			and _enemy._attack.is_in_range(_enemy, target) and _angle_to(target.global_position) <= _tuning.front_degrees * 0.5:
		_windup = _tuning.windup_seconds


## Takım emriyle yürürken gittiği yöne, beklerken kahramana döner.
func tick_order(delta: float) -> void:
	_stop_strike()
	_has_faced = true
	if not _enemy._nav_agent.is_navigation_finished():
		_turn_to(_enemy.velocity, delta)
	elif squad.is_gathering() and _enemy._target != null:
		_turn_to(_flat_offset(_enemy.global_position, _enemy._target.global_position), delta)


# --- Kalkan ---

## Kalkan şu an korumuyor mu?
func is_open() -> bool:
	return _windup > 0.0 or _is_striking or _enemy.status.is_immobilized() or Engine.get_physics_frames() < _open_until


## Bu noktadan gelen hasarı kalkan karşılar mı? Botlar da sorar.
func blocks_from(point: Vector3) -> bool:
	return not is_open() and _angle_to(point) <= _tuning.front_degrees * 0.5


func get_damage_taken_multiplier(attacker: Node3D) -> float:
	var origin: Vector3 = attacker.global_position
	if CombatLog.hit_origin != null:
		origin = CombatLog.hit_origin
		if origin == CombatLog.NO_ORIGIN or _flat_offset(_enemy.global_position, origin).length() <= _tuning.overhead_radius:
			return 1.0
	if not blocks_from(origin):
		return 1.0
	_has_blocked = true
	_show_block(origin)
	return 1.0 - _tuning.front_block


func consume_block() -> bool:
	var result: bool = _has_blocked
	_has_blocked = false
	return result


func _show_block(origin: Vector3) -> void:
	var now: int = Time.get_ticks_msec()
	var direction: Vector3 = _flat_offset(_enemy.global_position, origin).normalized()
	if now - _last_spark >= roundi(_tuning.spark_interval * 1000.0):
		_last_spark = now
		VfxHelper.spawn_sparks(_enemy.get_parent(), _enemy.global_position + direction * 0.7 + Vector3.UP * 0.4, COLOR_BLOCK, 4, 0.8)
	if now - _last_text >= roundi(_tuning.text_interval * 1000.0):
		_last_text = now
		VfxHelper.spawn_floating_text(_enemy.get_parent(), _enemy.global_position + Vector3.UP * 0.9, "ENGELLENDİ", COLOR_BLOCK)


## Yanma, yavaşlatma ve işaret de bu sinyali yayar: sadece donma ve sersemletme kalkanı indirir.
func _on_status_changed() -> void:
	if _enemy.status.is_immobilized():
		_was_controlled = true
		_stop_strike()
	elif _was_controlled:
		_was_controlled = false
		_open_until = Engine.get_physics_frames() + roundi(_tuning.control_open_seconds * float(Engine.physics_ticks_per_second))


func _stop_strike() -> void:
	_windup = 0.0
	_is_striking = false


# --- Yön ---

func _turn_to(direction: Vector3, delta: float) -> void:
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		return
	_enemy.rotation.y = rotate_toward(_enemy.rotation.y, atan2(-direction.x, -direction.z), minf(deg_to_rad(_tuning.turn_degrees) * delta, PI))


## Baktığı yön ile nokta arasındaki açı, 0 - 180 derece.
func _angle_to(point: Vector3) -> float:
	var offset: Vector3 = _flat_offset(_enemy.global_position, point)
	if offset.length_squared() < 0.0001:
		return 0.0
	return rad_to_deg(_flat_offset(Vector3.ZERO, -_enemy.global_basis.z).angle_to(offset))
