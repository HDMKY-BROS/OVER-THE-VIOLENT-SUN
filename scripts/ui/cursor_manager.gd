extends Node
## Oyunun fare imleci (autoload: CursorManager). Duruma göre imleci değiştirir.
##
## Oyun kodu sadece haber verir: set_attack_move_mode, set_skill_target_mode, set_camera_pan,
## set_enemy_hovered. Hangi imlecin görüneceğini buradaki öncelik sırası seçer.
## İmleç donanım imlecidir (Input.set_custom_mouse_cursor), fareyi gecikmesiz izler.
##
## Kendi çizimini kullanmak için CURSOR_DIR klasörüne FILES'taki adla kare bir PNG koy.
## Dosya yoksa aşağıdaki SVG çizilir. Boyut SettingsManager.cursor_size'dan gelir.
##
## Ağ notu: sadece görüntüdür, her bilgisayarda yerelde çalışır.

## Öncelik sırasıyla. UI_HOVER, DEFAULT ile aynı oku gösterir ama 3D ışın sorgusunu durdurur.
enum CursorState { CAMERA_PAN, UI_HOVER, ATTACK_MOVE, SKILL_TARGET, ENEMY_HOVER, DEFAULT }

const CURSOR_DIR: String = "res://assets/ui/cursors/"
const FILES: Dictionary[CursorState, String] = {
	CursorState.DEFAULT: "cursor_default.png",
	CursorState.ENEMY_HOVER: "cursor_enemy.png",
	CursorState.ATTACK_MOVE: "cursor_attack_move.png",
	CursorState.SKILL_TARGET: "cursor_skill.png",
	CursorState.CAMERA_PAN: "cursor_pan.png",
}
## SVG'lerin çizildiği kare. Tıklama noktaları da bu ölçüdedir.
const DESIGN_SIZE: float = 48.0
const ARROW_HOTSPOT := Vector2(3.0, 3.0)
const CENTER_HOTSPOT := Vector2(24.0, 24.0)

const ARROW_PATH: String = "M3 3 L3 36 L11.5 28.5 L17.5 42.5 L24.5 39.5 L18.5 26 L30 25.5 Z"
const ARROW_SVG: String = """
<path d="M5 6 L5 39 L13.5 31.5 L19.5 45.5 L26.5 42.5 L20.5 29 L32 28.5 Z" fill="#000000" fill-opacity="0.35"/>
<path d="{path}" fill="#0A0A0D" stroke="#0A0A0D" stroke-width="4" stroke-linejoin="round"/>
<path d="{path}" fill="{dark}"/>
<path d="M3 3 L3 36 L11.5 28.5 L14.5 27.2 Z" fill="{light}"/>
<path d="{path}" fill="none" stroke="{edge}" stroke-width="1.8" stroke-linejoin="miter"/>
<path d="M5 8 L5 17 L11 14 Z" fill="{accent}"/>
"""
const ATTACK_SVG: String = """
<g fill="#0A0A0D" stroke="#0A0A0D" stroke-width="4" stroke-linejoin="round">
<path d="M24 18 L19.5 4 L28.5 4 Z"/><path d="M24 30 L19.5 44 L28.5 44 Z"/>
<path d="M18 24 L4 19.5 L4 28.5 Z"/><path d="M30 24 L44 19.5 L44 28.5 Z"/></g>
<circle cx="24" cy="24" r="13" fill="none" stroke="#0A0A0D" stroke-width="4.5"/>
<circle cx="24" cy="24" r="13" fill="none" stroke="#8C6B43" stroke-width="1.8"/>
<g fill="#E04628" stroke="#FF9A6B" stroke-width="1">
<path d="M24 18 L19.5 4 L28.5 4 Z"/><path d="M24 30 L19.5 44 L28.5 44 Z"/>
<path d="M18 24 L4 19.5 L4 28.5 Z"/><path d="M30 24 L44 19.5 L44 28.5 Z"/></g>
<circle cx="24" cy="24" r="2.8" fill="#0A0A0D"/><circle cx="24" cy="24" r="1.6" fill="#FFC09A"/>
"""
const SKILL_SVG: String = """
<g fill="none" stroke="#0A0A0D" stroke-width="5">
<circle cx="24" cy="24" r="17"/><circle cx="24" cy="24" r="8.5"/>
<path d="M24 2 V12 M24 36 V46 M2 24 H12 M36 24 H46"/></g>
<circle cx="24" cy="24" r="17" fill="none" stroke="#7EE8FA" stroke-width="2.2"/>
<circle cx="24" cy="24" r="8.5" fill="none" stroke="#D9B36C" stroke-width="1.5"/>
<path d="M24 3 V12 M24 36 V45 M3 24 H12 M36 24 H45" stroke="#D9B36C" stroke-width="2.2"/>
<circle cx="24" cy="24" r="2.8" fill="#0A0A0D"/><circle cx="24" cy="24" r="1.6" fill="#E6FBFF"/>
"""
const PAN_SVG: String = """
<g fill="#0A0A0D" stroke="#0A0A0D" stroke-width="4" stroke-linejoin="round">
<path d="M24 4 L32 13 L16 13 Z"/><path d="M24 44 L32 35 L16 35 Z"/>
<path d="M4 24 L13 16 L13 32 Z"/><path d="M44 24 L35 16 L35 32 Z"/>
<path d="M22 13 H26 V35 H22 Z"/><path d="M13 22 H35 V26 H13 Z"/></g>
<path d="M22.5 13 H25.5 V35 H22.5 Z M13 22.5 H35 V25.5 H13 Z" fill="#59606C"/>
<g fill="#59606C" stroke="#C79A5E" stroke-width="1.6" stroke-linejoin="miter">
<path d="M24 4 L32 13 L16 13 Z"/><path d="M24 44 L32 35 L16 35 Z"/>
<path d="M4 24 L13 16 L13 32 Z"/><path d="M44 24 L35 16 L35 32 Z"/></g>
<circle cx="24" cy="24" r="4" fill="#0A0A0D" stroke="#7EE8FA" stroke-width="1.5"/>
"""

