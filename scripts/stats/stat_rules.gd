class_name StatRules
extends Resource
## Stat sisteminin bütün formülleri ve ayar sayıları (issue #81, D&D 3.5 tarzı).
##
## Sayılar scripts/stats/data/stat_rules.tres dosyasındadır, Inspector'dan değişir.
## Formüller aşağıdaki static fonksiyonlardır, başka dosyada formül yazılmaz.
##
## Ağ notu: buradaki fonksiyonlar sadece hesap yapar, zar atmaz ve bir şey değiştirmez.
## İsabet ve kurtarma zarı CombatStats içinde, sadece sunucuda atılır.

enum Stat { STR, DEX, CON, INT, WIS, CHA }

const STAT_COUNT: int = 6
const STAT_NAMES: PackedStringArray = ["STR", "DEX", "CON", "INT", "WIS", "CHA"]
const RULES_PATH: String = "res://scripts/stats/data/stat_rules.tres"

@export_group("Puan alımı")
@export_range(1, 20) var start_stat: int = 8
@export_range(1, 30) var max_bought_stat: int = 18
@export_range(0, 100) var point_budget: int = 25
## start_stat'tan sonraki her adımın maliyeti: 9, 10, 11, 12, 13, 14, 15, 16, 17, 18.
@export var step_costs: PackedInt32Array = PackedInt32Array([1, 1, 1, 1, 1, 1, 2, 2, 3, 3])

@export_group("Değiştirici başına etki")
@export_range(0.0, 1.0, 0.01) var melee_damage_per_str: float = 0.05
@export_range(0.0, 1.0, 0.01) var ranged_damage_per_dex: float = 0.05
@export_range(0.0, 1.0, 0.01) var attack_speed_per_dex: float = 0.02
## Seviye başına, CON değiştiricisi başına can.
@export_range(0, 100) var health_per_con: int = 10
@export_range(0.0, 1.0, 0.01) var mana_regen_per_wis: float = 0.05
@export_range(0.0, 1.0, 0.01) var aura_power_per_cha: float = 0.05
@export_range(0.0, 1.0, 0.01) var skill_damage_per_main: float = 0.05
## Eksi statlar çarpanları en fazla buraya kadar düşürür.
@export_range(0.0, 1.0, 0.05) var min_multiplier: float = 0.1

@export_group("Seviye")
## Şimdilik 20. Epik seviyeler (21-40) ayrı iş.
@export_range(1, 40) var max_level: int = 20
## Bir sonraki seviye için gereken XP = bu sayı × seviye.
@export_range(1, 10000) var xp_per_level: int = 1000
## Kendi gücünde (CR = seviye) kaç düşman bir seviye eder.
@export_range(1, 1000) var kills_per_level: int = 40
## Düşman bu kadar CR güçlüyse XP iki katına çıkar, bu kadar zayıfsa yarıya iner.
@export_range(1, 20) var cr_step_for_double_xp: int = 2
## XP artışında sayılan en büyük güç farkı (çok güçlü boss tek seferde seviyeler atlatmasın).
@export_range(0, 40) var max_cr_advantage: int = 8
## Can zarı ve CON her seviye kaç kat can verir (can zarının 1 puanı = 10 can).
@export_range(1, 100) var health_per_hit_die: int = 10
## Kaç seviyede bir +1 stat puanı. 4 yapılırsa saf 3.5.
@export_range(1, 20) var stat_point_every: int = 2
## İlk seviyedeki feat'ten sonra kaç seviyede bir feat hakkı (3, 6, 9...).
@export_range(1, 20) var feat_every: int = 3
## Ek feat hakkı olan sınıflarda (Fighter) ilk seviyeden sonra kaç seviyede bir (2, 4, 6...).
@export_range(1, 20) var class_feat_every: int = 2

@export_group("İsabet ve kurtarma")
@export_range(0, 30) var base_armor_class: int = 10
@export_range(0, 30) var base_save_dc: int = 10
@export_range(0.0, 1.0, 0.01) var min_chance: float = 0.05
@export_range(0.0, 1.0, 0.01) var max_chance: float = 0.95
## Kurtarma başarılıysa alan hasarı bununla çarpılır.
@export_range(0.0, 1.0, 0.05) var saved_damage_multiplier: float = 0.5

@export_group("Beceriler")
@export_range(1, 10) var first_level_skill_multiplier: int = 4
@export_range(0, 10) var max_skill_over_level: int = 3
@export_range(0.0, 1.0, 0.05) var cross_class_value: float = 0.5

