class_name RollingRock
extends RefCounted
## Tek bir kayanın kenardan kopup yamaca çarpması, sekmesi ve yuvarlanarak sahnedeki yerine
## oturması (issue #169). Fizik motoru kullanılmaz: yol, kayanın son yerinden geriye doğru
## hesaplanır. Bu yüzden her seferinde aynıdır ve kaya hep tam yerinde durur.
##
## Büyük kaya ağırdır: az seker, yavaş yuvarlanır. Küçük taş hızlıdır, çok seker, en son durur.
## Dönüş, gidilen yola bağlıdır (yol / yarıçap), kaya kaymaz.

## Kaya bir yere çarptı. speed: çarpma hızı (m/s).
signal bumped(rock: RollingRock, at: Vector3, speed: float)

enum Kind { FLIGHT, ROLL }

const GRAVITY: float = 20.0
## Uçarken en hızlı dönüş (radyan/sn).
const MAX_SPIN: float = 7.0
## Bu boydaki ve küçük kaya "taş", bu boydaki ve büyük kaya en ağır sayılır (metre).
const STONE_SIZE: float = 0.8
const HEAVY_SIZE: float = 6.0
## Yarısı gömülü duran kaya, yere çarpınca en fazla bu kadar gömülü olur, dururken yerleşir.
const MAX_IMPACT_SINK: float = 0.35

var node: Node3D
## 0: küçük taş, 1: en büyük kaya.
var weight: float = 0.0
var radius: float = 1.0
## Hareketin başladığı ve bittiği an.
var start_time: float = 0.0
var end_time: float = 0.0

var _rest: Transform3D
var _rest_quat: Quaternion
var _rest_center: Vector3
## Meshin ortası ve köşeleri (ölçekli, dönüşsüz).
var _center_offset: Vector3
var _points := PackedVector3Array()
## Her parça: kind, from, to (kayanın ortası), time, quat (parçanın sonundaki), axis, angle.
var _legs: Array[Dictionary] = []
var _leg: int = 0


## Bütün konumlar node'un ebeveynine göre. launch: koptuğu yer, slope: yamaçta çarptığı yer.
func _init(rock: Node3D, rest: Transform3D, launch: Vector3, slope: Vector3, delay: float) -> void:
	node = rock
	_rest = rest
	_rest_quat = Quaternion(rest.basis.orthonormalized())
	start_time = delay
	_read_mesh()
	_build_path(launch, slope)


func is_moving(time: float) -> bool:
	return time >= start_time and time < end_time


## Yamacı geçti, yerde sekiyor ya da yuvarlanıyor (toz izi için).
func is_rolling() -> bool:
	return _leg < _legs.size() and _leg >= 2


## Kayayı verilen andaki yerine koyar, geçilen çarpmaları bildirir. Zaman geriye gitmez.
func update(time: float) -> void:
	if time < start_time or _leg >= _legs.size():
		return
	node.visible = true
	var leg_start: float = start_time
	for i: int in _leg:
		leg_start += _legs[i].time
	while _leg < _legs.size() and time >= leg_start + float(_legs[_leg].time):
		leg_start += _legs[_leg].time
		_leg += 1
		if _leg < _legs.size():
			var hit: Dictionary = _legs[_leg - 1]
			bumped.emit(self, hit.to, hit.speed)
	if _leg >= _legs.size():
		node.transform = _rest
		return
	var leg: Dictionary = _legs[_leg]
	var t: float = time - leg_start
	var u: float = t / float(leg.time)
	var from: Vector3 = leg.from
	var to: Vector3 = leg.to
	var center: Vector3
	var quat: Quaternion
	if leg.kind == Kind.FLIGHT:
		center = from.lerp(to, u)
		# from ile to arasını tutturan atış: yerçekimi her kayada aynı.
		center.y = lerpf(from.y, to.y, u) + 0.5 * GRAVITY * t * (float(leg.time) - t)
		quat = Quaternion(leg.axis, -float(leg.angle) * (1.0 - u)) * (leg.quat as Quaternion)
	else:
		var left: float = (1.0 - u) * (1.0 - u)
		center = to.lerp(from, left)
		quat = Quaternion(leg.axis, -float(leg.angle) * left) * (leg.quat as Quaternion)
		# Köşesi yere değecek kadar kalkar ve iner, yavaşladıkça yerine gömülür.
		center.y = lerpf(_rest_bottom(), _impact_bottom(), left) + _depth(quat)
	node.quaternion = quat
	node.position = center - quat * _center_offset


