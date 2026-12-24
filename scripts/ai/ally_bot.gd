class_name AllyBot
extends Node
## Test botu (issue #87): bir kahramanı insan yerine oynatır. Sadece combat_test_01'de, F2 > Parti
## sekmesinden eklenir (CombatTestMap.add_ally_bot). Kahraman normal bir Player'dır, bu düğüm sadece emir verir;
## emirler oyuncununkiyle aynı yoldan geçer (Player._request_...), bot hile yapamaz.
##
## - Tank: en yakın kalabalığa girer, arka sırayı kovalayan ve komboya hazır düşmanı seçer.
## - Okçu: menzilden vurur, yaklaşan düşmandan geri çekilir.
## - Destek: partinin ortasında durur (aurası yetişsin), düşeni savaşın içinde bile kaldırır.
##
## Botun yapısı (statlar, ağaç) kendine aittir, oyuncunun kayıtlı yapılarına dokunmaz.
##
## Ağ notu: düğüm sadece sunucuda vardır ve orada karar verir (multiplayer.is_server()). İstemci botu
## herhangi bir müttefik kahraman gibi NetSync ile görür.

enum Behavior { TANK, ARCHER, SUPPORT }

const NODE_NAME: String = "AllyBot"
const BEHAVIOR_NAMES: PackedStringArray = ["Tank", "Okçu", "Destek"]
const THINK_INTERVAL: float = 0.2
## İki yetenek arası en az süre, hepsini aynı anda basmasın.
const CAST_GAP: float = 0.7
## Liderden bundan uzaktaki düşmanla ilgilenmez, yoksa haritaya dağılırlar.
const LEASH: float = 20.0
## Kalabalık sayılan yarıçap.
const CLUSTER_RADIUS: float = 4.0
## Düşünürken bakılan en fazla düşman (performans).
const MAX_ENEMIES: int = 40
## Uzak menzilli bot, düşman bundan yakınsa geri çekilir.
const KITE_DISTANCE: float = 4.5
const EVADE_TRIGGER: float = 2.2
## Destek, partinin ortasından en fazla bu kadar uzaklaşır.
const SUPPORT_LEASH: float = 5.0
## Destek olmayan bot, düşenin bu kadar yakınında düşman varken kaldırmaz.
const REVIVE_SAFE_DISTANCE: float = 7.0
## Düşman yokken lidere yaklaştığı mesafe, Behavior sırasıyla.
const FOLLOW_DISTANCES: PackedFloat32Array = [3.5, 4.5, 2.5]

var behavior: Behavior = Behavior.TANK

var _player: Player
var _map: CoopMap
var _think_timer: float = 0.0
var _cast_timer: float = 0.0
var _boss_tactics: BotBossTactics


static func find(target: Node) -> AllyBot:
	return target.get_node_or_null(NODE_NAME) as AllyBot if target != null else null


## Kahramanın rolüne uyan davranış.
static func get_default_behavior(hero: ArpgHeroData) -> Behavior:
	if hero.main_role == ArpgHeroData.Role.FRONTLINE:
		return Behavior.TANK
	if hero.main_role == ArpgHeroData.Role.SUPPORT or hero.side_role == ArpgHeroData.Role.SUPPORT:
		return Behavior.SUPPORT
	# Yakın dövüşçü okçu gibi uzakta durmasın.
	if not hero.is_ranged or hero.side_role == ArpgHeroData.Role.FRONTLINE:
		return Behavior.TANK
	return Behavior.ARCHER


## Sunucuda çalışır: bot olarak doğmuş kahramana bu düğümü takar.
static func attach(player: Player, map: CoopMap, new_behavior: Behavior) -> void:
	var bot := AllyBot.new()
	bot.name = NODE_NAME
	bot.behavior = new_behavior
	bot._player = player
	bot._map = map
	bot._boss_tactics = BotBossTactics.new(bot, player)
	# Bütün botlar aynı karede düşünmesin.
	bot._think_timer = randf() * THINK_INTERVAL
	player.add_child(bot)


## Sunucuda çalışır: önerilen statlar, seviye puanları ana stata, ağaç puanları sırayla. Feat almaz.
static func setup_build(player: Player, new_level: int) -> void:
	player.set_level(new_level)
	var block: StatBlock = player.stat_block
	while block.get_level_points_left() > 0 and block.change_stat(block.class_data.main_stat, 1):
		pass
	if block.tree != null:
		_fill_tree(block)
	player.refresh_stats(true)


## Önce aktif yetenekler, sonra pasifler; her turda her düğüme bir puan, puan bitene kadar.
static func _fill_tree(block: StatBlock) -> void:
	var nodes: Array[SkillTreeNode] = []
	for active: bool in [true, false]:
		for branch: SkillTreeBranch in block.tree.data.get_all_branches():
			for node: SkillTreeNode in branch.nodes:
				if node.is_active() == active:
					nodes.append(node)
	var has_added: bool = true
	while has_added:
		has_added = false
		for node: SkillTreeNode in nodes:
			if block.tree.add_point(node, block):
				has_added = true
				for tier: int in SkillTreeState.TIER_COUNT:
					block.tree.choose_upgrade(node, tier, 0)


