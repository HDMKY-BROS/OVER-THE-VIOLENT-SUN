class_name ArenaHud
extends CanvasLayer
## Dota 2 tarzı Arena Horde arayüzü:
## - Başlangıçta 3 kahraman (Barok, Veyra, Solarion) seçim ekranı
## - Üstte dalga durumu, kalan düşman, öldürme, altın ve dalga atlama (G) butonu
## - Sol üstte hızlı test kahraman değiştirme butonları (1-5) ve kontrol özeti
## - Altta dövülmüş savaş kalkanı paneli (WarHudStyle): can/kalkan ve mana barı, ortada portre ve pasif
##   mührü, yanlarda Q / W / E / R, iksir (F) ve kaçınma (Shift), en altta XP ve statlar
## - Sağ altta mini harita (MobaMinimap, M ile açılıp kapanır)
##
## Ağ notu: panel yalnızca görüntüdür, hesap yapmaz; sinyallerle güncellenir.

signal hero_confirmed(hero_id: String)

const COLOR_BG := Color(0.078, 0.082, 0.106, 0.92)
const COLOR_CARD_BG := Color(0.105, 0.11, 0.145, 0.96)
const COLOR_BORDER := Color(0.549, 0.42, 0.263)
const COLOR_ACCENT := Color(1.0, 0.616, 0.18)
const COLOR_TEXT := Color(0.93, 0.91, 0.87)
const COLOR_MUTED := Color(0.68, 0.67, 0.72)
const COLOR_XP := Color(0.92, 0.74, 0.24)

## Pasif mührü. Stat sistemi açıkken ipucu TooltipText'ten gelir, kapalıyken tooltip_text görünür (issue #145).
class TipCrest extends WarHudStyle.PassiveCrest:
	var tip: Callable

	func _make_custom_tooltip(_for_text: String) -> Object:
		return TooltipText.create_tip(tip.call())


var _player: Player
var _wave_manager: WaveManager

var _root: Control
var _hero_select_overlay: Control
var _top_bar: PanelContainer
var _wave_label: Label
var _enemies_label: Label
var _kills_label: Label
var _gold_top_label: Label
var _skip_wave_button: Button
var _banner_label: Label
var _banner_tween: Tween
var _minimap: MobaMinimap

var _quick_hero_buttons: Dictionary = {}

# Alt panel: dövülmüş savaş kalkanı
var _bottom_panel: PanelContainer
var _portrait: WarHudStyle.ShieldBossPortrait
var _hero_name_label: Label
var _hero_class_label: Label
var _stats_label: Label
var _xp_bar: ProgressBar
var _hp_bar: WarHudStyle.CagedWarBar
var _mana_bar: WarHudStyle.CagedWarBar
var _potion_button: Button
var _potion_label: Label
var _evade_button: Button
var _evade_label: Label
## 0: pasif mührü, 1..4: Q / W / E / R.
var _skill_buttons: Array[Button] = []
var _skill_cd_overlays: Array[ColorRect] = []
var _skill_cd_labels: Array[Label] = []
## Aelira'nın arınma işareti, Şafak Işını hangi tuştaysa onun üstünde durur (issue #189).
var _cleanse_mark := CleanseMark.new()
## Aşağıdaki üç dizide 0 (pasif) boştur: mühür kendi yazısını çizer.
var _skill_accent_bars: Array[ColorRect] = [null]
var _skill_mana_labels: Array[Label] = [null]
var _skill_name_labels: Array[Label] = [null]
var _passive_crest: WarHudStyle.PassiveCrest
var _passive_stacks: int = 0
var _passive_max: int = 0
var _active_aim_slot: int = -1


func _ready() -> void:
	layer = 10
	_build_ui()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_minimap") and not _minimap.is_menu_open():
		get_viewport().set_input_as_handled()
		_minimap.visible = not _minimap.visible


func bind(player: Player, wave_manager: WaveManager) -> void:
	_player = player
	_wave_manager = wave_manager
	_minimap.bind_player(player)

	if _player != null:
		_player.hero_changed.connect(_on_hero_changed)
		_player.targeting_skill_changed.connect(_on_targeting_changed)
		_player.progression_changed.connect(_on_progression_changed)
		_player.evade_changed.connect(_on_evade_changed)
		_player.potions_changed.connect(_on_potions_changed)
		_player.health.health_changed.connect(_on_health_changed)
		_player.health.shield_changed.connect(_on_shield_changed)
		if _player.abilities != null:
			_player.abilities.mana_changed.connect(_on_mana_changed)
			_player.abilities.cooldowns_changed.connect(_on_cooldowns_changed)
			_player.abilities.skills_changed.connect(_refresh_skill_slots)
			_player.abilities.passive_stacks_changed.connect(_on_passive_stacks_changed)
			_player.abilities.emit_passive_stacks()
			_on_mana_changed(_player.abilities.current_mana, _player.abilities.max_mana)

		if _player.arpg_hero_data != null:
			_on_hero_changed(_player.arpg_hero_data)
		_on_health_changed(_player.health.current_health, _player.health.max_health)
		_on_progression_changed(_player.level, _player.xp, _player.xp_to_next, _player.gold)
		_on_evade_changed(_player.evade_charges, Player.MAX_EVADE_CHARGES, 0.0)
		_on_potions_changed(_player.potions, Player.MAX_POTIONS)

	if _wave_manager != null:
		_wave_manager.wave_started.connect(_on_wave_started)
		_wave_manager.enemy_count_changed.connect(_on_enemy_count_changed)
		_wave_manager.wave_cleared.connect(_on_wave_cleared)
		_wave_manager.intermission_updated.connect(_on_intermission_updated)
		_wave_manager.kills_changed.connect(_on_kills_changed)


## Dalgası olmayan harita (bridge_01) için: seçim ekranı ve dalga yazıları gizlenir, altın sağ üste
## gider. Üst orta, haritanın kendi sayacına (CivilianCounter) kalır.
func use_map_layout() -> void:
	_hero_select_overlay.hide()
	_wave_label.hide()
	_enemies_label.hide()
	_kills_label.hide()
	_top_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_top_bar.offset_left = -160.0
	_top_bar.offset_top = 12.0
	_top_bar.offset_right = -14.0
	_top_bar.offset_bottom = 48.0


# ==============================================================================
# UI KURULUMU
# ==============================================================================

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_build_top_wave_bar()
	_build_quick_hero_bar()
	_build_banner()
	_build_bottom_war_panel()
	_minimap = MobaMinimap.new()
	_minimap.name = "Minimap"
	_root.add_child(_minimap)
	_build_hero_select_overlay()


func _build_top_wave_bar() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	panel.offset_left = -320.0
	panel.offset_top = 12.0
	panel.offset_right = 320.0
	panel.offset_bottom = 64.0
	panel.add_theme_stylebox_override("panel", _make_panel_style(COLOR_BG, COLOR_BORDER, 2, 8))
	_root.add_child(panel)
	_top_bar = panel

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 18)
	panel.add_child(hbox)

	_wave_label = _make_label("ARENA HORDE — KAHRAMAN SEÇ", 17, COLOR_ACCENT)
	hbox.add_child(_wave_label)

	_enemies_label = _make_label("Düşman: 0 / 0", 15, COLOR_TEXT)
	hbox.add_child(_enemies_label)

	_kills_label = _make_label("Öldürme: 0", 15, COLOR_MUTED)
	hbox.add_child(_kills_label)

	_gold_top_label = _make_label("Altın: 0", 15, COLOR_XP)
	hbox.add_child(_gold_top_label)

	_skip_wave_button = Button.new()
	_skip_wave_button.text = "Hemen Başlat (G)"
	_skip_wave_button.visible = false
	_skip_wave_button.focus_mode = Control.FOCUS_NONE
	_skip_wave_button.add_theme_stylebox_override("normal", _make_panel_style(Color(0.22, 0.13, 0.06, 0.95), COLOR_ACCENT, 1, 6))
	_skip_wave_button.add_theme_stylebox_override("hover", _make_panel_style(Color(0.32, 0.18, 0.08, 0.98), COLOR_ACCENT, 2, 6))
	_skip_wave_button.add_theme_color_override("font_color", Color.WHITE)
	_skip_wave_button.add_theme_font_size_override("font_size", 13)
	_skip_wave_button.pressed.connect(_on_skip_wave_pressed)
	hbox.add_child(_skip_wave_button)


func _build_quick_hero_bar() -> void:
	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_TOP_LEFT)
	vbox.offset_left = 14.0
	vbox.offset_top = 12.0
	vbox.offset_right = 330.0
	vbox.offset_bottom = 110.0
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 6)
	_root.add_child(vbox)

	# İki sütun: tek sıra, ortadaki dalga çubuğunun üstüne biniyordu.
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	vbox.add_child(grid)

	var heroes: Array[ArpgHeroData] = HeroCatalog.get_all_heroes()
	for i: int in heroes.size():
		var h: ArpgHeroData = heroes[i]
		var btn := Button.new()
		btn.text = "[%d] %s" % [i + 1, h.display_name]
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(96.0, 30.0)
		btn.add_theme_font_size_override("font_size", 13)
		btn.add_theme_stylebox_override("normal", _make_panel_style(COLOR_BG, COLOR_BORDER, 1, 5))
		btn.add_theme_stylebox_override("hover", _make_panel_style(COLOR_CARD_BG, h.accent_color, 2, 5))
		btn.add_theme_color_override("font_color", COLOR_TEXT)
		btn.pressed.connect(_on_quick_hero_pressed.bind(h.id))
		grid.add_child(btn)
		_quick_hero_buttons[h.id] = btn

	var hint := _make_label("Sağ Tık: Yürü/Saldır | S: Dur | A+Sol: Attack-Move\nSpace/F1: Kamera | Q/W/E/R: Yetenek | Esc: İptal/Menü\nM: Mini Harita | Alt+Sol: Ping | Alt: Haritada Portreler", 11, COLOR_MUTED)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(hint)


func _build_banner() -> void:
	_banner_label = _make_label("", 32, COLOR_ACCENT)
	_banner_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner_label.offset_left = -380.0
	_banner_label.offset_top = 84.0
	_banner_label.offset_right = 380.0
	_banner_label.offset_bottom = 140.0
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_label.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.06, 0.95))
	_banner_label.add_theme_constant_override("outline_size", 8)
	_banner_label.modulate.a = 0.0
	_banner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_banner_label)


func _build_bottom_war_panel() -> void:
	_bottom_panel = PanelContainer.new()
	_bottom_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	# Arayüz 1152 genişliğe göre kurulur ve ekrana büyütülür: 720, 1280x720'de 800 piksel eder.
	# Daha geniş olursa sol alttaki kamera düğmelerine (CameraHud) biner.
	_bottom_panel.offset_left = -360.0
	_bottom_panel.offset_top = -138.0
	_bottom_panel.offset_right = 360.0
	_bottom_panel.offset_bottom = -8.0
	var panel_style: StyleBoxFlat = WarHudStyle.make_forged_panel_style(Color(WarHudStyle.COLOR_IRON, 0.96), WarHudStyle.COLOR_BRONZE, 2, 12)
	panel_style.content_margin_top = 4.0
	panel_style.content_margin_bottom = 3.0
	_bottom_panel.add_theme_stylebox_override("panel", panel_style)
	_root.add_child(_bottom_panel)

	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 1)
	_bottom_panel.add_child(rows)
	_build_bar_row(rows)
	_build_battle_row(rows)
	_build_info_row(rows)
	WarHudStyle.add_rivet_overlay(_bottom_panel, 9.0, 3.5)


## Üst satır: can ve kalkan | kahraman adı | mana.
func _build_bar_row(parent: Control) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)

	_hp_bar = WarHudStyle.CagedWarBar.new(WarHudStyle.COLOR_HEALTH)
	_mana_bar = WarHudStyle.CagedWarBar.new(WarHudStyle.COLOR_MANA)
	for bar: Control in [_hp_bar, _mana_bar]:
		bar.custom_minimum_size = Vector2(0.0, 20.0)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_hero_name_label = _make_label("", 14, WarHudStyle.COLOR_PARCHMENT)
	_hero_name_label.custom_minimum_size = Vector2(120.0, 0.0)
	_hero_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	# Perçinler köşede kalsın diye barlar iki uçta biraz içeriden başlar.
	row.add_child(_make_spacer(6.0))
	row.add_child(_hp_bar)
	row.add_child(_hero_name_label)
	row.add_child(_mana_bar)
	row.add_child(_make_spacer(6.0))


## Orta satır: iksir | Q W | portre ve pasif mührü | E R | kaçınma.
func _build_battle_row(parent: Control) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)

	_potion_button = _make_forged_button(Vector2(54.0, 74.0), WarHudStyle.COLOR_LEATHER)
	_potion_button.tooltip_text = "Can İksiri (F)"
	_potion_button.pressed.connect(_on_potion_pressed)
	_potion_label = _add_pouch_labels(_potion_button, "[F]", "İksir")

	_portrait = WarHudStyle.ShieldBossPortrait.new()
	var crest := TipCrest.new()
	crest.tip = func() -> Dictionary: return TooltipText.describe_skill(_player, 0)
	_passive_crest = crest
	_passive_crest.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_passive_crest.offset_left = -17.0
	_passive_crest.offset_top = -3.0
	_passive_crest.offset_right = 17.0
	_passive_crest.offset_bottom = 23.0
	_portrait.add_child(_passive_crest)
	_skill_buttons.append(_passive_crest)
	_add_cooldown_overlay(_passive_crest, 13)

	_evade_button = _make_forged_button(Vector2(54.0, 74.0), WarHudStyle.COLOR_LEATHER)
	_evade_button.tooltip_text = "Kaçınma Taklası (Shift): imleç yönüne dokunulmaz takla atar."
	_evade_button.pressed.connect(_on_evade_pressed)
	_evade_label = _add_pouch_labels(_evade_button, "[Shf]", "Kaçınma")

	row.add_child(_potion_button)
	row.add_child(_make_skill_plate(1, "[Q]"))
	row.add_child(_make_skill_plate(2, "[W]"))
	row.add_child(_portrait)
	row.add_child(_make_skill_plate(3, "[E]"))
	row.add_child(_make_skill_plate(4, "[R]"))
	row.add_child(_evade_button)


## Alt şerit: XP çubuğu, unvan ve statlar.
func _build_info_row(parent: Control) -> void:
	_xp_bar = _make_bar(COLOR_XP, WarHudStyle.COLOR_IRON_LIGHT, 4.0)
	parent.add_child(_xp_bar)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)

	_hero_class_label = _make_label("", 11, WarHudStyle.COLOR_BRONZE_LIGHT)
	row.add_child(_hero_class_label)
	_stats_label = _make_label("", 11, WarHudStyle.COLOR_DULL_METAL)
	row.add_child(_stats_label)


## Q / W / E / R levhası: renk şeridi, tuş, mana bedeli, ad ve bekleme karartması.
func _make_skill_plate(slot_index: int, key_text: String) -> Button:
	var tip_button := TooltipText.TipButton.new()
	tip_button.tip = func() -> Dictionary: return TooltipText.describe_skill(_player, slot_index)
	var slot: Button = _make_forged_button(Vector2(115.0, 74.0), WarHudStyle.COLOR_IRON_LIGHT, tip_button)
	slot.pressed.connect(_on_skill_button_pressed.bind(slot_index))
	_skill_buttons.append(slot)
	if slot_index == 1:
		slot.add_child(_cleanse_mark)

	var accent_strip := ColorRect.new()
	accent_strip.set_anchors_preset(Control.PRESET_TOP_WIDE)
	accent_strip.offset_left = 13.0
	accent_strip.offset_top = 4.0
	accent_strip.offset_right = -13.0
	accent_strip.offset_bottom = 7.0
	accent_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(accent_strip)
	_skill_accent_bars.append(accent_strip)

	var key_lbl := _make_label(key_text, 14, WarHudStyle.COLOR_BRONZE_LIGHT)
	key_lbl.position = Vector2(9.0, 11.0)
	key_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(key_lbl)

	var mana_lbl := _make_label("", 12, WarHudStyle.COLOR_SHIELD)
	mana_lbl.set_anchors_preset(Control.PRESET_TOP_WIDE)
	mana_lbl.offset_top = 12.0
	mana_lbl.offset_right = -10.0
	mana_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	mana_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(mana_lbl)
	_skill_mana_labels.append(mana_lbl)

	var name_lbl := _make_label("", 12, WarHudStyle.COLOR_PARCHMENT)
	name_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	name_lbl.offset_left = 8.0
	name_lbl.offset_top = -42.0
	name_lbl.offset_right = -8.0
	name_lbl.offset_bottom = -6.0
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_lbl.add_theme_constant_override("line_spacing", -2)
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(name_lbl)
	_skill_name_labels.append(name_lbl)

	_add_cooldown_overlay(slot, 22)
	return slot


func _add_cooldown_overlay(slot: Button, font_size: int) -> void:
	var cd_overlay := ColorRect.new()
	cd_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	cd_overlay.color = Color(0.02, 0.02, 0.04, 0.72)
	cd_overlay.visible = false
	cd_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(cd_overlay)
	_skill_cd_overlays.append(cd_overlay)

	var cd_lbl := _make_label("", font_size, Color.WHITE)
	cd_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	cd_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cd_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cd_lbl.visible = false
	cd_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(cd_lbl)
	_skill_cd_labels.append(cd_lbl)


func _make_forged_button(min_size: Vector2, bg: Color, button: Button = Button.new()) -> Button:
	button.custom_minimum_size = min_size
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_stylebox_override("normal", WarHudStyle.make_forged_panel_style(bg, WarHudStyle.COLOR_BRONZE, 1))
	button.add_theme_stylebox_override("hover", WarHudStyle.make_forged_panel_style(bg.lightened(0.08), WarHudStyle.COLOR_BRONZE_LIGHT, 2))
	button.add_theme_stylebox_override("pressed", WarHudStyle.make_forged_panel_style(WarHudStyle.COLOR_LEATHER, COLOR_ACCENT, 2))
	WarHudStyle.add_rivet_overlay(button, 6.0, 2.0)
	return button


## İksir ve kaçınma düğmesinin yazıları: üstte tuş, ortada sayı, altta ad. Sayı etiketini döner.
func _add_pouch_labels(button: Button, key_text: String, title: String) -> Label:
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", -2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(box)
	var count_lbl := _make_label("", 17, WarHudStyle.COLOR_PARCHMENT)
	for lbl: Label in [_make_label(key_text, 13, WarHudStyle.COLOR_BRONZE_LIGHT), count_lbl, _make_label(title, 11, WarHudStyle.COLOR_DULL_METAL)]:
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(lbl)
	return count_lbl


func _make_spacer(width: float) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(width, 0.0)
	return spacer


func _build_hero_select_overlay() -> void:
	_hero_select_overlay = ColorRect.new()
	_hero_select_overlay.name = "HeroSelectOverlay"
	_hero_select_overlay.add_to_group("menus")
	_hero_select_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hero_select_overlay.color = Color(0.04, 0.04, 0.06, 0.82)
	_root.add_child(_hero_select_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hero_select_overlay.add_child(center)

	var outer_vbox := VBoxContainer.new()
	outer_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	outer_vbox.add_theme_constant_override("separation", 8)
	center.add_child(outer_vbox)

	var title := _make_label("ARENA HORDE — KAHRAMANINI SEÇ", 30, COLOR_ACCENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outer_vbox.add_child(title)

	var subtitle := _make_label("Dalgalar halinde gelen creep, yaratık ve bosslara karşı hayatta kal. Test için oyun içinde 1 / 2 / 3 ile kahraman değiştirebilirsin.", 14, COLOR_MUTED)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outer_vbox.add_child(subtitle)

	var cards_hbox := HBoxContainer.new()
	cards_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	cards_hbox.add_theme_constant_override("separation", 8)
	outer_vbox.add_child(cards_hbox)

	for hero: ArpgHeroData in HeroCatalog.get_all_heroes():
		var card := PanelContainer.new()
		# 5 kart 1152 birime (1280x720 pencere) sığar (issue #111).
		card.custom_minimum_size = Vector2(218.0, 520.0)
		card.add_theme_stylebox_override("panel", _make_panel_style(COLOR_CARD_BG, hero.accent_color, 2, 10))
		cards_hbox.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 6)
		card.add_child(cv)

		# LoL / Arcane boyalı kahraman portresi
		var art_frame := PanelContainer.new()
		art_frame.custom_minimum_size = Vector2(0.0, 140.0)
		var art_style := _make_panel_style(Color(0.04, 0.05, 0.08), hero.accent_color, 1, 6)
		art_style.content_margin_left = 2.0
		art_style.content_margin_right = 2.0
		art_style.content_margin_top = 2.0
		art_style.content_margin_bottom = 2.0
		art_frame.add_theme_stylebox_override("panel", art_style)
		cv.add_child(art_frame)

		var art_rect := TextureRect.new()
		art_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		art_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art_rect.texture = _load_portrait(hero.portrait_path)
		art_frame.add_child(art_rect)

		var badge := _make_label(hero.get_class_label(), 12, hero.accent_color)
		cv.add_child(badge)

		var hname := _make_label("%s — %s" % [hero.display_name, hero.title], 18, COLOR_TEXT)
		cv.add_child(hname)

		var hdesc := _make_label(hero.summary, 12, COLOR_MUTED)
		hdesc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cv.add_child(hdesc)

		var range_text: String = "Menzilli (%.0fm)" % hero.attack_range if hero.is_ranged else "Yakın Dövüş"
		var stat_str: String = "Can: %d  |  Mana: %d  |  Zırh: %.0f\nHasar: %d  |  %s" % [
			hero.max_health, int(hero.max_mana), hero.armor, hero.attack_damage, range_text
		]
		var hstats := _make_label(stat_str, 12, COLOR_XP)
		hstats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cv.add_child(hstats)

		var sep := HSeparator.new()
		cv.add_child(sep)

		for skill: ArpgSkillData in hero.skills:
			var s_line := _make_label("[%s] %s" % [skill.key_label, skill.display_name], 12, COLOR_TEXT)
			s_line.tooltip_text = skill.description
			cv.add_child(s_line)

		var spacer := Control.new()
		spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
		cv.add_child(spacer)

		var pick_btn := Button.new()
		pick_btn.text = "%s İLE BAŞLA" % hero.display_name.to_upper()
		pick_btn.custom_minimum_size = Vector2(0.0, 42.0)
		pick_btn.focus_mode = Control.FOCUS_NONE
		pick_btn.add_theme_font_size_override("font_size", 15)
		pick_btn.add_theme_color_override("font_color", Color.WHITE)
		pick_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(hero.primary_color.r * 0.7, hero.primary_color.g * 0.7, hero.primary_color.b * 0.7, 0.95), hero.accent_color, 2, 7))
		pick_btn.add_theme_stylebox_override("hover", _make_panel_style(hero.primary_color, Color.WHITE, 2, 7))
		pick_btn.pressed.connect(_on_hero_card_picked.bind(hero.id))
		cv.add_child(pick_btn)


# ==============================================================================
# SİNYAL İŞLEYİCİLERİ
# ==============================================================================

func _on_hero_card_picked(hero_id: String) -> void:
	_hero_select_overlay.hide()
	hero_confirmed.emit(hero_id)


func _on_quick_hero_pressed(hero_id: String) -> void:
	if _player != null and not _player.controls_locked:
		_player._send_switch_hero_order(hero_id)


func _on_skill_button_pressed(slot_index: int) -> void:
	if _player != null:
		_player.trigger_skill_slot(slot_index)


func _on_potion_pressed() -> void:
	if _player != null:
		_player._send_use_potion_order()


## Düğmeye tıklanınca imleç panelin üstündedir, bu yüzden takla kahramanın baktığı yöne atılır.
func _on_evade_pressed() -> void:
	if _player != null:
		_player._request_evade.rpc_id(1, Vector3.INF)


func _on_skip_wave_pressed() -> void:
	if _wave_manager != null:
		_wave_manager.skip_intermission()


func _on_hero_changed(hero: ArpgHeroData) -> void:
	_hero_name_label.text = hero.display_name.to_upper()
	_hero_class_label.text = _to_upper_tr(hero.title)
	_hero_class_label.tooltip_text = hero.get_class_label()
	_refresh_portrait()
	_refresh_passive_crest()
	_refresh_stats_text()

	_refresh_skill_slots()

	for hid: String in _quick_hero_buttons:
		var btn: Button = _quick_hero_buttons[hid]
		var selected: bool = (hid == hero.id)
		btn.add_theme_stylebox_override(
			"normal",
			_make_panel_style(Color(0.22, 0.14, 0.08, 0.96) if selected else COLOR_BG, hero.accent_color if selected else COLOR_BORDER, 2 if selected else 1, 5)
		)


## Takılı yetenekleri yazar. Yetenek ağacı açıksa tuş boş olabilir (issue #84).
func _refresh_skill_slots() -> void:
	_refresh_passive_crest()
	_refresh_cleanse_mark()
	for i: int in range(1, _skill_buttons.size()):
		var s: ArpgSkillData = _player.abilities.get_skill(i)
		if s == null:
			_skill_name_labels[i].text = "Boş"
			_skill_mana_labels[i].text = ""
			_skill_accent_bars[i].color = WarHudStyle.COLOR_BRONZE
			_skill_buttons[i].tooltip_text = "Yetenek ağacından (T) yetenek tak."
			continue
		_skill_name_labels[i].text = s.display_name
		_skill_mana_labels[i].text = "" if s.mana_cost <= 0.0 else "%d" % int(s.mana_cost)
		_skill_accent_bars[i].color = s.accent_color
		var cd_info: String = "Pasif" if s.cooldown <= 0.0 else "Bekleme: %.1f sn | Mana: %d" % [s.cooldown, int(s.mana_cost)]
		_skill_buttons[i].tooltip_text = "%s (%s)\n%s\n%s" % [s.display_name, s.key_label, cd_info, s.description]


func _on_targeting_changed(slot_index: int) -> void:
	_active_aim_slot = slot_index
	# Pasif mührü (0) hedeflenmez, kendi vurgusunu korur.
	for i: int in range(1, _skill_buttons.size()):
		var is_aim: bool = (i == _active_aim_slot)
		var border_col: Color = COLOR_ACCENT if is_aim else WarHudStyle.COLOR_BRONZE
		var bg_col: Color = WarHudStyle.COLOR_LEATHER if is_aim else WarHudStyle.COLOR_IRON_LIGHT
		_skill_buttons[i].add_theme_stylebox_override("normal", WarHudStyle.make_forged_panel_style(bg_col, border_col, 2 if is_aim else 1))


func _on_health_changed(_current_hp: int, _max_hp: int) -> void:
	_refresh_hp_bar()


func _on_shield_changed(_current_shield: int) -> void:
	_refresh_hp_bar()


func _refresh_hp_bar() -> void:
	if _player == null:
		return
	var health: Health = _player.health
	var text: String = "%d / %d" % [health.current_health, health.max_health]
	if health.current_shield > 0:
		text += "  (+%d Kalkan)" % health.current_shield
	_hp_bar.set_values(health.current_health, health.max_health, health.current_shield, text)


func _on_mana_changed(current_mana: float, max_mana: float) -> void:
	_mana_bar.set_values(current_mana, max_mana, 0.0, "%d / %d" % [int(current_mana), int(max_mana)])


## Arınma yoksa işaret gizlidir.
func _refresh_cleanse_mark() -> void:
	for i: int in range(1, _skill_buttons.size()):
		var skill: ArpgSkillData = _player.abilities.get_skill(i)
		if skill != null and _player.abilities.get_skill_numbers(skill.id).has("cleanse_seconds"):
			if _cleanse_mark.get_parent() != _skill_buttons[i]:
				_cleanse_mark.reparent(_skill_buttons[i], false)
			_cleanse_mark.set_state(_player.abilities.get_cleanses(), _player.abilities.cleanse_left)
			return
	_cleanse_mark.hide()


func _on_cooldowns_changed(cooldowns: Array[float], _max_cooldowns: Array[float]) -> void:
	_refresh_cleanse_mark()
	for i: int in mini(cooldowns.size(), 5):
		var cd: float = cooldowns[i]
		var on_cd: bool = cd > 0.05
		_skill_cd_overlays[i].visible = on_cd
		_skill_cd_labels[i].visible = on_cd
		if on_cd:
			_skill_cd_labels[i].text = "%.1f" % cd if cd < 10.0 else "%d" % ceili(cd)


func _on_passive_stacks_changed(stacks: int, max_stacks: int) -> void:
	_passive_stacks = stacks
	_passive_max = max_stacks
	_refresh_passive_crest()


## Pasif mührü: canlı yük ve ipucu. Tam dolunca kahramanın vurgu rengiyle parlar.
func _refresh_passive_crest() -> void:
	if _player == null or _player.arpg_hero_data == null:
		return
	var passive: ArpgSkillData = _player.abilities.get_skill(0)
	var tooltip: String = "" if passive == null else "%s (Pasif)\n%s" % [passive.display_name, passive.description]
	_passive_crest.set_state(_passive_stacks, _passive_max, _player.arpg_hero_data.accent_color, tooltip)


func _refresh_portrait() -> void:
	if _player == null or _player.arpg_hero_data == null:
		return
	var hero: ArpgHeroData = _player.arpg_hero_data
	_portrait.set_portrait(_load_portrait(hero.portrait_path), hero.display_name.left(1), hero.accent_color, _player.level)


func _on_evade_changed(charges: int, max_charges: int, _recharge_ratio: float) -> void:
	_evade_label.text = "%d/%d" % [charges, max_charges]
	_evade_button.modulate.a = 1.0 if charges > 0 else 0.5


func _on_potions_changed(current_potions: int, max_potions: int) -> void:
	_potion_label.text = "%d/%d" % [current_potions, max_potions]
	_potion_button.modulate.a = 1.0 if current_potions > 0 else 0.5


func _on_progression_changed(_lvl: int, current_xp: int, next_xp: int, total_gold: int) -> void:
	_refresh_portrait()
	_xp_bar.max_value = maxi(next_xp, 1)
	_xp_bar.value = current_xp
	_gold_top_label.text = "Altın: %d" % total_gold
	_refresh_stats_text()


func _refresh_stats_text() -> void:
	if _player == null or _player.arpg_hero_data == null:
		return
	_stats_label.text = "•  Hsr: %d  |  Zrh: %.0f  |  Hız: %.1f" % [
		_player._attack.damage, _player.health.armor, _player.move_speed
	]


func _on_wave_started(wave_number: int, title: String, total_enemies: int, has_boss: bool) -> void:
	_skip_wave_button.visible = false
	_wave_label.text = "DALGA %d — %s" % [wave_number, title]
	_enemies_label.text = "Düşman: %d / %d" % [total_enemies, total_enemies]
	var banner_text: String = "DALGA %d: %s!" % [wave_number, title.to_upper()]
	var banner_color: Color = Color(1.0, 0.28, 0.18) if has_boss else COLOR_ACCENT
	_show_banner(banner_text, banner_color)


func _on_enemy_count_changed(remaining: int, total: int) -> void:
	_enemies_label.text = "Düşman: %d / %d" % [remaining, total]


func _on_wave_cleared(wave_number: int, next_delay: float, bonus_gold: int) -> void:
	_skip_wave_button.visible = true
	_wave_label.text = "DALGA %d TEMİZLENDİ! (+%d Altın)" % [wave_number, bonus_gold]
	_enemies_label.text = "Sonraki dalga: %d sn" % ceili(next_delay)
	_show_banner("DALGA %d TEMİZLENDİ! (+%d ALTIN)" % [wave_number, bonus_gold], Color(0.35, 0.95, 0.48))


func _on_intermission_updated(seconds_left: float, next_wave: int) -> void:
	_enemies_label.text = "Dalga %d için: %d sn" % [next_wave, ceili(seconds_left)]


func _on_kills_changed(total_kills: int) -> void:
	_kills_label.text = "Öldürme: %d" % total_kills


func _show_banner(text: String, color: Color) -> void:
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner_label.text = text
	_banner_label.add_theme_color_override("font_color", color)
	_banner_label.modulate.a = 0.0
	_banner_tween = create_tween()
	_banner_tween.tween_property(_banner_label, "modulate:a", 1.0, 0.25)
	_banner_tween.tween_interval(2.0)
	_banner_tween.tween_property(_banner_label, "modulate:a", 0.0, 0.55)


# ==============================================================================
# STİL YARDIMCILARI
# ==============================================================================

## to_upper() Türkçe bilmez, "i" harfini "I" yapar.
func _to_upper_tr(text: String) -> String:
	return text.replace("i", "İ").to_upper()


func _load_portrait(path: String) -> Texture2D:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D

func _make_label(text: String, font_size: int, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	return lbl


func _make_bar(fill_color: Color, bg_color: Color, min_height: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0.0, min_height)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = bg_color
	bg.set_corner_radius_all(3)
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	return bar


func _make_panel_style(bg: Color, border: Color, border_width: int, chamfer: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(chamfer)
	style.corner_detail = 1
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	return style
