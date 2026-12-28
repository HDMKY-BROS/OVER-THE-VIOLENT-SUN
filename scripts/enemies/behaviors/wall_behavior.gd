class_name WallBehavior
extends EnemyBehavior
## Duvar (issue #86): yavaş yürür, menzile girince de durmaz, hedefe dayanana kadar ilerler ve değdiği
## ayaktaki oyuncuyu hafifçe iter. Diğer düşmanlar ona yol verir, böylece dar yerde yolu tıkar.
##
## Ağ notu: sadece sunucuda çalışır. İtilen oyuncunun yeri istemciye Player.NetSync ile gider.

const SPEED_MULTIPLIER: float = 0.7
## Oyuncunun itilme hızı. Oyuncunun yürüme hızından (yaklaşık 5) çok düşük ki hep kaçabilsin.
const PUSH_SPEED: float = 1.6
## Gövdeler arasında itmenin başladığı boşluk.
const PUSH_GAP: float = 0.35
const PLAYER_RADIUS: float = 0.4
const BODY_RADIUS: float = 0.4


func setup(enemy: Enemy) -> void:
	super(enemy)
	_enemy._nav_agent.avoidance_priority = 1.0


func get_speed_multiplier() -> float:
	return SPEED_MULTIPLIER


func holds_position(target: Node3D) -> bool:
	return _flat_offset(_enemy.global_position, target.global_position).length() <= _get_contact_distance()


func tick(delta: float) -> void:
	var forward: Vector3 = -_enemy.global_basis.z.normalized()
	for player: Player in _get_players():
		var offset: Vector3 = _flat_offset(_enemy.global_position, player.global_position)
		var distance: float = offset.length()
		if distance < 0.01 or distance > _get_contact_distance() + PUSH_GAP:
			continue
		var direction: Vector3 = offset / distance
		if direction.dot(forward) > 0.3:
			# Çarpışmalı itme: oyuncu duvarın içine girmez.
			player.move_and_collide(direction * PUSH_SPEED * delta)


func _get_contact_distance() -> float:
	return BODY_RADIUS * _enemy.scale.x + PLAYER_RADIUS + 0.1
