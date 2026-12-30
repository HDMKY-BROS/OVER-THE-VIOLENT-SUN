class_name SkillTreeNode
extends Resource
## Yetenek ağacının bir düğümü (issue #84): şartlar, etkiler ve kademe seçenekleri.
## Oyun sırasında değişmez. Oyuncunun puanları SkillTreeState'tedir.

enum Type { ACTIVE, PASSIVE, MASTERY }
## Yeteneğin asıl tuşu. Değerler HeroAbilityController'daki yuva numaralarıdır.
enum SkillKey { Q = 1, W = 2, E = 3, R = 4 }

const TYPE_NAMES: PackedStringArray = ["Aktif yetenek", "Pasif", "Ustalık"]

## Kayıt dosyasına yazılır, sonradan değiştirme.
@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var type: Type = Type.PASSIVE
@export_range(1, 40) var max_rank: int = 5

@export_group("Şartlar")
## Kademe seviyeleri: 1, 6, 12, 18, 24, 30.
@export_range(1, 40) var required_level: int = 1
@export var required_nodes: Array[StringName] = []
@export var required_stat: StatRules.Stat = StatRules.Stat.STR
## 0: stat şartı yok.
@export_range(0, 40) var required_stat_value: int = 0
## "Ya bu ya şu": aynı gruptaki düğümlerden sadece biri alınır. Boş: grup yok.
@export var exclusive_group: StringName = &""

@export_group("Pasif ve ustalık")
## Puan başına etkiler. Yetenek etkileri sınıf kökünde bütün yeteneklere,
## dalda sadece o dalın yeteneklerine işler.
@export var modifiers: Array[SkillModifier] = []

## Bu pasif alınınca Aelira'nın Q'su bu etkileri de temizler (issue #189). Boş: arınma düğümü değil.
@export var cleanses: Array[HeroStatusEffects.Kind] = []

@export_group("Aktif yetenek")
## Kahramanın yetenek listesindeki id, ör. "veyra_q".
@export var skill_id: String = ""
@export var default_key: SkillKey = SkillKey.Q
## Kademelerin ikişer seçeneği. Kaç puanla açıldıkları skill_tree_rules.tres'tedir.
@export var bronze: Array[SkillUpgrade] = []
@export var silver: Array[SkillUpgrade] = []
@export var gold: Array[SkillUpgrade] = []


func is_active() -> bool:
	return type == Type.ACTIVE


## R yetenekleri sadece R'ye, diğerleri sadece Q / W / E'ye takılır.
func is_ultimate() -> bool:
	return is_active() and default_key == SkillKey.R


func get_required_level() -> int:
	return maxi(required_level, SkillTreeRules.get_rules().ultimate_min_level) if is_ultimate() else required_level


## Bu seviyede basılabilecek en fazla puan: şartın üstündeki her seviye için 1.
func get_rank_cap(level: int) -> int:
	return clampi(level - get_required_level() + 1, 0, max_rank)


func get_upgrades(tier: int) -> Array[SkillUpgrade]:
	match tier:
		0:
			return bronze
		1:
			return silver
	return gold
