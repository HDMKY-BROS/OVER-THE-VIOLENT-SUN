class_name BotTargets
extends RefCounted
## Botların ortak hedefi (issue #148): oyuncunun, yoksa öndeki kahramanın saldırdığı düşman. İkisi de saldırmıyorsa
## saldıran ilk üyenin hedefi, ölene kadar. Ayrıca arka sıraya yapışan düşmanı hangi yakın dövüşçünün alacağını ve
## uzakta takılan son düşmanı seçer.
##
## Ağ notu: BotParty ile sadece sunucuda çalışır.

var _party: BotParty
var _map: CoopMap
var _tuning: BotTuning = BotTuning.get_tuning()
var _shared: Enemy
## Ortak hedefi seçen kahraman.
var _chooser: Player
var _hold_timer: float = 0.0
## Arka sırayı koruyan bot ve üstüne aldığı düşman.
var _guard: AllyBot
var _guard_target: Enemy
var _far_enemy: Enemy
var _far_timer: float = 0.0


func _init(party: BotParty, map: CoopMap) -> void:
	_party = party
	_map = map


## Sunucuda, BotParty her karar aralığında bir kez çağırır.
func update(delta: float) -> void:
	var enemies: Array[Enemy] = []
	for node: Node in _map.get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if AllyBot.is_valid_enemy(enemy):
			enemies.append(enemy)
	_update_shared(delta)
	_update_guard(enemies)
	_update_far_enemy(delta, enemies)


# --- Sorular ---

## Herkesin vuracağı düşman. Yoksa null.
func get_shared() -> Enemy:
	return _shared if _is_alive(_shared) else null


func is_chosen_by(player: Player) -> bool:
	return is_instance_valid(_chooser) and _chooser == player


## F2 > Parti'de görünen niyet yazısı.
func get_shared_intent() -> String:
	if not is_instance_valid(_chooser):
		return "Ortak hedefe vuruyor"
	if AllyBot.find(_chooser) == null:
		return "Oyuncunun hedefine vuruyor"
	return "Tankın hedefine vuruyor" if _party.is_front_hero(_chooser) else "Ortak hedefe vuruyor"


## Bu bot arka sırayı koruyorsa alacağı düşman. Yoksa null.
func get_guard_target(bot: AllyBot) -> Enemy:
	return _guard_target if is_instance_valid(_guard) and _guard == bot and _is_alive(_guard_target) else null


## Partinin yanında kimse kalmamışken uzakta takılan düşman. Yoksa null.
func get_far_enemy() -> Enemy:
	return _far_enemy if _is_alive(_far_enemy) else null


# --- Ortak hedef ---

func _update_shared(delta: float) -> void:
	_hold_timer -= delta
	if not _is_alive(_shared) or not _is_close(_shared):
		_shared = null
		_hold_timer = 0.0
	if _hold_timer > 0.0:
		return
	# Önce gerçek oyuncuların, sonra ön sıranın seçimi. Hiçbiri saldırmıyorsa eskisi kalır.
	for player: Player in _map.get_real_players():
		if AllyBot.find(player) == null and _try_share(player):
			return
	var front: Player = _party.get_front()
	if front != null and _try_share(front):
		return
	var standing: Array[Player] = _party.get_standing()
	for player: Player in standing:
		if _party.is_front_hero(player) and _try_share(player):
			return
	if _shared != null:
		return
	for player: Player in standing:
		if _try_share(player):
			return


## Kahramanın saldırdığı düşman uygunsa ortak hedef yapar.
func _try_share(player: Player) -> bool:
	var target: Enemy = player._attack_target if is_instance_valid(player._attack_target) else null
	if not player._has_attack_target or not _is_alive(target) or not _is_close(target):
		return false
	if target != _shared:
		if not _is_reachable(target):
			return false
		_shared = target
		_hold_timer = _tuning.target_hold
	_chooser = player
	return true


## Lider çevresinin dışındaki düşman ortak hedef olmaz.
func _is_close(enemy: Enemy) -> bool:
	var leader: Player = _party.get_leader()
	return leader != null and BotParty.flat_distance(enemy.global_position, leader.global_position) <= _tuning.leash


## Yürüyerek yanına kadar gidilebiliyor mu?
func _is_reachable(enemy: Enemy) -> bool:
	var leader: Player = _party.get_leader()
	if leader == null:
		return false
	var nav_map: RID = _map.get_world_3d().navigation_map
	var path: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, leader.global_position, enemy.global_position, true)
	return not path.is_empty() and BotParty.flat_distance(path[path.size() - 1], enemy.global_position) <= _tuning.reach_tolerance


# --- Arka sırayı koruma ---

## Uzak menzilli bir müttefike yapışan düşmana tek yakın dövüşçü gider. İşi bitene kadar el değiştirmez.
func _update_guard(enemies: Array[Enemy]) -> void:
	if is_instance_valid(_guard) and _guard in _get_guards() and _is_alive(_guard_target) and _is_diving(_guard_target):
		return
	_guard = null
	_guard_target = null
	var guards: Array[AllyBot] = _get_guards()
	if guards.is_empty():
		return
	var best_distance: float = _tuning.guard_reach
	for enemy: Enemy in enemies:
		if not _is_diving(enemy):
			continue
		for bot: AllyBot in guards:
			var distance: float = bot._distance_to(enemy)
			if distance < best_distance:
				best_distance = distance
				_guard = bot
				_guard_target = enemy


## Gidebilecek yakın dövüş botları. Kaldıran, çekilen ve boss'un vurduğu bot yerinde kalır.
func _get_guards() -> Array[AllyBot]:
	var result: Array[AllyBot] = []
	for player: Player in _party.get_standing():
		var bot: AllyBot = AllyBot.find(player)
		if bot != null and not player.arpg_hero_data.is_ranged and bot.is_safe() and _party.get_fallen_for(bot) == null:
			result.append(bot)
	return result


## Düşman, uzak menzilli bir kahramanın dibinde ve onu mu hedefliyor? Boss sayılmaz, onu tank tutar.
func _is_diving(enemy: Enemy) -> bool:
	if enemy.behavior is VaelorBehavior or not is_instance_valid(enemy._target):
		return false
	var target := enemy._target as Player
	return target != null and target.arpg_hero_data.is_ranged and _party.is_standing(target) \
			and BotParty.flat_distance(enemy.global_position, target.global_position) <= _tuning.guard_radius


# --- Uzakta takılan düşman ---

## Liderin yanında kimse yoksa ve az düşman kaldıysa, bir süre gelmeyen düşmana parti gider.
func _update_far_enemy(delta: float, enemies: Array[Enemy]) -> void:
	if enemies.is_empty() or enemies.size() > _tuning.far_count or enemies.any(_is_close):
		_far_enemy = null
		_far_timer = 0.0
		return
	_far_timer += delta
	if _far_timer < _tuning.far_wait or _is_alive(_far_enemy):
		return
	var leader: Player = _party.get_leader()
	if leader == null:
		return
	enemies.sort_custom(func(a: Enemy, b: Enemy) -> bool:
		return leader.global_position.distance_squared_to(a.global_position) < leader.global_position.distance_squared_to(b.global_position))
	for enemy: Enemy in enemies:
		if _is_reachable(enemy):
			_far_enemy = enemy
			return


static func _is_alive(enemy: Variant) -> bool:
	return is_instance_valid(enemy) and AllyBot.is_valid_enemy(enemy)
