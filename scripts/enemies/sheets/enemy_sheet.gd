class_name EnemySheet
extends Resource
## Düşman karakter kâğıdının ortak bölümü (issue #168): seviye, altı stat, sınıf ve feat'ler.
## Boss'lar BossProfile, normal düşmanlar MinionSheet kullanır.
##
## Ağ notu: oyun sırasında değişmez. Hesapların sonucunu sadece sunucu kullanır.

## Düşman tipinin id'si, ör. "miniboss".
@export var archetype_id: String = ""

@export_group("Altı stat")
## Saldırı bonusu, AC, kurtarmalar ve alan zorluğu bunlardan, kahramanların formülüyle (StatBlock) çıkar.
@export_range(1, 40) var level: int = 1
## STR, DEX, CON, INT, WIS, CHA.
@export var stats: PackedInt32Array = PackedInt32Array([10, 10, 10, 10, 10, 10])
## BAB hızı, iyi kurtarmalar, ana stat ve AC zırhı.
@export var class_data: ClassData
## Kahramanlarla ortak feat'lerin id'leri (FeatData.FOLDER). Sürekli etkileri (isabet, hasar, AC, Fort) işler.
@export var feats: Array[StringName] = []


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
			push_error("EnemySheet: %s adlı feat yok." % feat_id)
			continue
		block.feats.append(feat_id)
	return block
