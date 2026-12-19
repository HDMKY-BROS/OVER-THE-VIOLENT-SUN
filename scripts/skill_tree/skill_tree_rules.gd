class_name SkillTreeRules
extends Resource
## Yetenek ağacının ayar sayıları (issue #84). Inspector'dan değişir:
## scripts/skill_tree/data/skill_tree_rules.tres

const RULES_PATH: String = "res://scripts/skill_tree/data/skill_tree_rules.tres"
const TIER_NAMES: PackedStringArray = ["Bronz", "Gümüş", "Altın"]

## İlk puandan sonraki her puan yetenek gücünü bu kadar artırır.
@export_range(0.0, 1.0, 0.01) var damage_per_rank: float = 0.08
## İlk puandan sonraki her puan bekleme süresini bu kadar uzatır.
@export_range(0.0, 1.0, 0.01) var cooldown_per_rank: float = 0.03
## Dalın son aktifi, dalın diğer aktiflerindeki her puan için bu kadar güçlenir.
@export_range(0.0, 1.0, 0.01) var synergy_per_rank: float = 0.05
## Bronz, gümüş ve altın kademenin açıldığı puan.
@export var upgrade_ranks: PackedInt32Array = PackedInt32Array([1, 4, 7])
## R yetenekleri en erken bu seviyede açılır.
@export_range(1, 40) var ultimate_min_level: int = 6
## Azaltmalar (bekleme, mana) bir değeri en fazla bu orana indirir.
@export_range(0.05, 1.0, 0.05) var min_multiplier: float = 0.3

static var _rules: SkillTreeRules


static func get_rules() -> SkillTreeRules:
	if _rules == null:
		_rules = load(RULES_PATH) as SkillTreeRules
	if _rules == null:
		push_error("SkillTreeRules: %s yüklenemedi, varsayılan sayılar kullanılıyor." % RULES_PATH)
		_rules = SkillTreeRules.new()
	return _rules
