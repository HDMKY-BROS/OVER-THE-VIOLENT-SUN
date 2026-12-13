class_name GameHUD
extends CanvasLayer
## Oyun içi alt panel (Dota tarzı), ekranın alt ortasında 3 blok:
## - Sol: portre, seviye rozeti, statlar (saldırı, zırh, hız), XP barı
## - Orta: can ve mana barları, 5 yetenek kutusu (P, Q, W, E, R)
## - Sağ: 2x3 item yuvası ve altın sayacı (item sistemi gelince bağlanacak)
##
## Panel kahramana sıkı bağlı değildir: bind_hero() ile kahramanın
## sinyallerine bağlanır ve sadece gösterir, hiçbir hesap yapmaz.
## Görünüş ana menüyle aynı: koyu füme zemin, bronz kenar, pahlı köşeler.
##
## Ağ notu: HUD sadece görüntüdür. Co-op'ta her bilgisayar kendi
## kahramanını bağlar. Bu yüzden is_server() kontrolü yoktur.

## Gösterilecek kahraman. Boşsa panel boş görünür.
@export var hero: Hero

const PANEL_COLOR: Color = Color(0.078, 0.082, 0.106, 0.94) # #14151B
const FRAME_COLOR: Color = Color(0.549, 0.420, 0.263) # #8C6B43
const TEXT_COLOR: Color = Color(0.902, 0.886, 0.855) # #E6E2DA
const MUTED_COLOR: Color = Color(0.478, 0.471, 0.502) # #7A7880
const ACCENT_COLOR: Color = Color(1.0, 0.616, 0.180) # #FF9D2E
const HEALTH_COLOR: Color = Color(0.20, 0.66, 0.32)
const MANA_COLOR: Color = Color(0.29, 0.60, 0.95)
const XP_COLOR: Color = Color(0.85, 0.65, 0.25)
const ITEM_SLOT_COUNT: int = 6
const ICON_DIR: String = "res://assets/ui/icons/"

var _slots: Array[SkillSlot] = []
var _portrait: TextureRect
var _portrait_fallback: Label
var _level_label: Label
var _damage_label: Label
var _armor_label: Label
var _speed_label: Label
var _xp_bar: ProgressBar
var _health_bar: ProgressBar
var _health_label: Label
var _mana_bar: ProgressBar
var _mana_label: Label
var _gold_label: Label
var _targeting_slot: int = -1


func _ready() -> void:
	layer = 5
	_build()
	if hero != null:
		bind_hero(hero)


## Paneli bir kahramana bağlar ve tüm değerleri bir kez doldurur.
func bind_hero(new_hero: Hero) -> void:
	hero = new_hero
	if hero == null:
		return
	hero.health.health_changed.connect(_on_health_changed)
	hero.mana_changed.connect(_on_mana_changed)
	hero.xp_changed.connect(_on_xp_changed)
	hero.level_changed.connect(_on_level_changed)
	hero.stats_changed.connect(_refresh_stats)
	hero.skill_cooldown_started.connect(_on_skill_cooldown_started)
	hero.targeting_changed.connect(set_targeting_slot)
	hero.skill_failed.connect(flash_slot)

	var data: HeroData = hero.hero_data
	var portrait: Texture2D = data.get_portrait() if data != null else null
	_portrait.texture = portrait
	_portrait_fallback.visible = portrait == null
	if data != null:
		_portrait_fallback.text = data.hero_name.left(1)
		for i: int in _slots.size():
			var skill: SkillData = data.skills[i] if i < data.skills.size() else null
			_slots[i].set_skill(skill, hero.get_skill_level(i))
			_slots[i].get_parent().get_node("Name").text = _turkish_upper(skill.skill_name) if skill != null else ""

	_on_health_changed(hero.health.current_health, hero.health.max_health)
	_on_mana_changed(hero.get_mana(), hero.max_mana)
	_on_xp_changed(hero.xp, hero.get_xp_needed())
	_on_level_changed(hero.level)
	_refresh_stats()


## Altın sayacını günceller. Altın sistemi gelince ondan çağrılacak.
func set_gold(amount: int) -> void:
	_gold_label.text = "%d" % amount


## Hedefleme yapılan yetenek kutusunu vurgular (-1: hiçbiri).
func set_targeting_slot(skill_index: int) -> void:
	_targeting_slot = skill_index
	for i: int in _slots.size():
		_slots[i].set_targeting(i == skill_index)


