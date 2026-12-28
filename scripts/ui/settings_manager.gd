extends Node
## Oyuncunun ayarları (autoload: SettingsManager). user://settings.cfg dosyasına kaydedilir,
## oyun açılınca yüklenir. Ayarları SettingsMenu değiştirir, kamera (TopDownCamera) buradan okur.
##
## Yeni bir tuş atanabilir yapmak için REBINDABLE listesine ekle.
##
## Ağ notu: ayarlar her bilgisayarın kendisinindir, ağdan gönderilmez.

## Bir ayar ya da tuş değişti.
signal changed

const SECTION_CAMERA: String = "camera"
const SECTION_KEYS: String = "keys"
const SECTION_CURSOR: String = "cursor"
const SECTION_AUDIO: String = "audio"
const SECTION_UI: String = "ui"
const MIN_PAN_SPEED: float = 5.0
const MAX_PAN_SPEED: float = 60.0
const MIN_MINIMAP_SIZE: int = 130
const MAX_MINIMAP_SIZE: int = 300
## Bu ses seviyesinin altı kapalı sayılır.
const MUTE_THRESHOLD: float = 0.001

## İmleç boyutları: piksel -> menüde görünen ad.
const CURSOR_SIZES: Dictionary[int, String] = {32: "Küçük (32 px)", 48: "Orta (48 px)", 64: "Büyük (64 px)"}

## Menüden değiştirilebilen tuşlar: aksiyon -> menüde görünen ad.
const REBINDABLE: Dictionary[StringName, String] = {
	&"toggle_camera_lock": "Kamera kilidi",
	&"center_on_hero": "Karaktere odaklan",
}
## InputMap'te olmayan ama kodda sabit kullanılan tuşlar (Esc ve test tuşları).
const RESERVED_KEYS: Array[Key] = [KEY_ESCAPE, KEY_F2, KEY_F3, KEY_F4, KEY_J, KEY_K, KEY_L]

var file_path: String = "user://settings.cfg"

## Kamera kahramana kilitli mi? Son seçim hatırlanır, ilk açılışta serbesttir.
var camera_locked: bool = false:
	set(value):
		camera_locked = value
		_on_changed()
var edge_pan_enabled: bool = true:
	set(value):
		edge_pan_enabled = value
		_on_changed()
## Metre / saniye.
var edge_pan_speed: float = 18.0:
	set(value):
		edge_pan_speed = clampf(value, MIN_PAN_SPEED, MAX_PAN_SPEED)
		_on_changed()
## CURSOR_SIZES içinden bir değer.
var cursor_size: int = 48:
	set(value):
		if not value in CURSOR_SIZES:
			return
		cursor_size = value
		_on_changed()
## Mini haritanın kenarı, ekran pikseli. MobaMinimap okur.
var minimap_size: int = 190:
	set(value):
		minimap_size = clampi(value, MIN_MINIMAP_SIZE, MAX_MINIMAP_SIZE)
		_on_changed()
## Müzik ve efekt sesi: 0 kapalı, 1 tam. Kanallara _apply_volumes uygular, çalan ses de hemen değişir.
var music_volume: float = 0.8:
	set(value):
		music_volume = clampf(value, 0.0, 1.0)
		_on_changed()
var sfx_volume: float = 0.85:
	set(value):
		sfx_volume = clampf(value, 0.0, 1.0)
		_on_changed()

var _is_loading: bool = false


func _ready() -> void:
	# Tuş çakışması kontrolü oyunun bütün tuşlarını görsün.
	GameInput.ensure_actions()
	changed.connect(_apply_volumes)
	load_settings()
	_apply_volumes()


# --- Kayıt ---

func load_settings() -> void:
	var file := ConfigFile.new()
	if file.load(file_path) != OK:
		return  # İlk açılış: varsayılanlar.
	# Dosya elle değiştirilmiş olabilir: türü yanlış olan değer atlanır.
	_is_loading = true
	var locked: Variant = file.get_value(SECTION_CAMERA, "locked", camera_locked)
	if locked is bool:
		camera_locked = locked
	var enabled: Variant = file.get_value(SECTION_CAMERA, "edge_pan_enabled", edge_pan_enabled)
	if enabled is bool:
		edge_pan_enabled = enabled
	var speed: Variant = file.get_value(SECTION_CAMERA, "edge_pan_speed", edge_pan_speed)
	if speed is float or speed is int:
		edge_pan_speed = speed
	var size: Variant = file.get_value(SECTION_CURSOR, "size", cursor_size)
	if size is int:
		cursor_size = size
	var map_size: Variant = file.get_value(SECTION_UI, "minimap_size", minimap_size)
	if map_size is int or map_size is float:
		minimap_size = int(map_size)
	var music: Variant = file.get_value(SECTION_AUDIO, "music_volume", music_volume)
	if music is float or music is int:
		music_volume = music
	var sfx: Variant = file.get_value(SECTION_AUDIO, "sfx_volume", sfx_volume)
	if sfx is float or sfx is int:
		sfx_volume = sfx
	for action: StringName in REBINDABLE:
		var key: Variant = file.get_value(SECTION_KEYS, action, 0)
		if key is int and key > 0 and not key in RESERVED_KEYS:
			_set_key(action, key)
	_is_loading = false
	changed.emit()