@export_group("Yere düşme")
## Yere düşmede 1 puan kaç can eder (issue #85). Can zarıyla aynı ölçek: 3.5'in 1 canı = 10 can.
@export_range(1, 100) var health_per_downed_point: int = 10
## Bu kadar puan altına inen ölür (3.5: -10).
@export_range(1, 50) var death_points: int = 10
## Düşüren vuruş canı en fazla bu kadar puan eksiye indirir, fazlası sayılmaz (issue #147).
@export_range(1, 10) var fall_points: int = 1
## Can çekişirken bir tur.
@export_range(0.5, 30.0, 0.5, "suffix:s") var downed_turn_seconds: float = 3.0
## Her tur kendiliğinden stabil olma ihtimali.
@export_range(0.0, 1.0, 0.01) var stabilize_chance: float = 0.1
## Aciz (ve İnatçı) yürüme hızı oranı.
@export_range(0.0, 1.0, 0.05) var disabled_speed: float = 0.4
## Yerde sürünme hızı oranı.
@export_range(0.0, 1.0, 0.01) var crawl_speed: float = 0.1
## Her Yara azami canı bu kadar düşürür.
@export_range(0.0, 0.3, 0.01) var max_health_per_wound: float = 0.1
## Bu kadar Yara'yla tekrar düşen doğrudan ölür.
@export_range(1, 10) var max_wounds: int = 3

@export_group("Kaldırma")
@export_range(0.5, 30.0, 0.5, "suffix:s") var revive_seconds: float = 4.0
@export_range(0.1, 10.0, 0.1, "suffix:s") var min_revive_seconds: float = 1.0
@export_range(0.5, 10.0, 0.1, "suffix:m") var revive_range: float = 2.0
## İlk Yardım becerisinin her puanı ve her CHA değiştiricisi süreyi bu kadar kısaltır.
@export_range(0.0, 1.0, 0.01) var revive_time_per_healing: float = 0.05
@export_range(0.0, 1.0, 0.01) var revive_time_per_cha: float = 0.05
## Kaldırılan, azami canın bu oranı + 1 canla kalkar.
@export_range(0.0, 1.0, 0.05) var revive_health: float = 0.3
## Kaldıran ya da yerdeki hasar alınca ilerleme bu hıza düşer ve bu kadar sürer.
@export_range(0.0, 1.0, 0.05) var revive_hurt_speed: float = 0.5
@export_range(0.0, 10.0, 0.1, "suffix:s") var revive_hurt_seconds: float = 1.0
## Kaldırılan ya da İkinci Nefes'le kalkan bu kadar süre hasar almaz (issue #147).
@export_range(0.0, 10.0, 0.1, "suffix:s") var revive_protection_seconds: float = 1.5

@export_group("Ölüm ve hayatta kalma")
## Normal modda ölünce kaybedilen: seviyenin toplam XP'sinin ve altının oranı.
@export_range(0.0, 1.0, 0.01) var death_xp_loss: float = 0.1
@export_range(0.0, 1.0, 0.01) var death_gold_loss: float = 0.1
## Ceset alınınca kaybın geri gelen oranı.
@export_range(0.0, 1.0, 0.05) var corpse_recovery: float = 0.75
## Ölmeden ve düşmeden geçen her süre hasar ve azami can verir.
@export_range(1.0, 600.0, 1.0, "suffix:s") var survival_seconds: float = 60.0
@export_range(0.0, 0.2, 0.01) var survival_bonus_per_step: float = 0.01
@export_range(0, 50) var survival_max_steps: int = 10

@export_group("Düşman seviyesi")
## Her seviye, 1. seviyedeki değerin bu oranı kadar ekler. Artış toplanır, birikmez (issue #86).
@export_range(0.0, 5.0, 0.01) var enemy_health_per_level: float = 0.16
@export_range(0.0, 5.0, 0.01) var enemy_damage_per_level: float = 0.09
## Seviye başına düz eklenen puanlar (aşağı yuvarlanır).
@export_range(0.0, 2.0, 0.05) var enemy_ac_per_level: float = 0.75
@export_range(0.0, 2.0, 0.05) var enemy_attack_per_level: float = 0.5
@export_range(0.0, 2.0, 0.05) var enemy_save_per_level: float = 0.35
@export_range(0.0, 2.0, 0.05) var enemy_dc_per_level: float = 0.5
## İlk oyuncudan sonraki her oyuncu için. Can ve XP'de 0.5: 2 oyuncuda 1.5 kat, yani (n + 1) / 2.
@export_range(0.0, 2.0, 0.05) var enemy_health_per_player: float = 0.5
@export_range(0.0, 1.0, 0.0025) var enemy_damage_per_player: float = 0.0625

