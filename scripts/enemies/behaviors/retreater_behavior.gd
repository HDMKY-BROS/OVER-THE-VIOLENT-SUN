class_name RetreaterBehavior
extends FlankerBehavior
## Geri çekilen (issue #168): Kuşatıcı gibi dövüşür. Canı azalınca bir kez, en yakın arkadaş grubunun arkasına
## koşar, kısa süre bekleyip döner. Çekilirken saldırmaz ve iyileşmez, normal hasar alır.
##
## Yakında arkadaşı yoksa çekilmez, hakkı durur. Çekilen düşman başkasına arkadaş sayılmaz.
## Sayılar RetreatTuning'dedir. Donmuş ya da sersemken süre işlemez (tick çağrılmaz).
##
## Ağ notu: sadece sunucuda çalışır. İstemci sadece yürüyüşü görür.

const CHECK_INTERVAL: float = 0.2
## Çekilme noktasına bu kadar yaklaşınca varmış sayılır.
const ARRIVE_DISTANCE: float = 1.3
## stuck_seconds içinde bundan az yol aldıysa takılmıştır.
const STUCK_DISTANCE: float = 0.4
## Kaçış yönü ile "kahramandan uzağa" yönü arasındaki açının en küçük kosinüsü (0.5 = en fazla 60 derece).
const MIN_AWAY: float = 0.5

var _tuning: RetreatTuning = RetreatTuning.get_tuning()
var _has_retreated: bool = false
var _is_retreating: bool = false
var _retreat_point: Vector3
var _time_left: float = 0.0
var _check_timer: float = 0.0
var _stuck_timer: float = 0.0
var _stuck_position: Vector3
var _has_arrived: bool = false


func is_retreating() -> bool:
	return _is_retreating


func tick(delta: float) -> void:
	if _has_retreated and not _is_retreating:
		return
	_check_timer -= delta
	var is_check_due: bool = _check_timer <= 0.0
	if is_check_due:
		_check_timer = CHECK_INTERVAL
	if not _is_retreating:
		if is_check_due and _is_weak():
			_try_retreat()
		return
	_time_left -= delta
	if _time_left <= 0.0 or (is_check_due and _find_friends().is_empty()):
		_stop_retreat()
	elif not _has_arrived:
		_update_walk(delta)


func get_move_point(target: Node3D) -> Vector3:
	return _retreat_point if _is_retreating else super(target)


func holds_position(target: Node3D) -> bool:
	return not _is_retreating and super(target)


func can_attack(target: Node3D) -> bool:
	return not _is_retreating and super(target)


func get_speed_multiplier() -> float:
	return _tuning.speed_multiplier if _is_retreating else super()


func _is_weak() -> bool:
	return float(_enemy.health.current_health) < float(_enemy.health.max_health) * _tuning.health_fraction


func _try_retreat() -> void:
	var hero: Node3D = _enemy._target
	var friends: Array[Enemy] = _find_friends()
	if hero == null or friends.is_empty():
		return
	var away: Vector3 = _flat_offset(hero.global_position, _enemy.global_position).normalized()
	if away.is_zero_approx():
		away = Vector3.BACK
	var center: Vector3 = _get_group_center(friends)
	var point: Vector3 = center + _flat_offset(hero.global_position, center).normalized() * _tuning.distance_behind
	if _flat_offset(_enemy.global_position, point).normalized().dot(away) < MIN_AWAY:
		# Grubun arkası kahraman tarafında ya da yanda kalıyor: düz geriye kaçar, arkasını döndüğü belli olsun.
		point = _enemy.global_position + away * _tuning.distance_behind
	_retreat_point = HordeSpawner.get_ground_point(_enemy.get_world_3d().navigation_map, point)
	_has_retreated = true
	_is_retreating = true
	_has_arrived = false
	_time_left = _tuning.max_seconds
	_stuck_timer = 0.0
	_stuck_position = _enemy.global_position
	_enemy._repath_timer = 0.0


func _update_walk(delta: float) -> void:
	if _flat_offset(_enemy.global_position, _retreat_point).length() <= ARRIVE_DISTANCE:
		_has_arrived = true
		_time_left = minf(_time_left, _tuning.wait_seconds)
		return
	_stuck_timer += delta
	if _stuck_timer < _tuning.stuck_seconds:
		return
	if _flat_offset(_stuck_position, _enemy.global_position).length() < STUCK_DISTANCE:
		_stop_retreat()
	_stuck_timer = 0.0
	_stuck_position = _enemy.global_position


func _stop_retreat() -> void:
	_is_retreating = false
	_flank_target = null  # Dövüşe yeniden dolanarak girsin.
	_enemy._repath_timer = 0.0


## Yakındaki, aynı taraftan ve çekilmeyen düşmanlar.
func _find_friends() -> Array[Enemy]:
	var friends: Array[Enemy] = []
	for node: Node in _enemy.get_tree().get_nodes_in_group(&"enemies"):
		var other := node as Enemy
		if other == null or other == _enemy or other.faction != _enemy.faction or other.health.is_dead():
			continue
		var retreater := other.behavior as RetreaterBehavior
		if retreater != null and retreater.is_retreating():
			continue
		if _flat_offset(_enemy.global_position, other.global_position).length() <= _tuning.friend_radius:
			friends.append(other)
	return friends


## En yakın arkadaş ve çevresindekilerin ortası.
func _get_group_center(friends: Array[Enemy]) -> Vector3:
	var nearest: Enemy = friends[0]
	for friend: Enemy in friends:
		if _enemy.global_position.distance_squared_to(friend.global_position) < _enemy.global_position.distance_squared_to(nearest.global_position):
			nearest = friend
	var sum := Vector3.ZERO
	var count: int = 0
	for friend: Enemy in friends:
		if _flat_offset(nearest.global_position, friend.global_position).length() <= _tuning.group_radius:
			sum += friend.global_position
			count += 1
	return sum / float(count)