func save_settings() -> void:
	var file := ConfigFile.new()
	file.set_value(SECTION_CAMERA, "locked", camera_locked)
	file.set_value(SECTION_CAMERA, "edge_pan_enabled", edge_pan_enabled)
	file.set_value(SECTION_CAMERA, "edge_pan_speed", edge_pan_speed)
	file.set_value(SECTION_CURSOR, "size", cursor_size)
	file.set_value(SECTION_UI, "minimap_size", minimap_size)
	file.set_value(SECTION_AUDIO, "music_volume", music_volume)
	file.set_value(SECTION_AUDIO, "sfx_volume", sfx_volume)
	for action: StringName in REBINDABLE:
		file.set_value(SECTION_KEYS, action, int(get_key(action)))
	var error: Error = file.save(file_path)
	if error != OK:
		push_warning("SettingsManager: ayarlar kaydedilemedi: " + error_string(error))


func _on_changed() -> void:
	if _is_loading:
		return
	save_settings()
	changed.emit()


# --- Ses ---

## Seviye sadece kanala uygulanır, seslerin kendisine değil (iki kez kısılmasın).
func _apply_volumes() -> void:
	_set_bus_volume(SfxLibrary.MUSIC_BUS, music_volume)
	for bus: StringName in SfxLibrary.SFX_BUSES:
		_set_bus_volume(bus, sfx_volume)


func _set_bus_volume(bus: StringName, volume: float) -> void:
	var index: int = AudioServer.get_bus_index(bus)
	if index < 0:
		push_error("SettingsManager: ses kanalı yok: " + bus)
		return
	AudioServer.set_bus_mute(index, volume <= MUTE_THRESHOLD)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(volume, MUTE_THRESHOLD)))


# --- Tuşlar ---

## Aksiyonun ilk tuşu (fiziksel konum). Yoksa KEY_NONE.
func get_key(action: StringName) -> Key:
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventKey:
			return _get_physical_key(event)
	return KEY_NONE


## Tuşun bu klavyedeki adı, ör. "Y" ya da "Space".
func get_key_text(action: StringName) -> String:
	return _describe(get_key(action))


## Yeni tuşu atar ve kaydeder. Sorun yoksa boş yazı, varsa oyuncuya gösterilecek açıklama döner.
func rebind(action: StringName, event: InputEventKey) -> String:
	var key: Key = _get_physical_key(event)
	if key == KEY_NONE:
		return "Bu tuş kullanılamıyor."
	if key in RESERVED_KEYS or _is_used_elsewhere(action, key):
		return "%s tuşu başka bir işte kullanılıyor." % _describe(key)
	_set_key(action, key)
	_on_changed()
	return ""


## ui_ ile başlayanlar menü gezinme tuşlarıdır (Space, Enter), oyun içinde çakışmaz.
func _is_used_elsewhere(action: StringName, key: Key) -> bool:
	for other: StringName in InputMap.get_actions():
		if other == action or other.begins_with("ui_"):
			continue
		for event: InputEvent in InputMap.action_get_events(other):
			if event is InputEventKey and _get_physical_key(event) == key:
				return true
	return false


## Aksiyonun ilk tuşunu değiştirir. Varsa yedek tuş (F1: karaktere odaklan) kalır.
func _set_key(action: StringName, key: Key) -> void:
	var events: Array[InputEvent] = InputMap.action_get_events(action)
	InputMap.action_erase_events(action)
	var new_event := InputEventKey.new()
	new_event.physical_keycode = key
	InputMap.action_add_event(action, new_event)
	for event: InputEvent in events.slice(1):
		InputMap.action_add_event(action, event)


func _get_physical_key(event: InputEventKey) -> Key:
	return event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode


func _describe(key: Key) -> String:
	var label: Key = KEY_NONE
	if DisplayServer.get_name() != "headless":
		label = DisplayServer.keyboard_get_label_from_physical(key)
	return OS.get_keycode_string(label if label != KEY_NONE else key)
