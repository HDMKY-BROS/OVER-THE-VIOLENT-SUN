class_name ArpgSkillData
extends Resource
## Diablo ARPG seferindeki tek bir kahraman yeteneğinin veri tanımı.

enum TargetType {
	PASSIVE,
	SELF_INSTANT,
	DIRECTION,
	POINT_AOE,
	DASH,
}

@export var id: String = ""
@export var display_name: String = ""
@export var key_label: String = "Q"
@export_multiline var description: String = ""
@export var cooldown: float = 5.0
@export var mana_cost: float = 40.0
@export var cast_range: float = 10.0
@export var radius: float = 3.0
@export var target_type: TargetType = TargetType.DIRECTION
@export var accent_color: Color = Color(1.0, 0.62, 0.18)


static func create(
	p_id: String,
	p_name: String,
	p_key: String,
	p_desc: String,
	p_cd: float,
	p_mana: float,
	p_range: float,
	p_radius: float,
	p_type: TargetType,
	p_color: Color
) -> ArpgSkillData:
	var s := ArpgSkillData.new()
	s.id = p_id
	s.display_name = p_name
	s.key_label = p_key
	s.description = p_desc
	s.cooldown = p_cd
	s.mana_cost = p_mana
	s.cast_range = p_range
	s.radius = p_radius
	s.target_type = p_type
	s.accent_color = p_color
	return s
