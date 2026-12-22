class_name SettingsMenu
extends CanvasLayer
## Ayarlar menüsü: kamera tuşları, kenar kaydırma ve hızı, imleç ve mini harita boyutu, ses. Ana menüdeki dişli düğmesinden ve
## oyun içinde kamera göstergesinin yanındaki düğmeden açılır. Oyunu durdurmaz.
## Değerleri SettingsManager tutar ve kaydeder; değişiklik anında geçerlidir.
##
## Ağ notu: tamamen yerel arayüzdür.

const GROUP: StringName = &"settings_menu"
const COLOR_ACCENT := Color(1.0, 0.62, 0.18)
const COLOR_MUTED := Color(0.62, 0.63, 0.68)
const COLOR_ERROR := Color(1.0, 0.5, 0.42)

## Şu an yeni tuşu beklenen aksiyon. Boş: beklenmiyor.
var _listening: StringName = &""
var _key_buttons: Dictionary[StringName, Button] = {}
var _speed_label: Label
var _minimap_label: Label
var _status_label: Label


## Menüyü açar. Zaten açıksa bir şey yapmaz.
static func open(tree: SceneTree) -> void:
	if tree.get_first_node_in_group(GROUP) != null:
		return
	# En sona eklenir ki tuşları oyundan önce görsün (_unhandled_key_input sondan başa çalışır).
	var parent: Node = tree.current_scene if tree.current_scene != null else tree.root
	parent.add_child(SettingsMenu.new())


func _ready() -> void:
	layer = 50
	# Durdurma menüsünden (PauseMenu) açılınca da çalışsın.
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(GROUP)
	# Bu gruptaki bir ekran açıkken kamera kaymaz (TopDownCamera._is_menu_open).
	add_to_group("menus")
	_build_ui()
	_refresh_keys()


func close() -> void:
	queue_free()


## Tuş beklenirken basılan tuş, arayüze ve oyuna gitmeden burada yakalanır.
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if _listening != &"":
		get_viewport().set_input_as_handled()
		_finish_listening(key)
	elif key.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


## Menü açıkken tuşlar oyuna geçmez (yetenek atılmaz, ekran açılmaz).
func _unhandled_key_input(_event: InputEvent) -> void:
	get_viewport().set_input_as_handled()


# --- Tuş atama ---

func _start_listening(action: StringName) -> void:
	_listening = action
	_show_status("Vazgeçmek için Esc.")
	_refresh_keys()


func _finish_listening(key: InputEventKey) -> void:
	var action: StringName = _listening
	_listening = &""
	if key.is_action_pressed(&"ui_cancel"):
		_show_status("")
	else:
		var error: String = SettingsManager.rebind(action, key)
		_show_status(error if not error.is_empty() else "Kaydedildi.", not error.is_empty())
	_refresh_keys()


func _refresh_keys() -> void:
	for action: StringName in _key_buttons:
		_key_buttons[action].text = "Bir tuşa basın..." if action == _listening else SettingsManager.get_key_text(action)


func _show_status(text: String, is_error: bool = false) -> void:
	_status_label.text = text
	_status_label.add_theme_color_override(&"font_color", COLOR_ERROR if is_error else COLOR_MUTED)


func _on_speed_changed(value: float) -> void:
	SettingsManager.edge_pan_speed = value
	_refresh_speed()


func _refresh_speed() -> void:
	_speed_label.text = "%d m/sn" % roundi(SettingsManager.edge_pan_speed)


func _on_minimap_size_changed(value: float) -> void:
	SettingsManager.minimap_size = roundi(value)
	_refresh_minimap_size()


func _refresh_minimap_size() -> void:
	_minimap_label.text = "%d px" % SettingsManager.minimap_size


# --- Arayüz kurulumu ---

