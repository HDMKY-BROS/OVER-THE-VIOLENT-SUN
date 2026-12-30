class_name HealBeam
extends Node3D
## İyileştirici'den yaralı gobline uzanan ışın ve hedefin ayağındaki halka (issue #160). Uçlar yürüdükçe takip eder.
##
## Ağ notu: her bilgisayarda sadece görüntüdür. Sunucu Enemy.show_heal_beam ile açar, clear_heal_beam ile kapatır;
## kapatma mesajı gelmezse süresi dolunca kendisi silinir.

const COLOR := Color(1.0, 0.8, 0.2)
const HEIGHT: float = 1.0

var target: Node3D
var seconds: float = 2.0

var _age: float = 0.0
var _beam: Node3D
var _ring: MeshInstance3D


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_beam = Node3D.new()
	add_child(_beam)
	for layer: Array in [[0.08, Color(1.0, 0.98, 0.88, 1.0)], [0.24, Color(COLOR, 0.5)]]:
		var tube := CylinderMesh.new()
		tube.top_radius = layer[0]
		tube.bottom_radius = layer[0]
		tube.height = 1.0
		tube.radial_segments = 8
		tube.rings = 0
		tube.material = _make_material(layer[1])
		var part := _add_mesh(tube, _beam)
		part.rotation.x = PI * 0.5  # Silindirin boyu Z ekseni olsun.
	var torus := TorusMesh.new()
	torus.inner_radius = 0.66
	torus.outer_radius = 0.9
	torus.rings = 32
	torus.ring_segments = 4
	torus.material = _make_material(Color(COLOR, 0.85))
	_ring = _add_mesh(torus, self)
	_follow()


func _process(delta: float) -> void:
	_age += delta
	if _age > seconds + 0.3 or not is_instance_valid(target):
		queue_free()
		return
	_follow()


func _follow() -> void:
	var from: Vector3 = (get_parent() as Node3D).global_position + Vector3.UP * HEIGHT
	var to: Vector3 = target.global_position + Vector3.UP * HEIGHT
	var length: float = from.distance_to(to)
	_ring.global_position = target.global_position + Vector3.UP * 0.1
	_beam.visible = length > 0.1
	if not _beam.visible:
		return
	_beam.global_position = (from + to) * 0.5
	_beam.look_at(to, Vector3.UP)
	var pulse: float = 1.0 + 0.25 * sin(_age * 14.0)
	_beam.scale = Vector3(pulse, pulse, length)


func _add_mesh(mesh: Mesh, parent: Node3D) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


func _make_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = color
	return material
