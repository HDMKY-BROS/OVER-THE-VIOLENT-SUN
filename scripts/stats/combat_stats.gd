class_name CombatStats
extends Node
## Savaş anında kullanılan değerler: saldırı bonusu, AC ve kurtarmalar (issue #81).
## Player (stat sistemi açıksa) ve Enemy (EnemyArchetype'tan) alt düğüm olarak ekler.
##
## İsabet zarı sadece stat sistemi açık bir kahraman vuruyorsa ya da ona vuruluyorsa atılır.
## Diğer bütün vuruşlar (düşman-düşman, düşman-sivil, kuklaya vuruş, stat sistemi olmayan
## haritalar) eskisi gibi hep isabet eder.
##
## Ağ notu: zarlar sadece sunucuda atılır (multiplayer.is_server()); sonuç can ve yüzen
## yazıyla istemciye gider. Değerlerin kendisi istemciye eşitlenmez, ayrı co-op işi.

const NODE_NAME: String = "CombatStats"
## Bu saldırı için isabet zarı yok, hep isabet eder.
const NO_ROLL: int = -1000

## Stat sistemi açık bir kahramanın değerleri mi?
var is_hero: bool = false
var attack_bonus: int = 0
var armor_class: int = 10
## Duruma bağlı ek AC (FeatEffects: yürürken, kalabalıkta).
var situational_ac: int = 0
var fort: int = 0
var ref: int = 0
var will: int = 0
## Alan saldırılarının kurtarma zorluğu. 0: kurtarma yok.
var save_dc: int = 0
## Düşmanın gücü, XP hesabında kullanılır (issue #82). Kahramanda kullanılmaz.
var challenge_rating: int = 1
var xp_multiplier: float = 1.0


static func find(target: Node) -> CombatStats:
	return target.get_node_or_null(NODE_NAME) as CombatStats if target != null else null


static func get_or_create(target: Node) -> CombatStats:
	var stats: CombatStats = find(target)
	if stats == null:
		stats = CombatStats.new()
		stats.name = NODE_NAME
		target.add_child(stats)
	return stats


func apply_block(block: StatBlock, is_ranged: bool) -> void:
	is_hero = true
	attack_bonus = block.get_attack_bonus(is_ranged)
	armor_class = block.get_armor_class()
	fort = block.get_fort()
	ref = block.get_ref()
	will = block.get_will()
	save_dc = block.get_save_dc()


func apply_archetype(a: EnemyArchetype) -> void:
	attack_bonus = a.attack_bonus
	armor_class = a.armor_class
	fort = a.fort
	ref = a.ref
	will = a.will
	save_dc = a.save_dc
	challenge_rating = a.challenge_rating
	xp_multiplier = a.xp_multiplier


## Saldıranın bu hedefe karşı saldırı bonusu. Zar gerekmiyorsa NO_ROLL.
## Mermiler bunu atılırken saklar, çünkü mermi varmadan atan ölebilir.
static func get_bonus_against(attacker: Node, target: Node) -> int:
	var a: CombatStats = find(attacker)
	var t: CombatStats = find(target)
	if a == null or t == null or not (a.is_hero or t.is_hero):
		return NO_ROLL
	return a.attack_bonus


## get_bonus_against gibi, ama yakın dövüş için: kahramanı kuşatan düşman ek bonus alır (issue #147).
## Mermi ve yerdeki işaret bunu kullanmaz.
static func get_melee_bonus_against(attacker: Node, target: Node) -> int:
	var bonus: int = get_bonus_against(attacker, target)
	var hero := target as Player
	if bonus == NO_ROLL or hero == null or hero.net_siege <= 0 or not (attacker is Enemy):
		return bonus
	var offset: Vector3 = hero.global_position - (attacker as Enemy).global_position
	offset.y = 0.0
	return bonus + hero.net_siege if offset.length() <= StatRules.get_rules().siege_radius else bonus


## Sunucuda çalışır: isabet zarını atar. Iska olursa yazısını gösterir ve false döner.
static func roll_hit(bonus: int, target: Node3D) -> bool:
	var stats: CombatStats = find(target)
	if bonus == NO_ROLL or stats == null or not target.multiplayer.is_server():
		return true
	var is_hit: bool = randf() < StatRules.hit_chance(bonus, stats.armor_class + stats.situational_ac)
	CombatLog.report_roll(target, is_hit)
	if is_hit:
		return true
	show_miss(target)
	return false


static func show_miss(target: Node3D) -> void:
	VfxHelper.spawn_floating_text(target.get_parent(), target.global_position, "Iska", Color(0.78, 0.8, 0.86), false, "miss")


## Sunucuda çalışır: Ref kurtarmasını dener. Başarılıysa true döner (yarı hasar).
static func roll_ref_save(dc: int, target: Node3D) -> bool:
	var stats: CombatStats = find(target)
	if dc <= 0 or stats == null or not target.multiplayer.is_server():
		return false
	if randf() >= StatRules.save_chance(stats.ref, dc):
		return false
	VfxHelper.spawn_floating_text(target.get_parent(), target.global_position + Vector3.UP * 0.4, "Direndi", Color(0.55, 0.85, 1.0))
	return true
