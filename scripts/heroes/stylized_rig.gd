class_name StylizedRig
extends Node3D
## Eklemli 3D kahraman ve düşman modelleri için prosedürel animasyon,
## LoL stilize shader materyal kontrolü, hasar parlaması (hit flash) ve durum tonu yöneticisi.

enum RigStyle {
	BIPED,
	FLOATING_MAGE,
	QUADRUPED,
}

const UNIT_SHADER: Shader = preload("res://scenes/shaders/stylized_unit.gdshader")

var rig_style: RigStyle = RigStyle.BIPED
var base_hover_height: float = 0.0

var body_pivot: Node3D
var torso_pivot: Node3D
var head_pivot: Node3D
var left_arm_pivot: Node3D
var right_arm_pivot: Node3D
var left_leg_pivot: Node3D
var right_leg_pivot: Node3D
var back_left_leg_pivot: Node3D
var back_right_leg_pivot: Node3D
var cape_pivot: Node3D
var orbit_pivot: Node3D
var shield_dome: MeshInstance3D

var _materials: Array[ShaderMaterial] = []
var _time: float = 0.0
var _walk_phase: float = 0.0
var _attack_timer: float = 0.0
var _attack_duration: float = 0.32
var _cast_timer: float = 0.0
var _cast_duration: float = 0.38
var _hit_flash: float = 0.0
var _last_parent_pos: Vector3 = Vector3.ZERO
var _has_last_pos: bool = false
var _left_arm_rest: Vector3 = Vector3.ZERO
var _right_arm_rest: Vector3 = Vector3.ZERO


func register_material(mat: ShaderMaterial) -> void:
	if mat != null:
		_materials.append(mat)


func set_arm_rest_rotations(left_rot: Vector3, right_rot: Vector3) -> void:
	_left_arm_rest = left_rot
	_right_arm_rest = right_rot


func trigger_attack_anim() -> void:
	_attack_timer = _attack_duration


func trigger_cast_anim() -> void:
	_cast_timer = _cast_duration


func trigger_hit_flash() -> void:
	_hit_flash = 1.0
	_apply_shader_float("hit_flash", 1.0)


func set_status_tint(tint: Color) -> void:
	var active: bool = tint != Color.WHITE
	for mat: ShaderMaterial in _materials:
		mat.set_shader_parameter("status_tint", tint)
		mat.set_shader_parameter("status_mix", 1.0 if active else 0.0)


