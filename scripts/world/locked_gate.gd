class_name LockedGate
extends StaticBody3D
## Gerçek gotik taş kemer (Arch.glb) ve yükselen demir parmaklıklı (Arch_bars.glb)
## hikâye kapısı. NavMesh'te kalıcı delik açmaz; açılınca engeli kaldırıp parmaklıkları çeker.

const ARCH_SCENE: PackedScene = preload("res://assets/models/dungeon/Arch.glb")
const BARS_SCENE: PackedScene = preload("res://assets/models/dungeon/Arch_bars.glb")
const SPELL_ZONE_SHADER: Shader = preload("res://scenes/shaders/spell_zone.gdshader")

var gate_width: float = 9.0
var gate_title: String = "Mühürlü Geçit"
var is_open: bool = false

var _collider: CollisionShape3D
var _bars_root: Node3D
var _seal_mesh: MeshInstance3D
var _light: OmniLight3D
var _label: Label3D


func configure(p_width: float, p_title: String) -> void:
	gate_width = p_width
	gate_title = p_title


func _ready() -> void:
	add_to_group("locked_gates")
	_build_visual()


func open_gate() -> void:
	if is_open:
		return
	is_open = true
	AudioManager.play_sfx("slam")
	if _collider != null:
		_collider.set_deferred("disabled", true)
	if _seal_mesh != null:
		_seal_mesh.visible = false
	if _light != null:
		_light.light_color = Color(0.45, 0.9, 1.0)
		_light.light_energy = 1.3
	if _label != null:
		_label.visible = false

	VfxHelper.spawn_burst(get_parent(), global_position + Vector3.UP * 2.2, 3.4, Color(1.0, 0.45, 0.16), 0.5)
	VfxHelper.spawn_sparks(get_parent(), global_position + Vector3.UP * 2.2, Color(1.0, 0.65, 0.2), 14, 4.2)

	if _bars_root != null:
		var tw: Tween = create_tween()
		tw.tween_property(_bars_root, "position:y", 5.2, 1.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)


func _build_visual() -> void:
	_collider = CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(gate_width, 5.0, 1.6)
	_collider.shape = shape
	_collider.position = Vector3(0.0, 2.5, 0.0)
	add_child(_collider)

	# Gerçek gotik taş kemer (Arch.glb: 4.10m genişlik -> ~2.25x ölçekle görkemli geçit!)
	var arch_inst: Node3D = ARCH_SCENE.instantiate() as Node3D
	arch_inst.scale = Vector3(gate_width / 4.0, 1.55, 1.8)
	add_child(arch_inst)

	# Yükselen gerçek demir parmaklıklar (Arch_bars.glb)
	_bars_root = Node3D.new()
	add_child(_bars_root)
	var bars_inst: Node3D = BARS_SCENE.instantiate() as Node3D
	bars_inst.scale = Vector3(gate_width / 2.55, 1.48, 2.0)
	_bars_root.add_child(bars_inst)

	# Dönen kan mührü rünü
	_seal_mesh = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(3.4, 3.4)
	plane.orientation = PlaneMesh.FACE_Z
	var seal_mat := ShaderMaterial.new()
	seal_mat.shader = SPELL_ZONE_SHADER
	seal_mat.set_shader_parameter("zone_color", Color(1.0, 0.20, 0.12))
	seal_mat.set_shader_parameter("fill_progress", 0.7)
	seal_mat.set_shader_parameter("opacity", 0.9)
	seal_mat.set_shader_parameter("spin_speed", 1.8)
	_seal_mesh.mesh = plane
	_seal_mesh.material_override = seal_mat
	_seal_mesh.position = Vector3(0.0, 2.6, 0.45)
	_seal_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_seal_mesh)

	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.24, 0.12)
	_light.light_energy = 3.2
	_light.omni_range = 12.0
	_light.position = Vector3(0.0, 3.0, 1.2)
	add_child(_light)

	_label = Label3D.new()
	_label.text = gate_title
	_label.modulate = Color(1.0, 0.48, 0.32)
	_label.outline_modulate = Color(0.03, 0.02, 0.04, 0.95)
	_label.outline_size = 9
	_label.font_size = 32
	_label.pixel_size = 0.01
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.position = Vector3(0.0, 5.2, 0.0)
	add_child(_label)