@export_group("Tehdit")
## Tehdit = (verilen hasar + alınan hasar + yetenek tehdidi) × zırh çarpanı (issue #87).
@export_range(0.0, 10.0, 0.05) var threat_per_damage_dealt: float = 1.0
@export_range(0.0, 10.0, 0.05) var threat_per_damage_taken: float = 1.5
## Zırhın (AC - 10 - DEX) her puanı kazanılan tehdidi bu oranda artırır.
@export_range(0.0, 1.0, 0.01) var threat_per_armor: float = 0.1
## Saniyede kaybolan oran.
@export_range(0.0, 1.0, 0.01) var threat_decay: float = 0.15
## Partinin en yüksek tehdidi düşmana bu kadar metre daha yakınmış gibi görünür.
@export_range(0.0, 50.0, 0.5, "suffix:m") var threat_pull: float = 10.0
## Düşman hedef değiştirmek için en az bu kadar daha iyisini bekler. Kâğıtlı goblin tehdide bakmaz, onda bu sayı
## "yeni kahraman en az bu kadar daha yakın olmalı" demektir (issue #147).
@export_range(0.0, 10.0, 0.1, "suffix:m") var threat_switch_margin: float = 1.5
## Kışkırtma (issue #147): ağır zırhlı kahramanın vurduğu kâğıtlı goblin bu kadar süre ona döner. Meydan okuma
## bundan önce gelir. 0: kapalı.
@export_range(0.0, 10.0, 0.1, "suffix:s") var provoke_seconds: float = 2.0

@export_group("Kuşatma")
## Kahramana bu kadar yakın, dövüşebilen düşmanlar onu kuşatır (issue #147).
@export_range(0.5, 10.0, 0.1, "suffix:m") var siege_radius: float = 2.5
## Kuşatma bu kadar düşmanla başlar.
@export_range(1, 20) var siege_min_enemies: int = 3
## Kuşatanların yakın dövüş saldırı bonusu: ilk sayı siege_min_enemies düşmanda, sonrakiler her ek düşmanda.
## Daha kalabalıkta son sayı geçerli.
@export var siege_bonuses: PackedInt32Array = PackedInt32Array([2, 4, 6])
## Sınıfının zırhı (ClassData.ac_armor) en az bu kadar olan kahraman ağır zırhlıdır. Feat ve ağaçtan gelen AC
## sayılmaz: okçu feat'le ağır zırhlı olmasın. Kışkırtma da buna bakar.
@export_range(0, 30) var heavy_armor_min: int = 6
## Ağır zırhlı kahramana karşı kuşatma bonusunun bu kadarı geçerli (0.5 = yarısı).
@export_range(0.0, 1.0, 0.05) var heavy_armor_siege_share: float = 0.5

static var _rules: StatRules


static func get_rules() -> StatRules:
	if _rules == null:
		_rules = load(RULES_PATH) as StatRules
	if _rules == null:
		push_error("StatRules: %s yüklenemedi, varsayılan sayılar kullanılıyor." % RULES_PATH)
		_rules = StatRules.new()
	return _rules


## Klasördeki bütün .tres dosyaları, ada göre sıralı (ırk ve geçmiş listeleri).
## ResourceLoader.list_directory export edilmiş oyunda da çalışır.
static func load_folder(folder: String) -> Array[Resource]:
	var result: Array[Resource] = []
	var files: PackedStringArray = ResourceLoader.list_directory(folder)
	files.sort()
	for file: String in files:
		if file.ends_with(".tres"):
			result.append(load(folder + file))
	return result


# --- Statlar ve puan alımı ---

## floor((stat - 10) / 2)
static func modifier(stat_value: int) -> int:
	return floori(float(stat_value - 10) / 2.0)


## start_stat'tan stat_value'ya çıkmanın toplam maliyeti (14 = 6, 16 = 10, 18 = 16).
static func stat_cost(stat_value: int) -> int:
	var rules := get_rules()
	var total: int = 0
	for i: int in mini(stat_value - rules.start_stat, rules.step_costs.size()):
		total += rules.step_costs[i]
	return total


# --- Seviye atlama (issue #82) ---

## Bu seviyeden bir sonrakine geçmek için gereken XP. Toplamı 1000 × seviye × (seviye - 1) ÷ 2 eder.
static func xp_to_next(level: int) -> int:
	return get_rules().xp_per_level * level


