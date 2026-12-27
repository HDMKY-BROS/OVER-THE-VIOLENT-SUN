class_name CaravanVehicle
extends Node3D
## Kervan arabası (issue #170). Önü -Z. Tekerlekleri döner, önüne at koşulur, perdesi sallanır.
## Model scripts/tools/caravan_builder.gd ile üretilir.
##
## Haritada atsız durur: okları boş, koşumu kopuktur. Sahnede hitch() atı koşar, release() koparır.
##
## Ağ notu: sadece görüntüdür, her bilgisayarda yerelde çalışır.

const HARNESS_SCENE: PackedScene = preload("res://assets/models/caravan/horse_harness.glb")
## Harness düğümlerinin adı: "Kemik__parça".
const BONE_SEPARATOR: String = "__"
## Kopunca okta kalan parça.
const LOOPS_PART: String = "ShaftLoops"
const WHEEL_RADIUS: float = 0.6
## Perdenin sallanması: yay, sürtünme ve en büyük açı.
const SWAY_STIFFNESS: float = 26.0
const SWAY_DAMPING: float = 1.9
const MAX_SWAY: float = 0.16

@export var wheels: Array[Node3D] = []
## Atın durduğu yer, önü -Z.
@export var horse_spot: Marker3D
## Hamuttan gelen çekme kayışlarının arabada takıldığı yerler (sol, sağ).
@export var trace_points: Array[Marker3D] = []
## Dizginlerin arabada bağlandığı yerler (sol, sağ).
@export var rein_points: Array[Marker3D] = []
## Sürücünün ayaklarını bastığı yer, sıranın önünde. Önü -Z.
@export var driver_spot: Marker3D
@export var strap_material: Material
## Atsız arabada kalan kopuk koşum.
@export var torn_straps: Node3D
## Arka açıklığın perdeleri (kapalı arabada). Asıldıkları yerden sallanırlar.
@export var curtains: Array[Node3D] = []
## Küçük parçalar (perde, kopuk koşum) kameradan bu kadar uzakta çizilmez.
@export_range(0.0, 200.0, 1.0, "suffix:m") var detail_range: float = 45.0

var _horse: StageActor
var _loops: Node3D
## Arabaya bağlı kayışlar: koparken silinir.
var _cart_straps: Array[StretchedStrap] = []
var _reins: Array[StretchedStrap] = []
var _sway: float = 0.0
var _sway_speed: float = 0.0


func _ready() -> void:
	set_process(false)
	for part: Node3D in curtains + [torn_straps]:
		if part is GeometryInstance3D:
			(part as GeometryInstance3D).visibility_range_end = detail_range


## Arabayı distance metre ilerletmiş gibi tekerlekleri çevirir, perdeyi hafifçe sallar.
func roll(distance: float) -> void:
	for wheel: Node3D in wheels:
		wheel.rotate_object_local(Vector3.RIGHT, -distance / WHEEL_RADIUS)
	if absf(distance) > 0.0:
		shake(randf_range(-0.25, 0.25) * minf(absf(distance) * 8.0, 1.0))


## Perdeyi sallar. strength: 1 belirgin bir itme.
func shake(strength: float) -> void:
	if curtains.is_empty():
		return
	_sway_speed += strength
	set_process(true)


## Atı oklara koşar: koşumu kemiklerine takar, çekme kayışlarını ve dizginleri bağlar.
## At arabanın çocuğu olmaz, sahibi onu silebilir. hands: dizginleri tutan eller (sol, sağ), boşsa
## dizginler arabaya bağlıdır.
func hitch(horse: StageActor, hands: Array[Node3D] = []) -> void:
	_horse = horse
	horse.global_transform = horse_spot.global_transform
	torn_straps.hide()
	var skeleton := horse.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var harness: Node = HARNESS_SCENE.instantiate()
	for part: Node in harness.get_children():
		var attachment := BoneAttachment3D.new()
		attachment.bone_name = String(part.name).get_slice(BONE_SEPARATOR, 0)
		skeleton.add_child(attachment)
		part.owner = null
		part.reparent(attachment, false)
		if String(part.name).get_slice(BONE_SEPARATOR, 1) == LOOPS_PART:
			_loops = part as Node3D
	harness.free()
	for side: int in 2:
		var sign_x: float = -1.0 if side == 0 else 1.0
		var collar: Node3D = _pin(skeleton, "Torso3", Vector3(sign_x * 0.335, 1.20, -0.745))
		var ring: Node3D = _pin(skeleton, "Torso3", Vector3(sign_x * 0.27, 1.60, -0.72))
		var bit: Node3D = _pin(skeleton, "Head", Vector3(sign_x * 0.19, 1.86, -1.43))
		_cart_straps.append(_tie(collar, trace_points[side], 0.016))
		_tie(bit, ring, 0.009)
		_reins.append(_tie(ring, rein_points[side] if hands.is_empty() else hands[side], 0.009))


## Koşum kopar: at serbest kalır, ok halkaları ve kayış artıkları arabada kalır.
func release() -> void:
	for strap: Variant in _cart_straps + _reins:
		if is_instance_valid(strap):
			(strap as Node).queue_free()
	_cart_straps.clear()
	_reins.clear()
	if is_instance_valid(_loops):
		_loops.hide()
	_loops = null
	_horse = null
	torn_straps.show()


func show_reins(is_shown: bool) -> void:
	for rein: Variant in _reins:
		if is_instance_valid(rein):
			(rein as Node3D).visible = is_shown


## Yolda giderken çarpışmaz: gerçek karakterleri itmesin, ışınlara takılmasın.
func set_solid(is_solid: bool) -> void:
	for shape: Node in $Collision.get_children():
		(shape as CollisionShape3D).disabled = not is_solid


func _process(delta: float) -> void:
	_sway_speed += (-SWAY_STIFFNESS * _sway - SWAY_DAMPING * _sway_speed) * delta
	_sway = clampf(_sway + _sway_speed * delta, -MAX_SWAY, MAX_SWAY)
	if absf(_sway) < 0.002 and absf(_sway_speed) < 0.01:
		_sway = 0.0
		_sway_speed = 0.0
		set_process(false)
	for i: int in curtains.size():
		curtains[i].rotation.x = _sway * (1.0 if i == 0 else 0.8)


## Atın üstünde bir nokta (atın yerel yeri, bekleme pozunda), kemikle birlikte oynar.
func _pin(skeleton: Skeleton3D, bone: String, at: Vector3) -> Node3D:
	var attachment := BoneAttachment3D.new()
	attachment.bone_name = bone
	skeleton.add_child(attachment)
	var pin := Node3D.new()
	attachment.add_child(pin)
	pin.global_position = _horse.global_transform * at
	return pin


func _tie(from: Node3D, to: Node3D, radius: float) -> StretchedStrap:
	var strap := StretchedStrap.new()
	strap.from = from
	strap.to = to
	strap.radius = radius
	strap.material = strap_material
	add_child(strap)
	return strap
