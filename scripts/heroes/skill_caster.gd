class_name SkillCaster
extends Node3D
## Yetenek tuşlarını (Q, W, E, R) okur ve hedefleme göstergesini çizer.
##
## Akış: tuşa bas -> yerde gösterge çıkar (menzil çemberi + çizgi / koni / alan)
## -> sol tık kullanır, sağ tık veya Esc iptal eder.
## quick_cast açıksa gösterge çıkmaz, tuşa basınca farenin olduğu yere kullanılır.
##
## Kahramanın alt düğümüdür. Kahramanın yeteneklerini Hero.request_skill ile ister.
##
## Ağ notu: girdi ve gösterge her bilgisayarda yereldir. Yeteneğin doğrusu
## sunucuda hesaplanır (Hero.request_skill içinde is_server() kontrolü var).

## Açıksa tuşa basınca yetenek hemen farenin olduğu yere kullanılır.
@export var quick_cast: bool = false

const INDICATOR_COLOR: Color = Color(0.55, 0.85, 1.0, 0.85)
const FILL_COLOR: Color = Color(0.45, 0.75, 1.0, 0.18)
const RANGE_COLOR: Color = Color(0.85, 0.85, 0.9, 0.35)
const HEIGHT: float = 0.06

var _hero: Hero
var _active: int = -1
var _mesh := ImmediateMesh.new()
var _indicator := MeshInstance3D.new()


func _ready() -> void:
	_hero = get_parent() as Hero
	GameInput.ensure_actions()
	top_level = true
	global_transform = Transform3D.IDENTITY

	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.no_depth_test = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_indicator.mesh = _mesh
	_indicator.material_override = material
	_indicator.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_indicator)
	tree_exiting.connect(_set_active.bind(-1))


## Şu an hedeflenen yetenek (-1: yok).
func get_active_skill() -> int:
	return _active


func _unhandled_input(event: InputEvent) -> void:
	if _hero == null or _hero.health.is_dead():
		return

	for i: int in range(1, GameInput.SKILL_ACTIONS.size()):
		if event.is_action_pressed(GameInput.SKILL_ACTIONS[i], false, true):
			get_viewport().set_input_as_handled()
			_on_skill_key(i)
			return

	if _active < 0:
		return
	var mouse := event as InputEventMouseButton
	if mouse != null and mouse.pressed:
		if mouse.button_index == MOUSE_BUTTON_LEFT:
			get_viewport().set_input_as_handled()
			var point: Variant = _mouse_ground_point()
			var skill_index: int = _active
			_set_active(-1)
			if point != null:
				_hero.request_skill(skill_index, point)
		elif mouse.button_index == MOUSE_BUTTON_RIGHT:
			get_viewport().set_input_as_handled()
			_set_active(-1)
	elif event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_set_active(-1)


func _on_skill_key(skill_index: int) -> void:
	var skill: SkillData = _hero.get_skill(skill_index)
	if skill == null or skill.is_passive():
		return
	if not _hero.can_use_skill(skill_index):
		_set_active(-1)
		_hero.skill_failed.emit(skill_index)
		return
	if skill.target_type == SkillData.TargetType.NO_TARGET:
		_hero.request_skill(skill_index, _hero.global_position)
		return
	if quick_cast:
		var point: Variant = _mouse_ground_point()
		if point != null:
			_hero.request_skill(skill_index, point)
		return
	# Aynı tuşa tekrar basmak hedeflemeyi kapatır.
	_set_active(-1 if _active == skill_index else skill_index)


func _set_active(skill_index: int) -> void:
	if _active == skill_index:
		return
	_active = skill_index
	CursorManager.set_skill_target_mode(skill_index >= 0)
	_mesh.clear_surfaces()
	_hero.targeting_changed.emit(skill_index)


func _process(_delta: float) -> void:
	if _active < 0:
		return
	if _hero.health.is_dead():
		_set_active(-1)
		return
	var point: Variant = _mouse_ground_point()
	if point == null:
		return
	_draw_indicator(_hero.get_skill(_active), point)


## Fare altındaki yer noktası (kahramanın ayak yüksekliğindeki düzlem).
func _mouse_ground_point() -> Variant:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return null
	var mouse: Vector2 = get_viewport().get_mouse_position()
	var plane := Plane(Vector3.UP, _hero.global_position.y)
	return plane.intersects_ray(camera.project_ray_origin(mouse), camera.project_ray_normal(mouse))


# --- Gösterge çizimi ---

