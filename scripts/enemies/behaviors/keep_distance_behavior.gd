class_name KeepDistanceBehavior
extends EnemyBehavior
## Mesafe koruyan (issue #86): menzilinin %70'inde durup ateş eder. Hedef çok yaklaşırsa geri çekilir,
## sonra durup tekrar ateş eder. Köşeye sıkışırsa olduğu yerde ateş eder.
##
## Ağ notu: sadece sunucuda çalışır.

## Saldırı menzilinin oranları.
const STAND_RATIO: float = 0.7
const RETREAT_RATIO: float = 0.45
const RETREAT_STEP: float = 5.0
const MAX_RETREAT_TIME: float = 2.0
## Geri çekildikten sonra en az bu kadar durur ki ateş edebilsin.
const MIN_STAND_TIME: float = 1.2

var _is_settled: bool = false
var _is_retreating: bool = false
var _retreat_time: float = 0.0
var _stand_timer: float = 0.0


func tick(delta: float) -> void:
	if _is_retreating:
		_retreat_time += delta
	else:
		_stand_timer = maxf(_stand_timer - delta, 0.0)
	if _enemy._target == null or not _enemy._attack.is_in_range(_enemy, _enemy._target):
		_is_settled = false
		_is_retreating = false


func holds_position(target: Node3D) -> bool:
	var reach: float = _enemy._attack.attack_range
	var distance: float = _flat_offset(target.global_position, _enemy.global_position).length()
	if _is_retreating:
		# İlk anlarda yeni yol henüz hesaplanmadığı için "vardı" bilgisine bakılmaz.
		var is_cornered: bool = _retreat_time > 0.3 and _enemy._nav_agent.is_navigation_finished()
		if distance < reach * STAND_RATIO and _retreat_time < MAX_RETREAT_TIME and not is_cornered:
			return false
		_is_retreating = false
		_stand_timer = MIN_STAND_TIME
	elif distance < reach * RETREAT_RATIO and _stand_timer <= 0.0:
		_is_retreating = true
		_retreat_time = 0.0
		_enemy._repath_timer = 0.0
		return false
	if distance <= reach * STAND_RATIO:
		_is_settled = true
	return _is_settled


func can_attack(_target: Node3D) -> bool:
	return not _is_retreating


## Geri çekilirken: düz arkası ya da arka çaprazlarından, navmesh üstünde hedefe en uzak olanı.
func get_move_point(target: Node3D) -> Vector3:
	if not _is_retreating:
		return target.global_position
	var away: Vector3 = _flat_offset(target.global_position, _enemy.global_position)
	away = away.normalized() if away.length_squared() > 0.01 else Vector3.BACK
	var nav_map: RID = _enemy._nav_agent.get_navigation_map()
	var best: Vector3 = _enemy.global_position
	var best_distance: float = 0.0
	for angle: float in [0.0, 0.9, -0.9]:
		var wanted: Vector3 = _enemy.global_position + away.rotated(Vector3.UP, angle) * RETREAT_STEP
		var point: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, wanted)
		var distance: float = _flat_offset(target.global_position, point).length()
		# Düz arkası biraz öncelikli, yoksa her adımda yön değiştirir.
		if distance > best_distance + 0.5:
			best_distance = distance
			best = point
	return best
