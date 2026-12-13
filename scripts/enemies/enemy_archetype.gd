class_name EnemyArchetype
extends RefCounted
## Arena Horde modundaki 5 düşman/yaratık tipinin tanımı.

var id: String = "melee"
var display_name: String = "Kül Sürüngeni"
var max_health: int = 95
var armor: float = 0.0
var move_speed: float = 3.7
var damage: int = 10
var attack_speed: float = 1.0
var attack_range: float = 1.5
var is_ranged: bool = false
var is_boss: bool = false
var body_scale: float = 1.0
var base_color: Color = Color(0.88, 0.16, 0.16)
var accent_color: Color = Color(1.0, 0.45, 0.2)
var gold_reward: int = 12
var xp_reward: int = 20


static func create(archetype_id: String, wave_number: int = 1) -> EnemyArchetype:
	var a := EnemyArchetype.new()
	a.id = archetype_id
	match archetype_id:
		"runner":
			a.display_name = "Köz Tazısı"
			a.max_health = 62
			a.armor = 0.0
			a.move_speed = 5.4
			a.damage = 9
			a.attack_speed = 1.55
			a.attack_range = 1.4
			a.body_scale = 0.82
			a.base_color = Color(0.95, 0.42, 0.12)
			a.accent_color = Color(1.0, 0.8, 0.25)
			a.gold_reward = 14
			a.xp_reward = 24
		"ranged":
			a.display_name = "Gölge Okçusu"
			a.max_health = 78
			a.armor = 2.0
			a.move_speed = 3.3
			a.damage = 14
			a.attack_speed = 0.9
			a.attack_range = 8.5
			a.is_ranged = true
			a.body_scale = 0.96
			a.base_color = Color(0.55, 0.18, 0.72)
			a.accent_color = Color(0.95, 0.35, 1.0)
			a.gold_reward = 18
			a.xp_reward = 30
		"golem":
			a.display_name = "Obsidyen Golem"
			a.max_health = 320
			a.armor = 7.0
			a.move_speed = 2.55
			a.damage = 25
			a.attack_speed = 0.7
			a.attack_range = 1.95
			a.body_scale = 1.5
			a.base_color = Color(0.24, 0.22, 0.28)
			a.accent_color = Color(1.0, 0.42, 0.1)
			a.gold_reward = 36
			a.xp_reward = 62
		"boss":
			a.display_name = "Güneş Muhafızı"
			a.max_health = 920
			a.armor = 10.0
			a.move_speed = 3.0
			a.damage = 34
			a.attack_speed = 0.85
			a.attack_range = 2.4
			a.is_boss = true
			a.body_scale = 2.0
			a.base_color = Color(0.52, 0.08, 0.08)
			a.accent_color = Color(1.0, 0.72, 0.16)
			a.gold_reward = 160
			a.xp_reward = 220
		_:
			a.id = "melee"
			a.display_name = "Kül Sürüngeni"
			a.max_health = 95
			a.armor = 1.0
			a.move_speed = 3.7
			a.damage = 11
			a.attack_speed = 1.05
			a.attack_range = 1.5
			a.body_scale = 1.0
			a.base_color = Color(0.86, 0.16, 0.16)
			a.accent_color = Color(1.0, 0.5, 0.25)
			a.gold_reward = 12
			a.xp_reward = 20

	# Dalga ilerledikçe can ve hasar ölçeklenir.
	var scale_steps: int = maxi(wave_number - 1, 0)
	if scale_steps > 0:
		var hp_mult: float = 1.0 + float(scale_steps) * 0.16
		var dmg_mult: float = 1.0 + float(scale_steps) * 0.09
		a.max_health = roundi(float(a.max_health) * hp_mult)
		a.damage = roundi(float(a.damage) * dmg_mult)

	return a
