class_name SkillDefs
extends RefCounted
## 9 becerinin listesi: adı ve bağlı olduğu stat (issue #81).
## Şimdilik sadece veri ve karakter ekranı. Etkileri ayrı işlerde bağlanacak.

enum Skill {
	PERCEPTION, ## Algı
	STEALTH, ## Gizlilik
	TRACKING, ## İz Sürme
	HEALING, ## İlk Yardım
	CONCENTRATION, ## Konsantrasyon
	ATHLETICS, ## Atletizm
	BALANCE, ## Denge ve Kaçış
	TRAPS, ## Tuzak ve Kilit
	PERSUASION, ## İkna
}

## Skill sırasıyla görünen adlar.
const NAMES: PackedStringArray = [
	"Algı", "Gizlilik", "İz Sürme", "İlk Yardım", "Konsantrasyon",
	"Atletizm", "Denge ve Kaçış", "Tuzak ve Kilit", "İkna",
]

## Skill sırasıyla bağlı stat.
const KEY_STATS: Array[StatRules.Stat] = [
	StatRules.Stat.WIS, StatRules.Stat.DEX, StatRules.Stat.WIS, StatRules.Stat.WIS, StatRules.Stat.CON,
	StatRules.Stat.STR, StatRules.Stat.DEX, StatRules.Stat.INT, StatRules.Stat.CHA,
]
