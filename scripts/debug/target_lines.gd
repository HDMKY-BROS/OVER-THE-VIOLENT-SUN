class_name TargetLines
extends MeshInstance3D
## Hedef çizgileri (issue #86): her düşmandan hedefine ince bir çizgi. F2 > Horde'dan açılır.
## Mavi: ön cephe (tank işini yapıyor). Kırmızı: arka sıra. Sarı: yerdeki oyuncu. Mor: başka bir düşman ya da sivil.
##
## Ağ notu: düşmanların hedefini sadece sunucu bilir, bu yüzden çizgiler sadece host'ta görünür.

const HEIGHT: float = 1.0
const COLOR_FRONTLINE := Color(0.0, 0.35, 1.0)
const COLOR_BACKLINE := Color(1.0, 0.0, 0.0)
const COLOR_LYING := Color(1.0, 0.85, 0.0)
const COLOR_OTHER := Color(0.6, 0.0, 0.85)

var is_enabled: bool = false

var _lines := ImmediateMesh.new()


func _ready() -> void:
	mesh = _lines
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.no_depth_test = true
	material_override = material


## Sunucuda çalışır: çizgileri her karede yeniden çizer.
func _process(_delta: float) -> void:
	_lines.clear_surfaces()
	if not is_enabled or not multiplayer.is_server():
		return
	var points: PackedVector3Array = []
	var colors: PackedColorArray = []
	for node: Node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy == null or not is_instance_valid(enemy._target) or not enemy._target.is_inside_tree():
			continue
		var color: Color = COLOR_OTHER
		var player := enemy._target as Player
		if player != null:
			var is_tank: bool = player.arpg_hero_data.main_role == ArpgHeroData.Role.FRONTLINE
			color = COLOR_LYING if player.is_lying() else (COLOR_FRONTLINE if is_tank else COLOR_BACKLINE)
		points.append(enemy.global_position + Vector3.UP * HEIGHT)
		points.append(enemy._target.global_position + Vector3.UP * HEIGHT)
		colors.append(color)
	if points.is_empty():
		return
	_lines.surface_begin(Mesh.PRIMITIVE_LINES)
	for i: int in points.size():
		_lines.surface_set_color(colors[floori(i / 2.0)])
		_lines.surface_add_vertex(points[i])
	_lines.surface_end()
