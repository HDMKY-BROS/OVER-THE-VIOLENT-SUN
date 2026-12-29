class_name SurvivalResultCard
extends CanvasLayer
## Hayatta kalma denemesinin sonuç kartı ve en iyi 5 deneme listesi (issue #146). SurvivalRun açar.
##
## Ağ notu: sadece gösterim, her bilgisayarda yerelde kapanır. İçerik sunucudan hazır gelir.

const WIDTH: float = 460.0
## Üst çubuğun altı ile alt HUD'un üstü arasında durur.
const TOP: float = 76.0
const BOTTOM: float = 290.0
const GAP: float = 10.0
const COLOR_ACCENT := Color(1.0, 0.62, 0.18)
const REASONS: Dictionary[String, String] = {
	"party_died": "Parti öldü",
	"mission_finished": "Görev bitirildi",
	"survival_stopped": "Durduruldu",
}

## F2 paneli (sadece debug build). Açıkken kart onun sağına geçer. Yoksa null.
var debug_panel: Control
## F4 ölçüm kutusu (sadece debug build). Kart onun soluna sığar. Yoksa null.
var metrics_panel: Control

var _panel: PanelContainer
var _title: Label
var _scroll: ScrollContainer
var _text: Label


func _ready() -> void:
	# F2 panelinin (50) altında, HUD, F4 kutusu ve ölüm yazısının üstünde.
	layer = 40
	# Oyun durmuşken de kapatılabilsin.
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()
	_panel = PanelContainer.new()
	_panel.custom_minimum_size.x = WIDTH
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.07, 0.09, 0.96)
	style.border_color = Color(0.55, 0.42, 0.26)
	style.set_border_width_all(2)
	style.set_content_margin_all(14.0)
	_panel.add_theme_stylebox_override(&"panel", style)
	add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 8)
	_panel.add_child(box)
	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override(&"font_size", 22)
	_title.add_theme_color_override(&"font_color", COLOR_ACCENT)
	box.add_child(_title)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(_scroll)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text.add_theme_font_size_override(&"font_size", 14)
	_scroll.add_child(_text)
	var close := Button.new()
	close.text = "Kapat"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(hide)
	box.add_child(close)


## result: SurvivalRun._build_result. scores: SurvivalScores.add.
func show_result(result: Dictionary, scores: Dictionary) -> void:
	var lines: PackedStringArray = []
	var mode_name: String = SurvivalRun.MODE_NAMES[SurvivalRun.MODE_IDS.find(result["mode"])]
	lines.append("Mod: %s" % mode_name)
	lines.append("%s   Süre: %s" % [REASONS.get(result["reason"], ""), HordeDirector.format_time(result["seconds"])])
	if not result["killer"].is_empty():
		lines.append("Son vuruş: %s" % result["killer"])
	for member: Dictionary in result["party"]:
		lines.append("")
		lines.append("%s%s   Seviye %d   Düşme %d" % [
			member["hero"], " (bot)" if member["is_bot"] else "", member["level"], member["downs"]])
		if member["is_bot"]:
			continue
		lines.append("Feat: %s" % (", ".join(member["feats"]) if not member["feats"].is_empty() else "yok"))
		lines.append("Ağaç: %s" % (", ".join(member["tree"]) if not member["tree"].is_empty() else "yok"))
	_add_scores(lines, scores, mode_name)
	_open("DENEME BİTTİ: %d. DALGA" % result["wave"], lines)


## Bütün kahramanların iki moddaki en iyi denemeleri (F2 > Horde).
func show_scores() -> void:
	var lines: PackedStringArray = []
	for i: int in SurvivalRun.MODE_IDS.size():
		var scores: Dictionary = SurvivalScores.load_all(SurvivalRun.MODE_IDS[i])
		if scores.is_empty():
			lines.append("\n%s: henüz biten deneme yok." % SurvivalRun.MODE_NAMES[i])
		_add_scores(lines, scores, SurvivalRun.MODE_NAMES[i])
	_open("EN İYİ DENEMELER", lines)


## Kahraman başına en iyi denemeleri lines'a ekler.
func _add_scores(lines: PackedStringArray, scores: Dictionary, mode_name: String) -> void:
	for hero_id: String in scores:
		var hero: ArpgHeroData = HeroCatalog.get_by_net_id(hero_id)
		lines.append("")
		lines.append("En iyi %d - %s (%s)" % [SurvivalScores.MAX_PER_HERO, hero.display_name if hero != null else hero_id, mode_name])
		for i: int in scores[hero_id].size():
			var row: Dictionary = scores[hero_id][i]
			var mark: String = "   (bu deneme)" if row.has("is_new") else ("   (bitmedi)" if row.get("in_progress", false) else "")
			lines.append("%d.  dalga %d   %s   sv %d%s%s" % [i + 1, row["wave"], HordeDirector.format_time(row["seconds"]),
				row["level"], "   %d kişi" % row["party"] if row["party"] > 1 else "", mark])


func _open(title: String, lines: PackedStringArray) -> void:
	_title.text = title
	_text.text = "\n".join(lines).strip_edges()
	_scroll.scroll_vertical = 0
	show()


## Yerelde çalışır: yazı uzunsa kart ekrandan taşmaz, içi kaydırılır.
func _process(_delta: float) -> void:
	if not visible:
		return
	var screen: Vector2 = _panel.get_viewport_rect().size
	_scroll.custom_minimum_size.y = minf(_text.get_combined_minimum_size().y, maxf(screen.y - BOTTOM - TOP, 160.0))
	_panel.size = Vector2(WIDTH, 0.0)
	var left: float = (screen.x - WIDTH) * 0.5
	if is_instance_valid(metrics_panel) and metrics_panel.is_visible_in_tree():
		left = minf(left, metrics_panel.get_global_rect().position.x - GAP - WIDTH)
	if is_instance_valid(debug_panel) and debug_panel.is_visible_in_tree():
		left = maxf(left, debug_panel.get_global_rect().end.x + GAP)
	_panel.position = Vector2(left, TOP)
