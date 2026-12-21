class_name BuildStorage
extends RefCounted
## Hazır yapılar (issue #82): kahraman, seviye, ırk, geçmiş, puanlar, feat'ler ve yetenek ağacını JSON dosyasına
## kaydeder ve geri yükler. Dosyalar user://builds/ altındadır, başka birine gönderilebilir.
##
## Ağ notu: dosya okuma/yazma yereldir. Yüklenen yapı oyunun doğrusunu değiştirdiği için
## sadece sunucuda uygulanır (Player.apply_build içinde is_server() kontrolü var).

const FOLDER: String = "user://builds/"
const SLOT_COUNT: int = 5
const VERSION: int = 1


static func get_file_path(slot: int) -> String:
	return "%syapi_%d.json" % [FOLDER, slot]


## Kaydeder. Sorun yoksa boş yazı, varsa hata açıklaması döner.
static func save_build(slot: int, hero_id: String, block: StatBlock) -> String:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	var file := FileAccess.open(get_file_path(slot), FileAccess.WRITE)
	if file == null:
		return "Dosya yazılamadı: %s" % error_string(FileAccess.get_open_error())
	file.store_string(JSON.stringify(to_dictionary(hero_id, block), "\t"))
	return ""


## Yapının dosyaya yazılan hali. Test kaydı (TestRecord, issue #86) da bunu kullanır.
static func to_dictionary(hero_id: String, block: StatBlock) -> Dictionary:
	return {
		"version": VERSION,
		"hero": hero_id,
		"level": block.level,
		"race": String(block.race.id),
		"background": String(block.background.id) if block.background != null else "",
		"bought": Array(block.bought),
		"level_points": Array(block.level_points),
		"skill_points": Array(block.skill_points),
		"feats": Array(block.feats),
		"tree": block.tree.to_dictionary() if block.tree != null else {},
	}


## Yükler ve kontrol eder. Dosya elle değiştirilmiş olabilir, bu yüzden hiçbir değere güvenilmez.
## Sonuç: {"hero": ArpgHeroData, "block": StatBlock} ya da {"error": String}.
static func load_build(slot: int) -> Dictionary:
	if not FileAccess.file_exists(get_file_path(slot)):
		return {"error": "Bu kayıt yeri boş."}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(get_file_path(slot))) != OK or not (json.data is Dictionary):
		return {"error": "Dosya bozuk."}
	var data: Dictionary = json.data
	if _to_int(data.get("version")) != VERSION:
		return {"error": "Dosya başka bir sürümden."}

	var hero: ArpgHeroData = null
	for candidate: ArpgHeroData in HeroCatalog.get_all_heroes():
		if candidate.id == str(data.get("hero")):
			hero = candidate
	var block: StatBlock = StatBlock.create_for(hero)
	var race := _find_by_id(RaceData.FOLDER, str(data.get("race"))) as RaceData
	var background := _find_by_id(BackgroundData.FOLDER, str(data.get("background"))) as BackgroundData
	if block == null or race == null or background == null:
		return {"error": "Kahraman, ırk ya da geçmiş bulunamadı."}

	block.level = _to_int(data.get("level"))
	block.race = race
	block.background = background
	block.bought = _to_ints(data.get("bought"), StatRules.STAT_COUNT)
	block.level_points = _to_ints(data.get("level_points"), StatRules.STAT_COUNT)
	block.skill_points = _to_ints(data.get("skill_points"), SkillDefs.NAMES.size())
	if not _is_valid(block):
		return {"error": "Seviye ya da puanlar kurallara uymuyor."}
	# Feat'ten önceki kayıtlarda bu alan yok: liste boş kalır (issue #83).
	# Tanınmayan ya da şartı tutmayan feat atlanır (block.dropped_feats), kalanı yüklenir.
	var saved_feats: Variant = data.get("feats")
	if saved_feats is Array:
		for feat_id: Variant in saved_feats:
			block.feats.append(StringName(str(feat_id)))
	block.drop_invalid_feats()
	# Ağaçtan önceki kayıtlarda bu alan yok: ağaç boş başlar (issue #84).
	var saved_tree: Variant = data.get("tree")
	if block.tree != null and saved_tree is Dictionary:
		block.tree.load_dictionary(saved_tree, block)
	return {"hero": hero, "block": block}


## Kayıt yerinin listede görünen kısa adı.
static func describe(slot: int) -> String:
	if not FileAccess.file_exists(get_file_path(slot)):
		return "%d: boş" % slot
	var build: Dictionary = load_build(slot)
	if build.has("error"):
		return "%d: geçersiz dosya" % slot
	var block: StatBlock = build["block"]
	return "%d: %s, seviye %d, %s" % [slot, (build["hero"] as ArpgHeroData).display_name, block.level, block.race.display_name]


static func _is_valid(block: StatBlock) -> bool:
	var rules := StatRules.get_rules()
	if block.level < 1 or block.level > rules.max_level:
		return false
	if block.bought.is_empty() or block.level_points.is_empty() or block.skill_points.is_empty():
		return false
	for value: int in block.bought:
		if value < rules.start_stat or value > rules.max_bought_stat:
			return false
	for points: int in block.level_points:
		if points < 0:
			return false
	return block.get_points_left() >= 0 and block.get_level_points_left() >= 0 and block.has_valid_skill_points()


static func _find_by_id(folder: String, id: String) -> Resource:
	for item: Resource in StatRules.load_folder(folder):
		if String(item.get(&"id")) == id:
			return item
	return null


## JSON'da bütün sayılar float gelir. Tam ve makul bir sayı değilse -1 döner.
static func _to_int(value: Variant) -> int:
	if not (value is float or value is int):
		return -1
	var number := float(value)
	return int(number) if number == floorf(number) and absf(number) <= 1000.0 else -1


## Beklenen uzunlukta bir liste değilse boş dizi döner.
static func _to_ints(value: Variant, expected_size: int) -> PackedInt32Array:
	var result := PackedInt32Array()
	if value is Array and (value as Array).size() == expected_size:
		for item: Variant in value:
			result.append(_to_int(item))
	return result