## Kullanılamayan yeteneğe basılınca kutuyu kısa süre kırmızı yakar.
func flash_slot(skill_index: int) -> void:
	if skill_index >= 0 and skill_index < _slots.size():
		_slots[skill_index].flash()


# Bekleme sayaçları her karede kahramandan okunur (sadece görüntü).
func _process(_delta: float) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	for i: int in _slots.size():
		var slot: SkillSlot = _slots[i]
		if slot.skill == null:
			continue
		slot.set_cooldown(hero.get_cooldown_left(i), slot.cooldown_total)
		slot.set_not_enough_mana(hero.get_mana() < slot.skill.mana_cost)


# --- Sinyal karşılayıcıları ---

func _on_health_changed(current: int, maximum: int) -> void:
	_health_bar.max_value = maximum
	_health_bar.value = current
	_health_label.text = "%d / %d" % [current, maximum]


func _on_mana_changed(current: int, maximum: int) -> void:
	_mana_bar.max_value = maxi(maximum, 1)
	_mana_bar.value = current
	_mana_label.text = "%d / %d" % [current, maximum]


func _on_xp_changed(current: int, needed: int) -> void:
	_xp_bar.max_value = maxi(needed, 1)
	_xp_bar.value = current


func _on_level_changed(new_level: int) -> void:
	_level_label.text = str(new_level)


func _on_skill_cooldown_started(skill_index: int, duration: float) -> void:
	if skill_index >= 0 and skill_index < _slots.size():
		_slots[skill_index].set_cooldown(duration, duration)


func _refresh_stats() -> void:
	if hero == null:
		return
	_damage_label.text = str(hero._attack.damage)
	_armor_label.text = str(hero.hero_data.armor if hero.hero_data != null else 0)
	_speed_label.text = str(hero.get_display_move_speed())


# --- Test ve hata ayıklama için okuma fonksiyonları ---

func get_health_text() -> String:
	return _health_label.text


func get_mana_text() -> String:
	return _mana_label.text


func get_level_text() -> String:
	return _level_label.text


func get_slot_count() -> int:
	return _slots.size()


func get_slot_cooldown_text(skill_index: int) -> String:
	return _slots[skill_index].get_cooldown_text()


# --- Panelin kurulması ---

func _build() -> void:
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _make_theme()
	add_child(root)

	var bar := HBoxContainer.new()
	bar.name = "BottomBar"
	bar.add_theme_constant_override("separation", 6)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
	bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar.offset_bottom = -8
	root.add_child(bar)

	bar.add_child(_build_hero_block())
	bar.add_child(_build_skill_block())
	bar.add_child(_build_item_block())


func _build_hero_block() -> Control:
	var panel := _make_panel("HeroBlock")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	panel.add_child(row)

	# Portre + seviye rozeti
	var portrait_box := Control.new()
	portrait_box.custom_minimum_size = Vector2(112, 124)
	row.add_child(portrait_box)
	var frame := Panel.new()
	frame.position = Vector2(4, 0)
	frame.size = Vector2(108, 108)
	frame.add_theme_stylebox_override("panel", _make_box(Color(0.04, 0.04, 0.05), FRAME_COLOR, 2, 4))
	portrait_box.add_child(frame)
	_portrait = TextureRect.new()
	_portrait.position = Vector2(2, 2)
	_portrait.size = Vector2(104, 104)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	frame.add_child(_portrait)
	_portrait_fallback = _make_label("?", 48, FRAME_COLOR)
	_portrait_fallback.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_portrait_fallback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_portrait_fallback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	frame.add_child(_portrait_fallback)

	var badge := Panel.new()
	badge.position = Vector2(0, 90)
	badge.size = Vector2(34, 34)
	badge.add_theme_stylebox_override("panel", _make_box(Color(0.1, 0.08, 0.05), ACCENT_COLOR, 2, 17, 8))
	portrait_box.add_child(badge)
	_level_label = _make_label("1", 16, TEXT_COLOR)
	_level_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_level_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_child(_level_label)

	# Statlar + XP
	var stats := VBoxContainer.new()
	stats.custom_minimum_size = Vector2(110, 0)
	stats.add_theme_constant_override("separation", 6)
	row.add_child(stats)
	_damage_label = _add_stat_row(stats, "sword.svg", "Saldırı hasarı")
	_armor_label = _add_stat_row(stats, "shield.svg", "Zırh")
	_speed_label = _add_stat_row(stats, "boot.svg", "Hareket hızı")
	var xp_title := _make_label("XP", 11, MUTED_COLOR)
	stats.add_child(xp_title)
	_xp_bar = _make_bar(XP_COLOR, 6)
	stats.add_child(_xp_bar)
	return panel


