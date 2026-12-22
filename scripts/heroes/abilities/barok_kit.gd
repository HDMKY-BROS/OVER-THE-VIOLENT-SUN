class_name BarokKit
extends HeroAbilityKit
## Barok'un (tank) pasifi ve Q / W / E / R yetenekleri.
##
## Ağ notu: yetenekler ve pasif sadece sunucuda çalışır (HeroAbilityController kontrol eder).

## Tank yeteneklerinin vurduğu düşman başına tehdit puanı (issue #87) ve Meydan okumanın süresi.
const BAROK_THREAT: Dictionary[String, float] = {"q": 60.0, "w": 80.0, "e": 40.0, "r": 100.0}
const TAUNT_SECONDS: float = 3.0


func get_passive_max() -> int:
	return 4


## Pasif: her 4. vuruş yarık açar.
func on_auto_attack_hit(target_enemy: Enemy) -> void:
	ctrl.passive_counter += 1
	if ctrl.passive_counter >= 4:
		ctrl.passive_counter = 0
		_barok_passive_cleave(target_enemy.global_position)
	ctrl.emit_passive_stacks()


func cast_skill(skill_id: String, target_point: Vector3, mult: float, _radius_mult: float) -> bool:
	match skill_id:
		"barok_q":
			_cast_q(target_point, mult)
		"barok_w":
			_cast_w(mult)
		"barok_e":
			_cast_e(target_point, mult)
		"barok_r":
			_cast_r(mult)
		_:
			return false
	return true


func _barok_passive_cleave(center: Vector3) -> void:
	ctrl.reset_combos()
	VfxHelper.spawn_ring(ctrl.world_parent(), center, 2.8, Color(1.0, 0.8, 0.3), 0.35)
	for enemy: Enemy in ctrl.get_enemies_in_radius(center, 2.8):
		ctrl.heavy_blow(enemy)
		enemy.health.take_damage(35, false, true)


func _cast_q(target_point: Vector3, mult: float) -> void:
	var dir: Vector3 = ctrl.flat_direction_to(target_point)
	ctrl.face_player(dir)
	var origin: Vector3 = ctrl.player.global_position
	var size: float = ctrl.tree_mult(Effect.RADIUS)
	VfxHelper.spawn_beam(ctrl.world_parent(), origin, origin + dir * 5.0 * size, 2.2, Color(1.0, 0.78, 0.25), 0.32)
	VfxHelper.spawn_ring(ctrl.world_parent(), origin + dir * 2.4 * size, 3.0 * size, Color(1.0, 0.75, 0.22), 0.35)

	var dmg: int = roundi(70.0 * mult)
	for enemy: Enemy in ctrl.get_enemies_in_radius(origin, 5.5 * size):
		var to_enemy: Vector3 = enemy.global_position - origin
		to_enemy.y = 0.0
		if to_enemy.length_squared() < 0.01 or dir.dot(to_enemy.normalized()) >= 0.35:
			ctrl.heavy_blow(enemy)
			ctrl.add_threat(BAROK_THREAT["q"])
			enemy.health.take_damage(dmg, false, false)
			if enemy.status != null:
				enemy.status.apply_knockback(dir, 11.0 * ctrl.tree_mult(Effect.KNOCKBACK))
				enemy.status.apply_stun(1.5 * ctrl.tree_mult(Effect.STUN_DURATION))


func _cast_w(mult: float) -> void:
	var shield_amount: int = roundi(240.0 * mult * ctrl.tree_mult(Effect.SHIELD))
	var radius: float = 5.5 * ctrl.tree_mult(Effect.RADIUS)
	ctrl.player.health.apply_shield(shield_amount, 4.0 * ctrl.tree_mult(Effect.DURATION))
	VfxHelper.spawn_ring(ctrl.world_parent(), ctrl.player.global_position, radius, Color(0.45, 0.88, 1.0), 0.45)
	VfxHelper.spawn_floating_text(ctrl.world_parent(), ctrl.player.global_position + Vector3.UP * 0.4, "KALKAN +%d" % shield_amount, Color(0.45, 0.9, 1.0), true)
	# Demir Kalkan aynı zamanda Meydan okumadır (issue #87).
	var threat: Threat = Threat.find(ctrl.player)

	for enemy: Enemy in ctrl.get_enemies_in_radius(ctrl.player.global_position, radius):
		enemy.health.take_damage(roundi(25.0 * mult), false, false)
		ctrl.add_threat(BAROK_THREAT["w"])
		if threat != null:
			threat.taunt(enemy, TAUNT_SECONDS)
		if enemy.status != null:
			enemy.status.apply_slow(0.35, 2.5)


