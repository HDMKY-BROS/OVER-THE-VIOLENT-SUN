class_name SolarionKit
extends HeroAbilityKit
## Solarion'un (büyücü, güneş ateşi) pasifi ve Q / W / E / R yetenekleri.
##
## Ağ notu: yetenekler ve pasif sadece sunucuda çalışır (HeroAbilityController kontrol eder).

## Yeteneklerin sayıları: hem yetenek hem açıklama metni (issue #145) buradan okur.
## damage, shield ve heal yetenek gücüyle büyür (pasif hariç). Uzunluklar metre, süreler saniye, oranlar 0.3 = %30.
const NUMBERS: Dictionary[String, Dictionary] = {
	"solarion_p": {"casts": 3, "power": 1.35, "radius": 1.25},
	"solarion_q": {"damage": 85.0, "range": 15.5, "width": 1.0, "radius": 2.8, "burn": 14.0, "burn_seconds": 4.0},
	"solarion_w": {
		"damage": 120.0, "delay": 0.45, "range": 14.0, "radius": 4.2, "stun": 0.9, "burn": 14.0, "burn_seconds": 4.0,
	},
	"solarion_e": {"damage": 60.0, "range": 9.5, "radius": 3.0, "burn": 14.0, "burn_seconds": 4.0},
	"solarion_r": {
		"damage": 48.0, "interval": 0.5, "zone_seconds": 4.0, "end_damage": 140.0, "range": 13.0, "radius": 6.0,
		"stun": 1.1, "burn": 18.0, "burn_seconds": 4.0, "pull": 4.2,
	},
}


func get_numbers() -> Dictionary[String, Dictionary]:
	return NUMBERS


func get_passive_max() -> int:
	return NUMBERS["solarion_p"]["casts"]


## Pasif: her 3. yetenek %35 daha güçlü ve daha geniş!
func prepare_cast(_slot_index: int, _skill: ArpgSkillData) -> Dictionary:
	var n: Dictionary = NUMBERS["solarion_p"]
	var empowered: bool = false
	ctrl.passive_counter += 1
	if ctrl.passive_counter >= get_passive_max():
		ctrl.passive_counter = 0
		empowered = true
		VfxHelper.spawn_floating_text(ctrl.world_parent(), ctrl.player.global_position + Vector3.UP * 0.5, "GÜÇLENDİRİLDİ!", Color(1.0, 0.72, 0.15), true)
	ctrl.emit_passive_stacks()
	return {"power": n["power"] if empowered else 1.0, "radius": n["radius"] if empowered else 1.0}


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
	var n: Dictionary = NUMBERS["solarion_q"]
	var dir: Vector3 = ctrl.flat_direction_to(target_point)
	ctrl.face_player(dir)
	var proj := SpellProjectile.new()
	proj.speed = 24.0
	proj.max_range = n["range"] * ctrl.tree_mult(Effect.RANGE)
	proj.hit_radius = n["width"]
	proj.explode_radius = n["radius"] * radius_mult
	proj.damage = scale_amount(n["damage"], mult)
	proj.ignore_armor = true
	proj.is_skill = true
	proj.burn_dps = n["burn"] * ctrl.tree_mult(Effect.BURN_DAMAGE)
	proj.burn_duration = n["burn_seconds"]
	proj.color = Color(1.0, 0.45, 0.12)
	proj.projectile_scale = 1.4
	proj.direction = dir
	ctrl.world_parent().add_child(proj)
	proj.global_position = ctrl.player.global_position + Vector3.UP * 1.05 + dir * 0.6


