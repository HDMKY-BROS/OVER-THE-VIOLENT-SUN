class_name StatBlock
extends RefCounted
## Bir kahramanın stat durumu (issue #81): alınan puanlar, ırk, geçmiş, beceriler.
## Hesapları StatRules yapar, burada sadece seçimler tutulur.
##
## Ağ notu: oyunun doğrusudur, sadece sunucuda değişir. Player.stat_block'ta durur ve
## Player.refresh_stats() ile uygulanır. Kahramanın sahibinde gösterim için kopyası vardır (StatSync).

const DEFAULT_RACE_PATH: String = RaceData.FOLDER + "insan.tres"

var class_data: ClassData
var race: RaceData
var background: BackgroundData
var level: int = 1
## Puan alımıyla seçilen statlar (ırk bonusu hariç), StatRules.Stat sırasıyla.
var bought: PackedInt32Array = PackedInt32Array()
## Seviye atlayınca gelen stat puanlarından her stata verilen (issue #82). Maliyeti hep 1.
var level_points: PackedInt32Array = PackedInt32Array()
## Becerilere harcanan puanlar, SkillDefs.Skill sırasıyla.
var skill_points: PackedInt32Array = PackedInt32Array()
## Alınan feat'lerin id'leri, alınma sırasıyla (issue #83). Tekrar alınabilen birden çok kez bulunur.
var feats: Array[StringName] = []
## Şartı bozulduğu için geri verilen feat'lerin adları. Sadece uzar, ekran yenilerini gösterir.
var dropped_feats: PackedStringArray = PackedStringArray()
## Yetenek ağacındaki seçimler (issue #84). Kahramanın ağacı yoksa null.
var tree: SkillTreeState
## Kahraman menzilli mi? Bazı feat'lerin şartı.
var is_ranged: bool = false


## Kahramanın önerilen dağılımıyla başlar. Kahramanın stat sınıfı yoksa null döner.
static func create_for(hero: ArpgHeroData) -> StatBlock:
	if hero == null or hero.stat_class == null:
		return null
	var block := StatBlock.new()
	block.class_data = hero.stat_class
	block.is_ranged = hero.is_ranged
	block.race = load(DEFAULT_RACE_PATH) as RaceData
	block.background = hero.default_background
	block.level_points.resize(StatRules.STAT_COUNT)
	block.skill_points.resize(SkillDefs.NAMES.size())
	block.tree = SkillTreeState.create_for(hero.skill_tree)
	block.use_recommended()
	return block


## Bağımsız kopya: ekranlar "bunu alsam ne olur" sorusunu asıl yapıya dokunmadan dener (issue #145).
func create_copy() -> StatBlock:
	var copy := StatBlock.new()
	copy.class_data = class_data
	copy.race = race
	copy.background = background
	copy.level = level
	copy.bought = bought.duplicate()
	copy.level_points = level_points.duplicate()
	copy.skill_points = skill_points.duplicate()
	copy.feats = feats.duplicate()
	copy.is_ranged = is_ranged
	copy.tree = SkillTreeState.create_for(tree.data) if tree != null else null
	if tree != null:
		copy.tree.copy_from(tree.to_dictionary())
		copy.tree.item_ranks = tree.item_ranks.duplicate()
	return copy


# --- Puan alımı ---

func use_recommended() -> void:
	bought = class_data.recommended_stats.duplicate()
	_drop_invalid_choices()


## Bütün seçimleri geri verir: puan alımı, seviye stat puanları, beceriler, feat'ler ve ağaç. Seviye değişmez.
func reset_points() -> void:
	bought.fill(StatRules.get_rules().start_stat)
	level_points.fill(0)
	skill_points.fill(0)
	feats.clear()
	if tree != null:
		tree.reset()


## Seviye düşerse (F2 paneli) fazla kalan seviye puanları, beceri puanları, feat'ler ve ağaç puanları geri alınır.
func set_level(new_level: int) -> void:
	level = new_level
	if get_level_points_left() < 0:
		level_points.fill(0)
	_drop_invalid_choices()


func get_points_left() -> int:
	var spent: int = 0
	for value: int in bought:
		spent += StatRules.stat_cost(value)
	return StatRules.get_rules().point_budget - spent


func get_level_points_total() -> int:
	return StatRules.level_stat_points(level)


func get_level_points_left() -> int:
	var spent: int = 0
	for points: int in level_points:
		spent += points
	return get_level_points_total() - spent


func can_change_stat(stat: StatRules.Stat, step: int) -> bool:
	if step > 0:
		return _can_buy(stat, step) or step <= get_level_points_left()
	return level_points[stat] + step >= 0 or _can_buy(stat, step)


