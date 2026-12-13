class_name HealthBar
extends ProgressBar
## League of Legends tarzı bölmeli (segmented) üst can + kalkan barı.
##
## Her 100 canda bir koyu bölme çizgisi, aktif kalkan için camgöbeği uzantı
## ve keskin koyu çerçeve çizer.
##
## Ağ notu: bar sadece görüntüdür, oyunun doğrusunu etkilemez.

@export var health: Health
@export_range(0.0, 5.0, 0.05, "suffix:m") var height: float = 2.35
@export var fill_color: Color = Color(0.88, 0.20, 0.20)
@export var background_color: Color = Color(0.05, 0.06, 0.09, 0.85)

var _anchor: Node3D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_percentage = false
	_anchor = get_parent() as Node3D
	add_theme_stylebox_override("background", _make_style(background_color, Color(0.02, 0.02, 0.04, 0.95), 1))
	add_theme_stylebox_override("fill", _make_style(fill_color, Color.TRANSPARENT, 0))


func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if health == null or _anchor == null or camera == null:
		visible = false
		return

	max_value = health.max_health
	value = health.current_health

	var world_position: Vector3 = _anchor.global_position + Vector3.UP * height
	if camera.is_position_behind(world_position):
		visible = false
		return
	visible = true
	position = camera.unproject_position(world_position) - size * 0.5
	queue_redraw()


func _draw() -> void:
	if health == null or health.max_health <= 0:
		return

	var total_cap: float = float(health.max_health + health.current_shield)
	var hp_ratio: float = clampf(float(health.current_health) / maxf(total_cap, 1.0), 0.0, 1.0)
	var shield_ratio: float = clampf(float(health.current_shield) / maxf(total_cap, 1.0), 0.0, 1.0)

	# Kalkan varsa can barının sağında parlak açık mavi uzantı çiz
	if shield_ratio > 0.005:
		var sx: float = hp_ratio * size.x
		var sw: float = minf(shield_ratio * size.x, size.x - sx)
		draw_rect(Rect2(sx, 1.0, sw, size.y - 2.0), Color(0.68, 0.95, 1.0, 0.95))

	# LoL tarzı bölme çizgileri (her 100 HP'de bir; yüksek canlı bosslarda 250 HP)
	var step_hp: int = 250 if health.max_health >= 700 else 100
	var tick: int = step_hp
	while tick < health.max_health:
		var x: float = (float(tick) / total_cap) * size.x
		var line_h: float = size.y * 0.65 if (tick % (step_hp * 5) != 0) else size.y
		draw_line(Vector2(x, 1.0), Vector2(x, line_h), Color(0.03, 0.03, 0.05, 0.8), 1.0)
		tick += step_hp


func _make_style(color: Color, border_col: Color, border_w: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border_col
	style.set_border_width_all(border_w)
	style.set_corner_radius_all(2)
	return style
