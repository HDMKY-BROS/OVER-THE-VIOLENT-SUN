class_name DownedHud
extends CanvasLayer
## Yere düşme arayüzü (issue #85): kahramanların başı üstünde durum ve kaldırma çubuğu,
## kendi Yara sayın, hayatta kalma bonusun ve "X" ipucu. Haritaya eklenir, bind() ile yerel kahramana bağlanır.
##
## Ağ notu: sadece görüntüdür, her bilgisayarda yerelde çalışır. Değerler DownedState'ten okunur
## (istemcide sunucudan eşitlenir).

const COLOR_STATE: Dictionary = {
	DownedState.State.UP: Color(0.85, 0.9, 0.85),
	DownedState.State.DISABLED: Color(1.0, 0.82, 0.3),
	DownedState.State.DYING: Color(1.0, 0.35, 0.3),
	DownedState.State.STABLE: Color(0.55, 0.85, 1.0),
	DownedState.State.DIEHARD: Color(1.0, 0.6, 0.2),
	DownedState.State.DEAD: Color(0.6, 0.6, 0.65),
}
const COLOR_PROGRESS := Color(0.45, 0.95, 0.55)
const COLOR_WOUND := Color(1.0, 0.45, 0.4)
const COLOR_SURVIVAL := Color(1.0, 0.85, 0.4)
## Yazı, can barının (2,35 m) üstünde durur.
const HEAD_HEIGHT: float = 2.75
const BAR_SIZE := Vector2(120.0, 9.0)
## Can ve durum yazısı ayaktayken sadece debug build'de görünür.
var _show_health_when_up: bool = OS.is_debug_build()

var _player: Player
var _canvas: Control
var _wound_label: Label
var _hint_label: Label
var _survival_label: Label


func _ready() -> void:
	layer = 11
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_heads)
	add_child(_canvas)
	_wound_label = _make_label(18, -232.0)
	_wound_label.add_theme_color_override(&"font_color", COLOR_WOUND)
	_hint_label = _make_label(22, -272.0)
	_survival_label = _make_label(14, -203.0)
	_survival_label.add_theme_color_override(&"font_color", COLOR_SURVIVAL)


## Yerel kahramanı değiştirir. null olabilir (istemcide kahraman doğana kadar).
func bind(player: Player) -> void:
	_player = player


func _process(_delta: float) -> void:
	_canvas.queue_redraw()
	var downed: DownedState = _player.downed if is_instance_valid(_player) else null
	if downed == null:
		_wound_label.text = ""
		_hint_label.text = ""
		_survival_label.text = ""
		return
	var rules := StatRules.get_rules()
	_wound_label.text = "Yara: %d / %d   (azami can -%%%d)" % [
		downed.wounds, rules.max_wounds, roundi(rules.max_health_per_wound * float(downed.wounds) * 100.0)] if downed.wounds > 0 else ""
	_hint_label.text = _get_hint(downed)
	_survival_label.text = "Hayatta kalma: +%%%d hasar ve can" % roundi((downed.get_survival_multiplier() - 1.0) * 100.0) if downed.survival_steps > 0 else ""


func _get_hint(downed: DownedState) -> String:
	if downed.is_down():
		if downed.has_second_wind:
			return "X basılı tut: İkinci Nefes"
		if downed.is_lying():
			return "Yerdesin. Bir müttefikin seni kaldırmasını bekle."
		return "Yavaşsın. Saldırırsan ya da yetenek kullanırsan 1 puan can kaybedersin."
	var ally: DownedState = downed.find_ally_to_revive()
	if ally != null:
		return "X basılı tut: %s kahramanını kaldır" % ally.get_player().arpg_hero_data.display_name
	if downed.state == DownedState.State.UP:
		for node: Node in get_tree().get_nodes_in_group(HeroCorpse.GROUP):
			var corpse := node as HeroCorpse
			var offset: Vector3 = corpse.global_position - _player.global_position
			offset.y = 0.0
			if offset.length() <= StatRules.get_rules().revive_range:
				return "X: cesedi al (%s)" % corpse.hero_name
	return ""


## Her kahramanın başı üstünde can, durum ve kaldırma ilerlemesi.
func _draw_heads() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var font: Font = ThemeDB.fallback_font
	for node: Node in get_tree().get_nodes_in_group(DownedState.GROUP):
		var downed := node as DownedState
		var player: Player = downed.get_player()
		var head: Vector3 = player.global_position + Vector3.UP * HEAD_HEIGHT
		if camera.is_position_behind(head) or (downed.state == DownedState.State.UP and not _show_health_when_up):
			continue
		var at: Vector2 = camera.unproject_position(head)
		var text: String = _get_state_text(downed, player.health)
		var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16).x
		var origin := at - Vector2(width * 0.5, 6.0)
		_canvas.draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16, 6, Color.BLACK)
		_canvas.draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16, COLOR_STATE[downed.state])
		if downed.revive_progress > 0.0:
			var bar := Rect2(at - Vector2(BAR_SIZE.x * 0.5, 38.0), BAR_SIZE)
			_canvas.draw_rect(bar.grow(2.0), Color(0.0, 0.0, 0.0, 0.85))
			_canvas.draw_rect(Rect2(bar.position, Vector2(BAR_SIZE.x * minf(downed.revive_progress, 1.0), BAR_SIZE.y)), COLOR_PROGRESS)


func _get_state_text(downed: DownedState, health: Health) -> String:
	if downed.state == DownedState.State.UP:
		return "%d / %d" % [health.current_health, health.max_health]
	var state_name: String = DownedState.STATE_NAMES[downed.state]
	if downed.state == DownedState.State.DEAD:
		return state_name
	return "%s  %d  (%d can)" % [state_name, downed.get_points(), health.current_health]


func _make_label(font_size: int, offset_top: float) -> Label:
	var label := Label.new()
	label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	label.offset_left = -400.0
	label.offset_right = 400.0
	label.offset_top = offset_top
	label.offset_bottom = offset_top + 32.0
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	label.add_theme_constant_override(&"outline_size", 6)
	add_child(label)
	return label
