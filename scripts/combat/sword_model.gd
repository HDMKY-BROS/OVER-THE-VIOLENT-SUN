class_name SwordModel
extends Node3D
## Koddan çizilen kılıç (Barok): deri kabza, altın balçak ve topuz, çelik namlu,
## namlunun sırtında parlayan turuncu rün çizgisi.
## Hazır model dosyası gerekmez, renkler ve ölçüler aşağıdan ayarlanır.
##
## Yerel eksenler: başlangıç noktası kabzanın ortası (elin tuttuğu yer),
## +Y namlunun ucu, namlunun yassı yüzleri ±Z'ye bakar. Ölçüler metre.
##
## Sadece görüntüdür, oyunun doğrusunu etkilemez (sunucu / istemci farkı yok).

@export_group("Ölçüler")
@export_range(0.3, 2.0, 0.01, "suffix:m") var blade_length: float = 0.95
@export_range(0.02, 0.2, 0.005, "suffix:m") var blade_width: float = 0.075
@export_range(0.05, 0.4, 0.01, "suffix:m") var grip_length: float = 0.2

@export_group("Renkler")
@export var steel_color: Color = Color(0.72, 0.74, 0.78)
@export var gold_color: Color = Color(0.9, 0.68, 0.3)
@export var grip_color: Color = Color(0.22, 0.13, 0.08)
@export var rune_color: Color = Color(1.0, 0.55, 0.15)
## Rünlerin parlaklığı.
@export_range(0.0, 8.0, 0.1) var rune_glow: float = 1.6

const BLADE_THICKNESS: float = 0.016
## Namlunun ucuna doğru daralan kısmının oranı.
const TIP_PORTION: float = 0.2


func _ready() -> void:
	var steel := _make_material(steel_color, 0.6, 0.3)
	var gold := _make_material(gold_color, 0.55, 0.4)
	var leather := _make_material(grip_color, 0.0, 0.85)
	var rune := _make_material(rune_color, 0.0, 0.3, rune_glow)
	var half_grip: float = grip_length * 0.5

	var grip := CylinderMesh.new()
	grip.top_radius = 0.02
	grip.bottom_radius = 0.022
	grip.height = grip_length
	_add_part(grip, leather, Vector3.ZERO)

	var pommel := SphereMesh.new()
	pommel.radius = 0.034
	pommel.height = 0.068
	_add_part(pommel, gold, Vector3(0.0, -half_grip - 0.025, 0.0))

	var guard := BoxMesh.new()
	guard.size = Vector3(0.26, 0.04, 0.05)
	_add_part(guard, gold, Vector3(0.0, half_grip + 0.02, 0.0))
	for side: float in [-1.0, 1.0]:
		var gem := SphereMesh.new()
		gem.radius = 0.018
		gem.height = 0.036
		_add_part(gem, rune, Vector3(0.0, half_grip + 0.02, side * 0.026))

	var blade_start: float = half_grip + 0.04
	_add_part(_make_blade_mesh(blade_start), steel, Vector3.ZERO)

	# Namlunun iki yüzündeki sırt çizgisi boyunca parlayan rün.
	var rune_length: float = blade_length * 0.62
	for side: float in [-1.0, 1.0]:
		var line := BoxMesh.new()
		line.size = Vector3(0.012, rune_length, 0.002)
		var part := _add_part(line, rune, Vector3(0.0, blade_start + 0.05 + rune_length * 0.5, side * BLADE_THICKNESS * 0.5))
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Baklava kesitli namlu: ortası sırtlı, ucuna doğru sivrilir.
func _make_blade_mesh(start_y: float) -> ArrayMesh:
	var half_w: float = blade_width * 0.5
	var half_t: float = BLADE_THICKNESS * 0.5
	var shoulder_y: float = start_y + blade_length * (1.0 - TIP_PORTION)
	var tip := Vector3(0.0, start_y + blade_length, 0.0)
	var base: Array[Vector3] = [
		Vector3(half_w, start_y, 0.0), Vector3(0.0, start_y, half_t),
		Vector3(-half_w, start_y, 0.0), Vector3(0.0, start_y, -half_t),
	]
	var top: Array[Vector3] = []
	for p: Vector3 in base:
		top.append(Vector3(p.x, shoulder_y, p.z))

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i: int in 4:
		var j: int = (i + 1) % 4
		_add_triangle(st, base[i], top[i], top[j])
		_add_triangle(st, base[i], top[j], base[j])
		_add_triangle(st, top[i], tip, top[j])
	_add_triangle(st, base[0], base[2], base[1])
	_add_triangle(st, base[0], base[3], base[2])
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
