class_name SolarionKit
extends HeroAbilityKit
## Solarion'un (büyücü, güneş ateşi) pasifi ve Q / W / E / R yetenekleri.
##
## Ağ notu: yetenekler ve pasif sadece sunucuda çalışır (HeroAbilityController kontrol eder).


func get_passive_max() -> int:
	return 3


## Pasif: her 3. yetenek %35 daha güçlü ve daha geniş!
func prepare_cast(_slot_index: int, _skill: ArpgSkillData) -> Dictionary:
	var empowered: bool = false
	ctrl.passive_counter += 1
	if ctrl.passive_counter >= 3:
		ctrl.passive_counter = 0
		empowered = true
		VfxHelper.spawn_floating_text(ctrl.world_parent(), ctrl.player.global_position + Vector3.UP * 0.5, "GÜÇLENDİRİLDİ!", Color(1.0, 0.72, 0.15), true)
	ctrl.emit_passive_stacks()
	return {"power": 1.35 if empowered else 1.0, "radius": 1.25 if empowered else 1.0}


func cast_skill(skill_id: String, target_point: Vector3, mult: float, radius_mult: float) -> bool:
	match skill_id:
		"solarion_q":
			_cast_q(target_point, mult, radius_mult)
		"solarion_w":
			_cast_w(target_point, mult, radius_mult)
		"solarion_e":
			_cast_e(target_point, mult, radius_mult)
		"solarion_r":
			_cast_r(target_point, mult, radius_mult)
		_:
			return false
	return true


func _cast_q(target_point: Vector3, mult: float, radius_mult: float) -> void:
	var dir: Vector3 = ctrl.flat_direction_to(target_point)
	ctrl.face_player(dir)
	var proj := SpellProjectile.new()
	proj.speed = 24.0
	proj.max_range = 15.5 * ctrl.tree_mult(Effect.RANGE)
	proj.hit_radius = 1.0
	proj.explode_radius = 2.8 * radius_mult
	proj.damage = roundi(85.0 * mult)
	proj.ignore_armor = true
	proj.is_skill = true
	proj.burn_dps = 14.0 * ctrl.tree_mult(Effect.BURN_DAMAGE)
	proj.burn_duration = 4.0
	proj.color = Color(1.0, 0.45, 0.12)
	proj.projectile_scale = 1.4
	proj.direction = dir
	ctrl.world_parent().add_child(proj)
	proj.global_position = ctrl.player.global_position + Vector3.UP * 1.05 + dir * 0.6


func _cast_w(target_point: Vector3, mult: float, radius_mult: float) -> void:
	var clamped: Vector3 = ctrl.clamp_point_in_range(target_point, 14.0 * ctrl.tree_mult(Effect.RANGE))
	ctrl.face_player(ctrl.flat_direction_to(clamped))
	var zone := AoeZone.new()
	zone.radius = 4.2 * radius_mult
	zone.delay_before_hit = 0.45
	zone.burst_damage = roundi(120.0 * mult)
	zone.save_dc = ctrl.get_save_dc()
	zone.ignore_armor = true
	zone.burn_dps = 14.0 * ctrl.tree_mult(Effect.BURN_DAMAGE)
	zone.burn_duration = 4.0
	zone.stun_on_burst = 0.9 * ctrl.tree_mult(Effect.STUN_DURATION)
	zone.color = Color(1.0, 0.72, 0.18)
	zone.spawn_pillar_on_burst = true
	ctrl.world_parent().add_child(zone)
	zone.global_position = Vector3(clamped.x, 0.0, clamped.z)


func _cast_e(target_point: Vector3, mult: float, radius_mult: float) -> void:
	var start: Vector3 = ctrl.player.global_position
	var dest: Vector3 = ctrl.resolve_dash_destination(target_point, 9.5 * ctrl.tree_mult(Effect.RANGE))
	ctrl.face_player(ctrl.flat_direction_to(dest))
	var blast_radius: float = 3.0 * radius_mult
	var dmg: int = roundi(60.0 * mult)

	for blast_pos: Vector3 in [start, dest]:
		VfxHelper.spawn_burst(ctrl.world_parent(), blast_pos, blast_radius, Color(1.0, 0.38, 0.18), 0.32)
		VfxHelper.spawn_ring(ctrl.world_parent(), blast_pos, blast_radius, Color(1.0, 0.6, 0.2), 0.4)
		for enemy: Enemy in ctrl.get_enemies_in_radius(blast_pos, blast_radius):
			enemy.health.take_damage(dmg, true, false)
			if enemy.status != null:
				enemy.status.apply_burn(14.0 * ctrl.tree_mult(Effect.BURN_DAMAGE), 4.0)

	VfxHelper.spawn_beam(ctrl.world_parent(), start, dest, 0.7, Color(1.0, 0.55, 0.18), 0.28)
	ctrl.teleport_player(dest)


func _cast_r(target_point: Vector3, mult: float, radius_mult: float) -> void:
	var clamped: Vector3 = ctrl.clamp_point_in_range(target_point, 13.0 * ctrl.tree_mult(Effect.RANGE))
	ctrl.face_player(ctrl.flat_direction_to(clamped))
	var zone := AoeZone.new()
	zone.radius = 6.0 * radius_mult
	zone.duration = 4.0 * ctrl.tree_mult(Effect.DURATION)
	zone.tick_interval = 0.5
	zone.tick_damage = roundi(48.0 * mult)
	zone.burst_damage = roundi(140.0 * mult)
	zone.save_dc = ctrl.get_save_dc()
	zone.ignore_armor = true
	zone.burn_dps = 18.0 * ctrl.tree_mult(Effect.BURN_DAMAGE)
	zone.burn_duration = 4.0
	zone.stun_on_burst = 1.1 * ctrl.tree_mult(Effect.STUN_DURATION)
	zone.pull_strength = 4.2 * ctrl.tree_mult(Effect.PULL)
	zone.spawn_sun_orb = true
	zone.spawn_pillar_on_burst = true
	zone.color = Color(1.0, 0.32, 0.08)
	ctrl.world_parent().add_child(zone)
	zone.global_position = Vector3(clamped.x, 0.0, clamped.z)