func _build_skill_block() -> Control:
	var panel := _make_panel("SkillBlock")
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	panel.add_child(column)

	var health := _make_labeled_bar(HEALTH_COLOR, 22, 15)
	_health_bar = health[0]
	_health_label = health[1]
	column.add_child(_health_bar)
	var mana := _make_labeled_bar(MANA_COLOR, 18, 13)
	_mana_bar = mana[0]
	_mana_label = mana[1]
	column.add_child(_mana_bar)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(row)
	for i: int in 5:
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 2)
		row.add_child(cell)
		var slot := SkillSlot.new()
		slot.name = "Slot%d" % i
		cell.add_child(slot)
		var label := _make_label("", 9, MUTED_COLOR)
		label.name = "Name"
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.custom_minimum_size = Vector2(84, 0)
		label.clip_text = true
		cell.add_child(label)
		_slots.append(slot)
	return panel


func _build_item_block() -> Control:
	var panel := _make_panel("ItemBlock")
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	column.add_child(grid)
	for i: int in ITEM_SLOT_COUNT:
		var slot := Panel.new()
		slot.name = "Item%d" % i
		slot.custom_minimum_size = Vector2(52, 44)
		slot.tooltip_text = "Boş item yuvası"
		slot.add_theme_stylebox_override("panel", _make_box(Color(0.05, 0.05, 0.065), Color(0.30, 0.27, 0.24), 1, 3))
		grid.add_child(slot)

	var gold_row := HBoxContainer.new()
	gold_row.add_theme_constant_override("separation", 6)
	column.add_child(gold_row)
	gold_row.add_child(_make_icon("coin.svg", 20))
	_gold_label = _make_label("0", 16, Color(0.91, 0.70, 0.29))
	gold_row.add_child(_gold_label)
	return panel


# --- Küçük yardımcılar ---

## to_upper() Türkçe "i" ve "ı" harflerini bilmez ("Delici" -> "DELICI" olur).
func _turkish_upper(text: String) -> String:
	return text.replace("i", "İ").replace("ı", "I").to_upper()


func _make_theme() -> Theme:
	var theme := Theme.new()
	theme.set_stylebox("panel", "TooltipPanel", _make_box(Color(0.05, 0.055, 0.07, 0.97), FRAME_COLOR, 1, 6, 10))
	theme.set_color("font_color", "TooltipLabel", TEXT_COLOR)
	return theme


func _make_panel(panel_name: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = panel_name
	panel.custom_minimum_size = Vector2(0, 150)
	panel.add_theme_stylebox_override("panel", _make_box(PANEL_COLOR, FRAME_COLOR, 2, 10, 10))
	return panel


## Pahlı köşeli kutu (corner_detail = 1 köşeleri düz keser).
func _make_box(bg: Color, border: Color, border_width: int, corner: int, margin: int = 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(corner)
	box.corner_detail = 1
	box.set_content_margin_all(margin)
	return box


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 3)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _make_icon(file: String, icon_size: int) -> TextureRect:
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(icon_size, icon_size)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var path: String = ICON_DIR + file
	if ResourceLoader.exists(path):
		icon.texture = load(path)
	return icon


func _add_stat_row(parent: Control, icon_file: String, tooltip: String) -> Label:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.tooltip_text = tooltip
	parent.add_child(row)
	var icon := _make_icon(icon_file, 20)
	icon.modulate = FRAME_COLOR.lightened(0.35)
	row.add_child(icon)
	var label := _make_label("0", 17, TEXT_COLOR)
	row.add_child(label)
	return label


func _make_bar(fill: Color, height: int) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, height)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background", _make_box(Color(0.03, 0.03, 0.04), Color(0.2, 0.18, 0.16), 1, 2))
	bar.add_theme_stylebox_override("fill", _make_box(fill, fill.lightened(0.25), 1, 2))
	return bar


## Ortasında "450 / 450" yazan bar. [bar, label] döner.
func _make_labeled_bar(fill: Color, height: int, font_size: int) -> Array:
	var bar := _make_bar(fill, height)
	bar.custom_minimum_size.x = 440
	var label := _make_label("0 / 0", font_size, Color.WHITE)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(label)
	return [bar, label]
