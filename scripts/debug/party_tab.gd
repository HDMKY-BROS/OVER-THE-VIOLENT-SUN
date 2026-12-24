class_name PartyTab
extends VBoxContainer
## F2 panelinin "Parti" sekmesi (issue #87): hazır dizilişler, bot ekleme / silme, kayıt karşılaştırma.
## Panel (CombatDebugPanel) düğme yardımcıları için kullanılır.
##
## Ağ notu: botlar sadece sunucuda eklenir; co-op istemcisinde düğmeler kapalıdır.

const REFRESH_INTERVAL: float = 0.25

var _panel: CombatDebugPanel
var _map: CombatTestMap
var _members: VBoxContainer
## Listenin son çizilen hali, değişmediyse yeniden kurulmaz.
var _shown_members: String = ""
## Listedeki kahraman -> niyet yazısı. Niyet sık değişir, liste yeniden kurulmadan yazılır ki "Sil" basılabilsin.
var _intent_labels: Dictionary[Player, Label] = {}
var _hero_option: OptionButton
var _behavior_option: OptionButton
var _level_slider: HSlider
var _compare: RecordCompare
var _refresh_timer: float = 0.0


func setup(panel: CombatDebugPanel, map: CombatTestMap) -> void:
	_panel = panel
	_map = map
	add_theme_constant_override(&"separation", 4)

	_panel._add_header(self, "Hazır diziliş (sen de üyesisin)")
	var grid := GridContainer.new()
	grid.columns = 2
	add_child(grid)
	for preset: Dictionary in PartyPresets.PRESETS:
		var button: Button = _panel._add_button(grid, preset["name"], _on_preset_pressed.bind(preset), true)
		button.tooltip_text = "Eski botları ve düşmanları siler, dalga sayacını ve ölçümü sıfırlar.\nKahramanın dizilişte yoksa değişir. Botlar senin seviyende gelir."
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_panel._add_header(self, "Bot ekle")
	var row := _panel._add_row(self)
	_hero_option = _add_option(row)
	for hero: ArpgHeroData in HeroCatalog.get_all_heroes():
		_hero_option.add_item(hero.display_name)
		_hero_option.set_item_metadata(_hero_option.item_count - 1, hero.id)
	_behavior_option = _add_option(row)
	for behavior_name: String in AllyBot.BEHAVIOR_NAMES:
		_behavior_option.add_item(behavior_name)
	_hero_option.item_selected.connect(func(_index: int) -> void: _select_default_behavior())
	_select_default_behavior()
	_panel._add_button(row, "Ekle", _on_add_pressed, true)
	_build_level_slider()

	_panel._add_header(self, "Parti")
	_members = VBoxContainer.new()
	add_child(_members)
	_panel._add_button(self, "Bütün botları sil", _on_clear_pressed, true)

	_panel._add_header(self, "Kayıtlar")
	_panel._add_button(self, "Son iki kaydı karşılaştır", _on_compare_pressed)


## Yerelde çalışır: üye listesini tazeler.
func _process(delta: float) -> void:
	_refresh_timer -= delta
	if _refresh_timer > 0.0 or not is_visible_in_tree():
		return
	_refresh_timer = REFRESH_INTERVAL
	_level_slider.editable = multiplayer.is_server()
	var rows: PackedStringArray = []
	var players: Array[Player] = _map.get_all_players()
	for player: Player in players:
		rows.append(_describe(player))
	if "\n".join(rows) == _shown_members:
		_update_intents(players)
		return
	_shown_members = "\n".join(rows)
	for child: Node in _members.get_children():
		child.queue_free()
	_intent_labels.clear()
	for i: int in players.size():
		var row := _panel._add_row(_members)
		var label := Label.new()
		label.text = rows[i]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		if players[i].is_bot() and multiplayer.is_server():
			_panel._add_button(row, "Sil", _on_remove_pressed.bind(players[i].bot_id))
			_intent_labels[players[i]] = Label.new()
			_members.add_child(_intent_labels[players[i]])
	_update_intents(players)


## Botun o an ne yaptığı (issue #148). Bot sadece sunucuda düşündüğü için sadece host'ta görünür.
func _update_intents(players: Array[Player]) -> void:
	for player: Player in players:
		var bot: AllyBot = AllyBot.find(player)
		if bot != null and _intent_labels.has(player):
			_intent_labels[player].text = "    %s" % bot.intent


func _describe(player: Player) -> String:
	if player.arpg_hero_data == null:
		return "..."
	var kind: String = "oyuncu"
	if player.is_bot():
		# Davranış düğümü sadece sunucudadır.
		var bot: AllyBot = AllyBot.find(player)
		kind = "bot, %s" % AllyBot.BEHAVIOR_NAMES[bot.behavior] if bot != null else "bot"
	return "%s  sv %d  (%s)" % [player.arpg_hero_data.display_name, player.level, kind]


func _build_level_slider() -> void:
	var row := _panel._add_row(self)
	var label := Label.new()
	label.custom_minimum_size.x = 90.0
	row.add_child(label)
	_level_slider = HSlider.new()
	_level_slider.focus_mode = Control.FOCUS_NONE
	_level_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_level_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_level_slider.min_value = 1.0
	_level_slider.max_value = float(StatRules.get_rules().max_level)
	_level_slider.value_changed.connect(func(value: float) -> void: label.text = "Seviye %d" % int(value))
	_level_slider.value = 1.0
	label.text = "Seviye 1"
	row.add_child(_level_slider)


func _add_option(parent: Control) -> OptionButton:
	var option := OptionButton.new()
	option.focus_mode = Control.FOCUS_NONE
	parent.add_child(option)
	_panel._server_buttons.append(option)
	return option


func _select_default_behavior() -> void:
	_behavior_option.select(AllyBot.get_default_behavior(HeroCatalog.get_by_id(_hero_option.get_selected_metadata())))


# --- Düğmeler (bot işleri sunucuda) ---

func _on_preset_pressed(preset: Dictionary) -> void:
	_panel._show_status(PartyPresets.apply(_map, preset))


func _on_add_pressed() -> void:
	var bot: Player = _map.add_ally_bot(_hero_option.get_selected_metadata(), int(_level_slider.value),
		_behavior_option.selected as AllyBot.Behavior)
	_panel._show_status("%s botu eklendi." % bot.arpg_hero_data.display_name if bot != null
		else "Parti dolu (en fazla %d kişi)." % CombatTestMap.MAX_PARTY)


func _on_remove_pressed(bot_id: int) -> void:
	for player: Player in _map.get_all_players():
		if player.is_bot() and player.bot_id == bot_id:
			_map.remove_bot(player)


func _on_clear_pressed() -> void:
	_map.remove_all_bots()
	_panel._show_status("Botlar silindi.")


## Yerelde çalışır: kayıtlar bu bilgisayardadır.
func _on_compare_pressed() -> void:
	if _compare == null:
		_compare = RecordCompare.new()
		_panel.add_child(_compare)
	var error: String = _compare.open()
	if not error.is_empty():
		_panel._show_status(error)