## Öldürülen düşmanın XP'si: düşmanın gücü (CR) kahramanın seviyesinden ne kadar düşükse o kadar az.
static func kill_xp(challenge_rating: int, level: int) -> int:
	var rules := get_rules()
	var even_xp: float = float(xp_to_next(level)) / float(rules.kills_per_level)
	var difference: int = mini(challenge_rating - level, rules.max_cr_advantage)
	return maxi(roundi(even_xp * pow(2.0, float(difference) / float(rules.cr_step_for_double_xp))), 1)


## İlk seviyeden sonraki her seviye için can zarı ortalaması (d10 = 5,5). CON payı bonus_health'tedir.
static func level_health(hit_die: int, level: int) -> int:
	return roundi(float(hit_die + 1) / 2.0 * float(level - 1) * float(get_rules().health_per_hit_die))


static func level_stat_points(level: int) -> int:
	return floori(float(level) / float(get_rules().stat_point_every))


## Genel feat hakkı: 1, 3, 6, 9... ve ırkın ek hakkı.
static func general_feats(level: int, race_bonus: int) -> int:
	return 1 + floori(float(level) / float(get_rules().feat_every)) + race_bonus


## Sınıfın ek hakkı (Fighter): 1, 2, 4, 6... Sadece savaş feat'lerine harcanır (issue #83).
static func class_feats(level: int, has_class_feats: bool) -> int:
	return 1 + floori(float(level) / float(get_rules().class_feat_every)) if has_class_feats else 0


## Ağaç puanı (issue #84): her seviye 1.
static func total_tree_points(level: int) -> int:
	return level


# --- Saldırı, savunma, kurtarma ---

static func base_attack_bonus(progression: ClassData.BabProgression, level: int) -> int:
	match progression:
		ClassData.BabProgression.THREE_QUARTERS:
			return floori(float(level) * 0.75)
		ClassData.BabProgression.HALF:
			return floori(float(level) * 0.5)
	return level


## 3.5: iyi kurtarma 2 + seviye / 2, kötü kurtarma seviye / 3.
static func base_save(is_good: bool, level: int) -> int:
	return 2 + floori(float(level) / 2.0) if is_good else floori(float(level) / 3.0)


static func armor_class(ac_armor: int, dex_mod: int) -> int:
	return get_rules().base_armor_class + ac_armor + dex_mod


## Alan büyüsünün kurtarma zorluğu: 10 + seviye / 2 + ana stat değiştiricisi.
static func save_dc(level: int, main_mod: int) -> int:
	return get_rules().base_save_dc + floori(float(level) / 2.0) + main_mod


## (saldırı bonusu + 21 - AC) / 20, %5 ile %95 arası.
static func hit_chance(attack_bonus: int, target_ac: int) -> float:
	return _d20_chance(attack_bonus, target_ac)


## (kurtarma + 21 - zorluk) / 20, %5 ile %95 arası.
static func save_chance(save_bonus: int, dc: int) -> float:
	return _d20_chance(save_bonus, dc)


static func _d20_chance(bonus: int, target_number: int) -> float:
	var rules := get_rules()
	return clampf(float(bonus + 21 - target_number) / 20.0, rules.min_chance, rules.max_chance)


## Kahramanın dibindeki düşman sayısına göre her birinin yakın dövüş saldırı bonusu (issue #147).
## ac_armor: kahramanın sınıf zırhı.
static func siege_bonus(enemy_count: int, ac_armor: int = 0) -> int:
	var rules := get_rules()
	var index: int = mini(enemy_count - rules.siege_min_enemies, rules.siege_bonuses.size() - 1)
	var bonus: int = rules.siege_bonuses[index] if index >= 0 else 0
	return roundi(float(bonus) * rules.heavy_armor_siege_share) if is_heavy_armor(ac_armor) else bonus


## ac_armor: kahramanın sınıf zırhı.
static func is_heavy_armor(ac_armor: int) -> bool:
	return ac_armor >= get_rules().heavy_armor_min


# --- Stat etkileri ---

static func attack_damage_multiplier(is_ranged: bool, str_mod: int, dex_mod: int) -> float:
	var rules := get_rules()
	if is_ranged:
		return _multiplier(rules.ranged_damage_per_dex, dex_mod)
	return _multiplier(rules.melee_damage_per_str, str_mod)


