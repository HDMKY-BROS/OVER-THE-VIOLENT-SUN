class_name MetricsBox
extends CanvasLayer
## Ekranın sağındaki ölçüm kutusu (issue #86). F4 ile açılıp kapanır, F2 paneli kapalıyken de çalışır.
##
## Ağ notu: sadece görüntüdür, her bilgisayarda yerelde açılıp kapanır. Sayılar TestMetrics.view'dan
## okunur (istemcide sunucudan gelir), FPS ise bu bilgisayarındır.

const REFRESH_INTERVAL: float = 0.25
const TOP: float = 80.0
## Beş kişilik parti de 720 piksele sığsın.
const MAX_EVENT_LINES: int = 4

var metrics: TestMetrics

var _label: Label
var _timer: float = 0.0


func _ready() -> void:
	layer = 12
	# Oyun durmuşken de açılıp kapansın.
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.05, 0.07, 0.78)
	style.set_content_margin_all(10.0)
	style.set_corner_radius_all(4)
	panel.add_theme_stylebox_override(&"panel", style)
	# Kutu tıklamaları yutmasın, altındaki yere yürünebilsin.
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.offset_top = TOP
	panel.offset_right = -10.0
	add_child(panel)
	_label = Label.new()
	_label.add_theme_font_size_override(&"font_size", 12)
	_label.add_theme_constant_override(&"line_spacing", -3)
	panel.add_child(_label)


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and not key.alt_pressed and key.physical_keycode == KEY_F4:
		visible = not visible
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_timer -= delta
	if not visible or _timer > 0.0:
		return
	_timer = REFRESH_INTERVAL
	_label.text = _build_text(metrics.view)


func _build_text(view: Dictionary) -> String:
	var fps: String = "FPS: %d" % roundi(Engine.get_frames_per_second())
	if view.is_empty():
		return "ÖLÇÜM (F4)\nİlk dalga ya da ilk vuruşla başlar.\n%s" % fps
	var fight_time: float = maxf(view["fight_time"], 1.0)
	var total: int = 0
	for row: Dictionary in view["players"]:
		total += row["dealt"]
	var lines: PackedStringArray = ["ÖLÇÜM (F4)   %s" % ("sürüyor" if view["active"] else "BİTTİ")]
	lines.append("Süre: %s   %s" % [HordeDirector.format_time(view["elapsed"]), fps])
	lines.append("Düşman gücü: %s" % view["player_count"])
	lines.append("Düşman: %d   en fazla: %d" % [view["alive"], view["max_enemies"]])
	lines.append("Dalga: %d   temizleme: %s (ort. %s)" % [
		view["wave_count"], _format_seconds(view["last_clear"]), _format_seconds(view["average_clear"])])
	lines.append("Parti DPS: %.1f   son %d sn: %.1f" % [float(total) / fight_time, TestMetrics.RECENT_SECONDS, view["recent_dps"]])
	for row: Dictionary in view["players"]:
		lines.append("—  %s   DPS %.1f   öldürme %d" % [row["name"], float(row["dealt"]) / fight_time, row["kills"]])
		lines.append("Verilen %d   alınan %d (%%%d)   çektiği %d düşman·sn" % [
			row["dealt"], row["taken"], row["taken_share"], row["enemy_seconds"]])
		lines.append("Iska: verilen %s   alınan %s   Kombo: kurdu %d, patlattı %d" % [
			_format_rate(row["misses"], row["attacks"]), _format_rate(row["dodged"], row["received"]),
			row["combos_set"], row["combos_detonated"]])
		lines.append("Düşme %d   ölüm %d   kaldırma %d   İkinci Nefes %d" % [
			row["downs"], row["deaths"], row["revives"], row["second_winds"]])
		if row.has("threat"):
			lines.append("Tehdit %d   Meydan okuma %s%s" % [row["threat"],
				_format_seconds(row["taunt"]) if row["taunt"] > 0.0 else "-",
				"   Aura %s" % row["aura"] if not row["aura"].is_empty() else ""])
	if not view["events"].is_empty():
		lines.append("—  Son olaylar")
		lines.append_array(view["events"].slice(-MAX_EVENT_LINES))
	return "\n".join(lines)


func _format_seconds(seconds: float) -> String:
	return "%.1f sn" % seconds if seconds >= 0.0 else "-"


func _format_rate(count: int, total: int) -> String:
	return "%%%d" % roundi(100.0 * float(count) / float(total)) if total > 0 else "-"
