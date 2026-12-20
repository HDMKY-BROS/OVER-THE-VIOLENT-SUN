class_name NewHeroScreen
extends CanvasLayer
## Hardcore'da ölen oyuncunun yeni karakter seçtiği basit liste (issue #85).
##
## Ağ notu: sadece görüntüdür, oyuncunun kendi bilgisayarında çalışır. Seçim hero_chosen ile
## MissionState'e, oradan sunucuya gider; seçeneği ve seviyeyi sunucu belirler ve yine kontrol eder.

signal hero_chosen(hero_id: String)

var _info_label: Label
var _buttons: VBoxContainer


func _ready() -> void:
	layer = 20
	var background := ColorRect.new()
	background.color = Color(0.04, 0.04, 0.06, 0.95)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 12)
	center.add_child(box)

	var title := Label.new()
	title.text = "Yeni karakterini seç"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override(&"font_size", 30)
	title.add_theme_color_override(&"font_color", Color(1.0, 0.62, 0.18))
	box.add_child(title)
	_info_label = Label.new()
	_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_info_label)
	_buttons = VBoxContainer.new()
	_buttons.add_theme_constant_override(&"separation", 8)
	box.add_child(_buttons)
	hide()


func open(hero_ids: Array, level: int) -> void:
	_info_label.text = "Seviye %d ile başlar. %s" % [level,
		"Seçince puan dağıtma ekranı açılır." if multiplayer.is_server() else "Puanları önerilen dağılımla gelir."]
	for button: Node in _buttons.get_children():
		button.queue_free()
	for hero_id: String in hero_ids:
		var hero: ArpgHeroData = HeroCatalog.get_by_net_id(hero_id)
		var button := Button.new()
		button.text = "%s  (%s)" % [hero.display_name, hero.stat_class.display_name]
		button.custom_minimum_size = Vector2(360.0, 46.0)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(hero_chosen.emit.bind(hero_id))
		_buttons.add_child(button)
	show()
