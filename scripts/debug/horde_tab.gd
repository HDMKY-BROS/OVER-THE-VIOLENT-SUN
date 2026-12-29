class_name HordeTab
extends VBoxContainer
## F2 panelinin "Horde" sekmesi (issue #86). Ayarları HordeDirector'a yazar, kendisi oyun kuralı bilmez.
## Panel (CombatDebugPanel) düğme yardımcıları için kullanılır.
##
## Ağ notu: HordeDirector sadece sunucuda çalışır; co-op istemcisinde düğmeler ve kaydırıcılar kapalıdır.

const DIRECTION_COUNTS: PackedInt32Array = [1, 2, 4]
const LEVEL_MODE_NAMES: PackedStringArray = ["Oyuncuya eşit", "Sabit", "Oyuncu ±"]
const REFRESH_INTERVAL: float = 0.25
const PANEL_WIDTH: float = 430.0
## Panelin sekme dışında kalan yüksekliği (başlık, sekme adları, durum yazısı).
const PANEL_MARGIN: float = 150.0

var _panel: CombatDebugPanel
var _director: HordeDirector
## Hayatta kalma modu, haritada yoksa null.
var _survival: SurvivalRun
## Ölçümler, yoksa null.
var _metrics: TestMetrics
var _waves: Array[HordeWave] = []
var _wave_option: OptionButton
var _run_button: Button
var _survival_button: Button
## SurvivalRun.Mode sırasıyla. Deneme sürerken kapalıdır.
var _mode_buttons: Array[Button] = []
var _level_slider: HSlider
var _type_option: OptionButton
var _behavior_option: OptionButton
var _state_label: Label
var _box_button: Button
var _record_label: Label
var _sliders: Array[HSlider] = []
var _refresh_timer: float = 0.0


func setup(panel: CombatDebugPanel, director: HordeDirector) -> void:
	_panel = panel
	_director = director
	_survival = panel.get_tree().get_first_node_in_group(SurvivalRun.GROUP) as SurvivalRun
	_metrics = panel.get_tree().get_first_node_in_group(TestMetrics.GROUP) as TestMetrics
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override(&"separation", 3)
	_build_wave_controls()
	if _metrics != null:
		_build_metrics_controls()
	_build_sliders()
	_build_level_controls()
	_build_behavior_controls()


## Yerelde çalışır: durum yazısını ve düğme adlarını tazeler.
func _process(delta: float) -> void:
	_refresh_timer -= delta
	if _refresh_timer > 0.0 or not is_visible_in_tree():
		return
	_refresh_timer = REFRESH_INTERVAL
	# Küçük pencerede sekme ekrandan taşmasın, kalanı tekerlekle kaydırılır.
	(get_parent() as Control).custom_minimum_size.y = minf(get_combined_minimum_size().y, get_viewport_rect().size.y - PANEL_MARGIN)
	if _metrics != null:
		_box_button.set_pressed_no_signal(_metrics.box.visible)
		_record_label.text = _metrics.last_record
		_record_label.visible = not _metrics.last_record.is_empty()
	var is_server: bool = multiplayer.is_server()
	for slider: HSlider in _sliders:
		slider.editable = is_server
	for button: Button in _mode_buttons:
		button.disabled = not is_server or _survival.is_active()
	_level_slider.editable = is_server and _director.level_mode != HordeDirector.LevelMode.EQUAL
	if not is_server:
		_state_label.text = "Dalgaları host yönetir."
		return
	_run_button.text = "Durdur" if _director.is_running else ("Devam" if _director.wave_number > 0 else "Başlat")
	if _survival != null:
		_survival_button.set_pressed_no_signal(_survival.is_active())
	var lines: PackedStringArray = ["Dalga %d   Yaşayan %d   Bekleyen %d" % [
		_director.wave_number, _director.get_alive_count(), _director.get_queue_size()]]
	lines.append("Düşman seviyesi %d   Oyuncu sayısı %d" % [_director.get_wave_enemy_level(), _director.get_player_count()])
	if _director.is_survival:
		lines.append("Hayatta kalma sürüyor: %s" % SurvivalRun.MODE_NAMES[_survival.mode])
		lines.append("Aşağıdaki ayarlardan sadece sanal oyuncu geçerli.")
	elif _director.is_running:
		lines.append("Sonraki dalga: %d sn" % ceili(_director.get_seconds_to_next_wave()))
	_state_label.text = "\n".join(lines)


