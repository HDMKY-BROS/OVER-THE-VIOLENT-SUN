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
var is_miniboss: bool = false
var body_scale: float = 1.0
var base_color: Color = Color(0.88, 0.16, 0.16)
var accent_color: Color = Color(1.0, 0.45, 0.2)
var gold_reward: int = 12
var xp_reward: int = 20
## Taraf (issue #77). Bugünkü bütün tipler güneş yaratığıdır.
var faction: Faction.Id = Faction.Id.SUN_CREATURES

# D&D 3.5 tarzı savaş değerleri (issue #81). Sadece stat sistemi açık bir kahramanla
# vuruşurken kullanılır (CombatStats). Buradaki varsayılanlar "melee" tipinindir.
## Yüksek AC daha zor vurulur. Çevik düşmanlarda (runner, stalker, goblin) yüksektir.
var armor_class: int = 10
var attack_bonus: int = 5
var fort: int = 2
var ref: int = 1
var will: int = 0
## Alan saldırılarının Ref kurtarma zorluğu.
var save_dc: int = 12
## Düşmanın gücü (3.5: CR). Kahramanın seviyesiyle karşılaştırılıp XP verilir (issue #82).
var challenge_rating: int = 1
## Oyuncu sayısının XP çarpanı (issue #86).
var xp_multiplier: float = 1.0
## Karakter kâğıdındaki seviye (issue #168). 0: kâğıdı yok, üstüne gelince ad yazmaz.
var sheet_level: int = 0
## Goblin Şefi (MinionSheet.is_chief).
var is_chief: bool = false
## Meydan okunabilir (MinionSheet.is_tauntable).
var is_tauntable: bool = false
## Kontrol direnci (MinionSheet, issue #147). 0: yok.
var max_control_seconds: float = 0.0
var control_resist_seconds: float = 0.0
## Uyarı veren düşmanın rengi (MinionSheet.effect_color, issue #160). Saydam: yok.
var effect_color: Color = Color.TRANSPARENT
var telegraph_pattern: Telegraph.Pattern = Telegraph.Pattern.NONE
## MinionSheet.is_healer.
var is_healer: bool = false


