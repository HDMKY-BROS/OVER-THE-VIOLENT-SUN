class_name AeliraKit
extends HeroAbilityKit
## Aelira'nın (destek, issue #111) Av İşareti pasifi ve Q / W / E / R yetenekleri.
## İşaretin sayıları HeroAbilityController'dadır, çünkü Player da okur.
##
## Ağ notu: yetenekler ve pasif sadece sunucuda çalışır (HeroAbilityController kontrol eder).

const COLOR := Color(0.32, 0.90, 0.64)

## İyileştirme ya da kalkan verdi: sonraki normal saldırı işaret bırakır.
var _mark_ready: bool = false


func reset_passive() -> void:
	super()
	_mark_ready = false


func take_mark_shot() -> bool:
	if not _mark_ready:
		return false
	_mark_ready = false
	return true


func cast_skill(skill_id: String, target_point: Vector3, mult: float, _radius_mult: float) -> bool:
	match skill_id:
		"aelira_q":
			_cast_q(target_point, mult)
		"aelira_w":
			_cast_w(target_point, mult)
		"aelira_e":
			_cast_e(target_point, mult)
		"aelira_r":
			_cast_r(target_point, mult)
		_:
			return false
	return true


func _heal(ally: Player, amount: int) -> void:
	_mark_ready = true
	var gained: int = ally.health.heal(amount)
	if gained > 0:
		VfxHelper.spawn_floating_text(ctrl.world_parent(), ally.global_position, "+%d" % gained, Color(0.35, 0.95, 0.45))


## Alandaki ayaktaki müttefiklere kalkan verir.
func _shield_allies(center: Vector3, radius: float, amount: int, duration: float) -> void:
	for ally: Player in ctrl.get_standing_allies():
		if ctrl.flat_dist(ally.global_position, center) <= radius:
			_mark_ready = true
			ally.health.apply_shield(amount, duration)
			VfxHelper.spawn_floating_text(ctrl.world_parent(), ally.global_position + Vector3.UP * 0.4, "KALKAN +%d" % amount, COLOR, true)


func _cast_q(target_point: Vector3, mult: float) -> void:
	var dir: Vector3 = ctrl.flat_direction_to(target_point)
	ctrl.face_player(dir)
	var start: Vector3 = ctrl.player.global_position
	var end: Vector3 = start + dir * 14.0 * ctrl.tree_mult(Effect.RANGE)
	var width: float = 1.6 * ctrl.tree_mult(Effect.RADIUS)
	VfxHelper.spawn_beam(ctrl.world_parent(), start, end, width, Color(0.45, 0.96, 0.70), 0.35)

	var heal_mult: float = mult * ctrl.tree_mult(Effect.HEAL)
	var reached_ally: bool = false
	for ally: Player in ctrl.get_standing_allies():
		var closest: Vector3 = ctrl.closest_point_on_segment_xz(ally.global_position, start, end)
		if ally != ctrl.player and ctrl.flat_dist(ally.global_position, closest) <= width:
			reached_ally = true
			_heal(ally, roundi(95.0 * heal_mult))
	if not reached_ally and not ctrl.player.is_down():
		_heal(ctrl.player, roundi(48.0 * heal_mult))

	for enemy: Enemy in ctrl.get_all_alive_enemies():
		var closest: Vector3 = ctrl.closest_point_on_segment_xz(enemy.global_position, start, end)
		if ctrl.flat_dist(enemy.global_position, closest) <= width:
			enemy.health.take_damage(roundi(65.0 * mult), true, false)
			if enemy.status != null:
				enemy.status.apply_slow(0.3, 2.5)


func _cast_w(target_point: Vector3, mult: float) -> void:
	var center: Vector3 = ctrl.clamp_point_in_range(target_point, 12.0 * ctrl.tree_mult(Effect.RANGE))
	ctrl.face_player(ctrl.flat_direction_to(center))
	var radius: float = 4.5 * ctrl.tree_mult(Effect.RADIUS)
	VfxHelper.spawn_burst(ctrl.world_parent(), center, radius, COLOR, 0.4)
	VfxHelper.spawn_ring(ctrl.world_parent(), center, radius, COLOR, 0.5)
	_shield_allies(center, radius, roundi(180.0 * mult * ctrl.tree_mult(Effect.SHIELD)), 4.0 * ctrl.tree_mult(Effect.DURATION))
	for enemy: Enemy in ctrl.get_enemies_in_radius(center, radius):
		enemy.health.take_damage(roundi(35.0 * mult), true, false)
		if enemy.status != null:
			enemy.status.apply_knockback(enemy.global_position - center, 10.0 * ctrl.tree_mult(Effect.KNOCKBACK))


func _cast_e(target_point: Vector3, mult: float) -> void:
	var center: Vector3 = ctrl.clamp_point_in_range(target_point, 13.0 * ctrl.tree_mult(Effect.RANGE))
	ctrl.face_player(ctrl.flat_direction_to(center))
	var zone := AoeZone.new()
	zone.radius = 4.0 * ctrl.tree_mult(Effect.RADIUS)
	zone.duration = 3.5 * ctrl.tree_mult(Effect.DURATION)
	zone.tick_interval = 0.5
	zone.tick_damage = roundi(22.0 * mult)
	zone.save_dc = ctrl.get_save_dc()
	zone.mana_per_tick_allies = 10
	zone.slow_percent = 0.4
	zone.mark_bonus = HeroAbilityController.AELIRA_MARK_BONUS
	zone.color = COLOR
	ctrl.world_parent().add_child(zone)
	zone.global_position = Vector3(center.x, 0.0, center.z)


func _cast_r(target_point: Vector3, mult: float) -> void:
	var center: Vector3 = ctrl.clamp_point_in_range(target_point, 12.0 * ctrl.tree_mult(Effect.RANGE))
	ctrl.face_player(ctrl.flat_direction_to(center))
	var radius: float = 6.5 * ctrl.tree_mult(Effect.RADIUS)
	var color := Color(0.35, 0.95, 0.68)
	VfxHelper.spawn_pillar(ctrl.world_parent(), center, radius, color, 0.6)
	VfxHelper.spawn_ring(ctrl.world_parent(), center, radius, color, 0.6)
	_shield_allies(center, radius, roundi(150.0 * mult * ctrl.tree_mult(Effect.SHIELD)), 4.0)
	for enemy: Enemy in ctrl.get_enemies_in_radius(center, radius):
		enemy.health.take_damage(roundi(85.0 * mult), true, false)
		if enemy.status != null:
			enemy.status.apply_knockback(enemy.global_position - center, 11.0 * ctrl.tree_mult(Effect.KNOCKBACK))
			enemy.status.apply_stun(1.2 * ctrl.tree_mult(Effect.STUN_DURATION))

	# Şafak sunağı
	var zone := AoeZone.new()
	zone.radius = radius
	zone.duration = 5.0 * ctrl.tree_mult(Effect.DURATION)
	zone.tick_interval = 0.5
	zone.tick_damage = 0
	zone.heal_allies = true
	zone.heal_per_tick = roundi(36.0 * mult * ctrl.tree_mult(Effect.HEAL))
	zone.color = color
	ctrl.world_parent().add_child(zone)
	zone.global_position = Vector3(center.x, 0.0, center.z)
