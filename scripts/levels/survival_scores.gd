class_name SurvivalScores
extends RefCounted
## En iyi hayatta kalma denemeleri (issue #146), kahraman başına en fazla 5. Her modun dosyası ayrıdır (issue #147):
## survival_scores.json hep "Eski eğri"nindir, eski kayıtlar olduğu gibi kalır.
##
## Ağ notu: dosyayı sadece host yazar. İstemciye liste sonuç kartıyla gider (SurvivalRun).

## SurvivalRun.MODE_IDS -> dosya.
const PATHS: Dictionary[String, String] = {
	"curve": "user://survival_scores.json",
	"budget": "user://survival_scores_budget.json",
}
const MAX_PER_HERO: int = 5


## Kahraman id -> liste. Satır: {"run_id", "wave", "seconds", "level", "party", "date", "in_progress"}, en iyisi
## başta. in_progress: deneme bitmedi, son tamamlanan dalgaya kadarki sonuç (oyun kapandı ya da hâlâ sürüyor).
## Dosya elle bozulmuş olabilir: okunamayan satır atlanır.
static func load_all(mode_id: String) -> Dictionary:
	var result: Dictionary = {}
	var path: String = PATHS[mode_id]
	if not FileAccess.file_exists(path):
		return result
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not (json.data is Dictionary):
		return result
	for hero_id: String in json.data:
		if not (json.data[hero_id] is Array):
			continue
		var rows: Array = (json.data[hero_id] as Array).filter(func(row: Variant) -> bool:
			return row is Dictionary and ["wave", "seconds", "level", "party"].all(func(key: String) -> bool: return row.get(key) is float))
		if not rows.is_empty():
			result[hero_id] = rows
	return result


## Denemeyi kendi modunun dosyasına, her gerçek oyuncunun kahramanına yazar, aynı denemenin (run_id) eski satırını yeniler. Bu partideki kahramanların listelerini döner;
## yeni satırda "is_new" vardır (dosyaya yazılmaz).
static func add(run: Dictionary) -> Dictionary:
	var all: Dictionary = load_all(run["mode"])
	var result: Dictionary = {}
	for member: Dictionary in run["party"]:
		var hero_id: String = member["hero_id"]
		if member["is_bot"] or result.has(hero_id):
			continue
		var rows: Array = all.get(hero_id, []).filter(func(old: Dictionary) -> bool: return old.get("run_id") != run["run_id"])
		var row: Dictionary = {"run_id": run["run_id"], "in_progress": run["reason"] == TestRecord.IN_PROGRESS, "wave": run["wave"], "seconds": run["seconds"], "level": member["level"],
			"party": run["party"].size(), "date": Time.get_date_string_from_system()}
		rows.append(row)
		rows.sort_custom(_is_better)
		all[hero_id] = rows.slice(0, MAX_PER_HERO)
		result[hero_id] = all[hero_id].map(func(other: Dictionary) -> Dictionary:
			return other.merged({"is_new": true}) if is_same(other, row) else other)
	var error: Error = TestRecord.write_file(PATHS[run["mode"]], JSON.stringify(all, "\t"))
	if error != OK:
		push_warning("SurvivalScores: %s yazılamadı (%s)." % [PATHS[run["mode"]], error_string(error)])
	return result


## Daha çok dalga, eşitse daha uzun süre.
static func _is_better(a: Dictionary, b: Dictionary) -> bool:
	return a["wave"] > b["wave"] if a["wave"] != b["wave"] else a["seconds"] > b["seconds"]
