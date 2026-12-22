class_name PlayerVisuals
extends RefCounted
## Oyuncunun saf görsel parçaları: yetenek hedefleme halkaları, fener ışığı, engel arkasındaki
## mavi silüet ve kalkan kubbesi. Oynanışı etkilemez.
##
## Ağ notu: her bilgisayarda yerelde çalışır, ağa bir şey göndermez.

const SPELL_ZONE_SHADER: Shader = preload("res://scenes/shaders/spell_zone.gdshader")
## Objenin arkasında kalınca görünen mavi silüet (issue #64).
const HERO_SILHOUETTE_SHADER: Shader = preload("res://scenes/shaders/hero_silhouette.gdshader")

var player: Player

var _lantern_light: OmniLight3D
var _lantern_time: float = 0.0
## Mavi silüet malzemesi ve şu an açık mı (issue #64, sadece görüntü).
var _silhouette_mat: ShaderMaterial
var _silhouette_active: bool = false
var _silhouette_tween: Tween
var _shield_dome: MeshInstance3D
var _aim_range_ring: MeshInstance3D
var _aim_target_ring: MeshInstance3D
var _aim_line_mesh: MeshInstance3D
var _aim_range_mat: ShaderMaterial
var _aim_target_mat: ShaderMaterial
var _aim_line_mat: StandardMaterial3D


func _init(p_player: Player) -> void:
	player = p_player


# --- Yetenek hedefleme göstergeleri ---

func setup_aim_indicators() -> void:
	_aim_range_ring = MeshInstance3D.new()
	_aim_range_ring.top_level = true
	_aim_range_ring.visible = false
	_aim_range_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var range_plane := PlaneMesh.new()
	range_plane.size = Vector2(2.0, 2.0)
	_aim_range_mat = ShaderMaterial.new()
	_aim_range_mat.shader = SPELL_ZONE_SHADER
	_aim_range_mat.set_shader_parameter("fill_progress", 0.0)
	_aim_range_mat.set_shader_parameter("opacity", 0.52)
	_aim_range_mat.set_shader_parameter("spin_speed", 0.7)
	_aim_range_ring.mesh = range_plane
	_aim_range_ring.material_override = _aim_range_mat
	player.add_child(_aim_range_ring)

	_aim_target_ring = MeshInstance3D.new()
	_aim_target_ring.top_level = true
	_aim_target_ring.visible = false
	_aim_target_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var target_plane := PlaneMesh.new()
	target_plane.size = Vector2(2.0, 2.0)
	_aim_target_mat = ShaderMaterial.new()
	_aim_target_mat.shader = SPELL_ZONE_SHADER
	_aim_target_mat.set_shader_parameter("fill_progress", 0.85)
	_aim_target_mat.set_shader_parameter("opacity", 0.88)
	_aim_target_mat.set_shader_parameter("spin_speed", -1.8)
	_aim_target_ring.mesh = target_plane
	_aim_target_ring.material_override = _aim_target_mat
	player.add_child(_aim_target_ring)

	_aim_line_mesh = MeshInstance3D.new()
	_aim_line_mesh.top_level = true
	_aim_line_mesh.visible = false
	_aim_line_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var line_box := BoxMesh.new()
	line_box.size = Vector3(1.0, 0.03, 1.0)
	_aim_line_mat = StandardMaterial3D.new()
	_aim_line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_aim_line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_aim_line_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_aim_line_mat.albedo_color = Color(0.5, 0.9, 1.0, 0.55)
	line_box.material = _aim_line_mat
	_aim_line_mesh.mesh = line_box
	player.add_child(_aim_line_mesh)


