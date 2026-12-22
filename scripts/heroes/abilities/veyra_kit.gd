class_name VeyraKit
extends HeroAbilityKit
## Veyra'nın (buz okçusu, issue #19) pasifi ve Q / W / E / R yetenekleri.
##
## Ağ notu: yetenekler ve pasif sadece sunucuda çalışır (HeroAbilityController kontrol eder).


## Pasif: normal saldırı Ayaz yükü bırakır.
func on_auto_attack_hit(target_enemy: Enemy) -> void:
	if target_enemy.status != null:
		target_enemy.status.apply_chill(1)


func cast_skill(skill_id: String, target_point: Vector3, mult: float, _radius_mult: float) -> bool:
	match skill_id:
		"veyra_q":
			_cast_q(target_point, mult)
		"veyra_w":
			_cast_w(target_point, mult)
		"veyra_e":
			_cast_e(target_point, mult)
		"veyra_r":
			_cast_r(target_point, mult)
		_:
			return false
	return true


func _cast_q(target_point: Vector3, mult: float) -> void:
	var dir: Vector3 = ctrl.flat_direction_to(target_point)
	ctrl.face_player(dir)
	var proj := SpellProjectile.new()
	proj.speed = 28.0
	proj.max_range = 15.0 * ctrl.tree_mult(Effect.RANGE)
	proj.hit_radius = 1.25
	proj.damage = roundi(80.0 * mult)
	proj.ignore_armor = true
	proj.pierce = true
	proj.is_skill = true
	proj.chill_stacks = 2 + ctrl.tree_bonus(Effect.CHILL_STACKS)
	proj.freeze_mult = ctrl.tree_mult(Effect.FREEZE_DURATION)
	proj.frozen_bonus_mult = ctrl.tree_mult(Effect.FROZEN_DAMAGE)
	proj.bounces = ctrl.tree_bonus(Effect.BOUNCES)
	proj.color = Color(0.45, 0.92, 1.0)
	proj.projectile_scale = 1.35
	proj.direction = dir
	ctrl.world_parent().add_child(proj)
	proj.global_position = ctrl.player.global_position + Vector3.UP * 1.0 + dir * 0.6


func _cast_w(target_point: Vector3, mult: float) -> void:
	var clamped: Vector3 = ctrl.clamp_point_in_range(target_point, 13.0 * ctrl.tree_mult(Effect.RANGE))
	ctrl.face_player(ctrl.flat_direction_to(clamped))
	var zone := AoeZone.new()
	zone.radius = 4.5 * ctrl.tree_mult(Effect.RADIUS)
	zone.duration = 3.0 * ctrl.tree_mult(Effect.DURATION)
	zone.tick_interval = 0.5
	zone.tick_damage = roundi(26.0 * mult)
	zone.save_dc = ctrl.get_save_dc()
	zone.ignore_armor = true
	zone.chill_per_tick = 1 + ctrl.tree_bonus(Effect.CHILL_STACKS)
	zone.freeze_mult = ctrl.tree_mult(Effect.FREEZE_DURATION)
	zone.frozen_bonus_mult = ctrl.tree_mult(Effect.FROZEN_DAMAGE)
	zone.color = Color(0.32, 0.76, 1.0)
	zone.is_skill = true
	ctrl.world_parent().add_child(zone)
	zone.global_position = Vector3(clamped.x, 0.0, clamped.z)


func _cast_e(target_point: Vector3, mult: float) -> void:
	var start: Vector3 = ctrl.player.global_position
	var dest: Vector3 = ctrl.resolve_dash_destination(target_point, 8.0 * ctrl.tree_mult(Effect.RANGE))
	ctrl.face_player(ctrl.flat_direction_to(dest))

	# Çıkış noktasında iten ve donduran buz kapanı!
	var radius: float = 3.6 * ctrl.tree_mult(Effect.RADIUS)
	VfxHelper.spawn_burst(ctrl.world_parent(), start, radius, Color(0.55, 0.94, 1.0), 0.35)
	VfxHelper.spawn_ring(ctrl.world_parent(), start, radius, Color(0.62, 0.96, 1.0), 0.45)
	var trap_dmg: int = roundi(55.0 * mult)
	for enemy: Enemy in ctrl.get_enemies_in_radius(start, radius):
		var push_dir: Vector3 = enemy.global_position - start
		enemy.health.take_damage(trap_dmg, true, false)
		if enemy.status != null:
			enemy.status.apply_knockback(push_dir, 9.5 * ctrl.tree_mult(Effect.KNOCKBACK))
			enemy.status.apply_freeze(1.5 * ctrl.tree_mult(Effect.FREEZE_DURATION))

	VfxHelper.spawn_beam(ctrl.world_parent(), start, dest, 0.65, Color(0.55, 0.95, 1.0), 0.25)
	ctrl.teleport_player(dest)
	VfxHelper.spawn_ring(ctrl.world_parent(), dest, 1.4, Color(0.55, 0.95, 1.0), 0.25)


func _cast_r(target_point: Vector3, mult: float) -> void:
	var base_dir: Vector3 = ctrl.flat_direction_to(target_point)
	ctrl.face_player(base_dir)
	var count: int = 7 + ctrl.tree_bonus(Effect.PROJECTILES)
	var spread_deg: float = 52.0
	for i: int in count:
		var t: float = float(i) / float(count - 1) - 0.5
		var angle_rad: float = deg_to_rad(t * spread_deg)
		var dir: Vector3 = base_dir.rotated(Vector3.UP, angle_rad).normalized()
		var proj := SpellProjectile.new()
		proj.speed = 26.0
		proj.max_range = 15.0 * ctrl.tree_mult(Effect.RANGE)
		proj.hit_radius = 1.0
		proj.damage = roundi(90.0 * mult)
		proj.ignore_armor = true
		proj.pierce = true
		proj.is_skill = true
		proj.chill_stacks = 2 + ctrl.tree_bonus(Effect.CHILL_STACKS)
		proj.freeze_mult = ctrl.tree_mult(Effect.FREEZE_DURATION)
		proj.frozen_bonus_mult = 1.5 * ctrl.tree_mult(Effect.FROZEN_DAMAGE)
		proj.color = Color(0.55, 0.65, 1.0)
		proj.projectile_scale = 1.2
		proj.direction = dir
		ctrl.world_parent().add_child(proj)
		proj.global_position = ctrl.player.global_position + Vector3.UP * 1.0 + dir * 0.7