func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 460.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.07, 0.09, 0.97)
	style.border_color = Color(0.55, 0.42, 0.26)
	style.set_border_width_all(2)
	style.set_content_margin_all(18.0)
	panel.add_theme_stylebox_override(&"panel", style)
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 12)
	panel.add_child(box)

	var title := Label.new()
	title.text = "Ayarlar"
	title.add_theme_font_size_override(&"font_size", 20)
	title.add_theme_color_override(&"font_color", COLOR_ACCENT)
	box.add_child(title)

	for action: StringName in SettingsManager.REBINDABLE:
		var button := Button.new()
		button.custom_minimum_size.x = 180.0
		button.pressed.connect(_start_listening.bind(action))
		_add_row(box, SettingsManager.REBINDABLE[action] + " tuşu", button)
		_key_buttons[action] = button

	var edge_check := CheckButton.new()
	edge_check.button_pressed = SettingsManager.edge_pan_enabled
	edge_check.toggled.connect(func(pressed: bool) -> void: SettingsManager.edge_pan_enabled = pressed)
	_add_row(box, "Kenar kaydırma", edge_check)

	var speed_box := HBoxContainer.new()
	var slider := HSlider.new()
	slider.min_value = SettingsManager.MIN_PAN_SPEED
	slider.max_value = SettingsManager.MAX_PAN_SPEED
	slider.step = 1.0
	slider.value = SettingsManager.edge_pan_speed
	slider.custom_minimum_size.x = 150.0
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(_on_speed_changed)
	speed_box.add_child(slider)
	_speed_label = Label.new()
	_speed_label.custom_minimum_size.x = 70.0
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	speed_box.add_child(_speed_label)
	_add_row(box, "Kamera kaydırma hızı", speed_box)
	_refresh_speed()

	var size_option := OptionButton.new()
	size_option.custom_minimum_size.x = 180.0
	for size: int in SettingsManager.CURSOR_SIZES:
		size_option.add_item(SettingsManager.CURSOR_SIZES[size], size)
	size_option.select(size_option.get_item_index(SettingsManager.cursor_size))
	size_option.item_selected.connect(func(index: int) -> void: SettingsManager.cursor_size = size_option.get_item_id(index))
	_add_row(box, "İmleç boyutu", size_option)

	var minimap_box := HBoxContainer.new()
	var minimap_slider := HSlider.new()
	minimap_slider.min_value = SettingsManager.MIN_MINIMAP_SIZE
	minimap_slider.max_value = SettingsManager.MAX_MINIMAP_SIZE
	minimap_slider.step = 10.0
	minimap_slider.value = SettingsManager.minimap_size
	minimap_slider.custom_minimum_size.x = 150.0
	minimap_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	minimap_slider.tooltip_text = "Küçük pencerede alt panele binmesin diye harita bundan küçük çizilebilir."
	minimap_slider.value_changed.connect(_on_minimap_size_changed)
	minimap_box.add_child(minimap_slider)
	_minimap_label = Label.new()
	_minimap_label.custom_minimum_size.x = 70.0
	_minimap_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	minimap_box.add_child(_minimap_label)
	_add_row(box, "Mini harita boyutu", minimap_box)
	_refresh_minimap_size()

	var audio_title := Label.new()
	audio_title.text = "Ses"
	audio_title.add_theme_color_override(&"font_color", COLOR_ACCENT)
	box.add_child(audio_title)
	_add_volume_row(box, "Müzik Sesi", SettingsManager.music_volume, func(value: float) -> void: SettingsManager.music_volume = value)
	_add_volume_row(box, "Efekt Sesi (SFX)", SettingsManager.sfx_volume, func(value: float) -> void: SettingsManager.sfx_volume = value)

	_status_label = Label.new()
	box.add_child(_status_label)
	_show_status("")

	var close_button := Button.new()
	close_button.text = "Kapat (Esc)"
	close_button.pressed.connect(close)
	box.add_child(close_button)


## %0..%100 kaydırıcısı. on_changed 0..1 arası değeri alır.
func _add_volume_row(parent: Control, text: String, volume: float, on_changed: Callable) -> void:
	var volume_box := HBoxContainer.new()
	var slider := HSlider.new()
	slider.max_value = 100.0
	slider.value = roundf(volume * 100.0)
	slider.custom_minimum_size.x = 150.0
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	volume_box.add_child(slider)
	var percent_label := Label.new()
	percent_label.text = "%%%d" % int(slider.value)
	percent_label.custom_minimum_size.x = 70.0
	percent_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	volume_box.add_child(percent_label)
	slider.value_changed.connect(func(value: float) -> void:
		percent_label.text = "%%%d" % int(value)
		on_changed.call(value / 100.0))
	_add_row(parent, text, volume_box)


func _add_row(parent: Control, text: String, control: Control) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	row.add_child(control)