static func attack_speed_multiplier(dex_mod: int) -> float:
	return _multiplier(get_rules().attack_speed_per_dex, dex_mod)


static func skill_damage_multiplier(main_mod: int) -> float:
	return _multiplier(get_rules().skill_damage_per_main, main_mod)


static func mana_regen_multiplier(wis_mod: int) -> float:
	return _multiplier(get_rules().mana_regen_per_wis, wis_mod)


static func aura_power_multiplier(cha_mod: int) -> float:
	return _multiplier(get_rules().aura_power_per_cha, cha_mod)


static func bonus_health(con_mod: int, level: int) -> int:
	return con_mod * level * get_rules().health_per_con


# --- Yere düşme ve kaldırma (issue #85) ---

## Canın yere düşme puanı: 0 ile -9 can = 0, -10 ile -19 = -1 ... -100 = -10. Can artıysa 0.
static func downed_points(current_health: int) -> int:
	return mini(ceili(float(current_health) / float(get_rules().health_per_downed_point)), 0)


## Kaldırma süresi (sn). feat_reduction: Saha Hekimi, 0.4 = %40 kısa.
static func revive_time(healing_ranks: float, cha_mod: int, feat_reduction: float) -> float:
	var rules := get_rules()
	var reduction: float = rules.revive_time_per_healing * floorf(healing_ranks) + rules.revive_time_per_cha * float(cha_mod)
	return maxf(rules.revive_seconds * (1.0 - reduction) * (1.0 - feat_reduction), rules.min_revive_seconds)


# --- Tehdit (issue #87) ---

static func threat_armor_multiplier(armor_bonus: int) -> float:
	return 1.0 + get_rules().threat_per_armor * float(maxi(armor_bonus, 0))


## Azalmadan sonra kalan tehdit.
static func threat_after(threat: float, seconds: float) -> float:
	return threat * pow(1.0 - get_rules().threat_decay, seconds)


## Düşmanın hedef puanı, en düşük olan seçilir: uzaklık - çekim × (tehdit / en yüksek tehdit).
static func threat_score(distance: float, threat: float, highest_threat: float, is_current: bool) -> float:
	var rules := get_rules()
	var share: float = threat / highest_threat if highest_threat > 0.0 else 0.0
	return distance - rules.threat_pull * share - (rules.threat_switch_margin if is_current else 0.0)


# --- Düşman seviyesi ve oyuncu sayısı (issue #86) ---

## 1 + enemy_health_per_level × (seviye - 1). Toplanarak artar ki 40. seviyede sayılar patlamasın.
static func enemy_health_multiplier(level: int) -> float:
	return 1.0 + get_rules().enemy_health_per_level * float(level - 1)


static func enemy_damage_multiplier(level: int) -> float:
	return 1.0 + get_rules().enemy_damage_per_level * float(level - 1)


## Seviyenin AC, saldırı bonusu, kurtarma ve zorluğa eklediği puan.
static func enemy_level_bonus(per_level: float, level: int) -> int:
	return floori(per_level * float(level - 1))


## Düşman canı ve XP'si: (oyuncu + 1) / 2 (Diablo 2'deki /players X).
static func party_health_multiplier(player_count: int) -> float:
	return 1.0 + get_rules().enemy_health_per_player * float(player_count - 1)


## Düşman hasarı: ilk oyuncudan sonraki her oyuncu için enemy_damage_per_player kadar artar.
static func party_damage_multiplier(player_count: int) -> float:
	return 1.0 + get_rules().enemy_damage_per_player * float(player_count - 1)


static func _multiplier(per_modifier: float, mod: int) -> float:
	return maxf(1.0 + per_modifier * float(mod), get_rules().min_multiplier)


# --- Beceriler ---

## (sınıf sayısı + INT değiştiricisi) her seviye (en az 1), ilk seviyede 4 katı.
static func total_skill_points(per_level: int, int_mod: int, level: int) -> int:
	var each: int = maxi(per_level + int_mod, 1)
	return each * (get_rules().first_level_skill_multiplier + level - 1)


static func max_skill_points(level: int) -> int:
	return level + get_rules().max_skill_over_level


## Harcanan puanın değeri: sınıf dışı beceride yarısı.
static func skill_ranks(points: int, is_class_skill: bool) -> float:
	return float(points) if is_class_skill else float(points) * get_rules().cross_class_value


## Becerinin toplamı: değer (aşağı yuvarlanır) + stat değiştiricisi.
static func skill_total(ranks: float, stat_mod: int) -> int:
	return floori(ranks) + stat_mod
