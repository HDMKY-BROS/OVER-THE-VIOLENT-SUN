class_name SkillTreeScreen
extends CanvasLayer
## Yetenek ağacı ekranı (T tuşu, issue #84). Solda sınıf kökü ve iki dal, sağda seçilen
## düğümün ayrıntısı: puan bas, kademe seç, yeteneği Q/W/E/R'ye tak. Oyunu durdurmaz.
##
## Ağ notu: ekran hesap yapmaz (SkillTreeState yapar). Seçimler oyunun doğrusunu değiştirir,
## bu yüzden sunucudan istenir (Player.request_stat_change), sonuç stats_refreshed ile gelir.

const GROUP: StringName = &"skill_tree_screen"
const COLOR_ACCENT := Color(1.0, 0.62, 0.18)
const COLOR_HEADER := Color(0.85, 0.78, 0.62)
const COLOR_MUTED := Color(0.55, 0.56, 0.6)
const COLOR_TAKEN := Color(0.5, 0.9, 0.55)
const COLOR_BLOCKED := Color(1.0, 0.5, 0.42)
const COLUMN_WIDTH: float = 205.0
const DETAIL_WIDTH: float = 430.0
const DETAIL_HEIGHT: float = 530.0
## Ayrıntının kaydırma çubuğuna kalan yeri.
const SCROLL_BAR_WIDTH: float = 10.0
const NOTICE_TIME: float = 6.0

var _player: Player
var _selected: SkillTreeNode
## Listesi kurulu olan ağaç. Kahraman değişince yeniden kurulur.
var _shown_data: SkillTreeData
var _seen_state: SkillTreeState
var _seen_dropped: int = 0

var _panel: PanelContainer
## Geri verilen puan yazısı: ekran kapalıyken altta, açıkken "Takılı" satırının yerinde.
var _notice: Label
var _panel_notice: Label
var _points_label: Label
var _equipped_label: Label
var _columns: HBoxContainer
## Düğüm id -> listedeki düğmesi.
var _rows: Dictionary[StringName, Button] = {}
var _name_label: Label
var _tag_label: Label
## Açıklama, şimdiki → sonraki puan, bedel (TooltipText).
var _body: RichTextLabel
## Daha az önemli ayrıntılar, soluk. Aktif yetenekte kademelere yer kalsın diye kapalı başlar.
var _details: RichTextLabel
var _details_button: Button
var _show_details: bool = false
var _scroll: ScrollContainer
var _blocker_label: Label
var _point_button: Button
## Sadece aktif yeteneklerde görünen bölüm.
var _active_box: VBoxContainer
var _equip_row: HBoxContainer
var _tier_labels: Array[Label] = []
## Kademe × 2 seçenek, sırayla.
var _upgrade_buttons: Array[Button] = []
## Q, W, E, R sırasıyla.
var _equip_buttons: Array[Button] = []


func _ready() -> void:
	add_to_group(GROUP)
	GameInput.ensure_actions()
	_build_ui()
	_panel.hide()


func bind(player: Player) -> void:
	_player = player
	_player.stats_refreshed.connect(_on_stats_refreshed)
	# Kahraman değişince stats_refreshed, yetenekler kurulmadan önce gelir.
	_player.hero_changed.connect(func(_hero: ArpgHeroData) -> void: _refresh())
	_on_stats_refreshed()


func toggle() -> void:
	if _panel.visible:
		close()
	else:
		open()


func open() -> void:
	get_tree().call_group(CharacterSheet.GROUP, &"close")
	get_tree().call_group(FeatPicker.GROUP, &"close")
	_panel.show()
	_refresh_notice()
	_refresh()


func close() -> void:
	_panel.hide()
	_refresh_notice()


## Yerelde çalışır: T açar/kapar, Esc kapatır.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"skill_tree"):
		get_viewport().set_input_as_handled()
		toggle()
	elif _panel.visible and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


# --- Değişiklikler (sunucudan istenir) ---

## Gösterilen stat durumu. İstemcide sunucunun gönderdiği kopya. Stat sistemi kapalıysa ya da ağaç yoksa null.
func _get_block() -> StatBlock:
	if _player == null or not is_instance_valid(_player):
		return null
	var block: StatBlock = _player.stat_block
	return block if block != null and block.tree != null else null


func _on_point_pressed() -> void:
	var block: StatBlock = _get_block()
	if block != null and block.tree.get_blockers(_selected, block).is_empty():
		_request(StatSync.Action.TREE_POINT)


func _on_upgrade_pressed(tier: int, choice: int) -> void:
	var block: StatBlock = _get_block()
	if block != null and block.tree.get_upgrade_blocker(_selected, tier).is_empty():
		_request(StatSync.Action.TREE_UPGRADE, tier, choice)


