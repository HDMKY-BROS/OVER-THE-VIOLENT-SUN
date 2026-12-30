class_name StatusHud
extends CanvasLayer
## Kahramanların durum etkileri (issue #160): her kahramanın başı üstünde simge ve kalan saniye, kendi
## etkilerin ayrıca alt panelin sol üstünde adıyla yazar. Haritaya eklenir, bind() ile yerel kahramana bağlanır.
##
## Ağ notu: sadece görüntüdür, her bilgisayarda yerelde çalışır. Değerler HeroStatusEffects'ten okunur
## (istemcide sunucudan eşitlenir).

## Simgeler DownedHud'un yazısının ve kaldırma çubuğunun üstünde durur.
const HEAD_OFFSET := Vector2(0.0, -56.0)
const HEAD_RADIUS: float = 9.0
const HEAD_STEP: float = 34.0
const OWN_RADIUS: float = 13.0
const OWN_STEP: float = 82.0
## Kendi etkilerinin ilkinin, ekranın alt ortasına göre yeri. Ortadaki Yara ve ipucu yazılarına binmez.
const OWN_OFFSET := Vector2(-355.0, -178.0)
const COLOR_SHADOW := Color(0.03, 0.03, 0.05, 0.85)

var _player: Player
var _canvas: Control


func _ready() -> void:
	layer = 11
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_all)
	add_child(_canvas)


## Yerel kahramanı değiştirir. null olabilir (istemcide kahraman doğana kadar).
func bind(player: Player) -> void:
	_player = player


func _process(_delta: float) -> void:
	_canvas.queue_redraw()


func _draw_all() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null or HealthBar.is_suppressed:
		return
	for node: Node in get_tree().get_nodes_in_group(HeroStatusEffects.GROUP):
		var effects := node as HeroStatusEffects
		var kinds: Array[int] = _get_active(effects)
		if kinds.is_empty():
			continue
		var head: Vector3 = effects.get_player().global_position + Vector3.UP * DownedHud.HEAD_HEIGHT
		if not camera.is_position_behind(head):
			_draw_row(effects, kinds, camera.unproject_position(head) + HEAD_OFFSET - Vector2(HEAD_STEP * float(kinds.size() - 1) * 0.5, 0.0), HEAD_RADIUS, HEAD_STEP, false)
		if effects.get_player() == _player:
			_draw_row(effects, kinds, Vector2(_canvas.size.x * 0.5, _canvas.size.y) + OWN_OFFSET, OWN_RADIUS, OWN_STEP, true)


func _get_active(effects: HeroStatusEffects) -> Array[int]:
	var kinds: Array[int] = []
	for kind: int in HeroStatusEffects.NAMES.size():
		if effects.is_active(kind):
			kinds.append(kind)
	return kinds


## at: ilk simgenin yeri, diğerleri sağına dizilir. has_names: altına etkinin adı da yazılır.
func _draw_row(effects: HeroStatusEffects, kinds: Array[int], at: Vector2, radius: float, step: float, has_names: bool) -> void:
	var font_size: int = roundi(radius * 1.5)
	for kind: int in kinds:
		var color: Color = HeroStatusEffects.COLORS[kind]
		_canvas.draw_circle(at, radius + 3.0, COLOR_SHADOW)
		# Güçlü etkinin simgesi beyaz çerçevelidir.
		_canvas.draw_arc(at, radius + 2.0, 0.0, TAU, 24, Color.WHITE if effects.is_strong(kind) else color, 2.0)
		_draw_icon(kind, at, radius * 0.75, color)
		_draw_text("%d" % ceili(effects.get_time_left(kind)), at + Vector2(0.0, -radius - 6.0), font_size, Color.WHITE)
		if has_names:
			_draw_text(("Güçlü %s" % HeroStatusEffects.NAMES[kind].to_lower()) if effects.is_strong(kind) else HeroStatusEffects.NAMES[kind],
				at + Vector2(0.0, radius + 16.0), 12, color)
		at.x += step


func _draw_icon(kind: int, center: Vector2, r: float, color: Color) -> void:
	match kind:
		HeroStatusEffects.Kind.POISON:  # Damla
			_canvas.draw_circle(center + Vector2(0.0, r * 0.3), r * 0.65, color)
			_canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(0.0, -r), center + Vector2(r * 0.6, r * 0.1), center + Vector2(-r * 0.6, r * 0.1)]), color)
		HeroStatusEffects.Kind.STUN:  # Yıldız
			var star := PackedVector2Array()
			for i: int in 10:
				star.append(center + Vector2.UP.rotated(TAU * float(i) / 10.0) * (r if i % 2 == 0 else r * 0.45))
			_canvas.draw_colored_polygon(star, color)
		HeroStatusEffects.Kind.SLOW:  # Aşağı bakan iki ok
			for y: float in [-0.7, 0.1]:
				_canvas.draw_polyline(PackedVector2Array([center + Vector2(-r * 0.7, r * y), center + Vector2(0.0, r * (y + 0.6)),
					center + Vector2(r * 0.7, r * y)]), color, maxf(r * 0.3, 2.0))
		HeroStatusEffects.Kind.FEAR:  # Ünlem
			_canvas.draw_line(center + Vector2(0.0, -r), center + Vector2(0.0, r * 0.3), color, maxf(r * 0.4, 2.0))
			_canvas.draw_circle(center + Vector2(0.0, r * 0.8), maxf(r * 0.22, 1.5), color)


## Ortalanmış, siyah çerçeveli yazı. at: yazının alt ortası.
func _draw_text(text: String, at: Vector2, font_size: int, color: Color) -> void:
	var font: Font = ThemeDB.fallback_font
	var origin := at - Vector2(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x * 0.5, 0.0)
	_canvas.draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, 5, Color.BLACK)
	_canvas.draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, color)
