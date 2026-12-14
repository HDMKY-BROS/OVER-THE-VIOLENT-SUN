class_name CreditsScreen
extends Control
## Jenerik ekranı: ekip, oyunda kullanılan dış varlıklar ve lisansları.
##
## Yazılar scripts/ui/credits_list.gd dosyasındaki listeden gelir. Yeni bir varlık
## eklenince sadece o liste güncellenir, bu dosyaya ve sahneye dokunmak gerekmez.
## En alta Godot motorunun lisans metni eklenir (Godot'nun MIT lisansı bunu ister).
##
## Ana menü (MainMenu) açar. GERİ butonu ya da Esc ile kapanmak istediğinde
## closed sinyalini gönderir, kapatma işini menü yapar.
##
## Ağ notu: sadece görüntüdür, her bilgisayarda yerelde çalışır.

## GERİ butonuna ya da Esc'e basılınca gönderilir.
signal closed

const COLOR_SECTION := Color(1.0, 0.616, 0.18)
const COLOR_NAME := Color(0.925, 0.902, 0.863)
const COLOR_DETAIL := Color(0.62, 0.6, 0.64)
const SECTION_FONT_SIZE: int = 20
const NAME_FONT_SIZE: int = 17
const DETAIL_FONT_SIZE: int = 14
const LICENSE_FONT_SIZE: int = 12
## Bölüm başlığının üstündeki boşluk (piksel).
const SECTION_GAP: float = 18.0

@onready var _content: VBoxContainer = %Content
@onready var _back_button: Button = %BackButton


func _ready() -> void:
	_back_button.pressed.connect(closed.emit)
	_build_content()
	# Klavyeyle de dönülebilsin (Enter / boşluk).
	_back_button.grab_focus()


## Esc (ui_cancel) jeneriği kapatır.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


func _build_content() -> void:
	var first: bool = true
	for section: Dictionary in CreditsList.SECTIONS:
		_add_label(String(section.get("title", "")), SECTION_FONT_SIZE, COLOR_SECTION, 0.0 if first else SECTION_GAP)
		first = false
		for entry: Array in section.get("entries", []):
			_add_label(String(entry[0]), NAME_FONT_SIZE, COLOR_NAME, 4.0)
			var detail: String = String(entry[1]) if entry.size() > 1 else ""
			if not detail.is_empty():
				_add_label(detail, DETAIL_FONT_SIZE, COLOR_DETAIL, 0.0)

	_add_label("Godot Engine (godotengine.org), MIT lisansı", SECTION_FONT_SIZE, COLOR_SECTION, SECTION_GAP)
	_add_label(Engine.get_license_text(), LICENSE_FONT_SIZE, COLOR_DETAIL, 4.0)


## Listeye bir satır ekler. space_before > 0 ise üstüne o kadar boşluk bırakır.
func _add_label(text: String, font_size: int, color: Color, space_before: float) -> void:
	if space_before > 0.0:
		var spacer := Control.new()
		spacer.custom_minimum_size = Vector2(0.0, space_before)
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_content.add_child(spacer)

	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	_content.add_child(label)
