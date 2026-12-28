class_name SwarmBehavior
extends EnemyBehavior
## Sürü (issue #86): zayıf hedefe çullanır, ayaktakilerden canı oranca en düşük oyuncuya gider.
## Yere düşeni o da bırakır (issue #147).
##
## Ağ notu: sadece sunucuda çalışır.

## Hedef değiştirmek için yeni hedefin canı oranca en az bu kadar düşük olmalı (gidip gelmesinler).
const SWITCH_MARGIN: float = 0.1


func pick_target() -> Node3D:
	# Yakındaki sivil ve (taraf savaşı açıksa) rakip düşman için eski kural geçerli.
	var nearest: Node3D = _enemy._find_nearest_target()
	if nearest != null and not (nearest is Player):
		return nearest
	var weakest: Player = null
	var weakest_score: float = INF
	for player: Player in _get_players():
		var score: float = float(player.health.current_health) / float(maxi(player.health.max_health, 1))
		if player == _current_target:
			score -= SWITCH_MARGIN
		if score < weakest_score:
			weakest_score = score
			weakest = player
	return weakest


## Meydan okuma zayıf oyuncuyu sürüden kurtarmaz (issue #87).
func can_be_taunted() -> bool:
	return false
