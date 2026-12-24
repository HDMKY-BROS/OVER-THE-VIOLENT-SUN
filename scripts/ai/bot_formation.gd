class_name BotFormation
extends RefCounted
## Botların dizilişi (issue #148): önde tank, ortada destek, arkada uzak menzilliler. Herkesin yeri ayrıdır,
## üst üste yığılmazlar. Öndeki yoksa uzak menzilliler yan yana, destek bir adım arkada durur.
##
## Yön savaşta düşmanlara, yürürken liderin gittiği yere bakar ve yavaş döner ki botlar koşuşturmasın.
##
## Ağ notu: BotParty ile sadece sunucuda çalışır.

enum Row { FRONT, SUPPORT, RANGED }

var _party: BotParty
var _map: CoopMap
var _tuning: BotTuning = BotTuning.get_tuning()
## Partinin baktığı yön.
var _facing: Vector3 = Vector3.FORWARD
var _is_fighting: bool = false
## Kahraman -> dizilişteki yeri (dünya koordinatı).
var _slots: Dictionary[Player, Vector3] = {}


func _init(party: BotParty, map: CoopMap) -> void:
	_party = party
	_map = map


## Botun yeri. INF: yeri yok, serbest. Sabit nokta olan kahraman ve savaşta ön sıra serbesttir.
func get_slot(bot: AllyBot) -> Vector3:
	if _party.targets.get_far_enemy() != null:
		return Vector3.INF  # Parti uzakta takılan düşmana gidiyor.
	return _slots.get(bot._player, Vector3.INF)


## Sunucuda, BotParty her karar aralığında bir kez çağırır.
func update() -> void:
	var front: Player = _party.get_front()
	var front_bot: AllyBot = AllyBot.find(front)
	if front_bot != null and front_bot.is_retreating():
		return  # Öndeki iyileştiriciye geliyor: sıra onunla geri kaymasın, yerinde beklesin.
	_slots.clear()
	var leader: Player = _party.get_leader()
	if leader == null:
		return
	_update_facing(leader)
	var members: Array[Player] = _party.get_standing()
	var has_front: bool = members.any(func(p: Player) -> bool: return _get_row(p) == Row.FRONT)
	# Savaşta öndeki kahraman, yürürken lider sabit noktadır.
	var pivot: Player = front if _is_fighting and front != null else leader
	var origin: Vector3 = pivot.global_position + _facing * _get_depth(_get_row(pivot), has_front)
	var side: Vector3 = _facing.cross(Vector3.UP)
	for row: Row in [Row.FRONT, Row.SUPPORT, Row.RANGED]:
		var mates: Array[Player] = members.filter(func(p: Player) -> bool: return _get_row(p) == row)
		var center: Vector3 = origin - _facing * _get_depth(row, has_front)
		# Sabit duran kahraman sıranın ortasıdır, diğerleri sağına ve soluna dizilir.
		var has_pivot: bool = pivot in mates
		mates.erase(pivot)
		for i: int in mates.size():
			var offset: float = float(i) - float(mates.size() - 1) * 0.5
			if has_pivot:
				offset = float(i / 2 + 1) * (1.0 if i % 2 == 0 else -1.0)
			if _is_fighting and row == Row.FRONT:
				continue
			_slots[mates[i]] = HordeSpawner.get_ground_point(
					_map.get_world_3d().navigation_map, center + side * offset * _tuning.formation_spacing)


## Düşman varsa onlara, lider yürüyorsa gittiği yöne döner. İkisi de yoksa yön değişmez.
func _update_facing(leader: Player) -> void:
	var wanted: Vector3 = Vector3.ZERO
	var count: int = 0
	for node: Node in _map.get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if AllyBot.is_valid_enemy(enemy) and BotParty.flat_distance(enemy.global_position, leader.global_position) <= _tuning.leash:
			wanted += enemy.global_position - leader.global_position
			count += 1
	_is_fighting = count > 0
	if not _is_fighting:
		wanted = leader.velocity
	wanted.y = 0.0
	if wanted.length() < 1.0:
		return
	var angle: float = _facing.signed_angle_to(wanted.normalized(), Vector3.UP)
	_facing = _facing.rotated(Vector3.UP, angle * _tuning.formation_turn).normalized()


func _get_row(player: Player) -> Row:
	if _party.is_front_hero(player):
		return Row.FRONT
	var bot: AllyBot = AllyBot.find(player)
	var behavior: AllyBot.Behavior = bot.behavior if bot != null else AllyBot.get_default_behavior(player.arpg_hero_data)
	# Müttefik iyileştiremeyen uzak menzilli (ör. Solarion) arka sırada durur.
	if behavior == AllyBot.Behavior.SUPPORT and BotSkills.can_heal_allies(player):
		return Row.SUPPORT
	return Row.RANGED


## Sıranın ön çizgiden uzaklığı.
func _get_depth(row: Row, has_front: bool) -> float:
	match row:
		Row.SUPPORT:
			return _tuning.support_depth if has_front else _tuning.formation_spacing
		Row.RANGED:
			return _tuning.ranged_depth if has_front else 0.0
	return 0.0
