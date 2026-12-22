class_name LevelUpCard
extends CanvasLayer
## Seviye atlama kartı (issue #145): ne kazandın, hangi tuşla harcanır. Sol kenarda çıkar, tıklamaları
## engellemez ve kendiliğinden kaybolur. Harcanmamış hak kaldıysa yerinde küçük bir hatırlatma durur.
## Kart ekrandayken yeni seviye gelirse ikinci kart açılmaz, aynı kart büyür.
##
## Ağ notu: sadece gösterim. Haritadaki tek kart bu bilgisayarın kahramanına bağlıdır, co-op'ta
## herkes kendi kartını görür. Metin TooltipText'ten gelir.

const CARD_SECONDS: float = 9.0
const FADE_SECONDS: float = 0.6
const WIDTH: float = 262.0
## Kahraman düğmelerinin ve tuş yazısının altı, kamera düğmesinin üstü.
const HOME := Vector2(14.0, 196.0)
const GAP: float = 8.0
## Sağ kenardayken: üst çubuğun altı, mini haritanın üstü.
const RIGHT_TOP: float = 80.0
const NO_ROOM := Vector2(-1.0, -1.0)

## F2 paneli (sadece debug build). Sol kenarı kaplar, açıkken kart sağ kenara geçer. Yoksa null.
var debug_panel: Control

var _player: Player
## Son görülen durum: yeni seviye bununla karşılaştırılarak bulunur.
var _seen_block: StatBlock
var _seen_level: int = 0
## Ekrandaki kartın başladığı seviye.
var _from_level: int = 0
var _time_left: float = 0.0

var _card: PanelContainer
var _card_text: RichTextLabel
var _reminder: PanelContainer
var _reminder_text: RichTextLabel


func _ready() -> void:
	# Alt HUD (10) ile aynı katman; C, V, T ekranları ve durdurma menüsü üstte kalır.
	layer = 10
	_card = _create_box(Color(1.0, 0.62, 0.18))
	_card_text = _card.get_child(0)
	_reminder = _create_box(Color(0.55, 0.42, 0.26))
	_reminder_text = _reminder.get_child(0)


func bind(player: Player) -> void:
	_player = player
	_player.stats_refreshed.connect(_on_stats_refreshed)
	_on_stats_refreshed()


func _on_stats_refreshed() -> void:
	var block: StatBlock = _player.stat_block
	if block == null:
		_seen_block = null
		_time_left = 0.0
		return
	if block != _seen_block or block.level < _seen_level:
		# Kahraman değişti, yapı yüklendi ya da seviye düştü: bu seviye atlama değil.
		_time_left = 0.0
	elif block.level > _seen_level:
		if _time_left <= 0.0:
			_from_level = _seen_level
		_time_left = CARD_SECONDS
	_seen_block = block
	_seen_level = block.level
	if _time_left > 0.0:
		_card_text.text = TooltipText.to_bbcode(TooltipText.describe_level_up(_player, _from_level))
	_reminder_text.text = TooltipText.describe_unspent(block)


## Yerelde çalışır. Kart, üstünü kapatan bir ekran (C, V, T) açıkken, yer yokken ya da
## oyun durmuşken bekler: süresi işlemez.
func _process(delta: float) -> void:
	var corner: Vector2 = _find_corner()
	var is_covered: bool = corner == NO_ROOM or _is_screen_open()
	if _time_left > 0.0 and not is_covered and not get_tree().paused:
		_time_left -= delta
	_card.visible = _time_left > 0.0 and not is_covered
	_card.modulate.a = clampf(_time_left / FADE_SECONDS, 0.0, 1.0)
	_reminder.visible = _time_left <= 0.0 and not is_covered and not _reminder_text.text.is_empty()
	for box: PanelContainer in [_card, _reminder]:
		box.position = corner
		# Yazı kısalınca kutu da kısalsın.
		box.size = Vector2(WIDTH, 0.0)


## Kartın sol üst köşesi. F2 paneli açıksa sağ kenar, F4 kutusu da açıksa onun solu. Sığmıyorsa NO_ROOM.
func _find_corner() -> Vector2:
	if not is_instance_valid(debug_panel) or not debug_panel.is_visible_in_tree():
		return HOME
	var right: float = _card.get_viewport_rect().size.x - HOME.x
	var metrics := get_tree().get_first_node_in_group(TestMetrics.GROUP) as TestMetrics
	if metrics != null and metrics.box.visible:
		right = (metrics.box.get_child(0) as Control).get_global_rect().position.x - GAP
	var x: float = right - WIDTH
	return Vector2(x, RIGHT_TOP) if x > debug_panel.get_global_rect().end.x else NO_ROOM


func _is_screen_open() -> bool:
	for node: Node in get_tree().get_nodes_in_group(TopDownCamera.EDGE_PAN_BLOCKERS):
		var panel := node as Control
		if panel != null and panel.is_visible_in_tree():
			return true
	return false


## Fareyi hiç görmeyen kutu: altındaki yere yürünebilir ve saldırılabilir.
func _create_box(border: Color) -> PanelContainer:
	var box := PanelContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.hide()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.07, 0.09, 0.88)
	style.border_color = border
	style.border_width_left = 3
	style.set_content_margin_all(9.0)
	style.set_corner_radius_all(4)
	box.add_theme_stylebox_override(&"panel", style)
	var text: RichTextLabel = TooltipText.create_body()
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.custom_minimum_size.x = WIDTH - 21.0
	box.add_child(text)
	add_child(box)
	return box
