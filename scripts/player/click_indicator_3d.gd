class_name ClickIndicator3D
extends MeshInstance3D
## Tıklamanın yerde görünen işareti. Oyuncunun alt düğümüdür (player.tscn), yerinde kalır.
## - show_move: hareket. Dört köşe oku içe kapanır, ortadan ince bir halka yayılır.
## - show_attack_move: A + sol tık. Dört kızıl işaret ortaya kilitlenir, merkez parlar.
## - show_target: düşmana saldırı emri. Düşmanın ayağının altında kısa bir hedef kilidi.
## Çizim click_indicator.gdshader içindedir, burası süreyi ve yeri ayarlar.
##
## Ağ notu: sadece görüntüdür, tıklayan oyuncunun bilgisayarında çalışır.

const SHADER: Shader = preload("res://scenes/shaders/click_indicator.gdshader")
## Zeminle titreşmesin (z-fighting) diye biraz yukarıda durur.
const HEIGHT: float = 0.05
const RED := Color(1.0, 0.3, 0.14)
const ICE_BLUE := Color("7ee8fa")
const PALE_GOLD := Color(1.0, 0.87, 0.6)

@export_range(0.5, 5.0, 0.1, "suffix:m") var move_size: float = 1.8
@export_range(0.5, 5.0, 0.1, "suffix:m") var attack_move_size: float = 2.2
@export_range(0.5, 5.0, 0.1, "suffix:m") var target_size: float = 2.2

enum Mode { MOVE, ATTACK_MOVE, TARGET }

var _material := ShaderMaterial.new()
var _tween: Tween
## Hedef kilidinin izlediği düşman. Boşsa işaret olduğu yerde durur.
var _followed: Node3D


func _ready() -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	mesh = plane
	_material.shader = SHADER
	material_override = _material
	_stop()


func _process(_delta: float) -> void:
	if is_instance_valid(_followed):
		global_position = _followed.global_position + Vector3.UP * HEIGHT


func show_move(ground_position: Vector3, normal: Vector3 = Vector3.UP) -> void:
	_place(ground_position, normal, move_size)
	_play(Mode.MOVE, ICE_BLUE, PALE_GOLD, 0.35)


func show_attack_move(ground_position: Vector3, normal: Vector3 = Vector3.UP) -> void:
	_place(ground_position, normal, attack_move_size)
	_play(Mode.ATTACK_MOVE, RED, PALE_GOLD, 0.4)


func show_target(enemy: Node3D) -> void:
	# Büyük düşmanda (boss) işaret de büyür.
	_place(enemy.global_position, Vector3.UP, target_size * enemy.global_basis.x.length())
	_followed = enemy
	_play(Mode.TARGET, RED, RED, 0.3)


## İşareti eğimli zemine yatırır. Dik yüzeye (kaya, ağaç) tıklanmışsa düz durur.
func _place(ground_position: Vector3, normal: Vector3, size: float) -> void:
	_followed = null
	var up: Vector3 = normal if normal.y > 0.5 else Vector3.UP
	global_transform = Transform3D(Basis(Quaternion(Vector3.UP, up)).scaled(Vector3.ONE * size), ground_position + up * HEIGHT)


func _play(mode: Mode, main_color: Color, accent_color: Color, duration: float) -> void:
	if _tween != null:
		_tween.kill()
	_material.set_shader_parameter(&"mode", mode)
	_material.set_shader_parameter(&"main_color", main_color)
	_material.set_shader_parameter(&"accent_color", accent_color)
	_material.set_shader_parameter(&"progress", 0.0)
	visible = true
	set_process(true)
	_tween = create_tween()
	_tween.tween_property(_material, "shader_parameter/progress", 1.0, duration)
	_tween.tween_callback(_stop)


func _stop() -> void:
	visible = false
	_followed = null
	set_process(false)
