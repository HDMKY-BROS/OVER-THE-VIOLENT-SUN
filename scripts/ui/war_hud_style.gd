class_name WarHudStyle
extends RefCounted
## Dövülmüş savaş kalkanı temasının ortak parçaları: renkler, demir çerçeve, perçinler, kafesli bar,
## güneş dikenli portre ve pasif mührü. Hepsi kodla çizilir, görsel dosyası gerekmez.
##
## Ağ notu: sadece görüntüdür, oyunun doğrusunu etkilemez.

const COLOR_IRON := Color("171518")
const COLOR_IRON_LIGHT := Color("262328")
const COLOR_BRONZE := Color("8c6b43")
const COLOR_BRONZE_LIGHT := Color("d4af72")
const COLOR_LEATHER := Color("3a2b1b")
const COLOR_HEALTH := Color("a8241c")
const COLOR_SHIELD := Color("7ee8fa")
const COLOR_MANA := Color("2460a6")
const COLOR_PARCHMENT := Color("f3e8d4")
const COLOR_DULL_METAL := Color("9a9086")
const COLOR_OUTLINE := Color(0.03, 0.02, 0.03, 0.95)


## Dövülmüş demir / bronz çerçeve: pahlı köşe, gölge ve iç boşluk.
static func make_forged_panel_style(bg: Color, border: Color, border_w: int = 2, corner: int = 5) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_w)
	style.set_corner_radius_all(corner)
	style.corner_detail = 1
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	style.shadow_size = 3
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 5.0
	style.content_margin_bottom = 5.0
	return style


## Panelin köşelerine perçin, üst kenarına metal parıltısı çizen katmanı ekler.
static func add_rivet_overlay(parent: Control, corner_inset: float = 7.0, rivet_radius: float = 3.0) -> Control:
	var overlay := RivetOverlay.new()
	overlay.corner_inset = corner_inset
	overlay.rivet_radius = rivet_radius
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(overlay)
	parent.resized.connect(overlay.queue_redraw)
	return overlay


## Koyu gölge halkası, bronz gövde ve sol üstte küçük ışık noktası.
static func draw_rivet(canvas: CanvasItem, center: Vector2, radius: float) -> void:
	canvas.draw_circle(center, radius + 1.0, COLOR_OUTLINE)
	canvas.draw_circle(center, radius, COLOR_BRONZE)
	canvas.draw_circle(center - Vector2.ONE * radius * 0.35, radius * 0.4, COLOR_BRONZE_LIGHT)


## Verilen dikdörtgenin ortasına koyu dış konturlu yazı yazar.
static func draw_centered_text(canvas: Control, text: String, rect: Rect2, font_size: int, color: Color) -> void:
	var font: Font = canvas.get_theme_default_font()
	var baseline: float = rect.get_center().y + (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	var pos := Vector2(rect.position.x, baseline)
	canvas.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, 4, COLOR_OUTLINE)
	canvas.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, color)


class RivetOverlay extends Control:
	var corner_inset: float = 7.0
	var rivet_radius: float = 3.0

	func _draw() -> void:
		# PanelContainer çocuğunu iç boşluğa sığdırır; perçin yine panelin gerçek köşesine çizilir.
		var full := Rect2(-position, (get_parent() as Control).size)
		var near: Vector2 = full.position + Vector2.ONE * corner_inset
		var far: Vector2 = full.end - Vector2.ONE * corner_inset
		draw_line(
			Vector2(near.x + rivet_radius * 2.0, full.position.y + 2.5),
			Vector2(far.x - rivet_radius * 2.0, full.position.y + 2.5),
			Color(COLOR_BRONZE_LIGHT, 0.4), 1.0
		)
		for corner: Vector2 in [near, Vector2(far.x, near.y), Vector2(near.x, far.y), far]:
			WarHudStyle.draw_rivet(self, corner, rivet_radius)