static func create(archetype_id: String, wave_number: int = 1) -> EnemyArchetype:
	var a := EnemyArchetype.new()
	a.id = archetype_id
	match archetype_id:
		"runner":
			a._set_combat_stats(15, 6, 1, 5, 0, 12)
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
			a._set_combat_stats(12, 6, 1, 3, 2, 12)
			a.challenge_rating = 2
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
			a._set_combat_stats(8, 8, 7, -1, 1, 13)
			a.challenge_rating = 4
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
		"spider":
			a._set_combat_stats(14, 6, 3, 4, 0, 12)
			a.challenge_rating = 2
			a.display_name = "Zehirli Orman Örümceği"
			a.max_health = 92
			a.armor = 1.0
			a.move_speed = 5.0
			a.damage = 14
			a.attack_speed = 1.45
			a.attack_range = 1.75
			a.body_scale = 1.0
			a.base_color = Color(0.18, 0.42, 0.24)
			a.accent_color = Color(0.45, 0.98, 0.36)
			a.gold_reward = 18
			a.xp_reward = 32
		"stalker":
			a._set_combat_stats(16, 7, 2, 6, 2, 13)
			a.challenge_rating = 3
			a.display_name = "Sis Gölgesi"
			a.max_health = 118
			a.armor = 2.0
			a.move_speed = 4.55
			a.damage = 18
			a.attack_speed = 1.35
			a.attack_range = 1.65
			a.body_scale = 1.0
			a.base_color = Color(0.22, 0.26, 0.42)
			a.accent_color = Color(0.42, 0.88, 0.92)
			a.gold_reward = 22
			a.xp_reward = 38
		"miniboss":
			a._set_combat_stats(14, 9, 7, 3, 4, 14)
			a.challenge_rating = 6
			a.display_name = "Kara Şövalye Vaelor"
			a.max_health = 680
			a.armor = 8.0
			a.move_speed = 3.45
			a.damage = 26
			a.attack_speed = 0.95
			a.attack_range = 2.25
			a.is_miniboss = true
			a.body_scale = 1.65
			a.base_color = Color(0.28, 0.08, 0.22)
			a.accent_color = Color(0.95, 0.22, 0.36)
			a.gold_reward = 135
			a.xp_reward = 180
		"miniboss_witch":
			a._set_combat_stats(13, 9, 4, 4, 7, 15)
			a.challenge_rating = 7
			a.display_name = "Sis Cadısı Vespera"
			a.max_health = 760
			a.armor = 6.0
			a.move_speed = 3.25
			a.damage = 28
			a.attack_speed = 0.92
			a.attack_range = 9.0
			a.is_ranged = true
			a.is_miniboss = true
			a.body_scale = 1.5
			a.base_color = Color(0.32, 0.14, 0.48)
			a.accent_color = Color(0.76, 0.34, 1.0)
			a.gold_reward = 165
			a.xp_reward = 220
		"miniboss_flame":
			a._set_combat_stats(15, 10, 8, 4, 5, 15)
			a.challenge_rating = 8
			a.display_name = "Alev Başkomutanı Ignis"
			a.max_health = 920
			a.armor = 10.0
			a.move_speed = 3.55
			a.damage = 34
			a.attack_speed = 1.0
			a.attack_range = 2.35
			a.is_miniboss = true
			a.body_scale = 1.75
			a.base_color = Color(0.56, 0.14, 0.06)
			a.accent_color = Color(1.0, 0.62, 0.14)
			a.gold_reward = 210
			a.xp_reward = 280
		"sun_god_boss":
			a._set_combat_stats(17, 12, 10, 6, 9, 18)
			a.challenge_rating = 13
			a.display_name = "Güneş Tanrısı Solarius"
			a.max_health = 1520
			a.armor = 13.0
			a.move_speed = 3.45
			a.damage = 44
			a.attack_speed = 0.95
			a.attack_range = 2.85
			a.is_boss = true
			a.body_scale = 2.25
			a.base_color = Color(0.75, 0.18, 0.06)
			a.accent_color = Color(1.0, 0.80, 0.22)
			a.gold_reward = 420
			a.xp_reward = 520
		"forest_boss":
			a._set_combat_stats(15, 11, 10, 5, 7, 17)
			a.challenge_rating = 10
			a.display_name = "Orman Efendisi Sylvarok"
			a.max_health = 1150
			a.armor = 11.0
			a.move_speed = 3.55
			a.damage = 38
			a.attack_speed = 0.90
			a.attack_range = 2.6
			a.is_boss = true
			a.body_scale = 2.0
			a.base_color = Color(0.14, 0.36, 0.30)
			a.accent_color = Color(0.28, 0.98, 0.72)
			a.gold_reward = 240
			a.xp_reward = 340
		# Goblinler (issue #78): kervan baskınının yapanlar, taraf: GOBLINS.
		# Model sonra yapılacak; şimdilik küçük ve yeşil iskelet (EnemyVisualBuilder).
		"goblin":
			a._set_combat_stats(14, 5, 1, 3, 0, 11)
			a.display_name = "Goblin Akıncı"
			a.max_health = 70
			a.armor = 1.0
			a.move_speed = 4.2
			a.damage = 9
			a.attack_speed = 1.3
			a.attack_range = 1.4
			a.body_scale = 0.85
			a.base_color = Color(0.32, 0.58, 0.22)
			a.accent_color = Color(0.74, 0.95, 0.30)
			a.gold_reward = 10
			a.xp_reward = 16
			a.faction = Faction.Id.GOBLINS
		"goblin_archer":
			a._set_combat_stats(14, 5, 1, 3, 0, 11)
			a.display_name = "Goblin Sapancı"
			a.max_health = 55
			a.armor = 0.0
			a.move_speed = 3.8
			a.damage = 11
			a.attack_speed = 0.85
			a.attack_range = 7.5
			a.is_ranged = true
			a.body_scale = 0.82
			a.base_color = Color(0.36, 0.52, 0.20)
			a.accent_color = Color(0.86, 0.92, 0.36)
			a.gold_reward = 13
			a.xp_reward = 20
			a.faction = Faction.Id.GOBLINS
		"boss":
			a._set_combat_stats(14, 10, 9, 4, 6, 16)
			a.challenge_rating = 9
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


