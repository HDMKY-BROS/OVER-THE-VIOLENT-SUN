class_name HeroCorpse
extends Node3D
## Normal modda ölen kahramanın cesedi (issue #85): yanına gidip X'e basan, kaybın bir kısmını geri getirir.
##
## Ağ notu: sadece görüntüdür. Kaybı ve kimin aldığını sunucuda MissionState tutar; bu düğümü her
## bilgisayarda yine o oluşturur.

const GROUP: StringName = &"hero_corpses"
const COLOR := Color(0.75, 0.55, 1.0)

var hero_name: String = ""


func _ready() -> void:
	add_to_group(GROUP)
	var material := StandardMaterial3D.new()
	material.albedo_color = COLOR
	material.emission_enabled = true
	material.emission = COLOR
	material.emission_energy_multiplier = 0.6

	# Basit mezar işareti: yerde halka ve dik duran bir taş.
	var torus := TorusMesh.new()
	torus.inner_radius = 0.7
	torus.outer_radius = 0.8
	torus.material = material
	_add_mesh(torus, Vector3(0.0, 0.05, 0.0))
	var stone := BoxMesh.new()
	stone.size = Vector3(0.5, 0.8, 0.15)
	stone.material = material
	_add_mesh(stone, Vector3(0.0, 0.4, -0.7))

	var label := Label3D.new()
	label.text = "Ceset: %s" % hero_name
	label.modulate = COLOR
	label.outline_size = 8
	label.font_size = 32
	label.pixel_size = 0.008
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position = Vector3(0.0, 1.3, 0.0)
	add_child(label)


func _add_mesh(mesh: Mesh, at: Vector3) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = at
	add_child(instance)
