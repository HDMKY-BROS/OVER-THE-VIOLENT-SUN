class_name AmbusherBehavior
extends EnemyBehavior
## Pusucu (issue #86): yarı saydam yaklaşır ve yalnız kalan oyuncuyu (en yakın müttefikine en uzak
## olanı) seçer. Saldırınca ya da hasar alınca görünür olur, bir süre sakin kalırsa yine saklanır.
##
## Ağ notu: sadece sunucuda çalışır. Görünürlük istemciye Enemy.net_hidden ile gider.

const REVEAL_TIME: float = 4.0

var _reveal_timer: float = 0.0


func setup(enemy: Enemy) -> void:
	super(enemy)
	_enemy.net_hidden = true


func removed() -> void:
	super()
	_enemy.net_hidden = false


func tick(delta: float) -> void:
	if _reveal_timer > 0.0:
		_reveal_timer -= delta
		_enemy.net_hidden = _reveal_timer <= 0.0


func attacked() -> void:
	_reveal()


func damaged() -> void:
	_reveal()


func pick_target() -> Node3D:
	var players: Array[Player] = _get_players(false)
	var nearest: Node3D = _enemy._find_nearest_target()
	if players.size() < 2 or not (nearest is Player):
		return nearest
	var loneliest: Player = null
	var largest_gap: float = -1.0
	for player: Player in players:
		var gap: float = INF
		for other: Player in players:
			if other != player:
				gap = minf(gap, player.global_position.distance_to(other.global_position))
		# İki oyuncuda mesafe ikisi için de aynıdır: yakın olanı seçilir.
		if gap > largest_gap + 0.1 or (gap > largest_gap - 0.1 and player == nearest):
			largest_gap = gap
			loneliest = player
	return loneliest


func can_be_taunted() -> bool:
	return false


func _reveal() -> void:
	_reveal_timer = REVEAL_TIME
	_enemy.net_hidden = false