func _on_equip_pressed(slot: int) -> void:
	var block: StatBlock = _get_block()
	if block != null and block.tree.can_equip(_selected, slot) and block.tree.equipped_skills[slot] != _selected.id:
		_request(StatSync.Action.TREE_EQUIP, slot)
	# Basılan düğme kendiliğinden basılı kalır: gerçek duruma döndür.
	_refresh()


func _request(action: StatSync.Action, a: int = 0, b: int = 0) -> void:
	AudioManager.play_sfx("ui_click", -4.0)
	_player.request_stat_change(action, _selected.id, a, b)


func _on_stats_refreshed() -> void:
	var block: StatBlock = _get_block()
	if block == null:
		_refresh()
		return
	if block.tree != _seen_state:
		_seen_state = block.tree
	elif block.tree.dropped_nodes.size() > _seen_dropped:
		var names: PackedStringArray = []
		for node_name: String in block.tree.dropped_nodes.slice(_seen_dropped):
			if not names.has(node_name):
				names.append(node_name)
		_show_notice("Ağaçtan geri verilen puan: %s" % ", ".join(names))
	_seen_dropped = block.tree.dropped_nodes.size()
	_refresh()


func _show_notice(text: String) -> void:
	_notice.text = text
	_refresh_notice()
	get_tree().create_timer(NOTICE_TIME).timeout.connect(func() -> void:
		if is_instance_valid(_notice) and _notice.text == text:
			_notice.text = ""
			_refresh_notice())


func _refresh_notice() -> void:
	var has_notice: bool = not _notice.text.is_empty()
	_notice.visible = has_notice and not _panel.visible
	_panel_notice.text = _notice.text
	_panel_notice.visible = has_notice
	_equipped_label.visible = not has_notice


# --- Gösterim ---

func _select(node: SkillTreeNode) -> void:
	_selected = node
	_scroll.scroll_vertical = 0
	_refresh()


func _on_details_pressed() -> void:
	_show_details = not _show_details
	_scroll.scroll_vertical = 0
	_refresh()


func _refresh() -> void:
	if not _panel.visible:
		return
	# Kahraman değişirken yeni yetenekler henüz kurulmadı, hero_changed gelince yenilenir.
	if _player != null and _player.abilities.hero != _player.arpg_hero_data:
		return
	var block: StatBlock = _get_block()
	_columns.visible = block != null
	if block == null:
		_points_label.text = "Bu kahramanda yetenek ağacı kapalı"
		return
	var tree: SkillTreeState = block.tree
	if _shown_data != tree.data:
		_shown_data = tree.data
		_build_tree(tree.data)
	_points_label.text = "Kalan ağaç puanı: %d / %d   (seviye %d)" % [
		block.get_tree_points_left(), block.get_tree_points_total(), block.level]

	var equipped: PackedStringArray = []
	for slot: int in range(1, SkillTreeState.SLOT_COUNT):
		var node: SkillTreeNode = tree.get_equipped(slot)
		equipped.append("%s: %s" % [SkillTreeNode.SkillKey.find_key(slot), node.display_name if node != null else "boş"])
	_equipped_label.text = "Takılı:   " + "     ".join(equipped)

	for branch: SkillTreeBranch in tree.data.get_all_branches():
		for node: SkillTreeNode in branch.nodes:
			_refresh_row(node, block)
	_refresh_detail(block)


func _refresh_row(node: SkillTreeNode, block: StatBlock) -> void:
	var rank: int = block.tree.get_rank(node)
	var blockers: PackedStringArray = block.tree.get_blockers(node, block)
	var info: String = SkillTreeNode.TYPE_NAMES[node.type]
	var color: Color = Color.WHITE
	if rank > 0:
		color = COLOR_TAKEN
		if _has_open_upgrade(node, block.tree):
			info = "Kademe seç!"
	elif not blockers.is_empty():
		info = blockers[0]
		color = COLOR_MUTED
	var row: Button = _rows[node.id]
	row.text = "%s  %d/%d\n%s" % [node.display_name, rank, node.max_rank, info]
	row.set_pressed_no_signal(node == _selected)
	for state: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color"]:
		row.add_theme_color_override(state, color)


func _has_open_upgrade(node: SkillTreeNode, tree: SkillTreeState) -> bool:
	if not node.is_active():
		return false
	for tier: int in SkillTreeState.TIER_COUNT:
		if not node.get_upgrades(tier).is_empty() and tree.get_upgrade_blocker(node, tier).is_empty():
			return true
	return false


