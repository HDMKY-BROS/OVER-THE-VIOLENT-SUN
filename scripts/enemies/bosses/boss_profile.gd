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
## Bir özel saldırı bitince sıradakine kadar nefes payı.
@export_range(0.5, 20.0, 0.1, "suffix:s") var special_interval: float = 3.0

@export_group("Yön")
## Baktığı yönün çevresindeki toplam açı. Ön ve sırt dışında kalan yan taraf ×1'dir.
@export_range(0.0, 360.0, 5.0, "suffix:°") var front_degrees: float = 120.0
@export_range(0.0, 360.0, 5.0, "suffix:°") var back_degrees: float = 120.0
@export_range(0.0, 5.0, 0.05) var front_damage: float = 0.75
@export_range(0.0, 5.0, 0.05) var back_damage: float = 1.5
## Dönüş hızı, saniyede. Küçüldükçe arkasına geçmek kolaylaşır.
@export_range(10.0, 720.0, 5.0, "suffix:°/s") var turn_degrees: float = 100.0
## Hedef bu açının içindeyse normal vuruş yapabilir.
@export_range(10.0, 360.0, 5.0, "suffix:°") var attack_arc_degrees: float = 120.0

@export_group("Hücum")
## İşaret dolduktan sonra hattı geçme süresi.
@export_range(0.05, 2.0, 0.05, "suffix:s") var charge_dash_seconds: float = 0.35
## Duvar yüzünden çizgi bundan kısa kalacaksa hücum etmez.
@export_range(0.5, 30.0, 0.5, "suffix:m") var min_charge_length: float = 3.0
## Kimseye çarpmayan hücumdan sonraki sersemleme. Kontrol direncinden etkilenmez.
@export_range(0.0, 10.0, 0.1, "suffix:s") var stagger_seconds: float = 3.0
## Sersemken her yönden gelen hasarın çarpanı.
@export_range(0.0, 5.0, 0.05) var stagger_damage: float = 1.75

@export_group("Kesilebilen büyü")
@export_range(0.5, 10.0, 0.1, "suffix:s") var cast_seconds: float = 3.0
## Azami canın oranı.
@export_range(0.0, 1.0, 0.01) var heal_fraction: float = 0.1
## Canı bu oranın altına inmeden büyü yapmaz.
@export_range(0.0, 1.0, 0.05) var cast_below_health: float = 0.8
@export_range(1.0, 120.0, 1.0, "suffix:s") var cast_interval: float = 18.0
## Dövüş boyunca en fazla bu kadar kez iyileşir. Bozulan büyü sayılmaz.
@export_range(0, 10) var max_heals: int = 2

@export_group("İkinci aşama")
@export_range(0.0, 1.0, 0.05) var phase_two_health: float = 0.5
@export_range(0.1, 5.0, 0.05) var phase_two_move_speed: float = 1.25
@export_range(0.1, 5.0, 0.05) var phase_two_attack_speed: float = 1.2
@export_range(0.5, 20.0, 0.1, "suffix:s") var phase_two_special_interval: float = 2.2
## Kararlı Hücum: peş peşe hücum sayısı.
@export_range(1, 10) var phase_two_charges: int = 3
## İkinci ve sonraki hücumların işaret süresi.
@export_range(0.1, 5.0, 0.05, "suffix:s") var repeat_charge_fill_seconds: float = 0.8

@export_group("Yarma (boss hali)")
@export_range(0.0, 10.0, 0.1, "suffix:m") var cleave_radius: float = 3.0
## Normal vuruşun oranı.
@export_range(0.0, 2.0, 0.05) var cleave_damage: float = 0.5

@export_group("Kontrol direnci")
## Donma ve sersemletme en fazla bu kadar sürer, yeni isabetler uzatmaz.
@export_range(0.1, 10.0, 0.1, "suffix:s") var max_control_seconds: float = 1.5
## Etki bitince bu kadar süre yenisi tutmaz. Büyü sırasında sayılmaz.
@export_range(0.0, 60.0, 0.5, "suffix:s") var control_resist_seconds: float = 6.0

@export_group("Test botları")
## Bot işareti ya da büyüyü bu kadar geç fark eder.
@export_range(0.0, 2.0, 0.05, "suffix:s") var bot_reaction_seconds: float = 0.35
## Botun işareti ya da büyüyü hiç fark etmeme ihtimali.
@export_range(0.0, 1.0, 0.05) var bot_mistake_chance: float = 0.15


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