func _can_buy(stat: StatRules.Stat, step: int) -> bool:
	var rules := StatRules.get_rules()
	var next: int = bought[stat] + step
	if next < rules.start_stat or next > rules.max_bought_stat:
		return false
	return StatRules.stat_cost(next) - StatRules.stat_cost(bought[stat]) <= get_points_left()


## step: +1 ya da -1. Yapılamazsa false döner.
## Artırırken önce puan alımı, yetmezse seviye puanı harcanır. Azaltırken önce seviye puanı geri gelir.
func change_stat(stat: StatRules.Stat, step: int) -> bool:
	if not can_change_stat(stat, step):
		return false
	var use_level_point: bool = not _can_buy(stat, step) if step > 0 else level_points[stat] + step >= 0
	if use_level_point:
		level_points[stat] += step
	else:
		bought[stat] += step
	_drop_invalid_choices()
	return true


func set_race(new_race: RaceData) -> void:
	race = new_race
	_drop_invalid_choices()


func set_background(new_background: BackgroundData) -> void:
	background = new_background
	_drop_invalid_choices()


func get_stat(stat: StatRules.Stat) -> int:
	return bought[stat] + level_points[stat] + (race.get_bonus(stat) if race != null else 0)


func get_mod(stat: StatRules.Stat) -> int:
	return StatRules.modifier(get_stat(stat))


# --- Türeyen değerler ---

func get_bab() -> int:
	return StatRules.base_attack_bonus(class_data.bab_progression, level)


func get_attack_bonus(is_ranged: bool) -> int:
	return get_bab() + get_mod(StatRules.Stat.DEX if is_ranged else StatRules.Stat.STR) + int(sum_feats(&"attack_bonus")) + get_tree_bonus(SkillModifier.Effect.ATTACK_BONUS)


func get_armor_class() -> int:
	return StatRules.armor_class(class_data.ac_armor, get_mod(StatRules.Stat.DEX)) + int(sum_feats(&"armor_class")) + get_tree_bonus(SkillModifier.Effect.ARMOR_CLASS)


## AC'nin zırh, feat ve ağaçtan gelen kısmı (tehdit hesabı, issue #87).
func get_armor_bonus() -> int:
	return get_armor_class() - StatRules.get_rules().base_armor_class - get_mod(StatRules.Stat.DEX)


func get_fort() -> int:
	return StatRules.base_save(class_data.good_fort, level) + get_mod(StatRules.Stat.CON) + int(sum_feats(&"fort"))


func get_ref() -> int:
	return StatRules.base_save(class_data.good_ref, level) + get_mod(StatRules.Stat.DEX)


func get_will() -> int:
	return StatRules.base_save(class_data.good_will, level) + get_mod(StatRules.Stat.WIS) + int(sum_feats(&"will"))


func get_save_dc() -> int:
	return StatRules.save_dc(level, get_mod(class_data.main_stat))


# --- Feat'ler (issue #83) ---

## Her feat'e harcanabilen haklar.
func get_general_feats_total() -> int:
	return StatRules.general_feats(level, race.bonus_feats if race != null else 0)


## Sınıfın ek hakları, sadece savaş feat'lerine harcanır.
func get_class_feats_total() -> int:
	return StatRules.class_feats(level, class_data.has_class_feats)


func get_feats_total() -> int:
	return get_general_feats_total() + get_class_feats_total()


func get_feats_left() -> int:
	return get_feats_total() - feats.size()


## Boş genel hak. Savaş feat'leri önce ek hakları doldurur, taşanı genel haktan düşer.
func get_general_feats_left() -> int:
	var combat: int = _count_combat_feats()
	return get_general_feats_total() - (feats.size() - combat) - maxi(combat - get_class_feats_total(), 0)


func _count_combat_feats() -> int:
	var count: int = 0
	for feat_id: StringName in feats:
		if FeatData.find(feat_id).is_combat_feat:
			count += 1
	return count


func has_feat(feat_id: StringName) -> bool:
	return feats.has(feat_id)


## Feat'in neden alınamadığı (şartlar ve boş hak). Boş: alınabilir.
func get_feat_blockers(feat: FeatData) -> PackedStringArray:
	if has_feat(feat.id) and not feat.is_repeatable:
		return ["Alındı"]
	var blockers: PackedStringArray = feat.get_missing(self)
	if get_feats_left() <= 0:
		blockers.append("Feat hakkın yok")
	elif not feat.is_combat_feat and get_general_feats_left() <= 0:
		blockers.append("Kalan hak sadece savaş feat'leri için")
	return blockers


func take_feat(feat: FeatData) -> bool:
	if feat == null or not get_feat_blockers(feat).is_empty():
		return false
	feats.append(feat.id)
	return true