func _build_path(launch: Vector3, slope: Vector3) -> void:
	_rest_center = _rest.origin + _rest_quat * _center_offset
	var way := Vector3(_rest_center.x - slope.x, 0.0, _rest_center.z - slope.z)
	var distance: float = way.length()
	var direction: Vector3 = way / distance
	var axis: Vector3 = Vector3.UP.cross(direction).normalized()

	# Sondan başa: yuvarlanma, sekmeler, yamaçtan yere uçuş, kenardan yamaca uçuş.
	var roll_speed: float = lerpf(6.4, 4.6, weight)
	var roll_time: float = lerpf(1.2, 1.1, weight)
	var roll_length: float = minf(roll_speed * roll_time * 0.5, distance * 0.42)
	var hops: int = 3 if weight < 0.2 else (2 if weight < 0.7 else 1)
	var quat: Quaternion = _rest_quat
	var at: Vector3 = _rest_center
	var legs: Array[Dictionary] = []
	var angle: float = roll_length / radius
	legs.append({kind = Kind.ROLL, to = at, time = roll_time, quat = quat, axis = axis, angle = angle, speed = 0.0})
	quat = Quaternion(axis, -angle) * quat
	at = _contact(at - direction * roll_length, quat)
	legs[0].from = at

	var speed: float = 2.0 * roll_length / roll_time
	var height: float = lerpf(0.18, 0.4, weight)
	var room: float = (distance - roll_length) * 0.6
	for i: int in hops:
		var hop_time: float = 2.0 * sqrt(2.0 * height / GRAVITY)
		speed *= 1.25
		var length: float = minf(speed * hop_time, room / float(hops - i))
		room -= length
		angle = minf(length / radius, MAX_SPIN * hop_time)
		var before: Quaternion = Quaternion(axis, -angle) * quat
		var from: Vector3 = _contact(at - direction * length, before)
		legs.append({kind = Kind.FLIGHT, from = from, to = at, time = hop_time, quat = quat, axis = axis, angle = angle, speed = sqrt(2.0 * GRAVITY * height)})
		at = from
		quat = before
		height *= 1.7

	var slope_center: Vector3 = slope + (direction * 0.5 + Vector3.UP * 0.4) * radius
	var fall: float = maxf(slope_center.y - at.y, 0.5)
	var far: float = Vector2(at.x - slope_center.x, at.z - slope_center.z).length()
	# Uzağa giden kaya yamaçtan yukarı doğru seker, bu yüzden havada daha uzun kalır.
	var fall_time: float = sqrt(2.0 * fall / GRAVITY) + clampf(far / 90.0, 0.0, 0.2)
	angle = minf(far / radius, MAX_SPIN * fall_time)
	legs.append({kind = Kind.FLIGHT, from = slope_center, to = at, time = fall_time, quat = quat, axis = axis, angle = angle, speed = GRAVITY * fall_time})
	quat = Quaternion(axis, -angle) * quat

	var launch_time: float = 0.5
	angle = 2.0 * launch_time
	legs.append({kind = Kind.FLIGHT, from = launch + Vector3.UP * radius * 0.6, to = slope_center, time = launch_time, quat = quat, axis = axis, angle = angle, speed = 8.0})
	legs.reverse()
	_legs = legs
	end_time = start_time
	for leg: Dictionary in _legs:
		end_time += leg.time


## Kayanın yere değdiği andaki ortası.
func _contact(at: Vector3, quat: Quaternion) -> Vector3:
	return Vector3(at.x, _impact_bottom() + _depth(quat), at.z)


func _rest_bottom() -> float:
	return _rest_center.y - _depth(_rest_quat)


func _impact_bottom() -> float:
	return maxf(_rest_bottom(), -MAX_IMPACT_SINK * weight)


## Verilen dönüşte kayanın en alt köşesi ortasının ne kadar altında.
func _depth(quat: Quaternion) -> float:
	var lowest: float = 0.0
	for point: Vector3 in _points:
		lowest = minf(lowest, (quat * point).y)
	return -lowest


func _read_mesh() -> void:
	var scale: Vector3 = _rest.basis.get_scale()
	var seen: Dictionary[Vector3, bool] = {}
	var box := AABB()
	for part: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mesh_part := part as MeshInstance3D
		var local := Transform3D.IDENTITY
		var step: Node3D = mesh_part
		while step != node:
			local = step.transform * local
			step = step.get_parent() as Node3D
		for vertex: Vector3 in mesh_part.mesh.get_faces():
			var point: Vector3 = (local * vertex) * scale
			if seen.has(point):
				continue
			if seen.is_empty():
				box.position = point
			box = box.expand(point)
			seen[point] = true
	_center_offset = box.get_center()
	for point: Vector3 in seen:
		_points.append(point - _center_offset)
	var size: float = box.get_longest_axis_size()
	weight = clampf(inverse_lerp(STONE_SIZE, HEAVY_SIZE, size), 0.0, 1.0)
	radius = maxf((box.size.x + box.size.y + box.size.z) / 6.0, 0.15)