func _build_wave_controls() -> void:
	_panel._add_header(self, "Hazır dalga")
	_waves = HordeWave.load_all()
	_wave_option = _add_option()
	for wave: HordeWave in _waves:
		_wave_option.add_item(wave.display_name)
		_wave_option.set_item_tooltip(_wave_option.item_count - 1, wave.description)
	_wave_option.item_selected.connect(func(index: int) -> void: _director.selected_wave = _waves[index])
	if not _waves.is_empty():
		_director.selected_wave = _waves[0]
	var row := _panel._add_row(self)
	_panel._add_button(row, "Dalgayı şimdi gönder", func() -> void:
		if not _warn_if_survival():
			_director.send_wave(), true)
	_run_button = _panel._add_button(row, "Başlat", func() -> void:
		if not _warn_if_survival():
			_director.set_running(not _director.is_running), true)
	_run_button.tooltip_text = "Dalgalar, dalga aralığında bir kendiliğinden gelir."
	row = _panel._add_row(self)
	var style_label := Label.new()
	style_label.text = "Dalga tarzı"
	row.add_child(style_label)
	var style_option: OptionButton = _add_option(row)
	style_option.tooltip_text = "Sonraki dalgadan itibaren geçerli. Hayatta kalmayı etkilemez.\nKoordineli: Şef ve Gazi'lerin çevresinde takımlar. Lider yoksa dalga kaotik gelir."
	for style_name: String in PackedStringArray(["Dalganın kendi tarzı"]) + HordeWave.STYLE_NAMES:
		style_option.add_item(style_name)
	style_option.item_selected.connect(func(index: int) -> void: _director.style_override = index - 1)
	if _survival != null:
		row = _panel._add_row(self)
		_survival_button = _panel._add_button(row, "Hayatta kalma modu", _on_survival_toggled, true, true)
		_survival_button.tooltip_text = "Seviye 1'den, boş yapıyla başlar. Bitince eski yapın geri gelir.\nAşağıdaki kaydırıcılar bu modu etkilemez."
		_panel._add_button(row, "En iyi denemeler", _survival.card.show_scores)
		_build_mode_choice()
	_state_label = Label.new()
	_state_label.add_theme_color_override(&"font_color", Color(1.0, 0.95, 0.6))
	add_child(_state_label)


## Hayatta kalmanın iki modu (issue #147). Panelin sunucu düğmelerine eklenmez: panel onları her tazelemede
## açar, bunlar ise deneme sürerken kapalı kalmalı (_process).
func _build_mode_choice() -> void:
	var row := _panel._add_row(self)
	var group := ButtonGroup.new()
	var tooltips: PackedStringArray = [
		"Düşmanlar dalgayla güçlenir. Kuşatma kapalı.\nZorluk: survival_curve.tres",
		"Sadece goblinler. Canları ve hasarları hiç değişmez, sayıları ve karışımları büyür. Kuşatma açık.\nZorluk: threat_budget.tres",
	]
	for i: int in SurvivalRun.MODE_NAMES.size():
		var button: Button = _panel._add_button(row, SurvivalRun.MODE_NAMES[i],
			func() -> void: _survival.selected_mode = i as SurvivalRun.Mode)
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = i == _survival.selected_mode
		button.tooltip_text = tooltips[i]
		_mode_buttons.append(button)


func _build_metrics_controls() -> void:
	_panel._add_header(self, "Ölçüm ve kayıt")
	var row := _panel._add_row(self)
	_box_button = _panel._add_button(row, "Ölçüm kutusu (F4)", func(on: bool) -> void: _metrics.box.visible = on, false, true)
	var lines: Button = _panel._add_button(row, "Hedef çizgileri", func(on: bool) -> void: _metrics.lines.is_enabled = on, true, true)
	lines.tooltip_text = "Mavi: ön cephe. Kırmızı: arka sıra. Sarı: yerdeki oyuncu. Mor: başka düşman ya da sivil."
	row = _panel._add_row(self)
	_panel._add_button(row, "Bitir ve kaydet", _on_record_pressed, true)
	var restart: Button = _panel._add_button(row, "Sıfırla", _metrics.start, true)
	restart.tooltip_text = "Ölçümü baştan başlatır. Süren deneme kaydedilmez."
	_panel._add_button(row, "Kayıt klasörünü aç", TestRecord.open_folder, true)
	_record_label = Label.new()
	_record_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_record_label.add_theme_font_size_override(&"font_size", 12)
	add_child(_record_label)


