class_name RecordCompare
extends PanelContainer
## Son iki test kaydını yan yana gösteren pencere (issue #87, F2 > Parti). Dosyaları TestRecord yazar.
## Eski sürüm kayıtlarda olmayan değer "-" görünür.
##
## Ağ notu: sadece bu bilgisayardaki dosyaları okur. Kaydı host yazdığı için istemcide genelde boştur.

const COLUMN_WIDTH: float = 250.0

var _grid: GridContainer


func _ready() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.07, 0.09, 0.97)
	style.border_color = Color(0.55, 0.42, 0.26)
	style.set_border_width_all(2)
	style.set_content_margin_all(12.0)
	add_theme_stylebox_override(&"panel", style)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var box := VBoxContainer.new()
	add_child(box)
	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.add_theme_constant_override(&"h_separation", 18)
	box.add_child(_grid)
	var close := Button.new()
	close.text = "Kapat"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(hide)
	box.add_child(close)
	hide()


## Tabloyu son iki kayıtla doldurup açar. Olmazsa nedeni döner.
func open() -> String:
	var records: Array[Dictionary] = _load_last_two()
	if records.size() < 2:
		hide()
		return "Karşılaştırmak için en az iki kayıt gerekli (F2 > Horde > Bitir ve kaydet)."
	for child: Node in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	_add_row("", "Önceki kayıt", "Son kayıt", Color(1.0, 0.62, 0.18))
	for row: Array in _build_rows(records[0], records[1]):
		_add_row(row[0], row[1], row[2], Color.WHITE)
	show()
	reset_size.call_deferred()
	return ""


## En yenisi sonda. Dosya adı tarihle başladığı için ad sırası tarih sırasıdır.
static func _load_last_two() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not DirAccess.dir_exists_absolute(TestRecord.FOLDER):
		return result
	var files: PackedStringArray = DirAccess.get_files_at(TestRecord.FOLDER)
	files.sort()
	for i: int in range(files.size() - 1, -1, -1):
		if files[i].get_extension() != "json":
			continue
		var json := JSON.new()
		# Dosya elle bozulmuş olabilir: okunamayan atlanır.
		if json.parse(FileAccess.get_file_as_string(TestRecord.FOLDER + files[i])) != OK or not (json.data is Dictionary):
			continue
		result.push_front(json.data)
		if result.size() == 2:
			break
	return result


## Satırlar: [ad, önceki, son].
static func _build_rows(before: Dictionary, after: Dictionary) -> Array:
	var rows: Array = []
	var pair: Array[Dictionary] = [before, after]
	rows.append(["Tarih"] + pair.map(func(r: Dictionary) -> String: return str(r.get("date", "-")).replace("T", " ")))
	rows.append(["Dalga"] + pair.map(func(r: Dictionary) -> String:
		return "%s, %d kez" % [r.get("settings", {}).get("wave", "-"), r.get("results", {}).get("waves", []).size()]))
	rows.append(["Düşman gücü"] + pair.map(func(r: Dictionary) -> String:
		var s: Dictionary = r.get("settings", {})
		return "%s oyuncu, seviye %s" % [_number(s, "scaled_player_count"), _number(s, "enemy_level")]))
	rows.append(["Bitiş"] + pair.map(func(r: Dictionary) -> String: return str(r.get("end_reason", "-"))))
	for item: Array in [["Süre (sn)", "seconds"], ["Parti DPS", "party_dps"], ["Alınan hasar", "damage_taken"],
			["Ort. temizleme (sn)", "average_clear_seconds"], ["En fazla düşman", "max_enemies"], ["Ortalama FPS", "fps_average"]]:
		rows.append([item[0]] + pair.map(func(r: Dictionary) -> String: return _number(r.get("results", {}), item[1])))
	for item: Array in [["Düşme", "downs"], ["Ölüm", "deaths"], ["Kaldırma", "revives"], ["Kombo", "combos_detonated"]]:
		rows.append([item[0]] + pair.map(func(r: Dictionary) -> String: return _sum(r.get("players", []), item[1])))
	for i: int in maxi(before.get("players", []).size(), after.get("players", []).size()):
		rows.append(["Üye %d" % (i + 1)] + pair.map(func(r: Dictionary) -> String:
			var players: Array = r.get("players", [])
			return _describe_member(players[i]) if i < players.size() else "-"))
	return rows


static func _describe_member(member: Dictionary) -> String:
	return "%s%s sv %s, DPS %s\nalınan %%%s, çektiği %s düşman·sn\nkombo: kurdu %s, patlattı %s" % [
		member.get("hero_name", "?"), " (bot)" if member.get("is_bot", false) else "", _number(member, "level"),
		_number(member, "dps"), _number(member, "taken_share"), _number(member, "enemy_seconds"),
		_number(member, "combos_set"), _number(member, "combos_detonated")]


## Bütün üyelerin toplamı. Eski kayıtta alan yoksa "-".
static func _sum(players: Array, key: String) -> String:
	var total: int = 0
	for member: Dictionary in players:
		if not member.has(key):
			return "-"
		total += int(member[key])
	return str(total)


## JSON'da her sayı ondalıklıdır: tam sayı ".0" olmadan yazılır. -1: ölçülmedi.
static func _number(data: Dictionary, key: String) -> String:
	var value: Variant = data.get(key, -1.0)
	if not (value is float or value is int) or value < 0.0:
		return "-"
	return str(int(value)) if is_equal_approx(value, roundf(value)) else "%.1f" % value


func _add_row(title: String, before: String, after: String, color: Color) -> void:
	for text: String in [title, before, after]:
		var label := Label.new()
		label.text = text
		label.add_theme_font_size_override(&"font_size", 13)
		label.add_theme_constant_override(&"line_spacing", -3)
		label.add_theme_color_override(&"font_color", color if text != title else Color(0.85, 0.78, 0.62))
		if text != title:
			label.custom_minimum_size.x = COLUMN_WIDTH
		_grid.add_child(label)