func _refresh_detail(block: StatBlock) -> void:
	var tree: SkillTreeState = block.tree
	_name_label.text = "%s  %d/%d" % [_selected.display_name, tree.get_rank(_selected), _selected.max_rank]
	var tags: PackedStringArray = [SkillTreeNode.TYPE_NAMES[_selected.type], "seviye %d" % _selected.get_required_level()]
	if _selected.required_stat_value > 0:
		tags.append("%s %d" % [StatRules.STAT_NAMES[_selected.required_stat], _selected.required_stat_value])
	if _selected.is_ultimate():
		tags.append("sadece R tuşu")
	_tag_label.text = ", ".join(tags)
	var base: ArpgSkillData = _find_skill(_selected.skill_id) if _selected.is_active() else null
	var info: Dictionary = TooltipText.describe_node(_player, _selected)
	_body.text = TooltipText.to_bbcode(info, false)
	_details.text = TooltipText.details_to_bbcode(info)

	var blockers: PackedStringArray = tree.get_blockers(_selected, block)
	_blocker_label.text = ". ".join(blockers)
	_blocker_label.visible = not blockers.is_empty()
	_point_button.disabled = not blockers.is_empty()

	_details.visible = base == null or _show_details
	_details_button.visible = base != null
	_details_button.text = "Ayrıntıları gizle" if _show_details else "Ayrıntılar"
	_equip_row.visible = base != null
	_active_box.visible = base != null
	if base == null:
		return
	for tier: int in SkillTreeState.TIER_COUNT:
		_refresh_tier(tier, tree)
	for slot: int in range(1, SkillTreeState.SLOT_COUNT):
		var button: Button = _equip_buttons[slot - 1]
		button.disabled = not tree.can_equip(_selected, slot)
		button.set_pressed_no_signal(tree.equipped_skills[slot] == _selected.id)


func _refresh_tier(tier: int, tree: SkillTreeState) -> void:
	var upgrades: Array[SkillUpgrade] = _selected.get_upgrades(tier)
	var blocker: String = tree.get_upgrade_blocker(_selected, tier)
	var chosen: int = tree.get_upgrade_choice(_selected, tier)
	_tier_labels[tier].text = "%s: %s" % [SkillTreeRules.TIER_NAMES[tier], blocker if not blocker.is_empty() else "birini seç"]
	_tier_labels[tier].add_theme_color_override(&"font_color", COLOR_ACCENT if blocker.is_empty() else COLOR_HEADER)
	for choice: int in 2:
		var button: Button = _upgrade_buttons[tier * 2 + choice]
		button.visible = choice < upgrades.size()
		if not button.visible:
			continue
		button.text = "%s%s\n%s" % ["✓ " if choice == chosen else "", upgrades[choice].display_name,
			TooltipText.describe_upgrade(_player, _selected, tier, choice)]
		button.disabled = not blocker.is_empty()
		button.add_theme_color_override(&"font_disabled_color", COLOR_TAKEN if choice == chosen else COLOR_MUTED)


func _find_skill(skill_id: String) -> ArpgSkillData:
	for skill: ArpgSkillData in _player.arpg_hero_data.skills:
		if skill.id == skill_id:
			return skill
	return null


# --- Arayüz kurulumu ---

func _build_ui() -> void:
	_notice = _add_label(self, "", COLOR_ACCENT, 16)
	_notice.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	# En altta durur: üstte feat ekranının yazısı, ortada karakter ekranı var.
	_notice.offset_top = -26.0
	_notice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_notice.add_theme_constant_override(&"outline_size", 6)
	_notice.hide()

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
	root.add_theme_constant_override(&"separation", 6)
	_panel.add_child(root)

	var top := HBoxContainer.new()
	top.add_theme_constant_override(&"separation", 20)
	root.add_child(top)
	_add_label(top, "Yetenek ağacı", COLOR_ACCENT, 16)
	_points_label = _add_label(top, "", COLOR_HEADER)
	_points_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_button(top, "Kapat (T)", close)
	_equipped_label = _add_label(root, "", Color.WHITE, 13)
	_panel_notice = _add_label(root, "", COLOR_ACCENT, 13)
	_panel_notice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_panel_notice.hide()

	_columns = HBoxContainer.new()
	_columns.add_theme_constant_override(&"separation", 12)
	root.add_child(_columns)
	_build_detail()