## Halkaları ve çizgiyi yeteneğin menziline ve farenin gösterdiği yere (mouse_world) göre çizer.
func update_aim_indicators(skill: ArpgSkillData, mouse_world: Vector3) -> void:
	var c: Color = skill.accent_color
	_aim_range_mat.set_shader_parameter("zone_color", c)
	_aim_target_mat.set_shader_parameter("zone_color", c)
	_aim_line_mat.albedo_color = Color(c.r, c.g, c.b, 0.45)

	var r: float = maxf(skill.cast_range, 2.0)
	_aim_range_ring.global_position = Vector3(player.global_position.x, 0.06, player.global_position.z)
	_aim_range_ring.scale = Vector3(r, 1.0, r)
	_aim_range_ring.visible = true

	var offset: Vector3 = mouse_world - player.global_position
	offset.y = 0.0
	var dir: Vector3 = offset.normalized() if offset.length_squared() > 0.001 else -player.global_transform.basis.z
	if offset.length() > r:
		offset = dir * r
	var clamped_pos := Vector3(player.global_position.x + offset.x, 0.08, player.global_position.z + offset.z)

	if skill.target_type == ArpgSkillData.TargetType.DIRECTION or skill.target_type == ArpgSkillData.TargetType.DASH:
		var line_len: float = r if skill.target_type == ArpgSkillData.TargetType.DIRECTION else maxf(offset.length(), 1.2)
		var line_width: float = clampf(skill.radius * 0.55, 0.85, 2.6)
		var mid: Vector3 = player.global_position + dir * (line_len * 0.5)
		_aim_line_mesh.global_position = Vector3(mid.x, 0.07, mid.z)
		_aim_line_mesh.scale = Vector3(line_width, 1.0, line_len)
		_aim_line_mesh.rotation = Vector3(0.0, atan2(-dir.x, -dir.z), 0.0)
		_aim_line_mesh.visible = true
		var end_pos: Vector3 = player.global_position + dir * line_len
		_aim_target_ring.global_position = Vector3(end_pos.x, 0.09, end_pos.z)
		var end_r: float = maxf(skill.radius * 0.5, 1.0)
		_aim_target_ring.scale = Vector3(end_r, 1.0, end_r)
		_aim_target_ring.visible = true
	else:
		_aim_line_mesh.visible = false
		var target_r: float = maxf(skill.radius, 1.2)
		_aim_target_ring.global_position = clamped_pos
		_aim_target_ring.scale = Vector3(target_r, 1.0, target_r)
		_aim_target_ring.visible = true


func hide_aim_indicators() -> void:
	if _aim_range_ring != null:
		_aim_range_ring.visible = false
	if _aim_target_ring != null:
		_aim_target_ring.visible = false
	if _aim_line_mesh != null:
		_aim_line_mesh.visible = false


# --- Fener ---

func setup_lantern() -> void:
	# Klasik Diablo Light Radius: karanlık zindanda kahramanın etrafını sıcak fener ışığı aydınlatır!
	_lantern_light = OmniLight3D.new()
	_lantern_light.name = "DiabloLightRadius"
	_lantern_light.light_color = Color(1.0, 0.72, 0.42)
	_lantern_light.light_energy = 2.7
	_lantern_light.omni_range = 16.5
	_lantern_light.omni_attenuation = 1.35
	_lantern_light.position = Vector3(0.0, 2.35, 0.0)
	player.add_child(_lantern_light)


func update_lantern(delta: float) -> void:
	_lantern_time += delta
	if _lantern_light != null:
		_lantern_light.light_energy = 2.7 + sin(_lantern_time * 8.0) * 0.22 + sin(_lantern_time * 15.0) * 0.1


# --- Engel arkasındaki mavi silüet (issue #64) ---

## Kahramanın modeline (ve silahına) mavi silüet katmanı verir. Sadece görüntü.
## Zemin halkası, hale ve kalkan küresi hariç: ModelHolder (HeroVisualBuilder) ve
## HeroModel (Hero sahneleri, ör. veyra.tscn) altındaki meshler ile yedek kapsül.
func apply_silhouette(fallback_mesh: MeshInstance3D) -> void:
	if not player.is_inside_tree():
		return
	var mat := ShaderMaterial.new()
	mat.shader = HERO_SILHOUETTE_SHADER
	mat.set_shader_parameter(&"strength", 1.0 if _silhouette_active else 0.0)
	_silhouette_mat = mat
	var holders: Array[Node] = player.find_children("ModelHolder", "", true, false)
	holders.append_array(player.find_children("HeroModel", "", false, false))
	for holder: Node in holders:
		for n: Node in holder.find_children("*", "MeshInstance3D", true, false):
			(n as MeshInstance3D).material_overlay = mat
	if fallback_mesh != null:
		fallback_mesh.material_overlay = mat


## OcclusionFader çağırır (her bilgisayarda yerelde): kahraman bir objenin arkasındaysa
## silüeti yumuşakça açar, çıkınca kapatır. Açık alanda kapalı kalır; yoksa kahramanın
## başı kendi gövdesini örttüğü yerler de mavi görünürdü. Sadece görüntü.
func set_silhouette_active(active: bool) -> void:
	if _silhouette_mat == null or _silhouette_active == active:
		return
	_silhouette_active = active
	if _silhouette_tween != null and _silhouette_tween.is_valid():
		_silhouette_tween.kill()
	_silhouette_tween = player.create_tween()
	_silhouette_tween.tween_property(_silhouette_mat, "shader_parameter/strength", 1.0 if active else 0.0, 0.2)


# --- Kalkan kubbesi ---

## Kahraman (ve modeli) değişince yenisi verilir.
func set_shield_dome(dome: MeshInstance3D) -> void:
	_shield_dome = dome


func set_shield_visible(visible: bool) -> void:
	if _shield_dome != null:
		_shield_dome.visible = visible
