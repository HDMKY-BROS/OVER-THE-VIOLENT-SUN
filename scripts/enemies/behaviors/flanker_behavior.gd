class_name FlankerBehavior
extends EnemyBehavior
## Kuşatıcı (issue #86): hedefin çevresinde bir açı seçer, uzaktan dolanıp oradan saldırır.
## Tankı bilerek atlar: arka sıradaki, yani AC'si en düşük oyuncuyu seçer (issue #87).
## Aynı hedefe gelen kuşatıcılar farklı açılar alır; ilk gelen hedefin arkasını seçer.
##
## Ağ notu: sadece sunucuda çalışır.

## Dolanırken hedefe olan uzaklık.
const RING_RADIUS: float = 4.5
## Bu mesafeden uzaktayken dolanma süresi işlemez; saldırırken hedef bundan uzağa kaçarsa yeniden dolanır.
const ENGAGE_DISTANCE: float = 8.0
## Yol kapalıysa sonsuza kadar dolanmasın.
const MAX_CIRCLE_TIME: float = 5.0
## Bir adımda çember üstünde en fazla bu kadar ilerideki noktaya yürür (radyan).
const CIRCLE_STEP: float = 0.9
## Açısına bu kadar yaklaşınca saldırır (radyan).
const ARRIVE_ANGLE: float = 0.35
## Hedefin arkasına göre açılar (derece): arka, arka çaprazlar, yanlar, ön çaprazlar.
const SLOT_ANGLES: PackedFloat32Array = [0.0, 60.0, -60.0, 100.0, -100.0, 30.0, -30.0, 140.0, -140.0]

## AC'si en düşükten en fazla bu kadar yüksek olanlar eşit sayılır, aralarından en uzaktaki seçilir.
const AC_MARGIN: int = 1

var _flank_target: Node3D
var _slot: int = 0
var _slot_angle: float = 0.0
var _is_charging: bool = false
var _circle_time: float = 0.0


func pick_target() -> Node3D:
	var nearest: Node3D = _enemy._find_nearest_target()
	var players: Array[Player] = _get_players()
	if not (nearest is Player) or players.size() < 2:
		return nearest
	var lowest_ac: int = 1000
	for player: Player in players:
		lowest_ac = mini(lowest_ac, _get_armor_class(player))
	var best: Player = null
	var best_distance: float = -1.0
	for player: Player in players:
		if _get_armor_class(player) > lowest_ac + AC_MARGIN:
			continue
		if player == _current_target:
			return player  # Yaklaştıkça "en uzak" değişir, hedefini bırakmasın.
		var distance: float = _flat_offset(_enemy.global_position, player.global_position).length()
		if distance > best_distance:
			best_distance = distance
			best = player
	return best


func can_be_taunted() -> bool:
	return false


func _get_armor_class(player: Player) -> int:
	var stats: CombatStats = CombatStats.find(player)
	return stats.armor_class if stats != null else StatRules.get_rules().base_armor_class


func get_move_point(target: Node3D) -> Vector3:
	if _taunt_time > 0.0 or _provoke_time > 0.0:
		return target.global_position  # Meydan okuyana ve kışkırtana dolanmadan koşar, süre dolanırken bitmesin.
	if target != _flank_target:
		_start_flank(target)
	var offset: Vector3 = _flat_offset(target.global_position, _enemy.global_position)
	var distance: float = offset.length()
	if _is_charging:
		if distance <= ENGAGE_DISTANCE:
			return target.global_position
		_start_flank(target)

	var angle: float = atan2(offset.x, offset.z)
	var remaining: float = wrapf(_slot_angle - angle, -PI, PI)
	if distance <= ENGAGE_DISTANCE:
		_circle_time += _enemy.repath_interval
	if _circle_time >= MAX_CIRCLE_TIME or (absf(remaining) <= ARRIVE_ANGLE and distance <= ENGAGE_DISTANCE):
		_is_charging = true
		return target.global_position
	angle += clampf(remaining, -CIRCLE_STEP, CIRCLE_STEP)
	return target.global_position + Vector3(sin(angle), 0.0, cos(angle)) * RING_RADIUS


## Hedefin çevresindeki en az kullanılan açıyı alır.
func _start_flank(target: Node3D) -> void:
	_flank_target = target
	_is_charging = false
	_circle_time = 0.0
	var used := PackedInt32Array()
	used.resize(SLOT_ANGLES.size())
	for node: Node in _enemy.get_tree().get_nodes_in_group(&"enemies"):
		var other := node as Enemy
		if other == null or other == _enemy:
			continue
		var flanker := other.behavior as FlankerBehavior
		if flanker != null and flanker._flank_target == target:
			used[flanker._slot] += 1
	_slot = 0
	for i: int in used.size():
		if used[i] < used[_slot]:
			_slot = i
	# Kahramanın önü -Z'dir: dönüş açısı doğrudan arkasını verir.
	_slot_angle = target.global_rotation.y + deg_to_rad(SLOT_ANGLES[_slot])
