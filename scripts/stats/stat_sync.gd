class_name StatSync
extends RefCounted
## StatBlock'un co-op eşitlemesi (issue #94): stat, feat ve yetenek ağacı.
##
## Ağ notu: sunucu pack ile paketler, kahramanın sahibi unpack ile kendi kopyasını kurar
## (Player.net_build). Kopya sadece ekranları ve yetenek çubuğunu doldurur, kural hesaplamaz.
## Değişiklik isteği Player.request_stat_change ile sunucuya gider, orada apply_change uygular.

## İstemcinin isteyebileceği değişiklikler. id, a ve b'nin anlamı yanında yazar.
enum Action {
	STAT,  ## a: StatRules.Stat, b: +1 / -1
	SKILL,  ## a: SkillDefs.Skill, b: +1 / -1
	RECOMMENDED,
	CLEAR,
	RACE,  ## id: ırk
	BACKGROUND,  ## id: geçmiş
	FEAT,  ## id: feat
	TREE_POINT,  ## id: düğüm
	TREE_UPGRADE,  ## id: düğüm, a: kademe, b: seçenek
	TREE_EQUIP,  ## id: düğüm, a: yuva (1 = Q ... 4 = R)
}

## Kopyanın sunucudaki hangi StatBlock'a ait olduğu. Değişirse (yapı yüklendi, yeni karakter)
## istemci de yeni bir StatBlock kurar; ekranlar bunu "yeni hak" sanmaz.
const META_ID: StringName = &"net_id"


# --- Sunucuda ---

## Stat sistemi kapalıysa boş döner. damage ve attack_speed ekranda gösterilen son değerlerdir.
static func pack(hero_id: String, block: StatBlock, damage: int, attack_speed: float) -> PackedByteArray:
	if block == null:
		return PackedByteArray()
	var data: Dictionary = {
		"id": str(block.get_instance_id()),
		"hero": hero_id,
		"level": block.level,
		"race": String(block.race.id) if block.race != null else "",
		"background": String(block.background.id) if block.background != null else "",
		"bought": block.bought,
		"level_points": block.level_points,
		"skill_points": block.skill_points,
		"feats": PackedStringArray(block.feats),
		"dropped_feats": block.dropped_feats,
		"damage": damage,
		"attack_speed": attack_speed,
	}
	if block.tree != null:
		data["tree"] = block.tree.to_dictionary()
		data["dropped_nodes"] = block.tree.dropped_nodes
	return var_to_bytes(data)


## İsteği kurallara göre uygular. Değerler istemciden gelir, hiçbirine güvenilmez.
## Kurala uymuyorsa hiçbir şey değişmez ve false döner.
static func apply_change(block: StatBlock, action: Action, id: StringName, a: int, b: int) -> bool:
	match action:
		Action.STAT:
			return a >= 0 and a < StatRules.STAT_COUNT and absi(b) == 1 and block.change_stat(a as StatRules.Stat, b)
		Action.SKILL:
			return a >= 0 and a < SkillDefs.NAMES.size() and absi(b) == 1 and block.change_skill(a as SkillDefs.Skill, b)
		Action.RECOMMENDED:
			block.use_recommended()
			return true
		Action.CLEAR:
			block.reset_points()
			return true
		Action.RACE:
			var race := BuildStorage.find_by_id(RaceData.FOLDER, id) as RaceData
			if race != null:
				block.set_race(race)
			return race != null
		Action.BACKGROUND:
			var background := BuildStorage.find_by_id(BackgroundData.FOLDER, id) as BackgroundData
			if background != null:
				block.set_background(background)
			return background != null
		Action.FEAT:
			return block.take_feat(FeatData.find(id))
	if block.tree == null:
		return false
	var node: SkillTreeNode = block.tree.data.find_node(id)
	match action:
		Action.TREE_POINT:
			return block.tree.add_point(node, block)
		Action.TREE_UPGRADE:
			return block.tree.choose_upgrade(node, a, b)
		Action.TREE_EQUIP:
			return block.tree.equip(node, a)
	return false


# --- İstemcide ---

## Paketi açar. Boşsa ya da başka bir kahramana aitse boş sözlük döner.
static func read(bytes: PackedByteArray, hero_id: String) -> Dictionary:
	if bytes.is_empty():
		return {}
	var data: Dictionary = bytes_to_var(bytes)
	return data if data["hero"] == hero_id else {}


## Sunucunun seçimlerini aynen kopyalar. Aynı StatBlock ise current güncellenir, değilse yenisi kurulur.
static func unpack(data: Dictionary, hero: ArpgHeroData, current: StatBlock) -> StatBlock:
	var block: StatBlock = current
	if block == null or block.get_meta(META_ID, "") != data["id"]:
		block = StatBlock.create_for(hero)
		block.set_meta(META_ID, data["id"])
	block.level = data["level"]
	block.race = BuildStorage.find_by_id(RaceData.FOLDER, data["race"]) as RaceData
	block.background = BuildStorage.find_by_id(BackgroundData.FOLDER, data["background"]) as BackgroundData
	block.bought = data["bought"]
	block.level_points = data["level_points"]
	block.skill_points = data["skill_points"]
	block.feats.clear()
	for feat_id: String in data["feats"]:
		block.feats.append(StringName(feat_id))
	block.dropped_feats = data["dropped_feats"]
	if block.tree != null and data.has("tree"):
		block.tree.copy_from(data["tree"])
		block.tree.dropped_nodes = data["dropped_nodes"]
	return block
