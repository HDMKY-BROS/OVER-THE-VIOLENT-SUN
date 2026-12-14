class_name StaffModel
extends Node3D
## Koddan çizilen güneş asası (Solarion): koyu gövde, altın halkalar, tepede
## dikenli altın güneş çemberi ve ortasında parlayan ateş küresi.
## Hazır model dosyası gerekmez, renkler ve ölçüler aşağıdan ayarlanır.
##
## Yerel eksenler: başlangıç noktası elin tuttuğu yer, +Y asanın tepesi,
## güneş çemberi XY düzleminde durur. Ölçüler metre.
##
## Sadece görüntüdür, oyunun doğrusunu etkilemez (sunucu / istemci farkı yok).

@export_group("Ölçüler")
## Tutulan yerden tepeye uzaklık.
@export_range(0.3, 2.5, 0.01, "suffix:m") var top_length: float = 1.0
## Tutulan yerden alt uca uzaklık.
@export_range(0.1, 1.5, 0.01, "suffix:m") var bottom_length: float = 0.55
@export_range(0.05, 0.4, 0.01, "suffix:m") var ring_radius: float = 0.14

@export_group("Renkler")
@export var shaft_color: Color = Color(0.12, 0.07, 0.05)
@export var gold_color: Color = Color(0.9, 0.68, 0.3)
@export var orb_color: Color = Color(1.0, 0.62, 0.18)
## Kürenin parlaklığı.
@export_range(0.0, 8.0, 0.1) var orb_glow: float = 3.0

const SHAFT_RADIUS: float = 0.02
const SPIKES: int = 8


func _ready() -> void:
	var wood := _make_material(shaft_color, 0.1, 0.6)
	var gold := _make_material(gold_color, 0.55, 0.35)
	var orb := _make_material(orb_color, 0.0, 0.2, orb_glow)

	var shaft := CylinderMesh.new()
	shaft.top_radius = SHAFT_RADIUS
	shaft.bottom_radius = SHAFT_RADIUS * 0.85
	shaft.height = top_length + bottom_length
	_add_part(shaft, wood, Vector3(0.0, (top_length - bottom_length) * 0.5, 0.0))

	for band_y: float in [-bottom_length + 0.06, -0.12, 0.12, top_length * 0.55]:
		var band := CylinderMesh.new()
		band.top_radius = SHAFT_RADIUS * 1.35
		band.bottom_radius = SHAFT_RADIUS * 1.35
		band.height = 0.035
		_add_part(band, gold, Vector3(0.0, band_y, 0.0))

	var foot := CylinderMesh.new()
	foot.top_radius = SHAFT_RADIUS * 0.9
	foot.bottom_radius = 0.0
	foot.height = 0.09
	_add_part(foot, gold, Vector3(0.0, -bottom_length - 0.045, 0.0))

	var neck := CylinderMesh.new()
	neck.top_radius = SHAFT_RADIUS * 2.0
	neck.bottom_radius = SHAFT_RADIUS * 1.1
	neck.height = 0.1
	_add_part(neck, gold, Vector3(0.0, top_length - 0.03, 0.0))

	var head_center := Vector3(0.0, top_length + 0.02 + ring_radius, 0.0)
	var ring := TorusMesh.new()
	ring.inner_radius = ring_radius - 0.022
	ring.outer_radius = ring_radius
	var ring_part := _add_part(ring, gold, head_center)
	ring_part.rotation.x = PI * 0.5

	for i: int in SPIKES:
		var angle: float = TAU * float(i) / float(SPIKES)
		var spike := PrismMesh.new()
		spike.size = Vector3(0.045, 0.11 if i % 2 == 0 else 0.065, 0.02)
		var part := _add_part(spike, gold, Vector3.ZERO)
		part.rotation.z = angle
		part.position = head_center + Vector3(-sin(angle), cos(angle), 0.0) * (ring_radius + spike.size.y * 0.5 - 0.005)

	var core := SphereMesh.new()
	core.radius = ring_radius * 0.55
	core.height = ring_radius * 1.1
	var core_part := _add_part(core, orb, head_center)
	core_part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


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
	if glow > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = glow
	return material