func _draw_indicator(skill: SkillData, point: Vector3) -> void:
	_mesh.clear_surfaces()
	var origin: Vector3 = _hero.global_position + Vector3.UP * HEIGHT
	var direction: Vector3 = CombatQuery.flat_direction(origin, point, -_hero.global_basis.z)

	_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	_add_circle(origin, skill.cast_range, RANGE_COLOR)
	match skill.target_type:
		SkillData.TargetType.DIRECTION:
			if skill.cone_angle > 0.0:
				_add_cone_lines(origin, direction, skill.cast_range, skill.cone_angle)
			else:
				_add_rect_lines(origin, direction, skill.cast_range, maxf(skill.area_radius, 0.3))
		SkillData.TargetType.POINT_AREA:
			_add_circle(_area_center(origin, point, skill.cast_range), skill.area_radius, INDICATOR_COLOR)
	_mesh.surface_end()

	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	match skill.target_type:
		SkillData.TargetType.DIRECTION:
			if skill.cone_angle > 0.0:
				_add_cone_fill(origin, direction, skill.cast_range, skill.cone_angle)
			else:
				_add_rect_fill(origin, direction, skill.cast_range, maxf(skill.area_radius, 0.3))
		SkillData.TargetType.POINT_AREA:
			_add_disk(_area_center(origin, point, skill.cast_range), skill.area_radius)
		_:
			_add_disk(origin, 0.01)
	_mesh.surface_end()


func _area_center(origin: Vector3, point: Vector3, max_range: float) -> Vector3:
	var offset: Vector3 = point - origin
	offset.y = 0.0
	if offset.length() > max_range:
		offset = offset.normalized() * max_range
	return origin + offset


func _line(a: Vector3, b: Vector3, color: Color) -> void:
	_mesh.surface_set_color(color)
	_mesh.surface_add_vertex(a)
	_mesh.surface_set_color(color)
	_mesh.surface_add_vertex(b)


func _add_circle(center: Vector3, radius: float, color: Color) -> void:
	var steps: int = 48
	for i: int in steps:
		var a: float = TAU * i / steps
		var b: float = TAU * (i + 1) / steps
		_line(center + Vector3(cos(a), 0, sin(a)) * radius, center + Vector3(cos(b), 0, sin(b)) * radius, color)


func _add_disk(center: Vector3, radius: float) -> void:
	var steps: int = 48
	for i: int in steps:
		var a: float = TAU * i / steps
		var b: float = TAU * (i + 1) / steps
		_tri(center, center + Vector3(cos(a), 0, sin(a)) * radius, center + Vector3(cos(b), 0, sin(b)) * radius)


func _rect_corners(origin: Vector3, direction: Vector3, length: float, half_width: float) -> Array[Vector3]:
	var side: Vector3 = direction.cross(Vector3.UP).normalized() * half_width
	var end: Vector3 = origin + direction * length
	return [origin + side, origin - side, end - side, end + side]


func _add_rect_lines(origin: Vector3, direction: Vector3, length: float, half_width: float) -> void:
	var c: Array[Vector3] = _rect_corners(origin, direction, length, half_width)
	for i: int in 4:
		_line(c[i], c[(i + 1) % 4], INDICATOR_COLOR)


func _add_rect_fill(origin: Vector3, direction: Vector3, length: float, half_width: float) -> void:
	var c: Array[Vector3] = _rect_corners(origin, direction, length, half_width)
	_tri(c[0], c[1], c[2])
	_tri(c[0], c[2], c[3])


func _add_cone_lines(origin: Vector3, direction: Vector3, length: float, degrees: float) -> void:
	var half: float = deg_to_rad(degrees) * 0.5
	var steps: int = 16
	_line(origin, origin + direction.rotated(Vector3.UP, -half) * length, INDICATOR_COLOR)
	_line(origin, origin + direction.rotated(Vector3.UP, half) * length, INDICATOR_COLOR)
	for i: int in steps:
		var a: float = lerpf(-half, half, float(i) / steps)
		var b: float = lerpf(-half, half, float(i + 1) / steps)
		_line(origin + direction.rotated(Vector3.UP, a) * length, origin + direction.rotated(Vector3.UP, b) * length, INDICATOR_COLOR)


func _add_cone_fill(origin: Vector3, direction: Vector3, length: float, degrees: float) -> void:
	var half: float = deg_to_rad(degrees) * 0.5
	var steps: int = 16
	for i: int in steps:
		var a: float = lerpf(-half, half, float(i) / steps)
		var b: float = lerpf(-half, half, float(i + 1) / steps)
		_tri(origin, origin + direction.rotated(Vector3.UP, a) * length, origin + direction.rotated(Vector3.UP, b) * length)


func _tri(a: Vector3, b: Vector3, c: Vector3) -> void:
	for v: Vector3 in [a, b, c]:
		_mesh.surface_set_color(FILL_COLOR)
		_mesh.surface_add_vertex(v)
