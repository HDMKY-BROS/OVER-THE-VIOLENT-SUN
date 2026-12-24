class_name BossVisual
extends Node3D
## Boss'un çevresindeki yön halkası ve büyü çubuğu (issue #159). Kırmızı yay ön (az hasar), altın yay sırt
## (çok hasar). Sersemlerken halkanın tamamı altın olur. Çubuk büyünün ya da sersemlemenin kalan süresini gösterir.
##
## Ağ notu: sadece görüntüdür ve her bilgisayarda Enemy.net_boss'tan çizilir. Süre _physics_process'te
## sayılır, durdurma menüsünde donar.

enum Mode { NONE, NORMAL, CASTING, STAGGERED }

const RING_SHADER: Shader = preload("res://scenes/shaders/boss_ring.gdshader")
const RING_SIZE: float = 4.6
const BAR_HEIGHT: float = 4.7
const BAR_SIZE := Vector2(2.4, 0.22)
const TEXTS: Dictionary[Mode, String] = {Mode.CASTING: "KARA ŞİFA", Mode.STAGGERED: "SERSEM"}
const COLORS: Dictionary[Mode, Color] = {Mode.CASTING: Color(0.35, 0.95, 0.45), Mode.STAGGERED: Color(1.0, 0.82, 0.25)}

var _mode: Mode = Mode.NONE
var _seconds: float = 0.0
var _elapsed: float = 0.0
var _ring: ShaderMaterial
var _bar: Node3D
var _bar_fill: ShaderMaterial
var _label: Label3D


func _ready() -> void:
	# Boss'un boyu (scale) halkayı ve çubuğu büyütmesin.
	scale = Vector3.ONE / (get_parent() as Node3D).scale
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * RING_SIZE
	_ring = ShaderMaterial.new()
	_ring.shader = RING_SHADER
	_ring.render_priority = 2
	_add_mesh(self, plane, _ring).position.y = 0.1

	_bar = Node3D.new()
	_bar.position.y = BAR_HEIGHT
	add_child(_bar)
	var quad := QuadMesh.new()
	quad.size = BAR_SIZE
	_bar_fill = ShaderMaterial.new()
	_bar_fill.shader = preload("res://scenes/shaders/boss_bar.gdshader")
	_bar_fill.render_priority = 10
	_add_mesh(_bar, quad, _bar_fill)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.font_size = 52
	_label.pixel_size = 0.009
	_label.outline_size = 10
	_label.position.y = 0.42
	_bar.add_child(_label)
	_refresh()


## state: Enemy.net_boss = (Mode, süre sn, ön açı, sırt açısı).
func show_state(state: Vector4) -> void:
	_mode = int(state.x) as Mode
	_seconds = state.y
	_elapsed = 0.0
	if is_node_ready():
		_ring.set_shader_parameter(&"front_degrees", state.z)
		_ring.set_shader_parameter(&"back_degrees", state.w)
		_refresh()


func _refresh() -> void:
	visible = _mode != Mode.NONE
	_ring.set_shader_parameter(&"all_weak", _mode == Mode.STAGGERED)
	_bar.visible = TEXTS.has(_mode)
	if _bar.visible:
		_label.text = TEXTS[_mode]
		_label.modulate = COLORS[_mode]
		_bar_fill.set_shader_parameter(&"color", COLORS[_mode])


func _physics_process(delta: float) -> void:
	if not _bar.visible:
		return
	_elapsed += delta
	var ratio: float = clampf(_elapsed / maxf(_seconds, 0.01), 0.0, 1.0)
	# Büyü dolar, sersemleme boşalır.
	_bar_fill.set_shader_parameter(&"ratio", ratio if _mode == Mode.CASTING else 1.0 - ratio)


func _add_mesh(parent: Node3D, mesh: Mesh, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance
