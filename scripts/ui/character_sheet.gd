class_name CharacterSheet
extends CanvasLayer
## Karakter ekranı (C tuşu, issue #81): statlar, puan alımı, ırk, geçmiş, kurtarmalar,
## BAB, AC ve beceriler. Haritaya eklenir ve bind() ile kahramana bağlanır.
##
## Ağ notu: ekran hesap yapmaz (StatBlock / StatRules yapar). Değişiklikler oyunun doğrusunu
## değiştirdiği için sunucudan istenir (Player.request_stat_change), sonuç stats_refreshed ile gelir.

const GROUP: StringName = &"character_sheet"
const COLOR_ACCENT := Color(1.0, 0.62, 0.18)
const COLOR_HEADER := Color(0.85, 0.78, 0.62)
const COLOR_MUTED := Color(0.62, 0.63, 0.68)

## Savaş satırları, yukarıdan aşağıya. Adlar TooltipText.describe_combat_row'a gider.
const COMBAT_ROWS: Array[StringName] = [
	&"health", &"damage", &"attack_speed", &"attack_bonus", &"armor_class", &"saves", &"save_dc",
]

var _player: Player
var _races: Array[Resource] = []
var _backgrounds: Array[Resource] = []

var _panel: PanelContainer
var _title: Label
var _race_option: OptionButton
var _background_option: OptionButton
var _race_text: Label
var _points_label: Label
## COMBAT_ROWS sırasıyla.
var _combat_labels: Array[Label] = []
var _effects_label: Label
var _skill_points_label: Label
var _rights_label: Label
## Sadece harcanmamış feat hakkı varken görünür, V ekranını açar.
var _feat_button: Button
## StatRules.Stat / SkillDefs.Skill sırasıyla satırların parçaları.
var _stat_values: Array[Label] = []
var _stat_minus: Array[Button] = []
var _stat_plus: Array[Button] = []
var _skill_names: Array[Label] = []
var _skill_values: Array[Label] = []
var _skill_minus: Array[Button] = []
var _skill_plus: Array[Button] = []


func _ready() -> void:
	add_to_group(GROUP)
	GameInput.ensure_actions()
	_races = StatRules.load_folder(RaceData.FOLDER)
	_backgrounds = StatRules.load_folder(BackgroundData.FOLDER)
	_build_ui()
	_panel.hide()


func bind(player: Player) -> void:
	_player = player
	_player.stats_refreshed.connect(_refresh)
	# Düşman öldürünce başlıktaki XP de yenilensin.
	_player.progression_changed.connect(func(_level: int, _xp: int, _next: int, _gold: int) -> void: _refresh())
	_refresh()


func toggle() -> void:
	_panel.visible = not _panel.visible
	if _panel.visible:
		get_tree().call_group(FeatPicker.GROUP, &"close")
		get_tree().call_group(SkillTreeScreen.GROUP, &"close")
	_refresh()


func open() -> void:
	if not _panel.visible:
		toggle()


func close() -> void:
	_panel.hide()


## Yerelde çalışır: C açar/kapar, Esc kapatır.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"character_sheet"):
		get_viewport().set_input_as_handled()
		toggle()
	elif _panel.visible and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_panel.hide()


# --- Değişiklikler (sunucudan istenir) ---

## Gösterilen stat durumu. İstemcide sunucunun gönderdiği kopya. Stat sistemi kapalıyken null.
func _get_block() -> StatBlock:
	if _player == null or not is_instance_valid(_player):
		return null
	return _player.stat_block


func _request(action: StatSync.Action, id: StringName = &"", a: int = 0, b: int = 0) -> void:
	if _get_block() != null:
		_player.request_stat_change(action, id, a, b)


func _on_stat_pressed(step: int, stat: StatRules.Stat) -> void:
	_request(StatSync.Action.STAT, &"", stat, step)


func _on_skill_pressed(step: int, skill: SkillDefs.Skill) -> void:
	_request(StatSync.Action.SKILL, &"", skill, step)


func _on_recommended_pressed() -> void:
	_request(StatSync.Action.RECOMMENDED)


func _on_clear_pressed() -> void:
	_request(StatSync.Action.CLEAR)


func _on_race_selected(index: int) -> void:
	_request(StatSync.Action.RACE, (_races[index] as RaceData).id)


func _on_background_selected(index: int) -> void:
	_request(StatSync.Action.BACKGROUND, (_backgrounds[index] as BackgroundData).id)


# --- Gösterim ---

func _refresh() -> void:
	if not _panel.visible:
		return
	var block: StatBlock = _get_block()
	if block == null:
		_title.text = "Stat sistemi bu kahramanda kapalı"
		_feat_button.hide()
		return

	var xp_text: String = "en yüksek seviye" if block.level >= StatRules.get_rules().max_level else "XP %d / %d" % [_player.xp, _player.xp_to_next]
	_title.text = "%s  |  %s  |  %s  |  Seviye %d  |  %s" % [
		_player.arpg_hero_data.display_name, _player.arpg_hero_data.get_role_label(), block.class_data.display_name, block.level, xp_text]
	_race_option.select(_races.find(block.race))
	_background_option.select(_backgrounds.find(block.background))
	_race_text.text = block.race.trait_text

	var left: int = block.get_points_left()
	_points_label.text = "Kalan puan: %d / %d   Seviye puanı: %d / %d" % [
		left, StatRules.get_rules().point_budget, block.get_level_points_left(), block.get_level_points_total()]
	_feat_button.visible = block.get_feats_left() > 0
	_rights_label.text = "Kalan yetenek ağacı puanı: %d / %d" % [block.get_tree_points_left(), block.get_tree_points_total()]
	for i: int in StatRules.STAT_COUNT:
		var stat := i as StatRules.Stat
		var main_mark: String = "  (ana stat)" if stat == block.class_data.main_stat else ""
		var race_bonus: int = block.race.get_bonus(stat)
		var parts: PackedStringArray = [str(block.bought[i])]
		if race_bonus != 0:
			parts.append("ırk %s" % _signed(race_bonus))
		if block.level_points[i] != 0:
			parts.append("seviye %s" % _signed(block.level_points[i]))
		var parts_text: String = "  (%s)" % ", ".join(parts) if parts.size() > 1 else ""
		_stat_values[i].text = "%d%s   etki %s%s" % [block.get_stat(stat), parts_text, _signed(block.get_mod(stat)), main_mark]
		_stat_minus[i].disabled = not block.can_change_stat(stat, -1)
		_stat_plus[i].disabled = not block.can_change_stat(stat, 1)

	_refresh_combat(block)
	_refresh_skills(block)


func _refresh_combat(block: StatBlock) -> void:
	var is_ranged: bool = _player.arpg_hero_data.is_ranged
	var lines: PackedStringArray = [
		"Can: %d   (can zarı d%d)" % [_player.health.max_health, block.class_data.hit_die],
		"Normal saldırı hasarı: %d" % _player._attack.damage,
		"Saldırı hızı: %.2f / sn" % _player._attack.attack_speed,
		"Saldırı bonusu: %s   (BAB %s, %s %s%s)" % [
			_signed(block.get_attack_bonus(is_ranged)), _signed(block.get_bab()),
			"DEX" if is_ranged else "STR",
			_signed(block.get_mod(StatRules.Stat.DEX if is_ranged else StatRules.Stat.STR)),
			_feat_part(int(block.sum_feats(&"attack_bonus"))) + _tree_part(block, SkillModifier.Effect.ATTACK_BONUS)],
		"AC: %d   (%d, zırh %s, DEX %s%s)" % [
			block.get_armor_class(), StatRules.get_rules().base_armor_class,
			_signed(block.class_data.ac_armor), _signed(block.get_mod(StatRules.Stat.DEX)),
			_feat_part(int(block.sum_feats(&"armor_class"))) + _tree_part(block, SkillModifier.Effect.ARMOR_CLASS)],
		"Kurtarma:  Fort %s   Ref %s   Will %s" % [
			_signed(block.get_fort()), _signed(block.get_ref()), _signed(block.get_will())],
		"Büyülerinin zorluğu: %d" % block.get_save_dc(),
	]
	for i: int in COMBAT_ROWS.size():
		_combat_labels[i].text = lines[i]
	_effects_label.text = "\n".join([
		"Normal saldırı hasarı  %s" % _percent(StatRules.attack_damage_multiplier(
			is_ranged, block.get_mod(StatRules.Stat.STR), block.get_mod(StatRules.Stat.DEX))),
		"Yetenek gücü  %s" % _percent(StatRules.skill_damage_multiplier(block.get_mod(block.class_data.main_stat))),
		"Saldırı hızı  %s" % _percent(StatRules.attack_speed_multiplier(block.get_mod(StatRules.Stat.DEX))),
		"Can  %s" % _signed(StatRules.bonus_health(block.get_mod(StatRules.Stat.CON), block.level)),
		"Mana yenilenmesi  %s" % _percent(StatRules.mana_regen_multiplier(block.get_mod(StatRules.Stat.WIS))),
		"Aura gücü  %s" % _percent(StatRules.aura_power_multiplier(block.get_mod(StatRules.Stat.CHA))),
	])


func _refresh_skills(block: StatBlock) -> void:
	_skill_points_label.text = "Kalan beceri puanı: %d / %d   (en fazla %d)" % [
		block.get_skill_points_left(), block.get_skill_points_total(), StatRules.max_skill_points(block.level)]
	for i: int in SkillDefs.NAMES.size():
		var skill := i as SkillDefs.Skill
		var is_class: bool = block.is_class_skill(skill)
		_skill_names[i].add_theme_color_override(&"font_color", Color.WHITE if is_class else COLOR_MUTED)
		_skill_values[i].text = "%s   (değer %s, %s %s%s)" % [
			_signed(block.get_skill_total(skill)), str(block.get_skill_ranks(skill)),
			StatRules.STAT_NAMES[SkillDefs.KEY_STATS[i]], _signed(block.get_mod(SkillDefs.KEY_STATS[i])),
			_feat_part(block.get_skill_feat_bonus(skill))]
		_skill_minus[i].disabled = not block.can_change_skill(skill, -1)
		_skill_plus[i].disabled = not block.can_change_skill(skill, 1)


func _signed(value: int) -> String:
	return "%+d" % value


## Feat'lerden gelen pay. Yoksa boş.
func _feat_part(value: int) -> String:
	return ", feat %s" % _signed(value) if value != 0 else ""


## Yetenek ağacından gelen pay. Yoksa boş.
func _tree_part(block: StatBlock, effect: SkillModifier.Effect) -> String:
	var value: int = block.get_tree_bonus(effect)
	return ", ağaç %s" % _signed(value) if value != 0 else ""


func _percent(multiplier: float) -> String:
	return "%+d%%" % roundi((multiplier - 1.0) * 100.0)


# --- Arayüz kurulumu ---

func _build_ui() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_panel = PanelContainer.new()
	_panel.add_to_group(TopDownCamera.EDGE_PAN_BLOCKERS)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.07, 0.09, 0.96)
	style.border_color = Color(0.55, 0.42, 0.26)
	style.set_border_width_all(2)
	style.set_content_margin_all(14.0)
	_panel.add_theme_stylebox_override(&"panel", style)
	center.add_child(_panel)

	var root := VBoxContainer.new()
	root.add_theme_constant_override(&"separation", 8)
	_panel.add_child(root)

	var top := HBoxContainer.new()
	root.add_child(top)
	var screen_name := _add_label(top, "Statlar ve beceriler", COLOR_ACCENT)
	screen_name.add_theme_font_size_override(&"font_size", 16)
	screen_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_feat_button = _add_button(top, "Feat hakkın var: V", func() -> void: get_tree().call_group(FeatPicker.GROUP, &"open"))
	_add_button(top, "Yetenek ağacı (T)", func() -> void: get_tree().call_group(SkillTreeScreen.GROUP, &"open"))
	_add_button(top, "Kapat (C)", toggle)
	_title = _add_label(root, "", COLOR_HEADER)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override(&"separation", 28)
	root.add_child(columns)
	_build_left(_add_column(columns, 390.0))
	_build_right(_add_column(columns, 440.0))