func _build_detail() -> void:
	# Üst bölüm sabit: ad, "Puan bas" ve "Tuşa tak" hep görünür. Altındaki metin ve kademeler kaydırılır.
	var detail := VBoxContainer.new()
	detail.name = "Detail"
	detail.custom_minimum_size = Vector2(DETAIL_WIDTH, DETAIL_HEIGHT)
	detail.add_theme_constant_override(&"separation", 4)
	_columns.add_child(detail)
	var name_row := HBoxContainer.new()
	detail.add_child(name_row)
	_name_label = _add_label(name_row, "", COLOR_ACCENT, 17)
	_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_details_button = _add_button(name_row, "", _on_details_pressed)
	_tag_label = _add_wrapped_label(detail, COLOR_HEADER)

	var action_row := HBoxContainer.new()
	detail.add_child(action_row)
	_point_button = _add_button(action_row, "Puan bas (+1)", _on_point_pressed)
	_point_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_equip_row = HBoxContainer.new()
	action_row.add_child(_equip_row)
	_add_label(_equip_row, "Tuşa tak:", COLOR_HEADER, 13)
	for slot: int in range(1, SkillTreeState.SLOT_COUNT):
		var button := _add_button(_equip_row, SkillTreeNode.SkillKey.find_key(slot), _on_equip_pressed.bind(slot))
		button.toggle_mode = true
		button.custom_minimum_size.x = 44.0
		_equip_buttons.append(button)
	_blocker_label = _add_wrapped_label(detail, COLOR_BLOCKED)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_style_scroll_bar(_scroll.get_v_scroll_bar())
	detail.add_child(_scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override(&"separation", 4)
	_scroll.add_child(content)
	_body = TooltipText.create_body()
	content.add_child(_body)
	_details = TooltipText.create_body()
	content.add_child(_details)

	_active_box = VBoxContainer.new()
	_active_box.add_theme_constant_override(&"separation", 1)
	content.add_child(_active_box)
	for tier: int in SkillTreeState.TIER_COUNT:
		_tier_labels.append(_add_label(_active_box, "", COLOR_HEADER, 13))
		var row := HBoxContainer.new()
		_active_box.add_child(row)
		for choice: int in 2:
			var button := _add_button(row, "", _on_upgrade_pressed.bind(tier, choice))
			button.custom_minimum_size = Vector2((DETAIL_WIDTH - SCROLL_BAR_WIDTH - 4.0) / 2.0, 0.0)
			button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			button.add_theme_font_size_override(&"font_size", 12)
			_upgrade_buttons.append(button)
	_add_wrapped_label(content, COLOR_MUTED).text = "Geri almak için \"Statlar ve beceriler\" ekranında (C) \"Puanları sıfırla\"."


## Çubuk sadece taşan içerikte çıkar. Parlak renk ve koyu yol, aşağıda devamı olduğunu belli eder.
func _style_scroll_bar(bar: VScrollBar) -> void:
	bar.custom_minimum_size.x = SCROLL_BAR_WIDTH
	for style_name: StringName in [&"scroll", &"grabber", &"grabber_highlight", &"grabber_pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(1.0, 1.0, 1.0, 0.12) if style_name == &"scroll" else COLOR_ACCENT
		style.set_corner_radius_all(4)
		style.content_margin_left = SCROLL_BAR_WIDTH / 2.0
		style.content_margin_right = SCROLL_BAR_WIDTH / 2.0
		bar.add_theme_stylebox_override(style_name, style)


## Ağacın düğmelerini kurar: her dal bir sütun, seviyeler alt alta.
func _build_tree(data: SkillTreeData) -> void:
	for child: Node in _columns.get_children():
		if child.name != &"Detail":
			_columns.remove_child(child)
			child.queue_free()
	_rows.clear()
	var index: int = 0
	for branch: SkillTreeBranch in data.get_all_branches():
		var column := VBoxContainer.new()
		column.custom_minimum_size.x = COLUMN_WIDTH
		column.add_theme_constant_override(&"separation", 3)
		_columns.add_child(column)
		_columns.move_child(column, index)
		index += 1
		_add_label(column, branch.display_name, COLOR_ACCENT, 15)
		var level: int = 0
		var group: StringName = &""
		for node: SkillTreeNode in branch.nodes:
			if node.get_required_level() != level:
				level = node.get_required_level()
				_add_label(column, "Seviye %d" % level, COLOR_HEADER, 12)
			if node.exclusive_group != &"" and node.exclusive_group != group:
				_add_label(column, "Ya bu ya şu:", COLOR_HEADER, 12)
			group = node.exclusive_group
			var row := _add_button(column, "", _select.bind(node))
			row.toggle_mode = true
			row.alignment = HORIZONTAL_ALIGNMENT_LEFT
			row.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			_rows[node.id] = row
	_selected = data.find_node(data.starting_node)


func _add_label(parent: Node, text: String, color: Color, font_size: int = 14) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_font_size_override(&"font_size", font_size)
	parent.add_child(label)
	return label


func _add_wrapped_label(parent: Node, color: Color) -> Label:
	var label := _add_label(parent, "", color, 13)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


## Odak almaz (FOCUS_NONE), yoksa Space odaktaki düğmeye basardı.
func _add_button(parent: Node, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override(&"font_size", 13)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button
