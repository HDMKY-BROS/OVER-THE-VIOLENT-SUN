class_name ArpgHeroData
extends Resource
## Diablo ARPG seferindeki oynanabilir kahraman sınıfı, görünüm renkleri, temel statları ve yetenek listesi.

enum HeroClass {
	TANK,
	WARRIOR,
	MAGE,
}

@export var id: String = ""
@export var display_name: String = ""
@export var title: String = ""
@export var hero_class: HeroClass = HeroClass.WARRIOR
@export_multiline var summary: String = ""
@export var portrait_path: String = ""

@export var primary_color: Color = Color(0.2, 0.4, 0.95)
@export var secondary_color: Color = Color(0.75, 0.6, 0.35)
@export var accent_color: Color = Color(1.0, 0.62, 0.18)

@export var max_health: int = 500
@export var health_regen: float = 2.5
@export var max_mana: float = 260.0
@export var mana_regen: float = 7.0
@export var move_speed: float = 5.2
@export var attack_damage: int = 30
@export var attack_speed: float = 1.3
@export var attack_range: float = 2.0
@export var armor: float = 8.0
@export var is_ranged: bool = false
@export var projectile_color: Color = Color(0.6, 0.9, 1.0)

@export var skills: Array[ArpgSkillData] = []

## Stat sistemi (issue #81). Boşsa kahraman sadece yukarıdaki eski değerlerle oynanır.
@export var stat_class: ClassData
@export var default_background: BackgroundData
## Yetenek ağacı (issue #84). Boşsa ya da stat sistemi kapalıysa skills listesi aynen kullanılır.
@export var skill_tree: SkillTreeData

## Paralı asker: var olan bir kahramanın geçici adla kopyası (HeroCatalog.create_mercenary, issue #85).
var is_mercenary: bool = false


## Co-op'ta istemciye giden kimlik. Paralı asker aynı id'yi taşır ama ayırt edilir.
func get_net_id() -> String:
	return id + "*" if is_mercenary else id


func get_class_label() -> String:
	match hero_class:
		HeroClass.TANK:
			return "TANK"
		HeroClass.WARRIOR:
			return "SAVAŞÇI"
		HeroClass.MAGE:
			return "BÜYÜCÜ"
	return "KAHRAMAN"
