class_name FeatData
extends Resource
## Feat verisi (issue #83): şartlar, etiketler ve etki. Yeni feat = FOLDER altına yeni bir .tres.
## Seçilen feat'ler StatBlock'ta durur. Duruma bağlı etkiler (Behavior) FeatEffects'tedir.
##
## Ağ notu: sadece veri ve hesap, bir şey değiştirmez. Oyun sırasında dosya değişmez.

const FOLDER: String = "res://scripts/stats/data/feats/"

enum HeroType { ANY, MELEE, RANGED }

## Savaş sırasında koda bağlı etkiler. Sayıları aşağıdaki "Özel etki" alanlarından gelir.
enum Behavior {
	NONE,
	CLEAVE, ## Normal saldırıyla öldürünce yakındakine bedava vuruş (radius)
	GREAT_CLEAVE, ## Bedava vuruş da öldürürse zincir sürer
	MOBILITY, ## Yürürken AC (value)
	SPRING_ATTACK, ## Yürürken durmadan vurur
	POINT_BLANK, ## Yakındaki hedefe hasar (value = oran, radius)
	MANYSHOT, ## Ek oklar (value = ek okun hasar oranı, count = en fazla ok)
	PRECISE_SHOT, ## Kalabalıktaki hedefe isabet (value, radius)
	CROWD_FIGHTER, ## Yakında count düşman varken AC (value, radius)
	ENDURANCE, ## Can çekişirken her tur stabil olma ihtimali (value)
	DIEHARD, ## Canı eksiyken de ayakta kalır, can kaybetmez (DownedState)
	FIELD_MEDIC, ## Kaldırma süresi kısalır (value = oran), kaldırılan +count% canla kalkar
	RALLY, ## Kaldırılan müttefik hızlanır (value = oran, count = saniye)
	PROTECTOR, ## Yakındaki müttefike saldıran düşman yavaşlar (value = oran, radius, count = saniye)
}

@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
## Seçim ekranındaki başlık. Aynı zincirdekiler alt alta durur.
@export var chain: String = ""
## Seçim ekranındaki sıra.
@export var sort_order: int = 0
## Fighter'ın ek hakları sadece "savaş feat'i" etiketlilere harcanır.
@export var is_combat_feat: bool = false
@export var is_repeatable: bool = false
## Etkisi başka bir işi bekliyorsa nedeni. Boş: etkisi çalışıyor.
@export var pending_text: String = ""

@export_group("Şartlar")
@export var required_hero_type: HeroType = HeroType.ANY
@export var required_stat: StatRules.Stat = StatRules.Stat.STR
## 0: stat şartı yok.
@export_range(0, 40) var required_stat_value: int = 0
## Temel saldırı bonusu (BAB).
@export_range(0, 40) var required_bab: int = 0
@export_range(0, 40) var required_level: int = 0
@export var required_feats: Array[StringName] = []
@export var required_skill: SkillDefs.Skill = SkillDefs.Skill.PERCEPTION
## 0: beceri şartı yok. Sınıf dışı beceride puanın yarısı sayılır.
@export_range(0, 40) var required_skill_ranks: int = 0

@export_group("Sürekli etki")
@export_range(-20, 20) var attack_bonus: int = 0
@export_range(-20, 20) var armor_class: int = 0
@export_range(0, 1000) var health: int = 0
@export_range(-20, 20) var fort: int = 0
@export_range(-20, 20) var will: int = 0
## Sadece zehre karşı Fort (issue #160).
@export_range(-20, 20) var poison_fort: int = 0
## Zehir hasarından düşen oran, 0.4 = %40 az.
@export_range(0.0, 1.0, 0.05) var poison_resist: float = 0.0
## Normal saldırı hasarı, 0.2 = +%20.
@export_range(-1.0, 5.0, 0.01) var attack_damage: float = 0.0
## Saldırı hızı, 0.2 = +%20.
@export_range(-1.0, 5.0, 0.01) var attack_speed: float = 0.0
## Yaydığı auranın yarıçapı, 0.5 = +%50 (issue #87).
@export_range(0.0, 5.0, 0.01) var aura_radius: float = 0.0
@export var bonus_skill: SkillDefs.Skill = SkillDefs.Skill.PERCEPTION
@export_range(0, 20) var bonus_skill_amount: int = 0

@export_group("Özel etki")
@export var behavior: Behavior = Behavior.NONE
@export_range(0.0, 20.0, 0.05) var behavior_value: float = 0.0
@export_range(0.0, 30.0, 0.1, "suffix:m") var behavior_radius: float = 0.0
@export_range(0, 50) var behavior_count: int = 0

static var _all: Array[FeatData] = []


## Bütün feat'ler, seçim ekranı sırasıyla.
static func get_all() -> Array[FeatData]:
	if _all.is_empty():
		for item: Resource in StatRules.load_folder(FOLDER):
			if item is FeatData:
				_all.append(item)
		_all.sort_custom(func(a: FeatData, b: FeatData) -> bool: return a.sort_order < b.sort_order)
	return _all


## Tanınmayan id için null döner.
static func find(feat_id: StringName) -> FeatData:
	for feat: FeatData in get_all():
		if feat.id == feat_id:
			return feat
	return null


## Bütün şartlar: {"text": "STR 13", "have": "sende 10" ya da boş, "met": tutuyor mu}.
func get_requirements(block: StatBlock) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if required_hero_type == HeroType.MELEE:
		result.append(_requirement("Yakın dövüş kahramanı", not block.is_ranged))
	if required_hero_type == HeroType.RANGED:
		result.append(_requirement("Menzilli kahraman", block.is_ranged))
	if required_stat_value > 0:
		result.append(_requirement("%s %d" % [StatRules.STAT_NAMES[required_stat], required_stat_value],
			block.get_stat(required_stat) >= required_stat_value, "sende %d" % block.get_stat(required_stat)))
	if required_bab > 0:
		result.append(_requirement("BAB %d" % required_bab, block.get_bab() >= required_bab, "sende %d" % block.get_bab()))
	if required_level > 0:
		result.append(_requirement("Seviye %d" % required_level, block.level >= required_level))
	for feat_id: StringName in required_feats:
		var feat: FeatData = find(feat_id)
		result.append(_requirement(feat.display_name if feat != null else String(feat_id), block.has_feat(feat_id)))
	if required_skill_ranks > 0:
		var ranks: float = block.get_skill_ranks(required_skill)
		result.append(_requirement("%s değeri %d" % [SkillDefs.NAMES[required_skill], required_skill_ranks],
			ranks >= float(required_skill_ranks), "sende %s" % str(ranks).trim_suffix(".0").replace(".", ",")))
	return result


func _requirement(text: String, met: bool, have: String = "") -> Dictionary:
	return {"text": text, "have": have, "met": met}


## Bu yapının tutmadığı şartlar, oyuncuya gösterilecek yazıyla. Boş: hepsi tamam.
func get_missing(block: StatBlock) -> PackedStringArray:
	var missing: PackedStringArray = []
	for requirement: Dictionary in get_requirements(block):
		if not requirement["met"]:
			missing.append("%s gerekli%s" % [requirement["text"], "" if requirement["have"] == "" else ", " + requirement["have"]])
	return missing
