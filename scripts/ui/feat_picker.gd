class_name FeatPicker
extends CanvasLayer
## Feat seçim ekranı (V tuşu, issue #83). Solda feat listesi, sağda seçilenin ayrıntısı.
## Seviye atlayınca yeni hak geldiyse kendiliğinden açılır; yakında düşman varsa
## önce yazı gösterir, ortalık sakinleşince açılır. Oyunu durdurmaz.
##
## Ağ notu: ekran hesap yapmaz (StatBlock yapar). Feat almak oyunun doğrusunu değiştirir,
## bu yüzden sunucudan istenir (Player.request_stat_change), sonuç stats_refreshed ile gelir.

const GROUP: StringName = &"feat_picker"
const COLOR_ACCENT := Color(1.0, 0.62, 0.18)
const COLOR_HEADER := Color(0.85, 0.78, 0.62)
const COLOR_MUTED := Color(0.55, 0.56, 0.6)
const COLOR_TAKEN := Color(0.5, 0.9, 0.55)
const COLOR_BLOCKED := Color(1.0, 0.5, 0.42)
## Bu mesafede yaşayan düşman varken ekran kendiliğinden açılmaz.
const CALM_RADIUS: float = 12.0
const CALM_CHECK_INTERVAL: float = 0.5
const DROPPED_NOTICE_TIME: float = 6.0

var _player: Player
var _selected: FeatData
## Son görülen durum: yeni hak ve yeni düşen feat'ler bununla karşılaştırılarak bulunur.
var _seen_block: StatBlock
var _seen_level: int = 1
var _seen_total: int = 0
var _seen_dropped: int = 0
var _open_pending: bool = false
var _calm_timer: float = 0.0
var _dropped_timer: float = 0.0

var _panel: PanelContainer
var _notice: Label
var _rights_label: Label
## Feat id -> listedeki düğmesi.
var _rows: Dictionary[StringName, Button] = {}
var _name_label: Label
var _tag_label: Label
## Açıklama, sana etkisi, şartlar (TooltipText).
var _body: RichTextLabel
var _blocker_label: Label
var _take_button: Button


func _ready() -> void:
	add_to_group(GROUP)
	GameInput.ensure_actions()
	_build_ui()
	_panel.hide()
	_select(FeatData.get_all()[0])


func bind(player: Player) -> void:
	_player = player
	_player.stats_refreshed.connect(_on_stats_refreshed)
	_on_stats_refreshed()


func toggle() -> void:
	if _panel.visible:
		close()
	else:
		open()


func open() -> void:
	_open_pending = false
	get_tree().call_group(CharacterSheet.GROUP, &"close")
	get_tree().call_group(SkillTreeScreen.GROUP, &"close")
	_panel.show()
	_refresh()


func close() -> void:
	_panel.hide()


## Yerelde çalışır: V açar/kapar, Esc kapatır.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"feat_picker"):
		get_viewport().set_input_as_handled()
		toggle()
	elif _panel.visible and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


## Yerelde çalışır: yazıları günceller, bekleyen açılışı yapar.
func _process(delta: float) -> void:
	_dropped_timer -= delta
	# Oyun durmuşken durdurma menüsünün üstüne kendiliğinden açılmasın.
	if _open_pending and not get_tree().paused:
		_calm_timer -= delta
		if _calm_timer <= 0.0:
			_calm_timer = CALM_CHECK_INTERVAL
			if _is_calm():
				open()
		if _open_pending and _dropped_timer <= 0.0:
			_notice.text = "Yeni feat hakkı (V)"
	_notice.visible = _open_pending or _dropped_timer > 0.0


# --- Değişiklikler (sunucudan istenir) ---

## Gösterilen stat durumu. İstemcide sunucunun gönderdiği kopya. Stat sistemi kapalıyken null.
func _get_block() -> StatBlock:
	if _player == null or not is_instance_valid(_player):
		return null
	return _player.stat_block


func _on_take_pressed() -> void:
	var block: StatBlock = _get_block()
	if block != null and block.get_feat_blockers(_selected).is_empty():
		AudioManager.play_sfx("ui_click", -4.0)
		_player.request_stat_change(StatSync.Action.FEAT, _selected.id)


func _on_stats_refreshed() -> void:
	var block: StatBlock = _get_block()
	if block == null:
		return
	if block != _seen_block:
		# Kahraman değişti ya da yapı yüklendi: bu yeni bir hak sayılmaz.
		_seen_block = block
		_seen_dropped = block.dropped_feats.size()
		_open_pending = false
	else:
		if block.level > _seen_level and block.get_feats_total() > _seen_total:
			_open_pending = true
		if block.dropped_feats.size() > _seen_dropped:
			_notice.text = "Şartı bozulan feat geri verildi: %s" % ", ".join(block.dropped_feats.slice(_seen_dropped))
			_dropped_timer = DROPPED_NOTICE_TIME
			_seen_dropped = block.dropped_feats.size()
	if block.get_feats_left() <= 0:
		_open_pending = false
	_seen_level = block.level
	_seen_total = block.get_feats_total()
	_refresh()


## Kahraman yaşıyor ve yakında düşman yok mu? Eğitim kuklaları sayılmaz.
func _is_calm() -> bool:
	if not is_instance_valid(_player) or _player.health.is_dead():
		return false
	for enemy: Enemy in CombatQuery.enemies_in_radius(get_tree(), _player.global_position, CALM_RADIUS):
		if not enemy is TrainingDummy:
			return false
	return true


# --- Gösterim ---

func _select(feat: FeatData) -> void:
	_selected = feat
	_refresh()


