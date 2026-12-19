class_name RaceData
extends Resource
## Irk verisi (issue #81). Yeni ırk = scripts/stats/data/races/ altına yeni bir .tres.
## Bonuslar puan alımından sonra eklenir.

const FOLDER: String = "res://scripts/stats/data/races/"

@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var trait_text: String = ""

@export_group("Stat bonusları")
@export_range(-10, 10) var str_bonus: int = 0
@export_range(-10, 10) var dex_bonus: int = 0
@export_range(-10, 10) var con_bonus: int = 0
@export_range(-10, 10) var int_bonus: int = 0
@export_range(-10, 10) var wis_bonus: int = 0
@export_range(-10, 10) var cha_bonus: int = 0

@export_group("Feat")
## Seviye 1'de gelen ek genel feat hakkı.
@export_range(0, 5) var bonus_feats: int = 0

@export_group("Şimdilik sadece veri")
@export_range(0, 5) var bonus_skill_points: int = 0
@export var night_vision: bool = false


func get_bonus(stat: StatRules.Stat) -> int:
	match stat:
		StatRules.Stat.STR:
			return str_bonus
		StatRules.Stat.DEX:
			return dex_bonus
		StatRules.Stat.CON:
			return con_bonus
		StatRules.Stat.INT:
			return int_bonus
		StatRules.Stat.WIS:
			return wis_bonus
		StatRules.Stat.CHA:
			return cha_bonus
	return 0
