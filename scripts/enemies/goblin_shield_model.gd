class_name GoblinShieldModel
extends Node3D
## Kalkanlı'nın koddan çizilen kule kalkanı ve yerde koruduğu yön (issue #160). Açılınca kalkan yana iner, yay
## kaybolur. Hazır model dosyası gerekmez.
##
## Yerel eksenler: -Z düşmanın önü, başlangıç noktası ayaklarının ortası. Ölçüler metre.
##
## Ağ notu: sadece görüntüdür, her bilgisayarda Enemy.net_status'e göre açılır.

const SIZE := Vector3(0.95, 1.25, 0.09)
const COLOR_WOOD := Color(0.3, 0.2, 0.11)
const COLOR_METAL := Color(0.62, 0.66, 0.72)
const COLOR_ARC := Color(0.2, 0.42, 0.85, 0.75)
const ARC_INNER: float = 1.0
const ARC_OUTER: float = 1.2
const ARC_STEPS: int = 16

const CLOSED_POSITION := Vector3(0.0, 0.85, -0.78)
const OPEN_POSITION := Vector3(-0.72, 0.62, -0.12)
const OPEN_ROTATION := Vector3(0.35, 1.35, 0.25)
const MOVE_SECONDS: float = 0.15

var _is_open: bool = false
var _board: Node3D
var _arc: MeshInstance3D
var _tween: Tween


func _ready() -> void:
	_board = Node3D.new()
	_board.position = CLOSED_POSITION
	add_child(_board)
	var wood: StandardMaterial3D = _make_material(COLOR_WOOD, 0.0, 0.8)
	var metal: StandardMaterial3D = _make_material(COLOR_METAL, 0.7, 0.35)
	_add_box(SIZE, Vector3.ZERO, wood)
	for side: float in [-1.0, 1.0]:
		_add_box(Vector3(0.08, SIZE.y + 0.06, 0.13), Vector3(side * SIZE.x * 0.5, 0.0, 0.0), metal)
		_add_box(Vector3(SIZE.x, 0.08, 0.13), Vector3(0.0, side * SIZE.y * 0.5, 0.0), metal)
	var boss := SphereMesh.new()
	boss.radius = 0.17
	boss.height = 0.26
	boss.radial_segments = 12
	boss.rings = 6
	boss.material = metal
	_add_mesh(boss, Vector3(0.0, 0.0, -0.06), _board)
	_arc = _add_mesh(_make_arc(deg_to_rad(ShieldbearerTuning.get_tuning().front_degrees)), Vector3(0.0, 0.07, 0.0), self)


func set_open(value: bool) -> void:
	if value == _is_open:
		return
	_is_open = value
	_arc.visible = not value
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(_board, "position", OPEN_POSITION if value else CLOSED_POSITION, MOVE_SECONDS)
	_tween.tween_property(_board, "rotation", OPEN_ROTATION if value else Vector3.ZERO, MOVE_SECONDS)


## Yerde, korunan yönü gösteren yay.
func _make_arc(angle: float) -> ArrayMesh:
	var vertices := PackedVector3Array()
	for i: int in ARC_STEPS + 1:
		var direction: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, angle * (float(i) / float(ARC_STEPS) - 0.5))
		vertices.append(direction * ARC_INNER)
		vertices.append(direction * ARC_OUTER)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = COLOR_ARC
	mesh.surface_set_material(0, material)
	return mesh


func _add_box(size: Vector3, at: Vector3, material: Material) -> void:
	var box := BoxMesh.new()
	box.size = size
	box.material = material
	_add_mesh(box, at, _board)


func _add_mesh(mesh: Mesh, at: Vector3, parent: Node3D) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = at
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


func _make_material(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	return material