func _refresh() -> void:
	if not _panel.visible:
		return
	var block: StatBlock = _get_block()
	_take_button.disabled = true
	if block == null:
		_rights_label.text = "Stat sistemi bu kahramanda kapalı"
		return

	_rights_label.text = "Kalan feat hakkı: %d / %d" % [block.get_feats_left(), block.get_feats_total()]
	if block.get_class_feats_total() > 0:
		_rights_label.text += "   (her feat'e: %d, sadece savaş: %d)" % [
			block.get_general_feats_left(), block.get_feats_left() - block.get_general_feats_left()]

	for feat: FeatData in FeatData.get_all():
		var blockers: PackedStringArray = block.get_feat_blockers(feat)
		var count: int = block.feats.count(feat.id)
		var text: String = feat.display_name
		var color: Color = Color.WHITE
		if count > 0:
			text = "✓ %s%s" % [text, " x%d" % count if feat.is_repeatable else ""]
			color = COLOR_TAKEN
		elif not blockers.is_empty():
			text += "   (%s)" % blockers[0]
			color = COLOR_MUTED
		elif not feat.pending_text.is_empty():
			text += "   (henüz etkisiz)"
		_rows[feat.id].text = text
		_rows[feat.id].set_pressed_no_signal(feat == _selected)
		for state: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color"]:
			_rows[feat.id].add_theme_color_override(state, color)
	_refresh_detail(block)


func _refresh_detail(block: StatBlock) -> void:
	var tags: PackedStringArray = []
	if _selected.is_combat_feat:
		tags.append("Savaş feat'i")
	if _selected.is_repeatable:
		tags.append("Tekrar alınabilir")
	_name_label.text = _selected.display_name
	_tag_label.text = ", ".join(tags)
	_body.text = TooltipText.to_bbcode(TooltipText.describe_feat(_player, _selected))
	var blockers: PackedStringArray = block.get_feat_blockers(_selected)
	# Şartlar açıklamada zaten yeşil / kırmızı yazıyor, burada sadece kalan nedenler görünür.
	var missing: PackedStringArray = _selected.get_missing(block)
	var reasons: PackedStringArray = []
	for blocker: String in blockers:
		if not missing.has(blocker):
			reasons.append(blocker)
	_blocker_label.text = "\n".join(reasons)
	_blocker_label.visible = not reasons.is_empty()
	_blocker_label.add_theme_color_override(&"font_color",
		COLOR_TAKEN if block.has_feat(_selected.id) and not _selected.is_repeatable else COLOR_BLOCKED)
	_take_button.disabled = not blockers.is_empty()


# --- Arayüz kurulumu ---

func _build_ui() -> void:
	_notice = _add_label(self, "", COLOR_ACCENT, 18)
	_notice.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	# Karakter ekranının (C) üst kenarının da üstünde kalır, yazıları kapatmaz.
	_notice.offset_top = 2.0
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_notice.add_theme_constant_override(&"outline_size", 6)
	_notice.hide()

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_panel = PanelContainer.new()
	_panel.add_to_group(TopDownCamera.EDGE_PAN_BLOCKERS)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.07, 0.09, 0.96)
	style.border_color = Color(0.55, 0.42, 0.26)
	style.set_border_width_all(2)
	style.set_content_margin_all(14.0)
	_panel.add_theme_stylebox_override(&"panel", style)
	center.add_child(_panel)

	var root := VBoxContainer.new()
	root.add_theme_constant_override(&"separation", 8)
	_panel.add_child(root)

	var top := HBoxContainer.new()
	top.add_theme_constant_override(&"separation", 20)
	root.add_child(top)
	_add_label(top, "Feat'ler", COLOR_ACCENT, 16)
	_rights_label = _add_label(top, "", COLOR_HEADER)
	_rights_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_button(top, "Kapat (V)", close)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override(&"separation", 20)
	root.add_child(columns)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(470.0, 470.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	columns.add_child(scroll)
	_build_list(scroll)

	# Uzun açıklama ekrandan taşmasın diye ayrıntı da kaydırılır.
	var detail_scroll := ScrollContainer.new()
	detail_scroll.custom_minimum_size.x = 460.0
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	columns.add_child(detail_scroll)
	var detail := VBoxContainer.new()
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.add_theme_constant_override(&"separation", 8)
	detail_scroll.add_child(detail)
	_name_label = _add_label(detail, "", COLOR_ACCENT, 18)
	_tag_label = _add_wrapped_label(detail, COLOR_HEADER)
	_body = TooltipText.create_body()
	detail.add_child(_body)
	_blocker_label = _add_wrapped_label(detail, COLOR_BLOCKED)
	_take_button = _add_button(detail, "Feat'i al", _on_take_pressed)
	_add_wrapped_label(detail, COLOR_MUTED).text = "Geri almak için karakter ekranında (C) \"Puanları sıfırla\"."


func _build_list(scroll: ScrollContainer) -> void:
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override(&"separation", 2)
	scroll.add_child(list)
	var chain: String = ""
	for feat: FeatData in FeatData.get_all():
		if feat.chain != chain:
			chain = feat.chain
			_add_label(list, chain, COLOR_HEADER)
		var row := _add_button(list, feat.display_name, _select.bind(feat))
		row.toggle_mode = true
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_rows[feat.id] = row


func _add_label(parent: Node, text: String, color: Color, font_size: int = 14) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_font_size_override(&"font_size", font_size)
	parent.add_child(label)
	return label


func _add_wrapped_label(parent: Node, color: Color) -> Label:
	var label := _add_label(parent, "", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


## Odak almaz (FOCUS_NONE), yoksa Space odaktaki düğmeye basardı.
func _add_button(parent: Node, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override(&"font_size", 13)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button