func _build_sliders() -> void:
	_panel._add_header(self, "Dalga ayarları")
	_add_slider("Düşman hızı", 0.25, 3.0, 0.05, 1.0, "x%.2f", func(v: float) -> void: _director.speed_multiplier = v)
	_add_slider("Düşman canı", 0.25, 5.0, 0.05, 1.0, "x%.2f", func(v: float) -> void: _director.health_multiplier = v)
	_add_slider("Düşman hasarı", 0.0, 5.0, 0.05, 1.0, "x%.2f", func(v: float) -> void: _director.damage_multiplier = v)
	_add_slider("Dalga aralığı", 5.0, 90.0, 1.0, _director.wave_interval, "%d sn", func(v: float) -> void: _director.wave_interval = v)
	_add_slider("Dalga sayısı", 1.0, 100.0, 1.0, _director.wave_size, "%d", func(v: float) -> void: _director.wave_size = int(v))
	_add_slider("En fazla düşman", 5.0, 150.0, 5.0, _director.max_alive, "%d", func(v: float) -> void: _director.max_alive = int(v))
	var labels: PackedStringArray = []
	for count: int in DIRECTION_COUNTS:
		labels.append("%d yön" % count)
	_add_choice(labels, DIRECTION_COUNTS.find(_director.direction_count), func(i: int) -> void: _director.direction_count = DIRECTION_COUNTS[i])


func _build_level_controls() -> void:
	_panel._add_header(self, "Düşman seviyesi ve parti")
	_add_choice(LEVEL_MODE_NAMES, _director.level_mode, _on_level_mode_selected)
	_level_slider = _add_slider("Seviye", 1.0, HordeDirector.MAX_LEVEL, 1.0, 1.0, "%d", _on_level_changed)
	_sliders.erase(_level_slider)
	_add_slider("Sanal oyuncu", 1.0, HordeDirector.MAX_VIRTUAL_PLAYERS, 1.0, 1.0, "%d",
		func(v: float) -> void: _director.virtual_players = int(v))
	var war: Button = _panel._add_button(self, "Taraf savaşı", _on_faction_war_toggled, true, true)
	war.tooltip_text = "Açıkken goblinler ve güneş yaratıkları birbirine de saldırır."
	var siege: Button = _panel._add_button(self, "Kuşatma", func(on: bool) -> void: _director.siege_enabled = on, true, true)
	siege.set_pressed_no_signal(_director.siege_enabled)
	siege.tooltip_text = "Bir kahramanın dibinde 3 ya da daha çok düşman varsa yakın dövüşte daha isabetli vururlar.\nHayatta kalmada bu düğme geçmez: eski eğride kapalı, tehdit bütçesinde açıktır."


func _build_behavior_controls() -> void:
	_panel._add_header(self, "Davranış değiştir")
	var row := _panel._add_row(self)
	_type_option = _add_option(row)
	for id: String in _panel.archetype_ids:
		_type_option.add_item(id)
	_behavior_option = _add_option(row)
	_type_option.item_selected.connect(func(_index: int) -> void: _refresh_behavior_option())
	_behavior_option.item_selected.connect(_on_behavior_selected)
	_refresh_behavior_option()


# --- Olaylar ---

func _on_record_pressed() -> void:
	if not _metrics.finish("manual"):
		_panel._show_status("Süren bir deneme yok.")


func _on_survival_toggled(pressed: bool) -> void:
	if pressed:
		var error: String = _survival.start()
		_panel._show_status(error if not error.is_empty() else "Deneme başladı.")
	else:
		_survival.finish("survival_stopped")