var state: CursorState = CursorState.DEFAULT

var _attack_move: bool = false
var _skill_target: bool = false
var _camera_pan: bool = false
var _enemy_hovered: bool = false
var _textures: Dictionary[CursorState, Texture2D] = {}
var _built_size: int = 0


func _ready() -> void:
	# Oyun duraklatılınca menüde de çalışsın.
	process_mode = Node.PROCESS_MODE_ALWAYS
	SettingsManager.changed.connect(_on_settings_changed)
	_on_settings_changed()


func _process(_delta: float) -> void:
	_refresh()


# --- Oyunun haber verdiği durumlar ---

func set_attack_move_mode(active: bool) -> void:
	_attack_move = active
	_refresh()


func set_skill_target_mode(active: bool) -> void:
	_skill_target = active
	_refresh()


func set_camera_pan(active: bool) -> void:
	_camera_pan = active
	_refresh()


func set_enemy_hovered(hovered: bool) -> void:
	_enemy_hovered = hovered
	_refresh()


## Farenin altında düşman var mı diye bakmaya gerek var mı? Daha öncelikli bir durum
## (arayüz, hedefleme, sürükleme) varsa sonuç görünmez, ışın sorgusu boşa gider.
func needs_enemy_check() -> bool:
	return state == CursorState.DEFAULT or state == CursorState.ENEMY_HOVER


# --- Durum seçimi ---

func _resolve_state() -> CursorState:
	if _camera_pan:
		return CursorState.CAMERA_PAN
	if get_viewport().gui_get_hovered_control() != null:
		return CursorState.UI_HOVER
	if _attack_move:
		return CursorState.ATTACK_MOVE
	if _skill_target:
		return CursorState.SKILL_TARGET
	if _enemy_hovered:
		return CursorState.ENEMY_HOVER
	return CursorState.DEFAULT


func _refresh() -> void:
	var new_state: CursorState = _resolve_state()
	if new_state == state:
		return
	var old_texture: Texture2D = _get_texture(state)
	state = new_state
	if _get_texture(state) != old_texture:
		_apply()


func _apply() -> void:
	var is_arrow: bool = state in [CursorState.DEFAULT, CursorState.UI_HOVER, CursorState.ENEMY_HOVER]
	var hotspot: Vector2 = ARROW_HOTSPOT if is_arrow else CENTER_HOTSPOT
	Input.set_custom_mouse_cursor(_get_texture(state), Input.CURSOR_ARROW, hotspot * _built_size / DESIGN_SIZE)


func _get_texture(for_state: CursorState) -> Texture2D:
	return _textures[CursorState.DEFAULT if for_state == CursorState.UI_HOVER else for_state]


# --- Dokular ---

func _on_settings_changed() -> void:
	if SettingsManager.cursor_size == _built_size:
		return
	_built_size = SettingsManager.cursor_size
	for key: CursorState in FILES:
		_textures[key] = _build_texture(key)
	_apply()


func _build_texture(for_state: CursorState) -> Texture2D:
	var image: Image = _load_png(CURSOR_DIR + FILES[for_state])
	if image == null:
		image = Image.new()
		var svg: String = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"48\" height=\"48\" viewBox=\"0 0 48 48\">%s</svg>" % _get_svg(for_state)
		var error: Error = image.load_svg_from_string(svg, _built_size / DESIGN_SIZE)
		if error != OK:
			push_warning("CursorManager: imleç çizilemedi: " + error_string(error))
			return null  # Sistem oku görünür.
	return ImageTexture.create_from_image(image)


## Klasörde PNG varsa istenen boyutta döndürür, yoksa null.
func _load_png(path: String) -> Image:
	if not ResourceLoader.exists(path):
		return null
	var texture := load(path) as Texture2D
	if texture == null:
		return null
	var image: Image = texture.get_image()
	if image.is_compressed():
		image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	image.resize(_built_size, _built_size, Image.INTERPOLATE_LANCZOS)
	return image


func _get_svg(for_state: CursorState) -> String:
	match for_state:
		CursorState.ATTACK_MOVE:
			return ATTACK_SVG
		CursorState.SKILL_TARGET:
			return SKILL_SVG
		CursorState.CAMERA_PAN:
			return PAN_SVG
		CursorState.ENEMY_HOVER:
			return ARROW_SVG.format({"path": ARROW_PATH, "light": "#A8321F", "dark": "#4A1512", "edge": "#FF6A45", "accent": "#FFC09A"})
	return ARROW_SVG.format({"path": ARROW_PATH, "light": "#59606C", "dark": "#262A32", "edge": "#C79A5E", "accent": "#B9C4D2"})
