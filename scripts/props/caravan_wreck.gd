class_name CaravanWreck
extends CaravanVehicle
## Kütüğün devirdiği yük arabası (issue #170). Haritada hep enkaz hâlindedir: parçaların sahnedeki
## yerleri son yerleridir, çarpışma kutuları da oradadır.
##
## Bütün parçalar sıfır dönüşümdeyken araba sağlam görünür (caravan_builder.gd). Açılış sahnesi
## stand() ile arabayı diker, kütük çarpınca knock() parçaları yeniden aynı yerlerine savurur.
##
## Ağ notu: sadece görüntüdür, her bilgisayarda yerelde çalışır.

## Gövdeyle birlikte devrilenler.
const BODY_PART: StringName = &"Body"
const TOP_WHEEL: StringName = &"WheelRight"

## Parçaların kabı.
@export var model: Node3D
## Haritadaki kütük: son yeri burasıdır, SwingingLog oynatır.
@export var ram_log: Node3D
@export_range(0.3, 3.0, 0.05, "suffix:s") var tumble_time: float = 0.95
## Kopan parça -> x: çarpmadan kaç saniye sonra kopar, y: kaç saniyede yerine varır, z: sekme yüksekliği.
@export var pieces: Dictionary[StringName, Vector3] = {}

var _rest: Dictionary[Node3D, Transform3D] = {}
var _body: Node3D
var _wheel: Node3D
## Gövdenin dışbükey köşeleri: devrilirken yere bunlar değer.
var _hull: PackedVector3Array
var _centers: Dictionary[Node3D, Vector3] = {}
## Parçanın gövdeden koptuğu andaki yeri.
var _loose_from: Dictionary[Node3D, Transform3D] = {}
var _time: float = -1.0
var _length: float = 0.0


func _ready() -> void:
	super()
	for node: Node in model.get_children():
		var part := node as MeshInstance3D
		if part == null:
			continue
		_rest[part] = part.transform
		_centers[part] = part.get_aabb().get_center()
		if part.name == BODY_PART:
			_body = part
			_hull = (part.mesh.create_convex_shape(true, true) as ConvexPolygonShape3D).points
		elif part.name == TOP_WHEEL:
			_wheel = part
			_centers[part] = Vector3.ZERO
	_length = tumble_time
	for piece: StringName in pieces:
		_length = maxf(_length, pieces[piece].x + pieces[piece].y)


## Araba yolda, sağlam.
func stand() -> void:
	_time = -1.0
	_loose_from.clear()
	for part: Node3D in _rest:
		part.transform = Transform3D(Basis(), _get_home(part))


## Sağlamken tekerlekleri döner, son yerlerini settle() geri verir.
func roll(distance: float) -> void:
	for part: Node3D in _rest:
		if part.name == TOP_WHEEL or part.name == &"WheelLeft":
			part.rotate_object_local(Vector3.RIGHT, -distance / WHEEL_RADIUS)


## Kütük çarptı.
func knock() -> void:
	_time = 0.0
	for part: Node3D in _rest:
		if pieces.has(part.name) and pieces[part.name].x <= 0.0:
			_loose_from[part] = part.transform
	set_process(true)


## Hemen haritadaki yerine geçer.
func settle() -> void:
	_time = -1.0
	for part: Node3D in _rest:
		part.transform = _rest[part]


func get_center() -> Vector3:
	return _body.global_transform * _centers[_body]


func _process(delta: float) -> void:
	super(delta)
	if _time < 0.0:
		return
	set_process(true)
	_time += delta
	if _time >= _length:
		settle()
		return
	_tumble(clampf(_time / tumble_time, 0.0, 1.0))
	for part: Node3D in _rest:
		if pieces.has(part.name):
			_fly(part)


## Gövde önce yana savrulur, sonra sol yanına yatar. En alt köşesi yere girmez.
func _tumble(progress: float) -> void:
	var rest: Transform3D = _rest[_body]
	var slide: float = ease(progress, 0.45)
	# Devrilme hızlanır, yere vurunca hafifçe geri seker.
	var tip: float = minf(pow(progress / 0.72, 1.8), 1.0) - 0.06 * sin(clampf((progress - 0.72) / 0.28, 0.0, 1.0) * PI)
	var angles: Vector3 = rest.basis.get_euler(EULER_ORDER_YXZ)
	var turn := Basis.from_euler(Vector3(angles.x * tip, angles.y * slide, angles.z * tip), EULER_ORDER_YXZ)
	var center: Vector3 = _centers[_body]
	var at: Vector3 = center.lerp(rest * center, slide)
	var lowest: float = INF
	for point: Vector3 in _hull:
		lowest = minf(lowest, (turn * (point - center)).y)
	# Tekerlek üstündeyken yüksekte, tekerlek kopunca gövde yerde.
	at.y = lerpf(maxf(center.y * cos(angles.z * tip * 0.5), -lowest), -lowest, smoothstep(0.3, 0.75, tip))
	_body.transform = Transform3D(turn, at - turn * center)
	# Üstte kalan tekerlek çarpmanın hızıyla döner, yavaşlar.
	var spin := Basis(Vector3.RIGHT, 9.0 * (1.0 - pow(1.0 - progress, 2.0)) - 9.0)
	_wheel.transform = _body.transform * Transform3D(spin, _get_home(_wheel))


func _fly(part: Node3D) -> void:
	var timing: Vector3 = pieces[part.name]
	var home := Transform3D(Basis(), _get_home(part))
	if _time < timing.x:
		part.transform = _body.transform * home
		return
	if not _loose_from.has(part):
		_loose_from[part] = _body.transform * home
	var from: Transform3D = _loose_from[part]
	var rest: Transform3D = _rest[part]
	var weight: float = clampf((_time - timing.x) / timing.y, 0.0, 1.0)
	var center: Vector3 = _centers[part]
	var at: Vector3 = (from * center).lerp(rest * center, ease(weight, 0.7))
	# Düşüş: yatayda sürerken yükseklik parabol çizer, sonunda bir kez küçük seker.
	var fall: float = minf(weight / 0.75, 1.0)
	var high: float = (from * center).y
	var low: float = (rest * center).y
	at.y = lerpf(high, low, fall * fall) + sin(fall * PI) * timing.z
	if weight > 0.75:
		at.y = low + sin((weight - 0.75) / 0.25 * PI) * timing.z * 0.2
	var turn := Basis(from.basis.get_rotation_quaternion().slerp(rest.basis.get_rotation_quaternion(), smoothstep(0.0, 0.85, weight)))
	part.transform = Transform3D(turn, at - turn * center)


## Parça sağlam arabadayken nerede: tekerleklerin sıfır noktası kendi göbekleridir.
func _get_home(part: Node3D) -> Vector3:
	if part.name == TOP_WHEEL:
		return Vector3(0.98, WHEEL_RADIUS, 0.0)
	if part.name == &"WheelLeft":
		return Vector3(-0.98, WHEEL_RADIUS, 0.0)
	return Vector3.ZERO