## Hayatta kalma sürerken elle dalga gönderilmez. Sürüyorsa söyler ve true döner.
func _warn_if_survival() -> bool:
	if _director.is_survival:
		_panel._show_status("Hayatta kalma sürerken elle dalga gönderilmez. Önce modu durdur.")
	return _director.is_survival


func _on_level_mode_selected(mode: int) -> void:
	_director.level_mode = mode as HordeDirector.LevelMode
	var is_offset: bool = _director.level_mode == HordeDirector.LevelMode.OFFSET
	# Önce sınırlar: değer sınır dışına düşerse kaydırıcı kendisi düzeltir.
	_level_slider.min_value = -10.0 if is_offset else 1.0
	_level_slider.max_value = 10.0 if is_offset else float(HordeDirector.MAX_LEVEL)
	_level_slider.value = float(_director.level_offset if is_offset else _director.fixed_level)


func _on_level_changed(value: float) -> void:
	match _director.level_mode:
		HordeDirector.LevelMode.FIXED:
			_director.fixed_level = int(value)
		HordeDirector.LevelMode.OFFSET:
			_director.level_offset = int(value)


func _on_faction_war_toggled(pressed: bool) -> void:
	_director.faction_war = pressed
	_director.apply_settings()


func _on_behavior_selected(index: int) -> void:
	var profile_id: StringName = _behavior_option.get_item_metadata(index)
	var archetype_id: String = _panel.archetype_ids[_type_option.selected]
	_director.set_behavior_override(archetype_id, profile_id)
	_panel._show_status("%s: %s" % [archetype_id, _behavior_option.get_item_text(index)])


## Seçili tipin varsayılanını ve şu anki profilini gösterir.
func _refresh_behavior_option() -> void:
	var archetype_id: String = _panel.archetype_ids[_type_option.selected]
	var default_id: StringName = _director.get_default_behavior_id(archetype_id)
	_behavior_option.clear()
	_behavior_option.add_item("Varsayılan (%s)" % BehaviorCatalog.NAMES.get(default_id, "eski"))
	_behavior_option.set_item_metadata(0, &"")
	for profile_id: StringName in BehaviorCatalog.NAMES:
		_behavior_option.add_item(BehaviorCatalog.NAMES[profile_id])
		_behavior_option.set_item_metadata(_behavior_option.item_count - 1, profile_id)
		if _director.behavior_overrides.get(archetype_id, &"") == profile_id:
			_behavior_option.select(_behavior_option.item_count - 1)


# --- Arayüz yardımcıları ---

func _add_option(parent: Control = self) -> OptionButton:
	var option := OptionButton.new()
	option.focus_mode = Control.FOCUS_NONE
	parent.add_child(option)
	_panel._server_buttons.append(option)
	return option


## Yalnız biri basılı kalan düğme sırası. callback(index).
func _add_choice(labels: PackedStringArray, selected: int, callback: Callable) -> void:
	var row := _panel._add_row(self)
	var group := ButtonGroup.new()
	for i: int in labels.size():
		var button: Button = _panel._add_button(row, labels[i], func() -> void:
			callback.call(i)
			_director.apply_settings(), true)
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = i == selected


## Adı, kaydırıcısı ve değeri olan satır. Değer değişince callback çağrılır ve yaşayan düşmanlar güncellenir.
func _add_slider(text: String, from: float, to: float, step: float, value: float, format: String, callback: Callable) -> HSlider:
	var row := _panel._add_row(self)
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = 118.0
	row.add_child(label)
	var slider := HSlider.new()
	slider.focus_mode = Control.FOCUS_NONE
	slider.scrollable = false  # Tekerlek sekmeyi kaydırsın, değeri değiştirmesin.
	slider.custom_minimum_size.x = 130.0
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.min_value = from
	slider.max_value = to
	slider.step = step
	slider.value = value
	row.add_child(slider)
	var value_label := Label.new()
	value_label.custom_minimum_size.x = 48.0
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.text = format % value
	row.add_child(value_label)
	slider.value_changed.connect(func(new_value: float) -> void:
		value_label.text = format % new_value
		callback.call(new_value)
		_director.apply_settings())
	_sliders.append(slider)
	return slider
