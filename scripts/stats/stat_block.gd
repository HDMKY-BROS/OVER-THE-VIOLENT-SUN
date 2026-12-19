class_name StatBlock
extends RefCounted
## Bir kahramanın stat durumu (issue #81): alınan puanlar, ırk, geçmiş, beceriler.
## Hesapları StatRules yapar, burada sadece seçimler tutulur.
##
## Ağ notu: oyunun doğrusudur, sadece sunucuda değişir. Player.stat_block'ta durur ve
## Player.refresh_stats() ile uygulanır. İstemciye eşitleme henüz yok, ayrı co-op işi.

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


## Kahramanın önerilen dağılımıyla başlar. Kahramanın stat sınıfı yoksa null döner.
static func create_for(hero: ArpgHeroData) -> StatBlock:
	if hero == null or hero.stat_class == null:
		return null
	var block := StatBlock.new()
	block.class_data = hero.stat_class
	block.race = load(DEFAULT_RACE_PATH) as RaceData
	block.background = hero.default_background
	block.level_points.resize(StatRules.STAT_COUNT)
	block.skill_points.resize(SkillDefs.NAMES.size())
	block.use_recommended()
	return block


# --- Puan alımı ---

func use_recommended() -> void:
	bought = class_data.recommended_stats.duplicate()
	_drop_invalid_skill_points()


## Bütün puanları geri verir: puan alımı, seviye stat puanları ve beceriler. Seviye değişmez.
func reset_points() -> void:
	bought.fill(StatRules.get_rules().start_stat)
	level_points.fill(0)
	skill_points.fill(0)


## Seviye düşerse (F2 paneli) fazla kalan seviye ve beceri puanları geri alınır.
func set_level(new_level: int) -> void:
	level = new_level
	if get_level_points_left() < 0:
		level_points.fill(0)
	_drop_invalid_skill_points()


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
	_drop_invalid_skill_points()
	return true


func set_race(new_race: RaceData) -> void:
	race = new_race
	_drop_invalid_skill_points()


func get_stat(stat: StatRules.Stat) -> int:
	return bought[stat] + level_points[stat] + (race.get_bonus(stat) if race != null else 0)


func get_mod(stat: StatRules.Stat) -> int:
	return StatRules.modifier(get_stat(stat))


# --- Türeyen değerler ---

func get_bab() -> int:
	return StatRules.base_attack_bonus(class_data.bab_progression, level)


func get_attack_bonus(is_ranged: bool) -> int:
	return get_bab() + get_mod(StatRules.Stat.DEX if is_ranged else StatRules.Stat.STR)


func get_armor_class() -> int:
	return StatRules.armor_class(class_data.ac_armor, get_mod(StatRules.Stat.DEX))


func get_fort() -> int:
	return StatRules.base_save(class_data.good_fort, level) + get_mod(StatRules.Stat.CON)


func get_ref() -> int:
	return StatRules.base_save(class_data.good_ref, level) + get_mod(StatRules.Stat.DEX)


func get_will() -> int:
	return StatRules.base_save(class_data.good_will, level) + get_mod(StatRules.Stat.WIS)


func get_save_dc() -> int:
	return StatRules.save_dc(level, get_mod(class_data.main_stat))


# --- Feat ve ağaç hakları (şimdilik sadece sayaç, #83 ve #84 harcayacak) ---

func get_feats_total() -> int:
	return StatRules.total_feats(level, class_data.has_class_feats, race.bonus_feats if race != null else 0)


func get_tree_points_total() -> int:
	return StatRules.total_tree_points(level)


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
	return true


func get_skill_ranks(skill: SkillDefs.Skill) -> float:
	return StatRules.skill_ranks(skill_points[skill], is_class_skill(skill))


func get_skill_total(skill: SkillDefs.Skill) -> int:
	return StatRules.skill_total(get_skill_ranks(skill), get_mod(SkillDefs.KEY_STATS[skill]))


func has_valid_skill_points() -> bool:
	for points: int in skill_points:
		if points < 0 or points > StatRules.max_skill_points(level):
			return false
	return get_skill_points_left() >= 0


## INT ya da seviye düşünce beceri puanı da azalır. Harcanan fazla kalırsa beceriler sıfırlanır.
func _drop_invalid_skill_points() -> void:
	if not has_valid_skill_points():
		skill_points.fill(0)