## LoL tarzı sıcak/soğuk tonlamalı ve kenar ışıklı stilize ShaderMaterial üretir.
static func make_unit_material(
	color: Color,
	rim_color: Color = Color(1.0, 0.86, 0.65),
	metallic: float = 0.12,
	roughness: float = 0.48,
	emission_color: Color = Color.BLACK,
	emission_energy: float = 0.0,
	rim_strength: float = 0.58
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = UNIT_SHADER
	mat.set_shader_parameter("albedo_color", color)
	mat.set_shader_parameter("shadow_tint", Color(0.16, 0.15, 0.30))
	mat.set_shader_parameter("rim_color", rim_color)
	mat.set_shader_parameter("rim_power", 2.6)
	mat.set_shader_parameter("rim_strength", rim_strength)
	mat.set_shader_parameter("metallic_amount", metallic)
	mat.set_shader_parameter("roughness_amount", roughness)
	mat.set_shader_parameter("emission_color", emission_color)
	mat.set_shader_parameter("emission_energy", emission_energy)
	return mat


## Bir parça (MeshInstance3D) ekleyip materyalini otomatik olarak rig'e kaydeder.
func add_part(
	parent_node: Node3D,
	mesh: Mesh,
	mat: Material,
	pos: Vector3,
	rot_deg: Vector3 = Vector3.ZERO,
	part_scale: Vector3 = Vector3.ONE,
	cast_shadow: bool = true
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = part_scale
	if not cast_shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent_node.add_child(mi)
	var shader_mat := mat as ShaderMaterial
	if shader_mat != null:
		register_material(shader_mat)
	return mi


func _process(delta: float) -> void:
	_time += delta

	# Hasar parlaması sönümlemesi
	if _hit_flash > 0.0:
		_hit_flash = maxf(_hit_flash - delta * 8.5, 0.0)
		_apply_shader_float("hit_flash", _hit_flash)

	# Hareket hızını hesapla (CharacterBody3D velocity veya pozisyon farkından)
	var speed: float = 0.0
	var parent_3d := get_parent() as Node3D
	if parent_3d != null:
		var body := parent_3d as CharacterBody3D
		if body != null:
			speed = Vector2(body.velocity.x, body.velocity.z).length()
		elif _has_last_pos and delta > 0.0001:
			var d: Vector3 = parent_3d.global_position - _last_parent_pos
			speed = Vector2(d.x, d.z).length() / delta
		_last_parent_pos = parent_3d.global_position
		_has_last_pos = true

	var move_factor: float = clampf(speed / 4.5, 0.0, 1.25)
	if move_factor > 0.05:
		_walk_phase += delta * (7.5 + move_factor * 3.8)
	else:
		_walk_phase = lerp_angle(_walk_phase, 0.0, minf(1.0, delta * 8.0))

	if _attack_timer > 0.0:
		_attack_timer = maxf(_attack_timer - delta, 0.0)
	if _cast_timer > 0.0:
		_cast_timer = maxf(_cast_timer - delta, 0.0)

	var attack_t: float = sin((_attack_timer / _attack_duration) * PI) if _attack_timer > 0.0 else 0.0
	var cast_t: float = sin((_cast_timer / _cast_duration) * PI) if _cast_timer > 0.0 else 0.0

	if orbit_pivot != null:
		orbit_pivot.rotate_y(delta * 1.9)

	match rig_style:
		RigStyle.BIPED:
			_animate_biped(move_factor, attack_t, cast_t)
		RigStyle.FLOATING_MAGE:
			_animate_floating_mage(move_factor, attack_t, cast_t)
		RigStyle.QUADRUPED:
			_animate_quadruped(move_factor, attack_t)


func _animate_biped(move_factor: float, attack_t: float, cast_t: float) -> void:
	var stride: float = sin(_walk_phase) * move_factor
	var bob: float = absf(cos(_walk_phase)) * 0.09 * move_factor + sin(_time * 2.6) * 0.025

	if body_pivot != null:
		body_pivot.position.y = base_hover_height + bob
		body_pivot.rotation.x = -0.14 * move_factor - 0.12 * attack_t

	if torso_pivot != null:
		torso_pivot.rotation.y = stride * 0.14 + attack_t * 0.55

	if left_leg_pivot != null:
		left_leg_pivot.rotation.x = stride * 0.68
	if right_leg_pivot != null:
		right_leg_pivot.rotation.x = -stride * 0.68

	if left_arm_pivot != null:
		left_arm_pivot.rotation = _left_arm_rest + Vector3(-stride * 0.48 - cast_t * 0.9, 0.0, cast_t * 0.28)
	if right_arm_pivot != null:
		right_arm_pivot.rotation = _right_arm_rest + Vector3(stride * 0.48 - attack_t * 1.35 - cast_t * 1.0, 0.0, -cast_t * 0.25)

	if cape_pivot != null:
		cape_pivot.rotation.x = 0.18 + move_factor * 0.42 + sin(_time * 4.5 + _walk_phase) * (0.06 + 0.12 * move_factor)


func _animate_floating_mage(move_factor: float, attack_t: float, cast_t: float) -> void:
	var hover: float = sin(_time * 3.0) * 0.11
	if body_pivot != null:
		body_pivot.position.y = base_hover_height + hover
		body_pivot.rotation.x = -0.20 * move_factor - 0.10 * cast_t

	if torso_pivot != null:
		torso_pivot.rotation.y = sin(_time * 1.5) * 0.06 + attack_t * 0.35

	if left_arm_pivot != null:
		left_arm_pivot.rotation = _left_arm_rest + Vector3(sin(_time * 2.4) * 0.08 - cast_t * 1.05, 0.0, cast_t * 0.35)
	if right_arm_pivot != null:
		right_arm_pivot.rotation = _right_arm_rest + Vector3(-sin(_time * 2.4) * 0.08 - attack_t * 0.85 - cast_t * 1.15, 0.0, -cast_t * 0.35)

	if cape_pivot != null:
		cape_pivot.rotation.x = 0.22 + move_factor * 0.48 + sin(_time * 5.0) * 0.09


func _animate_quadruped(move_factor: float, attack_t: float) -> void:
	var gallop: float = sin(_walk_phase * 1.25) * move_factor
	if body_pivot != null:
		body_pivot.position.y = base_hover_height + absf(cos(_walk_phase * 1.25)) * 0.12 * move_factor
		body_pivot.rotation.x = cos(_walk_phase * 1.25) * 0.14 * move_factor - attack_t * 0.35

	if left_leg_pivot != null:
		left_leg_pivot.rotation.x = gallop * 0.78 - attack_t * 0.4
	if right_leg_pivot != null:
		right_leg_pivot.rotation.x = gallop * 0.72 - attack_t * 0.4
	if back_left_leg_pivot != null:
		back_left_leg_pivot.rotation.x = -gallop * 0.78
	if back_right_leg_pivot != null:
		back_right_leg_pivot.rotation.x = -gallop * 0.72

	if cape_pivot != null:
		# Kuyruk sallanması
		cape_pivot.rotation.y = sin(_time * 8.0) * 0.25
		cape_pivot.rotation.x = 0.25 + move_factor * 0.25


func _apply_shader_float(param: String, val: float) -> void:
	for mat: ShaderMaterial in _materials:
		mat.set_shader_parameter(param, val)