## Demir kafesli can / mana barı. Kalkan varsa üst kenarda buz-çelik şerit çizer.
class CagedWarBar extends Control:
	const CAGE_COUNT: int = 8
	const FRAME: float = 3.0

	var fill_color: Color = COLOR_HEALTH
	var _current: float = 0.0
	var _maximum: float = 1.0
	var _shield: float = 0.0
	var _text: String = ""

	func _init(p_fill_color: Color = COLOR_HEALTH) -> void:
		fill_color = p_fill_color
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_values(current: float, maximum: float, shield: float = 0.0, label_text: String = "") -> void:
		_current = current
		_maximum = maxf(maximum, 1.0)
		_shield = shield
		_text = label_text
		queue_redraw()

	func _draw() -> void:
		var full := Rect2(Vector2.ZERO, size)
		var inner: Rect2 = full.grow(-FRAME)
		draw_rect(full, COLOR_IRON)
		var fill := Rect2(inner.position, Vector2(inner.size.x * clampf(_current / _maximum, 0.0, 1.0), inner.size.y))
		draw_rect(fill, fill_color)
		draw_rect(Rect2(fill.position, Vector2(fill.size.x, fill.size.y * 0.35)), Color(1.0, 1.0, 1.0, 0.14))
		if _shield > 0.0:
			draw_rect(Rect2(inner.position, Vector2(inner.size.x * clampf(_shield / _maximum, 0.0, 1.0), 4.0)), COLOR_SHIELD)

		for i: int in range(1, CAGE_COUNT):
			var x: float = roundf(inner.position.x + inner.size.x * float(i) / float(CAGE_COUNT))
			draw_rect(Rect2(x - 1.0, inner.position.y, 2.0, inner.size.y), COLOR_IRON)
			draw_rect(Rect2(x + 1.0, inner.position.y, 1.0, inner.size.y), Color(COLOR_BRONZE, 0.6))

		draw_rect(full.grow(-0.5), COLOR_BRONZE, false, 1.0)
		draw_rect(full.grow(-2.5), COLOR_IRON_LIGHT, false, 1.0)
		WarHudStyle.draw_centered_text(self, _text, full, 12, COLOR_PARCHMENT)


