class_name BossProfile
extends Resource
## Bir boss'un bütün ayarları (issue #159). Dosyalar scripts/enemies/bosses/data/ altında durur ve
## Inspector'dan değişir.
##
## Sadece isteyen harita kullanır: CombatTestMap bunu HordeDirector.boss_profiles'a yazar. Yazılmayan
## yerde (Bölüm I ve II) aynı düşman tipi EnemyArchetype'taki sabit değerleriyle kalır.
##
## Ağ notu: değerleri sadece sunucu okur. Oyun sırasında dosya değişmez.

## EnemyArchetype tipi, ör. "miniboss". Görünüş, hız ve menzil o tipten gelir.
@export var archetype_id: String = ""

@export_group("Elle ayarlanan güç")
## 1. seviye canı. Dalga ve parti çarpanları bunun üstüne gelir.
@export_range(1, 50000) var max_health: int = 100
## 1. seviye normal vuruş hasarı, feat'lerden önce.
@export_range(1, 1000) var damage: int = 10

@export_group("Altı stat")
## Saldırı bonusu, AC, kurtarmalar ve alan zorluğu bunlardan, kahramanların formülüyle (StatBlock) çıkar.
@export_range(1, 40) var level: int = 1
## STR, DEX, CON, INT, WIS, CHA.
@export var stats: PackedInt32Array = PackedInt32Array([10, 10, 10, 10, 10, 10])
## BAB hızı, iyi kurtarmalar, ana stat ve AC zırhı.
@export var class_data: ClassData
## Kahramanlarla ortak feat'lerin id'leri (FeatData.FOLDER). Sürekli etkileri (isabet, hasar, AC, Fort) işler.
@export var feats: Array[StringName] = []

@export_group("İşaretli saldırılar")
## Azami canın oranı. Ref kurtarması başarılıysa StatRules.saved_damage_multiplier ile çarpılır.
@export_range(0.0, 1.0, 0.01) var telegraph_health_fraction: float = 0.5
@export_range(0.1, 5.0, 0.05, "suffix:s") var charge_fill_seconds: float = 1.0
@export_range(0.5, 10.0, 0.1, "suffix:m") var charge_width: float = 2.4
@export_range(1.0, 30.0, 0.5, "suffix:m") var charge_length: float = 12.0
@export_range(0.1, 5.0, 0.05, "suffix:s") var ring_fill_seconds: float = 1.6
@export_range(0.5, 15.0, 0.1, "suffix:m") var ring_radius: float = 5.0


## Statları kahramanların kullandığı StatBlock'a koyar. Formül burada yazılmaz.
func create_stat_block() -> StatBlock:
	var block := StatBlock.new()
	block.class_data = class_data
	block.level = level
	block.bought = stats.duplicate()
	block.level_points.resize(StatRules.STAT_COUNT)
	block.skill_points.resize(SkillDefs.NAMES.size())
	for feat_id: StringName in feats:
		if FeatData.find(feat_id) == null:
			push_error("BossProfile: %s adlı feat yok." % feat_id)
			continue
		block.feats.append(feat_id)
	return block
