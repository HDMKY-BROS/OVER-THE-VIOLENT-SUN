class_name AreaMageBehavior
extends PoisonerBehavior
## Alan büyücüsü (issue #160): Zehirci gibi geride durur ve daire koyar. Dairesi daha büyük ve yavaştır, en çok
## kahramanı içine alacak yere gelir. Patlayınca hasar verir, Will tutmazsa korkutur.
##
## Ağ notu: sadece sunucuda çalışır, istemci Zehirci'nin dairesi gibi görür.

const PATH: String = "res://scripts/enemies/behaviors/data/area_mage_tuning.tres"


func _init() -> void:
	_tuning = load(PATH) as PoisonerTuning


## Kışkırtılmışsa kışkırtan. Yoksa menzilde, çevresinde en çok kahraman olan; eşitlikte kendi hedefi.
func _pick_circle_target(target: Player) -> Player:
	if is_pulled():
		return target
	var players: Array[Player] = _get_players()
	var best: Player = target
	var best_count: int = _count_around(target, players)
	for player: Player in players:
		var count: int = _count_around(player, players)
		if count > best_count and _flat_offset(_enemy.global_position, player.global_position).length() <= _tuning.cast_range:
			best_count = count
			best = player
	return best


func _count_around(center: Player, players: Array[Player]) -> int:
	var count: int = 0
	for player: Player in players:
		if _flat_offset(center.global_position, player.global_position).length() <= _tuning.diameter * 0.5:
			count += 1
	return count


func _apply_effect(player: Player) -> void:
	HeroStatusEffects.try_apply(player, HeroStatusEffects.Kind.FEAR, false, _enemy._get_save_dc(),
		[_enemy.archetype_id, _enemy.get_instance_id()])
