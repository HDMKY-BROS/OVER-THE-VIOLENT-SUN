class_name CoopJoinPanel
extends PanelContainer
## Ana menüde KATIL'a basınca açılan panel: host'un IP adresi yazılır, BAĞLAN'a basılır.
## Bağlantının kendisini MainMenu kurar; bu panel sadece adres alır ve durumu gösterir.
## Görünüm MainMenu'nün temasından gelir (panel UILayer'ın altına eklenir).
##
## Ağ notu: tamamen yerel arayüzdür, ağ koduna dokunmaz.

## BAĞLAN'a basıldı. Adres boşsa "127.0.0.1" gönderilir.
signal join_requested(address: String)
## GERİ veya Esc'e basıldı.
signal closed

const DEFAULT_ADDRESS: String = "127.0.0.1"
const COLOR_ERROR := Color(1.0, 0.45, 0.35)
const COLOR_INFO := Color(0.925, 0.902, 0.863)

var _address_edit: LineEdit
var _connect_button: Button
var _back_button: Button
var _status_label: Label


func _ready() -> void:
	# Menü butonlarının olduğu sol tarafa yerleşir (jenerik paneliyle aynı yer).
	set_anchors_preset(Control.PRESET_LEFT_WIDE)
	offset_left = 70.0
	offset_top = 200.0
	offset_right = 520.0
	offset_bottom = -200.0

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	add_child(box)

	var title := Label.new()
	title.text = "CO-OP'A KATIL"
	title.add_theme_font_size_override("font_size", 26)
	box.add_child(title)

	var hint := Label.new()
	hint.text = "Host'un IP adresini yaz. Aynı bilgisayarda deniyorsan 127.0.0.1 kalsın."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)

	_address_edit = LineEdit.new()
	_address_edit.text = DEFAULT_ADDRESS
	_address_edit.placeholder_text = DEFAULT_ADDRESS
	_address_edit.custom_minimum_size = Vector2(0, 42)
	_address_edit.text_submitted.connect(func(_text: String) -> void: _on_connect_pressed())
	box.add_child(_address_edit)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	box.add_child(buttons)

	_connect_button = Button.new()
	_connect_button.text = "BAĞLAN"
	_connect_button.custom_minimum_size = Vector2(0, 46)
	_connect_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_connect_button.pressed.connect(_on_connect_pressed)
	buttons.add_child(_connect_button)

	_back_button = Button.new()
	_back_button.text = "GERİ"
	_back_button.custom_minimum_size = Vector2(0, 46)
	_back_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_back_button.pressed.connect(closed.emit)
	buttons.add_child(_back_button)

	_status_label = Label.new()
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status_label)

	_address_edit.grab_focus()
	_address_edit.select_all()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


## Durum yazısı. is_error true ise kırmızımsı gösterilir.
func set_status(text: String, is_error: bool = false) -> void:
	_status_label.text = text
	_status_label.add_theme_color_override("font_color", COLOR_ERROR if is_error else COLOR_INFO)


## Bağlanırken adres ve BAĞLAN kilitlenir; GERİ açık kalır (bağlanmayı iptal eder).
func set_busy(busy: bool) -> void:
	_address_edit.editable = not busy
	_connect_button.disabled = busy


func _on_connect_pressed() -> void:
	if _connect_button.disabled:
		return
	var address: String = _address_edit.text.strip_edges()
	if address.is_empty():
		address = DEFAULT_ADDRESS
	join_requested.emit(address)
