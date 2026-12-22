class_name MapSelectPanel
extends PanelContainer
## Ana menüde TEK OYUNCULU'ya basınca açılan panel: oynanacak harita seçilir.
## Haritayı MainMenu açar; bu panel sadece hangi haritanın seçildiğini bildirir.
## Görünüm MainMenu'nün temasından gelir (panel UILayer'ın altına eklenir).
##
## Yeni harita eklemek için MAPS listesine bir satır yaz.
##
## Ağ notu: tamamen yerel arayüzdür, ağ koduna dokunmaz.

## Bir haritaya basıldı.
signal map_selected(scene_path: String)
## GERİ veya Esc'e basıldı.
signal closed

## debug_only: harita sadece debug build'de listelenir (oyuncuya giden sürümde görünmez).
const MAPS: Array[Dictionary] = [
	{
		"title": "SEFER",
		"info": "Üç bölümlük hikâye seferi.",
		"path": "res://scenes/levels/campaign_act1.tscn",
		"debug_only": false,
	},
	{
		"title": "BÜYÜK HARİTA",
		"info": "Köprü, siviller ve goblin kampı. Yapım aşamasında.",
		"path": "res://scenes/maps/bridge_01.tscn",
		"debug_only": false,
	},
	{
		"title": "SAVAŞ TESTİ",
		"info": "Stat, feat ve yetenek ağacını deneme alanı.",
		"path": "res://scenes/maps/combat_test_01.tscn",
		"debug_only": true,
	},
]


func _ready() -> void:
	# Menü butonlarının olduğu sol tarafa yerleşir (KATIL paneliyle aynı yer).
	set_anchors_preset(Control.PRESET_LEFT_WIDE)
	offset_left = 70.0
	offset_top = 120.0
	offset_right = 520.0
	offset_bottom = -120.0

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	add_child(box)

	var title := Label.new()
	title.text = "HARİTA SEÇ"
	title.add_theme_font_size_override("font_size", 26)
	box.add_child(title)

	var first_button: Button = null
	for map: Dictionary in MAPS:
		if map["debug_only"] and not OS.is_debug_build():
			continue
		var button: Button = _add_button(box, map["title"])
		button.pressed.connect(map_selected.emit.bind(map["path"]))
		if first_button == null:
			first_button = button

		var info := Label.new()
		info.text = map["info"]
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_theme_font_size_override("font_size", 14)
		box.add_child(info)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 8)
	box.add_child(spacer)

	var back_button: Button = _add_button(box, "GERİ")
	back_button.pressed.connect(closed.emit)

	first_button.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


func _add_button(box: VBoxContainer, text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 46)
	box.add_child(button)
	# Menü temasında odak çerçevesi boş; klavyeyle seçilen de parlasın diye hover görünümü verilir.
	button.add_theme_stylebox_override("focus", button.get_theme_stylebox("hover"))
	# Fareyle üstüne gelmek de seçmek sayılır; böylece aynı anda tek buton parlar.
	button.mouse_entered.connect(button.grab_focus)
	return button