func _build_left(box: VBoxContainer) -> void:
	_race_option = _add_option(box, "Irk", _races, _on_race_selected)
	_race_text = _add_label(box, "", COLOR_MUTED)
	_race_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_background_option = _add_option(box, "Geçmiş", _backgrounds, _on_background_selected)

	_points_label = _add_label(box, "", COLOR_HEADER)
	for i: int in StatRules.STAT_COUNT:
		var row := _add_row(box, StatRules.STAT_NAMES[i], 60.0, _on_stat_pressed.bind(i), _tip(TooltipText.describe_stat, i))
		_stat_minus.append(row[1])
		_stat_values.append(row[2])
		_stat_plus.append(row[3])
	var buttons := HBoxContainer.new()
	box.add_child(buttons)
	_add_button(buttons, "Önerileni kullan", _on_recommended_pressed)
	_add_button(buttons, "Puanları sıfırla", _on_clear_pressed)

	_add_label(box, "Savaş", COLOR_HEADER)
	var combat := VBoxContainer.new()
	combat.add_theme_constant_override(&"separation", 1)
	box.add_child(combat)
	for row_name: StringName in COMBAT_ROWS:
		_combat_labels.append(_add_label(combat, "", Color.WHITE, _tip(TooltipText.describe_combat_row, row_name)))


func _build_right(box: VBoxContainer) -> void:
	_rights_label = _add_label(box, "", COLOR_HEADER)
	_skill_points_label = _add_label(box, "", COLOR_HEADER)
	for i: int in SkillDefs.NAMES.size():
		var row := _add_row(box, SkillDefs.NAMES[i], 130.0, _on_skill_pressed.bind(i), _tip(TooltipText.describe_ability, i))
		_skill_names.append(row[0])
		_skill_minus.append(row[1])
		_skill_values.append(row[2])
		_skill_plus.append(row[3])
	_add_label(box, "Beyaz: sınıf becerisi. Gri: yarı değer. Şifa kaldırmayı hızlandırır, diğerleri henüz etkisiz.", COLOR_MUTED)

	_add_label(box, "Stat etkileri", COLOR_HEADER)
	_effects_label = _add_label(box, "", Color.WHITE)


func _add_column(parent: Control, width: float) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = width
	box.add_theme_constant_override(&"separation", 3)
	parent.add_child(box)
	return box


## Üstüne gelince çağrılacak açıklama (issue #145). Stat sistemi kapalıysa boş.
func _tip(describe: Callable, what: Variant) -> Callable:
	return func() -> Dictionary: return describe.call(_player, what) if _get_block() != null else {}


## Satır: ad, − düğmesi, değer, + düğmesi. callback(adım) çağrılır. Sırayla dördünü döndürür.
func _add_row(parent: Control, text: String, name_width: float, callback: Callable, tip: Callable) -> Array[Control]:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var name_label := _add_label(row, text, Color.WHITE, tip)
	name_label.custom_minimum_size.x = name_width
	var minus := _add_button(row, "−", func() -> void: callback.call(-1))
	var value := _add_label(row, "", Color.WHITE, tip)
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var plus := _add_button(row, "+", func() -> void: callback.call(1))
	return [name_label, minus, value, plus]


func _add_option(parent: Control, text: String, items: Array[Resource], callback: Callable) -> OptionButton:
	var row := HBoxContainer.new()
	parent.add_child(row)
	_add_label(row, text, COLOR_HEADER).custom_minimum_size.x = 60.0
	var option := OptionButton.new()
	option.focus_mode = Control.FOCUS_NONE
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for item: Resource in items:
		option.add_item(str(item.get(&"display_name")))
	option.item_selected.connect(callback)
	row.add_child(option)
	return option


## tip verilirse üstüne gelince açıklama çıkar.
func _add_label(parent: Control, text: String, color: Color, tip: Callable = Callable()) -> Label:
	var label := Label.new()
	if tip.is_valid():
		label = TooltipText.TipLabel.new()
		(label as TooltipText.TipLabel).tip = tip
	label.text = text
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_font_size_override(&"font_size", 14)
	parent.add_child(label)
	return label


## Odak almaz (FOCUS_NONE), yoksa Space odaktaki düğmeye basardı.
func _add_button(parent: Control, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.x = 28.0
	button.add_theme_font_size_override(&"font_size", 13)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button