## Sunucuda çalışır.
func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	_cast_timer -= delta
	_think_timer -= delta
	if _think_timer > 0.0:
		return
	_think_timer = THINK_INTERVAL
	_think()


func _think() -> void:
	if _player.downed == null or _player.health.is_dead() or _player.is_lying():
		_set_reviving(false)
		return
	var leader: Player = _get_leader()
	if _player.is_down():
		# Aciz: saldırırsa düşer, kaldırılmayı liderin yanında bekler.
		_set_reviving(false)
		_follow(leader)
		return
	var enemies: Array[Enemy] = _get_enemies(leader.global_position)
	if _boss_tactics.think(THINK_INTERVAL, enemies):
		_set_reviving(false)
		return
	if _try_revive(enemies):
		return
	_set_reviving(false)
	if enemies.is_empty():
		_follow(leader)
	elif behavior == Behavior.TANK:
		_fight_as_tank(enemies)
	else:
		_fight_from_range(enemies, leader)


# --- Davranışlar ---

func _fight_as_tank(enemies: Array[Enemy]) -> void:
	var best: Enemy = null
	var best_score: float = INF
	for enemy: Enemy in enemies:
		var score: float = _distance_to(enemy) - 1.5 * float(mini(_count_near(enemies, enemy.global_position, CLUSTER_RADIUS), 5))
		if enemy.status != null and (enemy.status.is_frozen() or enemy.status.is_burning()):
			score -= 3.0  # Komboya hazır.
		if is_instance_valid(enemy._target) and enemy._target is Player and enemy._target != _player:
			score -= 3.0  # Arka sırayı kovalıyor.
		if enemy == _player._attack_target:
			score -= 2.0
		if score < best_score:
			best_score = score
			best = enemy
	_try_cast(best, enemies)
	_attack(best)


func _fight_from_range(enemies: Array[Enemy], leader: Player) -> void:
	var nearest: Enemy = null
	for enemy: Enemy in enemies:
		if nearest == null or _distance_to(enemy) < _distance_to(nearest):
			nearest = enemy
	var distance: float = _distance_to(nearest)
	var center: Vector3 = _get_party_center(leader)
	if distance < EVADE_TRIGGER and _player.evade_charges > 0 and _player.trigger_evade(_get_retreat_point(enemies, center)):
		return
	if _try_cast(nearest, enemies):
		return
	# Vurduktan sonra, sıradaki vuruşu beklerken geri çekilir.
	if distance < KITE_DISTANCE and _player._ranged_cooldown > 0.1:
		_move_to(_get_retreat_point(enemies, center))
		return
	if behavior == Behavior.SUPPORT and distance > _player._attack.attack_range:
		# Düşmanı kovalamaz, partiyle kalır.
		_move_to(center)
		return
	if behavior == Behavior.SUPPORT and _flat_distance(_player.global_position, center) > SUPPORT_LEASH:
		_move_to(center)
		return
	_attack(nearest)


## Düşen müttefike gider ve kaldırır. Yapacak iş yoksa false.
func _try_revive(enemies: Array[Enemy]) -> bool:
	var fallen: Player = null
	for ally: Player in _map.get_all_players():
		if ally == _player or not ally.is_down() or ally.health.is_dead():
			continue
		if fallen == null or _distance_to(ally) < _distance_to(fallen):
			fallen = ally
	if fallen == null:
		return false
	if behavior != Behavior.SUPPORT and _count_near(enemies, fallen.global_position, REVIVE_SAFE_DISTANCE) > 0:
		return false
	if _distance_to(fallen) > StatRules.get_rules().revive_range * 0.8:
		_set_reviving(false)
		_move_to(fallen.global_position)
		return true
	if not _player.is_idle():
		_player.halt()
	_set_reviving(true)
	return true


func _follow(leader: Player) -> void:
	if leader == _player:
		return
	var is_near: bool = _distance_to(leader) <= FOLLOW_DISTANCES[behavior]
	if not is_near:
		_move_to(leader.global_position)
	elif not _player.is_idle():
		_player.halt()


# --- Yetenekler ---

## Uygun ilk yeteneği kullanır. Yeteneğin adına değil hedef türüne bakar, yeni kahramanla da çalışır.
func _try_cast(target: Enemy, enemies: Array[Enemy]) -> bool:
	if _cast_timer > 0.0:
		return false
	for slot: int in [4, 2, 1, 3]:
		if not _player.abilities.can_cast(slot):
			continue
		var point: Vector3 = _get_cast_point(_player.abilities.get_skill(slot), slot == 4, target, enemies)
		if point == Vector3.INF:
			continue
		_cast_timer = CAST_GAP
		_player._request_cast_skill(slot, point)
		return true
	return false


