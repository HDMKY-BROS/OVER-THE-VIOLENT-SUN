class_name ClassData
extends Resource
## D&D 3.5 tarzı sınıf verisi (issue #81): can zarı, BAB, kurtarmalar, beceriler
## ve bu sınıftaki kahramanın önerilen puan dağılımı.
## Oyun sırasında değiştirilmez, aynı dosya paylaşılır.

## Saldırı bonusunun (BAB) seviyeyle büyüme hızı.
enum BabProgression {
	FULL, ## Seviye başına 1
	THREE_QUARTERS, ## Seviye başına 3/4
	HALF, ## Seviye başına 1/2
}

@export var id: StringName = &""
@export var display_name: String = ""
## Can zarı (d10 = 10). Her seviyede ortalaması kadar can verir (StatRules.level_health).
@export_range(4, 12, 2) var hit_die: int = 8
@export var bab_progression: BabProgression = BabProgression.FULL

## Fighter gibi sınıfların ek feat hakkı (seviye 1, 2, 4, 6...).
@export var has_class_feats: bool = false

@export_group("İyi kurtarmalar")
@export var good_fort: bool = false
@export var good_ref: bool = false
@export var good_will: bool = false

@export_group("Beceriler")
@export_range(0, 12) var skill_points_per_level: int = 2
@export var class_skills: Array[SkillDefs.Skill] = []

@export_group("Kahraman")
## Yetenek hasarını büyüten stat.
@export var main_stat: StatRules.Stat = StatRules.Stat.STR
## AC'ye eklenen zırh. Health.armor'dan (yüzde azaltma) ayrıdır.
@export_range(0, 30) var ac_armor: int = 0
## Önerilen dağılım, sırasıyla STR, DEX, CON, INT, WIS, CHA (ırk bonusu hariç).
@export var recommended_stats: PackedInt32Array = PackedInt32Array([8, 8, 8, 8, 8, 8])