func _cast_w(target_point: Vector3, mult: float, radius_mult: float) -> void:
	var n: Dictionary = NUMBERS["solarion_w"]
	var clamped: Vector3 = ctrl.clamp_point_in_range(target_point, n["range"] * ctrl.tree_mult(Effect.RANGE))
	ctrl.face_player(ctrl.flat_direction_to(clamped))
	var zone := AoeZone.new()
	zone.radius = n["radius"] * radius_mult
	zone.delay_before_hit = n["delay"]
	zone.burst_damage = scale_amount(n["damage"], mult)
	zone.save_dc = ctrl.get_save_dc()
	zone.ignore_armor = true
	zone.burn_dps = n["burn"] * ctrl.tree_mult(Effect.BURN_DAMAGE)
	zone.burn_duration = n["burn_seconds"]
	zone.stun_on_burst = n["stun"] * ctrl.tree_mult(Effect.STUN_DURATION)
	zone.color = Color(1.0, 0.72, 0.18)
	zone.spawn_pillar_on_burst = true
	ctrl.world_parent().add_child(zone)
	zone.global_position = Vector3(clamped.x, 0.0, clamped.z)


func _cast_e(target_point: Vector3, mult: float, radius_mult: float) -> void:
	var n: Dictionary = NUMBERS["solarion_e"]
	var start: Vector3 = ctrl.player.global_position
	var dest: Vector3 = ctrl.resolve_dash_destination(target_point, n["range"] * ctrl.tree_mult(Effect.RANGE))
	ctrl.face_player(ctrl.flat_direction_to(dest))
	var blast_radius: float = n["radius"] * radius_mult
	var dmg: int = scale_amount(n["damage"], mult)

	_blast_e(start, blast_radius, dmg)
	ctrl.start_dash(dest, _land_e.bind(blast_radius, dmg), Color(1.0, 0.45, 0.14))


## Kor Sıçraması'nın varış patlaması.
func _land_e(blast_radius: float, dmg: int) -> void:
	_blast_e(ctrl.player.global_position, blast_radius, dmg)


func _blast_e(blast_pos: Vector3, blast_radius: float, dmg: int) -> void:
	var n: Dictionary = NUMBERS["solarion_e"]
	VfxHelper.spawn_burst(ctrl.world_parent(), blast_pos, blast_radius, Color(1.0, 0.38, 0.18), 0.32)
	VfxHelper.spawn_ring(ctrl.world_parent(), blast_pos, blast_radius, Color(1.0, 0.6, 0.2), 0.4)
	for enemy: Enemy in ctrl.get_enemies_in_radius(blast_pos, blast_radius):
		enemy.health.take_damage(dmg, true, false)
		if enemy.status != null:
			enemy.status.apply_burn(n["burn"] * ctrl.tree_mult(Effect.BURN_DAMAGE), n["burn_seconds"])


func _cast_r(target_point: Vector3, mult: float, radius_mult: float) -> void:
	var n: Dictionary = NUMBERS["solarion_r"]
	var clamped: Vector3 = ctrl.clamp_point_in_range(target_point, n["range"] * ctrl.tree_mult(Effect.RANGE))
	ctrl.face_player(ctrl.flat_direction_to(clamped))
	var zone := AoeZone.new()
	zone.radius = n["radius"] * radius_mult
	zone.duration = n["zone_seconds"] * ctrl.tree_mult(Effect.DURATION)
	zone.tick_interval = n["interval"]
	zone.tick_damage = scale_amount(n["damage"], mult)
	zone.burst_damage = scale_amount(n["end_damage"], mult)
	zone.save_dc = ctrl.get_save_dc()
	zone.ignore_armor = true
	zone.burn_dps = n["burn"] * ctrl.tree_mult(Effect.BURN_DAMAGE)
	zone.burn_duration = n["burn_seconds"]
	zone.stun_on_burst = n["stun"] * ctrl.tree_mult(Effect.STUN_DURATION)
	zone.pull_strength = n["pull"] * ctrl.tree_mult(Effect.PULL)
	zone.spawn_sun_orb = true
	zone.spawn_pillar_on_burst = true
	zone.color = Color(1.0, 0.32, 0.08)
	ctrl.world_parent().add_child(zone)
	zone.global_position = Vector3(clamped.x, 0.0, clamped.z)