## Yeteneğin atılacağı nokta. INF: şimdi atma.
func _get_cast_point(skill: ArpgSkillData, is_ultimate: bool, target: Enemy, enemies: Array[Enemy]) -> Vector3:
	var needed: int = 3 if is_ultimate else 2
	if target.is_elite or target.is_boss or target.is_miniboss:
		needed = 1
	var distance: float = _distance_to(target)
	match skill.target_type:
		ArpgSkillData.TargetType.SELF_INSTANT:
			if _count_near(enemies, _player.global_position, skill.radius) >= needed:
				return _player.global_position
		ArpgSkillData.TargetType.DIRECTION:
			var is_worth: bool = not is_ultimate or _count_near(enemies, target.global_position, CLUSTER_RADIUS) >= needed
			if distance <= skill.cast_range * 0.9 and is_worth:
				return target.global_position
		ArpgSkillData.TargetType.POINT_AOE:
			return _get_crowded_point(enemies, skill, needed)
		ArpgSkillData.TargetType.DASH:
			# Tank içeri, diğerleri dışarı atılır.
			if behavior == Behavior.TANK:
				if distance > 4.0 and distance <= skill.cast_range:
					return target.global_position
			elif distance < 3.5:
				return _get_retreat_point(enemies, target.global_position)
	return Vector3.INF


## Menzildeki en kalabalık yer. Yeterince düşman yoksa INF.
func _get_crowded_point(enemies: Array[Enemy], skill: ArpgSkillData, needed: int) -> Vector3:
	var best: Vector3 = Vector3.INF
	var best_count: int = needed - 1
	for enemy: Enemy in enemies:
		if _distance_to(enemy) > skill.cast_range:
			continue
		var count: int = _count_near(enemies, enemy.global_position, skill.radius)
		if count > best_count:
			best_count = count
			best = enemy.global_position
	return best


# --- Emirler ---

func _attack(enemy: Enemy) -> void:
	if not _player._has_attack_target or _player._attack_target != enemy:
		_player._request_attack_path(enemy.get_path())


func _move_to(point: Vector3) -> void:
	if _player._has_attack_target or _flat_distance(_player._nav_agent.target_position, point) > 0.5:
		_player._request_move(point)


## Oyuncunun X tuşunu basılı tutması gibi.
func _set_reviving(value: bool) -> void:
	if _player.downed != null:
		_player.downed.set_holding(value)


# --- Sorular ---

## İlk yaşayan gerçek oyuncu, yoksa yaşayan başka bir üye, yoksa kendisi.
func _get_leader() -> Player:
	for ally: Player in _map.get_real_players() + _map.get_all_players():
		if ally != _player and not ally.health.is_dead():
			return ally
	return _player


## Liderin çevresindeki düşmanlar. Kuklalar ve pusudaki görünmeyenler sayılmaz.
func _get_enemies(center: Vector3) -> Array[Enemy]:
	var result: Array[Enemy] = []
	for node: Node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy == null or enemy is TrainingDummy or enemy.net_hidden or enemy.is_queued_for_deletion() or enemy.health.is_dead():
			continue
		if _flat_distance(enemy.global_position, center) <= LEASH:
			result.append(enemy)
	if result.size() > MAX_ENEMIES:
		result.sort_custom(func(a: Enemy, b: Enemy) -> bool: return _distance_to(a) < _distance_to(b))
		result.resize(MAX_ENEMIES)
	return result


## Ayaktaki diğer üyelerin ortası.
func _get_party_center(leader: Player) -> Vector3:
	var total: Vector3 = Vector3.ZERO
	var count: int = 0
	for ally: Player in _map.get_all_players():
		if ally != _player and not ally.health.is_dead() and not ally.is_lying():
			total += ally.global_position
			count += 1
	return total / float(count) if count > 0 else leader.global_position


## Yakındaki düşmanlardan uzak nokta. Köşeye sıkıştıysa fallback'e doğru gider.
func _get_retreat_point(enemies: Array[Enemy], fallback: Vector3) -> Vector3:
	var away: Vector3 = Vector3.ZERO
	for enemy: Enemy in enemies:
		var offset: Vector3 = _player.global_position - enemy.global_position
		offset.y = 0.0
		if offset.length() < KITE_DISTANCE * 1.5:
			away += offset.normalized() / maxf(offset.length(), 0.5)
	if away.length_squared() < 0.0001:
		away = _player.global_transform.basis.z
	var nav_map: RID = _player.get_world_3d().navigation_map
	var point: Vector3 = HordeSpawner.get_ground_point(nav_map, _player.global_position + away.normalized() * 4.5)
	return point if _distance_to_point(point) > 1.5 else fallback


func _count_near(enemies: Array[Enemy], center: Vector3, radius: float) -> int:
	var count: int = 0
	for enemy: Enemy in enemies:
		if _flat_distance(enemy.global_position, center) <= radius:
			count += 1
	return count


func _distance_to(target: Node3D) -> float:
	return _distance_to_point(target.global_position)


func _distance_to_point(point: Vector3) -> float:
	return _flat_distance(_player.global_position, point)


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
