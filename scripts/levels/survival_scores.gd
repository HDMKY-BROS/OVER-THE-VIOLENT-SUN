class_name SurvivalScores
extends RefCounted
## En iyi hayatta kalma denemeleri (issue #146), kahraman başına en fazla 5. Dosya: user://survival_scores.json.
##
## Ağ notu: dosyayı sadece host yazar. İstemciye liste sonuç kartıyla gider (SurvivalRun).

const PATH: String = "user://survival_scores.json"
const MAX_PER_HERO: int = 5


## Kahraman id -> liste. Satır: {"wave", "seconds", "level", "party", "date"}, en iyisi başta.
## Dosya elle bozulmuş olabilir: okunamayan satır atlanır.
static func load_all() -> Dictionary:
	var result: Dictionary = {}
	if not FileAccess.file_exists(PATH):
		return result
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(PATH)) != OK or not (json.data is Dictionary):
		return result
	for hero_id: String in json.data:
		if not (json.data[hero_id] is Array):
			continue
		var rows: Array = (json.data[hero_id] as Array).filter(func(row: Variant) -> bool:
			return row is Dictionary and ["wave", "seconds", "level", "party"].all(func(key: String) -> bool: return row.get(key) is float))
		if not rows.is_empty():
			result[hero_id] = rows
	return result


## Denemeyi her gerçek oyuncunun kahramanına yazar. Bu partideki kahramanların listelerini döner;
## yeni satırda "is_new" vardır (dosyaya yazılmaz).
static func add(run: Dictionary) -> Dictionary:
	var all: Dictionary = load_all()
	var result: Dictionary = {}
	for member: Dictionary in run["party"]:
		var hero_id: String = member["hero_id"]
		if member["is_bot"] or result.has(hero_id):
			continue
		var rows: Array = all.get(hero_id, [])
		var row: Dictionary = {"wave": run["wave"], "seconds": run["seconds"], "level": member["level"],
			"party": run["party"].size(), "date": Time.get_date_string_from_system()}
		rows.append(row)
		rows.sort_custom(_is_better)
		all[hero_id] = rows.slice(0, MAX_PER_HERO)
		result[hero_id] = all[hero_id].map(func(other: Dictionary) -> Dictionary:
			return other.merged({"is_new": true}) if is_same(other, row) else other)
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file == null:
		push_warning("SurvivalScores: %s yazılamadı (%s)." % [PATH, error_string(FileAccess.get_open_error())])
	else:
		file.store_string(JSON.stringify(all, "\t"))
	return result


## Daha çok dalga, eşitse daha uzun süre.
static func _is_better(a: Dictionary, b: Dictionary) -> bool:
	return a["wave"] > b["wave"] if a["wave"] != b["wave"] else a["seconds"] > b["seconds"]
