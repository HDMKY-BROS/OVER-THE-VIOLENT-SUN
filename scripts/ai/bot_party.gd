class_name BotParty
extends Node
## Botların ortak bilgisi (issue #148): düşen kimi hangi bot kaldıracak. Her düşene tek bot gider.
## Ortak hedef BotTargets'te, diziliş BotFormation'dadır.
## İlk bot eklenince haritanın altında açılır (AllyBot.attach).
##
## Ağ notu: AllyBot gibi sadece sunucuda vardır ve sadece orada karar verir (multiplayer.is_server()).

const NODE_NAME: String = "BotParty"

var _map: CoopMap
var _tuning: BotTuning = BotTuning.get_tuning()
var _timer: float = 0.0
## Şimdiye kadar eklenen bot sayısı, düşünme sırası için.
var _joined: int = 0
## Düşen kahraman -> onu kaldıracak bot.
var _rescuers: Dictionary[Player, AllyBot] = {}
## Çevresi kalabalık olduğu için kimsenin gidemediği düşenler.
var _surrounded: Array[Player] = []
var targets: BotTargets
var formation: BotFormation


static func get_or_create(map: CoopMap) -> BotParty:
	var party := map.get_node_or_null(NODE_NAME) as BotParty
	if party == null:
		party = BotParty.new()
		party.name = NODE_NAME
		party._map = map
		party.targets = BotTargets.new(party, map)
		party.formation = BotFormation.new(party, map)
		map.add_child(party)
	return party


## Yeni botun ilk düşünmesine kalan süre: botlar aralığa eşit dağılır.
func get_first_think_delay() -> float:
	_joined += 1
	return _tuning.think_interval * float(_joined % CombatTestMap.MAX_PARTY) / float(CombatTestMap.MAX_PARTY)


## Sunucuda çalışır.
func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = _tuning.think_interval
		_assign_rescuers()
		targets.update(_tuning.think_interval)
		formation.update()


# --- Sorular ---

## Bu botun kaldıracağı kahraman. Yoksa null.
func get_fallen_for(bot: AllyBot) -> Player:
	for fallen: Variant in _rescuers:
		if is_instance_valid(fallen) and _rescuers[fallen] == bot and _needs_rescue(fallen):
			return fallen
	return null


func has_rescuer(fallen: Player) -> bool:
	return _rescuers.has(fallen)


## Düşenin çevresini saran düşmanlar. Kimsenin çevresi kalabalık değilse boş.
func get_enemies_to_clear(enemies: Array[Enemy]) -> Array[Enemy]:
	var result: Array[Enemy] = []
	for fallen: Variant in _surrounded:
		if is_instance_valid(fallen) and _needs_rescue(fallen):
			for enemy: Enemy in enemies:
				if _is_crowding(enemy, fallen) and enemy not in result:
					result.append(enemy)
	return result


## Partinin önünde duran kahraman mı? Tank yoksa ön cephe, tank gibi oynayan bottur (ör. Korgath).
func is_front(bot: AllyBot) -> bool:
	if _is_tank(bot._player):
		return true
	return bot.behavior == AllyBot.Behavior.TANK and not _map.get_all_players().any(
		func(p: Player) -> bool: return _is_tank(p) and is_standing(p))


## Dizilişte ön sırada mı: tank ya da yakın dövüşçü.
func is_front_hero(player: Player) -> bool:
	return _is_tank(player) or not player.arpg_hero_data.is_ranged


## Ayaktaki tank, yoksa ayaktaki ilk yakın dövüşçü. O da yoksa null.
func get_front() -> Player:
	var best: Player = null
	for player: Player in get_standing():
		if _is_tank(player):
			return player
		if best == null and is_front_hero(player):
			best = player
	return best


## Partinin çevresinde toplandığı kahraman: yaşayan ilk gerçek oyuncu, yoksa ayaktaki ilk bot.
func get_leader() -> Player:
	for player: Player in _map.get_real_players():
		if not player.health.is_dead():
			return player
	var standing: Array[Player] = get_standing()
	return standing[0] if not standing.is_empty() else null