## Düşmanı verilen seviyeye ve oyuncu sayısına göre büyütür (issue #86). create'in wave_number
## ölçeğinden ayrıdır; HordeDirector wave_number = 1 ile oluşturup bunu çağırır.
func apply_level(level: int, player_count: int) -> void:
	var rules := StatRules.get_rules()
	max_health = roundi(float(max_health) * StatRules.enemy_health_multiplier(level) * StatRules.party_health_multiplier(player_count))
	damage = roundi(float(damage) * StatRules.enemy_damage_multiplier(level) * StatRules.party_damage_multiplier(player_count))
	armor_class += StatRules.enemy_level_bonus(rules.enemy_ac_per_level, level)
	attack_bonus += StatRules.enemy_level_bonus(rules.enemy_attack_per_level, level)
	var save_bonus: int = StatRules.enemy_level_bonus(rules.enemy_save_per_level, level)
	fort += save_bonus
	ref += save_bonus
	will += save_bonus
	save_dc += StatRules.enemy_level_bonus(rules.enemy_dc_per_level, level)
	challenge_rating += level - 1
	xp_multiplier = StatRules.party_health_multiplier(player_count)


## Altı statlı boss'un değerlerini uygular (issue #159). create'ten sonra, seviye ve çarpanlardan önce çağrılır.
func apply_boss_profile(profile: BossProfile) -> void:
	var block: StatBlock = profile.create_stat_block()
	max_health = profile.max_health
	damage = roundi(float(profile.damage) * (1.0 + block.sum_feats(&"attack_damage")))
	_apply_stat_block(block)


## Karakter kâğıtlı normal düşman (issue #168). Kâğıtta yazmayanlar temel tipten gelir.
static func create_from_sheet(sheet: MinionSheet) -> EnemyArchetype:
	var a: EnemyArchetype = create(sheet.base_archetype_id)
	var block: StatBlock = sheet.create_stat_block()
	a.id = sheet.archetype_id
	a.display_name = sheet.display_name
	a.sheet_level = sheet.level
	a.is_chief = sheet.is_chief
	a.is_tauntable = sheet.is_tauntable
	a.max_control_seconds = sheet.max_control_seconds
	a.control_resist_seconds = sheet.control_resist_seconds
	a.effect_color = sheet.effect_color
	a.telegraph_pattern = sheet.telegraph_pattern
	a.is_healer = sheet.is_healer
	a.challenge_rating = sheet.level
	a.max_health = sheet.get_max_health(block)
	a.damage = sheet.get_damage(block, a.is_ranged)
	if sheet.attack_speed > 0.0:
		a.attack_speed = sheet.attack_speed
	if sheet.move_speed > 0.0:
		a.move_speed = sheet.move_speed
	if sheet.attack_range > 0.0:
		a.attack_range = sheet.attack_range
	a._apply_stat_block(block)
	return a


func _apply_stat_block(block: StatBlock) -> void:
	_set_combat_stats(block.get_armor_class(), block.get_attack_bonus(is_ranged),
		block.get_fort(), block.get_ref(), block.get_will(), block.get_save_dc())


func _set_combat_stats(p_ac: int, p_attack: int, p_fort: int, p_ref: int, p_will: int, p_dc: int) -> void:
	armor_class = p_ac
	attack_bonus = p_attack
	fort = p_fort
	ref = p_ref
	will = p_will
	save_dc = p_dc
