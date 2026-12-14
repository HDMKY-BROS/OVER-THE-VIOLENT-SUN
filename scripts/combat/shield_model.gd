class_name ShieldModel
extends Node3D
## Koddan çizilen kalkan (Barok): altın kenarlı koyu çelik üçgen kalkan, ortada
## dikenli altın güneş göbeği ve çevresinde parlayan turuncu rünler.
## Hazır model dosyası gerekmez, renkler ve ölçüler aşağıdan ayarlanır.
##
## Yerel eksenler: başlangıç noktası kalkanın arkasındaki tutamak (kolun değdiği yer),
## kalkanın ön yüzü +Z'ye bakar, +Y kalkanın üst kenarı. Ölçüler metre.
##
## Sadece görüntüdür, oyunun doğrusunu etkilemez (sunucu / istemci farkı yok).

@export_group("Ölçüler")
@export_range(0.2, 1.5, 0.01, "suffix:m") var width: float = 0.64
@export_range(0.3, 2.0, 0.01, "suffix:m") var height: float = 0.9
@export_range(0.01, 0.15, 0.005, "suffix:m") var thickness: float = 0.045
## Tutamağın kalkan ortasına göre yeri (kalkan biraz yukarıda durur).
@export var handle_offset: Vector3 = Vector3(0.0, -0.05, 0.0)

@export_group("Renkler")
@export var plate_color: Color = Color(0.3, 0.31, 0.34)
@export var gold_color: Color = Color(0.9, 0.68, 0.3)
@export var leather_color: Color = Color(0.22, 0.13, 0.08)
@export var rune_color: Color = Color(1.0, 0.55, 0.15)
## Rünlerin parlaklığı.
@export_range(0.0, 8.0, 0.1) var rune_glow: float = 1.6

const SPIKES: int = 8
const RUNES: int = 8
const CURVE_STEPS: int = 10


func _ready() -> void:
	var plate := _make_material(plate_color, 0.6, 0.45)
	var gold := _make_material(gold_color, 0.55, 0.4)
	var leather := _make_material(leather_color, 0.0, 0.85)
	var rune := _make_material(rune_color, 0.0, 0.3, rune_glow)
	# Tutamak başlangıç noktasında olsun diye bütün parçalar bu kadar kayar.
	var center: Vector3 = -handle_offset + Vector3(0.0, 0.0, thickness * 0.5 + 0.03)
	var front_z: float = center.z + thickness * 0.5

	var outline := _make_outline(1.0)
	_add_part(_make_slab(outline, thickness), gold, center)
	_add_part(_make_slab(_make_outline(0.88), 0.012), plate, Vector3(center.x, center.y, front_z + 0.004))

	var boss := SphereMesh.new()
	boss.radius = 0.1
	boss.height = 0.09
	var boss_at := Vector3(center.x, center.y + height * 0.06, front_z + 0.012)
	_add_part(boss, gold, boss_at)
	for i: int in SPIKES:
		var angle: float = TAU * float(i) / float(SPIKES)
		var spike := PrismMesh.new()
		spike.size = Vector3(0.06, 0.13 if i % 2 == 0 else 0.08, 0.02)
		var part := _add_part(spike, gold, Vector3.ZERO)
		var dir := Vector3(-sin(angle), cos(angle), 0.0)
		part.rotation.z = angle
		part.position = boss_at + dir * (0.1 + spike.size.y * 0.5) + Vector3(0.0, 0.0, -0.01)

	for i: int in RUNES:
		var angle: float = TAU * (float(i) + 0.5) / float(RUNES)
		var bar := BoxMesh.new()
		bar.size = Vector3(0.07, 0.014, 0.004)
		var part := _add_part(bar, rune, Vector3.ZERO)
		part.rotation.z = angle
		part.position = boss_at + Vector3(-sin(angle), cos(angle), 0.0) * 0.22
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var handle := BoxMesh.new()
	handle.size = Vector3(0.05, 0.2, 0.03)
	_add_part(handle, leather, Vector3(0.0, 0.0, 0.0))


## Kalkanın dış çizgisi: düz üst kenar, aşağı inen yanlar, sivri alt uç.
func _make_outline(scale_factor: float) -> PackedVector2Array:
	var half_w: float = width * 0.5 * scale_factor
	var top: float = height * 0.45 * scale_factor
	var side_end: float = height * 0.05 * scale_factor
	var bottom: float = -height * 0.55 * scale_factor
	var points := PackedVector2Array([Vector2(-half_w, top), Vector2(half_w, top), Vector2(half_w, side_end)])
	# Sağ yandan alt uca eğri, sonra simetriği ile sol yana.
	for i: int in range(1, CURVE_STEPS + 1):
		var t: float = float(i) / float(CURVE_STEPS)
		points.append(_curve_point(Vector2(half_w, side_end), Vector2(half_w, bottom * 0.55), Vector2(0.0, bottom), t))
	for i: int in range(CURVE_STEPS - 1, -1, -1):
		var t: float = float(i) / float(CURVE_STEPS)
		var p := _curve_point(Vector2(half_w, side_end), Vector2(half_w, bottom * 0.55), Vector2(0.0, bottom), t)
		points.append(Vector2(-p.x, p.y))
	return points


func _curve_point(a: Vector2, control: Vector2, b: Vector2, t: float) -> Vector2:
	return a.lerp(control, t).lerp(control.lerp(b, t), t)


## Düz bir çizgiden kalınlığı olan levha yapar (ön yüzü +Z).
func _make_slab(outline: PackedVector2Array, slab_thickness: float) -> ArrayMesh:
	var half_t: float = slab_thickness * 0.5
	var indices: PackedInt32Array = Geometry2D.triangulate_polygon(outline)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i: int in range(0, indices.size(), 3):
		var a: Vector2 = outline[indices[i]]
		var b: Vector2 = outline[indices[i + 1]]
		var c: Vector2 = outline[indices[i + 2]]
		_add_triangle(st, Vector3(a.x, a.y, half_t), Vector3(b.x, b.y, half_t), Vector3(c.x, c.y, half_t))
		_add_triangle(st, Vector3(a.x, a.y, -half_t), Vector3(c.x, c.y, -half_t), Vector3(b.x, b.y, -half_t))
	for i: int in outline.size():
		var a: Vector2 = outline[i]
		var b: Vector2 = outline[(i + 1) % outline.size()]
		_add_triangle(st, Vector3(a.x, a.y, half_t), Vector3(a.x, a.y, -half_t), Vector3(b.x, b.y, -half_t))
		_add_triangle(st, Vector3(a.x, a.y, half_t), Vector3(b.x, b.y, -half_t), Vector3(b.x, b.y, half_t))
	st.generate_normals()
	return st.commit()


func _add_triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


func _add_part(mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = at
	add_child(part)
	return part


func _make_material(color: Color, metallic: float, roughness: float, glow: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if glow > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = glow
	return material
