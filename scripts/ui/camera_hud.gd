class_name CameraHud
extends CanvasLayer
## Sol alttaki kamera göstergesi: kilitli mi serbest mi. Tıklanınca kilidi değiştirir.
## Yanındaki dişli Ayarlar menüsünü açar. TopDownCamera kendisi ekler, haritaya koymak gerekmez.
##
## Ağ notu: tamamen yerel arayüzdür.

const LOCK_ICON: Texture2D = preload("res://assets/ui/icons/lock.svg")
const GEAR_ICON: Texture2D = preload("res://assets/ui/icons/gear.svg")
const COLOR_LOCKED := Color(1.0, 0.62, 0.18)
const COLOR_FREE := Color(0.72, 0.74, 0.8)
## Kenardan uzaklık. Kenar kaydırma payından büyük: düğmeye giderken kamera kaymasın.
const MARGIN: float = 26.0

var _camera: TopDownCamera
var _lock_button: Button


func setup(camera: TopDownCamera) -> void:
	_camera = camera


func _ready() -> void:
	# Oyun HUD'larının altında: tam ekran menüler bunu da örter.
	layer = 4
	var box := HBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.offset_left = MARGIN
	box.offset_bottom = -MARGIN
	add_child(box)

	_lock_button = _add_button(box, LOCK_ICON, _camera.toggle_camera_lock)
	_add_button(box, GEAR_ICON, func() -> void: SettingsMenu.open(get_tree())).tooltip_text = "Ayarlar"
	_camera.lock_changed.connect(_refresh)
	SettingsManager.changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	var locked: bool = _camera.is_camera_locked
	_lock_button.text = "Kamera: %s (%s)" % ["Kilitli" if locked else "Serbest", SettingsManager.get_key_text(&"toggle_camera_lock")]
	_lock_button.tooltip_text = "Serbest bırak" if locked else "Karaktere kilitle"
	_lock_button.modulate = COLOR_LOCKED if locked else COLOR_FREE


## Odak almaz (FOCUS_NONE), yoksa Space odaktaki düğmeye basardı.
func _add_button(parent: Control, icon: Texture2D, callback: Callable) -> Button:
	var button := Button.new()
	button.icon = icon
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(30.0, 30.0)
	button.add_theme_constant_override(&"icon_max_width", 16)
	button.add_theme_font_size_override(&"font_size", 13)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button
