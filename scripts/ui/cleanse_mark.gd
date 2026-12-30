class_name CleanseMark
extends Control
## Yetenek yuvasının üstündeki küçük arınma işareti (issue #189): hazırsa temizlediği etkinin renginde artı,
## değilse koyu daire ve kalan saniye. Arınma düğümü alınmamışsa görünmez. Sadece görüntüdür.

const RADIUS: float = 9.0
const COLOR_WAITING := Color(0.12, 0.12, 0.15, 0.95)

var _color: Color = Color.WHITE
var _seconds: int = 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	offset_left = -RADIUS
	offset_right = RADIUS
	offset_top = 10.0
	offset_bottom = 10.0 + RADIUS * 2.0
	hide()


## kinds boşsa gizlenir. seconds: arınmanın kalan beklemesi.
func set_state(kinds: Array[HeroStatusEffects.Kind], seconds: float) -> void:
	visible = not kinds.is_empty()
	if not visible:
		return
	var color: Color = HeroStatusEffects.COLORS[kinds[0]]
	if color == _color and ceili(seconds) == _seconds:
		return
	_color = color
	_seconds = ceili(seconds)
	queue_redraw()


func _draw() -> void:
	var center: Vector2 = size * 0.5
	draw_circle(center, RADIUS, _color if _seconds <= 0 else COLOR_WAITING)
	draw_arc(center, RADIUS, 0.0, TAU, 24, Color.WHITE if _seconds <= 0 else _color, 1.5, true)
	if _seconds <= 0:
		draw_line(center + Vector2(-4.5, 0.0), center + Vector2(4.5, 0.0), Color.BLACK, 2.5)
		draw_line(center + Vector2(0.0, -4.5), center + Vector2(0.0, 4.5), Color.BLACK, 2.5)
		return
	var font: Font = get_theme_default_font()
	draw_string(font, center + Vector2(-RADIUS, 4.0), str(_seconds), HORIZONTAL_ALIGNMENT_CENTER, RADIUS * 2.0, 11, Color.WHITE)