func get_standing() -> Array[Player]:
	return _map.get_all_players().filter(is_standing)


## Müttefiki iyileştirebilen, ayaktaki en yakın başka kahraman (bot ya da oyuncu). Yoksa null.
func get_nearest_healer(bot: AllyBot) -> Player:
	var best: Player = null
	for ally: Player in _map.get_all_players():
		if ally != bot._player and is_standing(ally) and BotSkills.can_heal_allies(ally) \
				and (best == null or bot._distance_to(ally) < bot._distance_to(best)):
			best = ally
	return best


# --- Kaldırma ---

func _assign_rescuers() -> void:
	var previous: Dictionary[Player, AllyBot] = _rescuers.duplicate()
	_rescuers.clear()
	_surrounded.clear()
	var players: Array[Player] = _map.get_all_players()
	var free_bots: Array[AllyBot] = []
	var fallen_players: Array[Player] = []
	for player: Player in players:
		var bot: AllyBot = AllyBot.find(player)
		if bot != null and is_standing(player):
			free_bots.append(bot)
		if _needs_rescue(player) and not _is_rescued_by_player(player):
			fallen_players.append(player)
	# Ölüme en yakın olan önce.
	fallen_players.sort_custom(func(a: Player, b: Player) -> bool: return a.health.current_health < b.health.current_health)
	for fallen: Player in fallen_players:
		var current: AllyBot = previous[fallen] if is_instance_valid(previous.get(fallen)) else null
		var bot: AllyBot = _pick_rescuer(fallen, free_bots, current)
		if bot != null:
			_rescuers[fallen] = bot
			free_bots.erase(bot)


func _pick_rescuer(fallen: Player, bots: Array[AllyBot], current: AllyBot) -> AllyBot:
	# Başlanmış kaldırma el değiştirmesin, ilerleme sıfırlanırdı.
	if current in bots and (current.is_safe() or fallen.downed.revive_progress > 0.0):
		return current
	var safe: Array[AllyBot] = bots.filter(func(bot: AllyBot) -> bool: return bot.is_safe())
	if safe.is_empty():
		return _get_nearest(bots, fallen)  # Güvenli bot kalmadı: düşen ortada kalmasın.
	var supports: Array[AllyBot] = safe.filter(func(bot: AllyBot) -> bool: return bot.behavior == AllyBot.Behavior.SUPPORT)
	var support: AllyBot = _get_nearest(supports, fallen)
	if _is_surrounded(fallen):
		if support == null:
			_surrounded.append(fallen)
		return support
	if support != null and support._distance_to(fallen) <= _tuning.support_rescue_distance:
		return support
	return _get_nearest(safe, fallen)


func _get_nearest(bots: Array[AllyBot], target: Player) -> AllyBot:
	var best: AllyBot = null
	for bot: AllyBot in bots:
		if best == null or bot._distance_to(target) < best._distance_to(target):
			best = bot
	return best


func _is_surrounded(fallen: Player) -> bool:
	var count: int = 0
	for node: Node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if AllyBot.is_valid_enemy(enemy) and _is_crowding(enemy, fallen):
			count += 1
	return count >= _tuning.crowd_count


func _is_crowding(enemy: Enemy, fallen: Player) -> bool:
	if enemy.behavior is VaelorBehavior:
		return false
	var offset: Vector3 = enemy.global_position - fallen.global_position
	return Vector2(offset.x, offset.z).length() <= _tuning.crowd_radius


## Bir oyuncu zaten kaldırıyorsa bot gitmez.
func _is_rescued_by_player(fallen: Player) -> bool:
	var helper: DownedState = fallen.downed._find_helper()
	return helper != null and AllyBot.find(helper.get_player()) == null


func _needs_rescue(player: Player) -> bool:
	return player.downed != null and player.is_down() and not player.health.is_dead()


func is_standing(player: Player) -> bool:
	return player.arpg_hero_data != null and not player.health.is_dead() and not player.is_down()


static func flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _is_tank(player: Player) -> bool:
	return player.arpg_hero_data.main_role == ArpgHeroData.Role.FRONTLINE