## Kalkan göbeği: yuvarlak portre, bronz çember, 8 güneş dikeni ve altta seviye rozeti.
## Tepedeki dikenin önüne pasif mührü, alttakinin önüne rozet oturur.
class ShieldBossPortrait extends Control:
	const SPIKE_COUNT: int = 8
	const FACE_POINTS: int = 40
	const CENTER_Y: float = 46.0
	const FACE_RADIUS: float = 28.0
	const RING_RADIUS: float = 33.0
	const SPIKE_RADIUS: float = 41.0

	var _texture: Texture2D
	var _letter: String = ""
	var _accent: Color = COLOR_BRONZE_LIGHT
	var _level: int = 1

	func _init() -> void:
		custom_minimum_size = Vector2(88.0, 80.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_portrait(tex: Texture2D, fallback_letter: String, accent: Color, level: int) -> void:
		_texture = tex
		_letter = fallback_letter
		_accent = accent
		_level = level
		queue_redraw()

	func _draw() -> void:
		var center := Vector2(size.x * 0.5, CENTER_Y)
		for i: int in SPIKE_COUNT:
			var angle: float = TAU * float(i) / float(SPIKE_COUNT)
			var tip: Vector2 = center + Vector2.from_angle(angle) * SPIKE_RADIUS
			var left: Vector2 = center + Vector2.from_angle(angle - 0.2) * (RING_RADIUS - 1.0)
			var right: Vector2 = center + Vector2.from_angle(angle + 0.2) * (RING_RADIUS - 1.0)
			draw_colored_polygon(PackedVector2Array([left, tip, right]), COLOR_BRONZE)
			draw_line(left, tip, COLOR_BRONZE_LIGHT, 1.0, true)
			draw_line(right, tip, COLOR_OUTLINE, 1.0, true)

		draw_circle(center, RING_RADIUS + 1.0, COLOR_OUTLINE)
		draw_circle(center, RING_RADIUS, COLOR_BRONZE)
		draw_arc(center, RING_RADIUS - 1.5, PI * 0.95, PI * 1.75, 24, COLOR_BRONZE_LIGHT, 1.5, true)
		draw_circle(center, FACE_RADIUS + 2.0, _accent)
		draw_circle(center, FACE_RADIUS + 1.0, COLOR_IRON)
		if _texture != null:
			_draw_face(center)
		else:
			var letter_rect := Rect2(center - Vector2.ONE * FACE_RADIUS, Vector2.ONE * FACE_RADIUS * 2.0)
			WarHudStyle.draw_centered_text(self, _letter, letter_rect, 32, _accent)

		var badge := Rect2(center.x - 20.0, size.y - 15.0, 40.0, 15.0)
		draw_rect(badge, COLOR_LEATHER)
		draw_rect(badge, COLOR_BRONZE_LIGHT, false, 1.0)
		for x: float in [badge.position.x, badge.end.x]:
			WarHudStyle.draw_rivet(self, Vector2(x, badge.get_center().y), 2.0)
		WarHudStyle.draw_centered_text(self, "SV.%d" % _level, badge, 11, COLOR_PARCHMENT)

	## Dokunun ortasındaki kareyi daire olarak çizer.
	func _draw_face(center: Vector2) -> void:
		var tex_size: Vector2 = _texture.get_size()
		var half_uv: Vector2 = Vector2.ONE * minf(tex_size.x, tex_size.y) * 0.5 / tex_size
		var points := PackedVector2Array()
		var uvs := PackedVector2Array()
		for i: int in FACE_POINTS:
			var dir := Vector2.from_angle(TAU * float(i) / float(FACE_POINTS))
			points.append(center + dir * FACE_RADIUS)
			uvs.append(Vector2.ONE * 0.5 + dir * half_uv)
		draw_colored_polygon(points, Color.WHITE, uvs, _texture)


## Pasif mührü: üstte dört köşeli yıldız (✦), altta canlı yük ("3/5"). Tam dolunca parlar.
## Yıldız yazı değil çizimdir, çünkü bu işaret her yazı tipinde bulunmaz.
class PassiveCrest extends Button:
	var stacks_text: String = ""
	var is_ready: bool = false
	var _symbol_color: Color = COLOR_BRONZE_LIGHT

	func _init() -> void:
		custom_minimum_size = Vector2(34.0, 26.0)
		focus_mode = Control.FOCUS_NONE
		set_state(0, 0, COLOR_BRONZE_LIGHT, "")

	func set_state(stacks: int, max_stacks: int, accent: Color, tooltip: String) -> void:
		is_ready = max_stacks > 0 and stacks >= max_stacks
		stacks_text = "%d/%d" % [stacks, max_stacks] if max_stacks > 0 else ""
		_symbol_color = accent if is_ready else COLOR_BRONZE_LIGHT
		tooltip_text = tooltip
		var style: StyleBoxFlat = WarHudStyle.make_forged_panel_style(COLOR_IRON, COLOR_BRONZE, 1, 5)
		if is_ready:
			style = WarHudStyle.make_forged_panel_style(Color(0.36, 0.14, 0.05), accent, 2, 5)
			style.shadow_color = Color(accent, 0.55)
			style.shadow_size = 6
		for state: StringName in [&"normal", &"hover", &"pressed"]:
			add_theme_stylebox_override(state, style)
		queue_redraw()

	func _draw() -> void:
		var has_stacks: bool = not stacks_text.is_empty()
		var center := Vector2(size.x * 0.5, 8.0 if has_stacks else size.y * 0.5)
		var radius: float = 6.5 if has_stacks else 8.0
		var star := PackedVector2Array()
		for i: int in 8:
			star.append(center + Vector2.from_angle(TAU * float(i) / 8.0) * (radius if i % 2 == 0 else radius * 0.42))
		draw_colored_polygon(star, _symbol_color)
		if has_stacks:
			WarHudStyle.draw_centered_text(self, stacks_text, Rect2(0.0, 12.0, size.x, 13.0), 11, COLOR_PARCHMENT)


## Köşeleri perçinli dövme demir düğme.
class ForgedButton extends Button:
	var _bg: Color = COLOR_IRON_LIGHT

	func _init(min_size: Vector2, bg: Color) -> void:
		_bg = bg
		custom_minimum_size = min_size
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		focus_mode = Control.FOCUS_NONE
		add_theme_stylebox_override(&"hover", WarHudStyle.make_forged_panel_style(bg.lightened(0.08), COLOR_BRONZE_LIGHT, 2))
		add_theme_stylebox_override(&"pressed", WarHudStyle.make_forged_panel_style(COLOR_LEATHER, COLOR_BRONZE_LIGHT, 2))
		set_highlighted(false)
		WarHudStyle.add_rivet_overlay(self, 6.0, 2.0)

	func set_highlighted(on: bool, accent: Color = COLOR_BRONZE_LIGHT) -> void:
		add_theme_stylebox_override(&"normal", WarHudStyle.make_forged_panel_style(COLOR_LEATHER if on else _bg, accent if on else COLOR_BRONZE, 2 if on else 1))

	func _add_label(parent: Control, font_size: int, color: Color, alignment: HorizontalAlignment) -> Label:
		var label := Label.new()
		label.add_theme_font_size_override(&"font_size", font_size)
		label.add_theme_color_override(&"font_color", color)
		label.horizontal_alignment = alignment
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(label)
		return label


## İksir ve kaçınma düğmesi: üstte tuş, ortada sayı, altta ad.
class PouchButton extends ForgedButton:
	var count_label: Label

	func _init(key_text: String, title: String) -> void:
		super(Vector2(54.0, 74.0), COLOR_LEATHER)
		var box := VBoxContainer.new()
		box.set_anchors_preset(Control.PRESET_FULL_RECT)
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		box.add_theme_constant_override(&"separation", -2)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(box)
		_add_label(box, 13, COLOR_BRONZE_LIGHT, HORIZONTAL_ALIGNMENT_CENTER).text = key_text
		count_label = _add_label(box, 17, COLOR_PARCHMENT, HORIZONTAL_ALIGNMENT_CENTER)
		_add_label(box, 11, COLOR_DULL_METAL, HORIZONTAL_ALIGNMENT_CENTER).text = title

	func set_count(current: int, maximum: int) -> void:
		count_label.text = "%d/%d" % [current, maximum]
		modulate.a = 1.0 if current > 0 else 0.5


## Yetenek levhası: üstte renk şeridi, tuş, mana bedeli, ad ve bekleme karartması.
class SkillPlate extends ForgedButton:
	var name_label: Label
	var mana_label: Label
	var cooldown_label: Label
	var _strip: ColorRect
	var _cooldown_overlay: ColorRect

	func _init(key_text: String) -> void:
		super(Vector2(115.0, 74.0), COLOR_IRON_LIGHT)
		_strip = _add_rect(COLOR_BRONZE)
		_strip.set_anchors_preset(Control.PRESET_TOP_WIDE)
		_strip.offset_left = 13.0
		_strip.offset_top = 4.0
		_strip.offset_right = -13.0
		_strip.offset_bottom = 7.0

		var key_label: Label = _add_label(self, 14, COLOR_BRONZE_LIGHT, HORIZONTAL_ALIGNMENT_LEFT)
		key_label.text = key_text
		key_label.position = Vector2(9.0, 11.0)

		mana_label = _add_label(self, 12, COLOR_SHIELD, HORIZONTAL_ALIGNMENT_RIGHT)
		mana_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
		mana_label.offset_top = 12.0
		mana_label.offset_right = -10.0

		name_label = _add_label(self, 12, COLOR_PARCHMENT, HORIZONTAL_ALIGNMENT_CENTER)
		name_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		name_label.offset_left = 8.0
		name_label.offset_top = -42.0
		name_label.offset_right = -8.0
		name_label.offset_bottom = -6.0
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_label.add_theme_constant_override(&"line_spacing", -2)

		_cooldown_overlay = _add_rect(Color(0.02, 0.02, 0.04, 0.72))
		_cooldown_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		cooldown_label = _add_label(self, 22, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
		cooldown_label.set_anchors_preset(Control.PRESET_FULL_RECT)
		set_cooldown(0.0)

	func set_skill(skill_name: String, mana_cost: float, accent: Color, tooltip: String) -> void:
		name_label.text = skill_name
		mana_label.text = "" if mana_cost <= 0.0 else "%d" % int(mana_cost)
		_strip.color = accent
		tooltip_text = tooltip

	func set_cooldown(seconds: float) -> void:
		var is_waiting: bool = seconds > 0.05
		_cooldown_overlay.visible = is_waiting
		cooldown_label.visible = is_waiting
		cooldown_label.text = "%.1f" % seconds if seconds < 10.0 else "%d" % ceili(seconds)

	func _add_rect(color: Color) -> ColorRect:
		var rect := ColorRect.new()
		rect.color = color
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(rect)
		return rect
