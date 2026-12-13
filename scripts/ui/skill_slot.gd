class_name SkillSlot
extends Control
## HUD'daki tek bir yetenek kutusu: ikon, tuş etiketi, mana maliyeti,
## bekleme süresi kararması ve sayacı, seviye noktaları ve açıklama kutusu.
##
## Sadece gösterir. Değerleri GameHUD verir (set_skill, set_cooldown...).
## Ağ notu: görüntüdür, her bilgisayar kendi kutusunu çizer.

const FRAME_COLOR: Color = Color(0.549, 0.420, 0.263) # #8C6B43
const ACTIVE_COLOR: Color = Color(1.0, 0.616, 0.180) # #FF9D2E
const TEXT_COLOR: Color = Color(0.902, 0.886, 0.855) # #E6E2DA
const MANA_COLOR: Color = Color(0.45, 0.75, 1.0)
const COOLDOWN_SHADE: Color = Color(0.0, 0.0, 0.0, 0.68)
const NO_MANA_TINT: Color = Color(0.1, 0.25, 0.6, 0.45)
const BG_COLOR: Color = Color(0.06, 0.065, 0.085)

var skill: SkillData
var level: int = 1
var cooldown_left: float = 0.0
var cooldown_total: float = 0.0
var not_enough_mana: bool = false
var targeting: bool = false

var _icon: Texture2D
var _flash: float = 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(66, 66)
	mouse_filter = Control.MOUSE_FILTER_STOP


func set_skill(value: SkillData, skill_level: int) -> void:
	skill = value
	level = skill_level
	_icon = skill.get_icon() if skill != null else null
	# Açıklama kutusunun çıkması için boş olmayan bir tooltip_text gerekir.
	tooltip_text = skill.skill_name if skill != null else ""
	queue_redraw()


func set_cooldown(left: float, total: float) -> void:
	if is_equal_approx(left, cooldown_left) and is_equal_approx(total, cooldown_total):
		return
	cooldown_left = left
	cooldown_total = maxf(total, left)
	queue_redraw()


func set_not_enough_mana(value: bool) -> void:
	if value != not_enough_mana:
		not_enough_mana = value
		queue_redraw()


func set_targeting(value: bool) -> void:
	if value != targeting:
		targeting = value
		queue_redraw()


## Kullanılamayan yeteneğe basılınca kutuyu kısa süre kırmızı yakar.
func flash() -> void:
	_flash = 0.35
	queue_redraw()


func _process(delta: float) -> void:
	if _flash > 0.0:
		_flash = maxf(_flash - delta, 0.0)
		queue_redraw()


## Ekranda görünen bekleme sayacı ("4", "0.8" gibi), hazırsa boş.
func get_cooldown_text() -> String:
	if cooldown_left <= 0.0:
		return ""
	if cooldown_left < 1.0:
		return "%.1f" % cooldown_left
	return str(ceili(cooldown_left))


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	draw_rect(rect, BG_COLOR)
	var inner := rect.grow(-3.0)

	if _icon != null:
		draw_texture_rect(_icon, inner, false)
	elif skill != null:
		_draw_centered_text(skill.hotkey, inner, 26, FRAME_COLOR)

	if not_enough_mana and cooldown_left <= 0.0:
		draw_rect(inner, NO_MANA_TINT)

	if cooldown_left > 0.0 and cooldown_total > 0.0:
		_draw_cooldown_sweep(inner, cooldown_left / cooldown_total)
		_draw_centered_text(get_cooldown_text(), inner, 22, TEXT_COLOR)

	var font: Font = get_theme_default_font()
	if skill != null:
		# Tuş etiketi (sol üst)
		var key_rect := Rect2(1, 1, 18, 18)
		draw_rect(key_rect, Color(0.0, 0.0, 0.0, 0.75))
		draw_rect(key_rect, FRAME_COLOR, false, 1.0)
		draw_string(font, Vector2(1, 15), skill.hotkey, HORIZONTAL_ALIGNMENT_CENTER, 18, 12, TEXT_COLOR)
		# Mana maliyeti (sağ alt)
		if skill.mana_cost > 0:
			var text := str(skill.mana_cost)
			draw_string_outline(font, Vector2(0, size.y - 5), text, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 4, 12, 3, Color.BLACK)
			draw_string(font, Vector2(0, size.y - 5), text, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 4, 12, MANA_COLOR)
		# Seviye noktaları (alt orta)
		if not skill.is_passive():
			var dots: int = skill.max_level
			var spacing: float = 7.0
			var start_x: float = size.x * 0.5 - (dots - 1) * spacing * 0.5
			for i: int in dots:
				var color: Color = ACTIVE_COLOR if i < level else Color(0.25, 0.25, 0.28)
				draw_circle(Vector2(start_x + i * spacing, size.y - 17), 2.2, color)

	var border: Color = FRAME_COLOR
	var width: float = 2.0
	if _flash > 0.0:
		border = Color(0.95, 0.2, 0.15)
		width = 3.0
	elif targeting:
		border = ACTIVE_COLOR
		width = 3.0
	draw_rect(rect.grow(-width * 0.5), border, false, width)


## Kalan süre oranında saat yönünde koyu bir dilim çizer.
func _draw_cooldown_sweep(rect: Rect2, fraction: float) -> void:
	fraction = clampf(fraction, 0.0, 1.0)
	var center: Vector2 = rect.get_center()
	var radius: float = rect.size.length()
	var points := PackedVector2Array([center])
	var start: float = -PI * 0.5 + TAU * (1.0 - fraction)
	var steps: int = maxi(int(fraction * 48.0), 2)
	for i: int in steps + 1:
		var angle: float = lerpf(start, -PI * 0.5 + TAU, float(i) / steps)
		var p: Vector2 = center + Vector2(cos(angle), sin(angle)) * radius
		points.append(Vector2(clampf(p.x, rect.position.x, rect.end.x), clampf(p.y, rect.position.y, rect.end.y)))
	draw_colored_polygon(points, COOLDOWN_SHADE)


func _draw_centered_text(text: String, rect: Rect2, font_size: int, color: Color) -> void:
	var font: Font = get_theme_default_font()
	var y: float = rect.get_center().y + font_size * 0.35
	draw_string_outline(font, Vector2(rect.position.x, y), text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, 4, Color.BLACK)
	draw_string(font, Vector2(rect.position.x, y), text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, color)


## Fare üstüne gelince açılan açıklama kutusu: ad, bekleme, mana, açıklama.
func _make_custom_tooltip(_for_text: String) -> Object:
	if skill == null:
		return null
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(300, 0)
	box.add_theme_constant_override("separation", 4)

	var title := Label.new()
	title.text = "%s  [%s]" % [skill.skill_name, skill.hotkey]
	title.add_theme_color_override("font_color", ACTIVE_COLOR)
	title.add_theme_font_size_override("font_size", 17)
	box.add_child(title)

	var info := Label.new()
	if skill.is_passive():
		info.text = "Pasif"
	else:
		info.text = "Bekleme: %s sn     Mana: %d" % [str(skill.cooldown).trim_suffix(".0"), skill.mana_cost]
	info.add_theme_color_override("font_color", MANA_COLOR)
	info.add_theme_font_size_override("font_size", 13)
	box.add_child(info)

	var desc := Label.new()
	desc.text = skill.description
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(300, 0)
	desc.add_theme_color_override("font_color", TEXT_COLOR)
	desc.add_theme_font_size_override("font_size", 13)
	box.add_child(desc)
	return box
