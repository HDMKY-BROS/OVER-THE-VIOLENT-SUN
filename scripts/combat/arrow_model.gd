class_name ArrowModel
extends Node3D
## Koddan çizilen ok: kara gövde, parlayan buz kristali uç ve tüyler.
## Yayda gerilen ok (HeroModel) ve uçan ok (RangedAttack.projectile_scene) aynı
## sahneyi kullanır, böylece ikisi aynı görünür.
##
## Ucu başlangıç noktasındadır, gövdesi +Z yönünde (arkaya) uzanır.
## Yani -Z okun gittiği yöndür (look_at ile uyumlu). Ölçüler metre (dünya).
##
## Sadece görüntüdür, oyunun doğrusunu etkilemez.

## Uçtan arka uca (gez) okun boyu.
@export_range(0.2, 2.0, 0.01, "suffix:m") var length: float = 0.82
@export_range(0.002, 0.05, 0.001, "suffix:m") var shaft_radius: float = 0.008
@export var shaft_color: Color = Color(0.09, 0.1, 0.13)
@export var head_color: Color = Color(0.6, 0.9, 1.0)
@export var fletching_color: Color = Color(0.75, 0.9, 1.0)
## Uç kristalin parlaklığı.
@export_range(0.0, 8.0, 0.1) var glow: float = 1.2
## Uçarken arkasında soluk bir iz bırakır. Yaydaki okta kapalı.
@export var show_trail: bool = false:
	set(value):
		show_trail = value
		if _trail != null:
			_trail.visible = value

const HEAD_LENGTH: float = 0.1
const HEAD_RADIUS: float = 0.024

var _trail: MeshInstance3D


func _ready() -> void:
	var head_material := StandardMaterial3D.new()
	head_material.albedo_color = head_color
	head_material.emission_enabled = true
	head_material.emission = head_color
	head_material.emission_energy_multiplier = glow
	var shaft_material := StandardMaterial3D.new()
	shaft_material.albedo_color = shaft_color
	shaft_material.metallic = 0.4
	shaft_material.roughness = 0.45
	var fletching_material := StandardMaterial3D.new()
	fletching_material.albedo_color = fletching_color
	fletching_material.emission_enabled = true
	fletching_material.emission = fletching_color
	fletching_material.emission_energy_multiplier = glow * 0.15

	# Uç: iki piramitten buz kristali. Silindirin üstü +Y, -90 derece ile -Z'ye (ileri) döner.
	var head := CylinderMesh.new()
	head.top_radius = 0.0
	head.bottom_radius = HEAD_RADIUS
	head.height = HEAD_LENGTH
	head.radial_segments = 4
	head.rings = 1
	_add_part(head, head_material, Vector3(0.0, 0.0, HEAD_LENGTH * 0.5), -90.0)
	var head_back := CylinderMesh.new()
	head_back.top_radius = HEAD_RADIUS
	head_back.bottom_radius = 0.0
	head_back.height = HEAD_LENGTH * 0.35
	head_back.radial_segments = 4
	head_back.rings = 1
	_add_part(head_back, head_material, Vector3(0.0, 0.0, HEAD_LENGTH * 1.175), -90.0)

	var shaft := CylinderMesh.new()
	shaft.top_radius = shaft_radius
	shaft.bottom_radius = shaft_radius
	shaft.height = length - HEAD_LENGTH
	shaft.radial_segments = 6
	shaft.rings = 1
	_add_part(shaft, shaft_material, Vector3(0.0, 0.0, (length + HEAD_LENGTH) * 0.5), 90.0)

	# Arka uçta üç ince tüy.
	var fin := BoxMesh.new()
	fin.size = Vector3(0.003, 0.028, 0.12)
	for k: int in 3:
		var holder := Node3D.new()
		holder.rotation.z = TAU * k / 3.0
		add_child(holder)
		var part := MeshInstance3D.new()
		part.mesh = fin
		part.material_override = fletching_material
		part.position = Vector3(0.0, shaft_radius + 0.012, length - 0.08)
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(part)

	# Uçarken arkada kalan soluk iz: okun arka ucunda geniş, geride incelir.
	var trail_mesh := CylinderMesh.new()
	trail_mesh.top_radius = 0.045
	trail_mesh.bottom_radius = 0.0
	trail_mesh.height = 1.1
	var trail_material := StandardMaterial3D.new()
	trail_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trail_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	trail_material.albedo_color = Color(head_color, 0.45)
	_trail = _add_part(trail_mesh, trail_material, Vector3(0.0, 0.0, length + trail_mesh.height * 0.5), -90.0)
	_trail.visible = show_trail


func _add_part(mesh: Mesh, material: Material, at: Vector3, tilt_degrees: float) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = at
	part.rotation_degrees.x = tilt_degrees
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	return part