## Alınan feat'lerin bir alanının toplamı, ör. &"health".
func sum_feats(property: StringName) -> float:
	var total: float = 0.0
	for feat_id: StringName in feats:
		total += float(FeatData.find(feat_id).get(property))
	return total


## Özel etkisi bu olan, alınmış feat. Yoksa null.
func get_feat_with(behavior: FeatData.Behavior) -> FeatData:
	for feat_id: StringName in feats:
		var feat: FeatData = FeatData.find(feat_id)
		if feat.behavior == behavior:
			return feat
	return null


## Şartı bozulan feat'leri geri verir. Biri düşünce ona bağlı olanlar da düşer.
## Hak azaldıysa en son alınandan başlar.
func drop_invalid_feats() -> void:
	var index: int = _find_invalid_feat()
	while index >= 0:
		var feat: FeatData = FeatData.find(feats[index])
		dropped_feats.append(feat.display_name if feat != null else String(feats[index]))
		feats.remove_at(index)
		index = _find_invalid_feat()


## Geri verilmesi gereken bir feat'in sırası. Hepsi geçerliyse -1.
func _find_invalid_feat() -> int:
	for i: int in feats.size():
		var feat: FeatData = FeatData.find(feats[i])
		if feat == null or not feat.get_missing(self).is_empty():
			return i
		if not feat.is_repeatable and feats.find(feat.id) < i:
			return i
	if get_general_feats_left() >= 0:
		return -1
	# Savaş feat'i ek haktan düşüyorsa onu geri vermek genel hakkı açmaz.
	var combat_uses_general: bool = _count_combat_feats() > get_class_feats_total()
	for i: int in range(feats.size() - 1, -1, -1):
		if combat_uses_general or not FeatData.find(feats[i]).is_combat_feat:
			return i
	return -1


# --- Yetenek ağacı (issue #84) ---

func get_tree_points_total() -> int:
	return StatRules.total_tree_points(level)


func get_tree_points_left() -> int:
	return get_tree_points_total() - (tree.get_points_spent() if tree != null else 0)


## Ağaç pasiflerinden gelen tam sayı bonus (can, AC, isabet).
func get_tree_bonus(effect: SkillModifier.Effect) -> int:
	return roundi(tree.sum_hero(effect)) if tree != null else 0


## Ağaç pasiflerinden gelen çarpan (hız, hasar, mana).
func get_tree_multiplier(effect: SkillModifier.Effect) -> float:
	return 1.0 + tree.sum_hero(effect) if tree != null else 1.0


# --- Beceriler ---

func is_class_skill(skill: SkillDefs.Skill) -> bool:
	return class_data.class_skills.has(skill) or (background != null and background.class_skills.has(skill))


func get_skill_points_total() -> int:
	return StatRules.total_skill_points(class_data.skill_points_per_level, get_mod(StatRules.Stat.INT), level)


func get_skill_points_left() -> int:
	var spent: int = 0
	for points: int in skill_points:
		spent += points
	return get_skill_points_total() - spent


func can_change_skill(skill: SkillDefs.Skill, step: int) -> bool:
	var next: int = skill_points[skill] + step
	return next >= 0 and next <= StatRules.max_skill_points(level) and step <= get_skill_points_left()


func change_skill(skill: SkillDefs.Skill, step: int) -> bool:
	if not can_change_skill(skill, step):
		return false
	skill_points[skill] += step
	drop_invalid_feats()
	return true


func get_skill_ranks(skill: SkillDefs.Skill) -> float:
	return StatRules.skill_ranks(skill_points[skill], is_class_skill(skill))


func get_skill_total(skill: SkillDefs.Skill) -> int:
	return StatRules.skill_total(get_skill_ranks(skill), get_mod(SkillDefs.KEY_STATS[skill])) + get_skill_feat_bonus(skill)


func get_skill_feat_bonus(skill: SkillDefs.Skill) -> int:
	var total: int = 0
	for feat_id: StringName in feats:
		var feat: FeatData = FeatData.find(feat_id)
		if feat.bonus_skill == skill:
			total += feat.bonus_skill_amount
	return total


func has_valid_skill_points() -> bool:
	for points: int in skill_points:
		if points < 0 or points > StatRules.max_skill_points(level):
			return false
	return get_skill_points_left() >= 0


## Stat, ırk, geçmiş ya da seviye değişince artık kurala uymayan seçimleri geri verir.
func _drop_invalid_choices() -> void:
	_drop_invalid_skill_points()
	drop_invalid_feats()
	if tree != null:
		tree.drop_invalid(self)


## INT ya da seviye düşünce beceri puanı da azalır. Harcanan fazla kalırsa beceriler sıfırlanır.
func _drop_invalid_skill_points() -> void:
	if not has_valid_skill_points():
		skill_points.fill(0)