func _cast_e(target_point: Vector3, mult: float) -> void:
	var start: Vector3 = ctrl.player.global_position
	var dest: Vector3 = ctrl.resolve_dash_destination(target_point, 8.5 * ctrl.tree_mult(Effect.RANGE))
	var dir: Vector3 = ctrl.flat_direction_to(dest)
	ctrl.face_player(dir)
	VfxHelper.spawn_beam(ctrl.world_parent(), start, dest, 1.2, Color(1.0, 0.58, 0.2), 0.35)

	# Yol üstündeki düşmanlara hasar ve yavaşlatma
	var path_dmg: int = roundi(60.0 * mult)
	var hit_set: Dictionary = {}
	for enemy: Enemy in ctrl.get_all_alive_enemies():
		var closest: Vector3 = ctrl.closest_point_on_segment_xz(enemy.global_position, start, dest)
		if ctrl.flat_dist(enemy.global_position, closest) <= 2.1:
			hit_set[enemy.get_instance_id()] = true
			enemy.health.take_damage(path_dmg, false, false)
			ctrl.add_threat(BAROK_THREAT["e"])
			if enemy.status != null:
				enemy.status.apply_slow(0.35, 2.0)

	ctrl.teleport_player(dest)
	var blast_radius: float = 3.2 * ctrl.tree_mult(Effect.RADIUS)
	VfxHelper.spawn_ring(ctrl.world_parent(), dest, blast_radius, Color(1.0, 0.65, 0.2), 0.4)
	for enemy: Enemy in ctrl.get_enemies_in_radius(dest, blast_radius):
		ctrl.heavy_blow(enemy)
		if not hit_set.has(enemy.get_instance_id()):
			ctrl.add_threat(BAROK_THREAT["e"])
			enemy.health.take_damage(roundi(45.0 * mult), false, false)
		if enemy.status != null:
			enemy.status.apply_stun(0.7 * ctrl.tree_mult(Effect.STUN_DURATION))


func _cast_r(mult: float) -> void:
	var origin: Vector3 = ctrl.player.global_position
	var radius: float = 6.5 * ctrl.tree_mult(Effect.RADIUS)
	ctrl.player.health.apply_shield(roundi(180.0 * mult * ctrl.tree_mult(Effect.SHIELD)), 5.0)
	VfxHelper.spawn_pillar(ctrl.world_parent(), origin, radius, Color(1.0, 0.82, 0.24), 0.6)
	VfxHelper.spawn_ring(ctrl.world_parent(), origin, radius, Color(1.0, 0.85, 0.3), 0.65)

	var dmg: int = roundi(145.0 * mult)
	for enemy: Enemy in ctrl.get_enemies_in_radius(origin, radius):
		ctrl.heavy_blow(enemy)
		ctrl.add_threat(BAROK_THREAT["r"])
		enemy.health.take_damage(dmg, true, true)
		if enemy.status != null:
			enemy.status.apply_stun(2.2 * ctrl.tree_mult(Effect.STUN_DURATION))

	# 5 saniyelik can yenileyen altın kale alanı
	var zone := AoeZone.new()
	zone.radius = radius
	zone.duration = 5.0 * ctrl.tree_mult(Effect.DURATION)
	zone.tick_interval = 0.5
	zone.tick_damage = 0
	zone.heal_per_tick = roundi(22.0 * mult * ctrl.tree_mult(Effect.HEAL))
	zone.heal_target = ctrl.player
	zone.color = Color(1.0, 0.82, 0.24)
	ctrl.world_parent().add_child(zone)
	zone.global_position = Vector3(origin.x, 0.0, origin.z)
