class_name KorgathKit
extends HeroAbilityKit
## Korgath'ın (dövüşçü / güreşçi, issue #110) Öfke pasifi ve Q / W / E / R yetenekleri.
##
## Ağ notu: yetenekler ve pasif sadece sunucuda çalışır (HeroAbilityController kontrol eder).

const MAX_RAGE: int = 5
const RAGE_POWER: float = 1.25
const RAGE_HEAL: float = 0.08
## Yeteneklerin sayıları: hem yetenek hem açıklama metni (issue #145) buradan okur.
## damage, shield ve heal yetenek gücüyle büyür (pasif hariç). Uzunluklar metre, süreler saniye, oranlar 0.3 = %30.
## pull: aradaki yolun ne kadarı çekilir (1 = tamamı). Pasifin sayıları yukarıdadır (MAX_RAGE, RAGE_...).
const NUMBERS: Dictionary[String, Dictionary] = {
	"korgath_q": {"damage": 85.0, "radius": 4.5, "stun": 0.8, "pull": 0.8},
	"korgath_w": {"damage": 55.0, "radius": 4.5, "slow": 0.3, "slow_seconds": 2.5, "shield": 160.0, "shield_seconds": 4.0},
	"korgath_e": {"damage": 75.0, "range": 8.0, "radius": 3.4, "stun": 1.0, "pull": 0.4},
	"korgath_r": {
		"damage": 175.0, "range": 7.5, "radius": 5.5, "stun": 1.8,
		"zone_damage": 28.0, "interval": 0.5, "zone_seconds": 4.0,
	},
}
const COLOR := Color(0.95, 0.42, 0.16)
## StatusEffectComponent geri itme hızını saniyede bu oranla söndürür: gidilen yol = hız / 9.
const KNOCKBACK_DECAY: float = 9.0


func get_numbers() -> Dictionary[String, Dictionary]:
	return NUMBERS


## heavy_blow çağıran yetenekler.
func is_heavy_blow(skill_id: String) -> bool:
	return skill_id in ["korgath_q", "korgath_e", "korgath_r"]


func get_passive_max() -> int:
	return MAX_RAGE


func on_auto_attack_hit(_target_enemy: Enemy) -> void:
	ctrl.passive_counter = mini(ctrl.passive_counter + 1, MAX_RAGE)
	ctrl.emit_passive_stacks()


func prepare_cast(_slot_index: int, _skill: ArpgSkillData) -> Dictionary:
	return {"power": _use_rage(), "radius": 1.0}


func cast_skill(skill_id: String, target_point: Vector3, mult: float, _radius_mult: float) -> bool:
	match skill_id:
		"korgath_q":
			_cast_q(target_point, mult)
		"korgath_w":
			_cast_w(mult)
		"korgath_e":
			_cast_e(target_point, mult)
		"korgath_r":
			_cast_r(target_point, mult)
		_:
			return false
	return true


## Yetenek kullanılınca: 5 yük varsa harcar ve güç çarpanını döner, yoksa 1 yük ekler.
func _use_rage() -> float:
	var power: float = 1.0
	if ctrl.passive_counter >= MAX_RAGE:
		ctrl.passive_counter = 0
		power = RAGE_POWER
		# Aciz kahraman (canı 0 puanda) bedavaya kalkmasın (issue #85).
		if not ctrl.player.is_down():
			ctrl.player.health.heal(roundi(float(ctrl.player.health.max_health - ctrl.player.health.current_health) * RAGE_HEAL))
		VfxHelper.spawn_floating_text(ctrl.world_parent(), ctrl.player.global_position + Vector3.UP * 0.5, "ÖFKE PATLAMASI!", COLOR, true)
	else:
		ctrl.passive_counter += 1
	ctrl.emit_passive_stacks()
	return power


## Düşmanı noktaya çeker. part: aradaki yolun ne kadarı (1 = tamamı), noktayı geçmez.
func _pull_enemy_to(enemy: Enemy, point: Vector3, part: float) -> void:
	if enemy.status == null:
		return
	var way: Vector3 = point - enemy.global_position
	way.y = 0.0
	enemy.status.apply_knockback(way, way.length() * KNOCKBACK_DECAY * minf(part * ctrl.tree_mult(Effect.PULL), 1.0))


func _cast_q(target_point: Vector3, mult: float) -> void:
	var n: Dictionary = NUMBERS["korgath_q"]
	var dir: Vector3 = ctrl.flat_direction_to(target_point)
	ctrl.face_player(dir)
	var origin: Vector3 = ctrl.player.global_position
	var reach: float = n["radius"] * ctrl.tree_mult(Effect.RADIUS)
	var front: Vector3 = origin + dir * 1.6
	VfxHelper.spawn_beam(ctrl.world_parent(), origin + dir * reach, front, 1.8, COLOR, 0.3)
	VfxHelper.spawn_burst(ctrl.world_parent(), front, 2.0, COLOR, 0.35)
	VfxHelper.spawn_slash_arc(ctrl.world_parent(), origin, dir, 2, COLOR, 2.4)

	var dmg: int = scale_amount(n["damage"], mult)
	for enemy: Enemy in ctrl.get_enemies_in_radius(origin, reach):
		var to_enemy: Vector3 = enemy.global_position - origin
		to_enemy.y = 0.0
		if to_enemy.length_squared() < 0.01 or dir.dot(to_enemy.normalized()) >= 0.35:
			_pull_enemy_to(enemy, front, n["pull"])
			ctrl.heavy_blow(enemy)
			enemy.health.take_damage(dmg, false, false)
			if enemy.status != null:
				enemy.status.apply_stun(n["stun"] * ctrl.tree_mult(Effect.STUN_DURATION))


func _cast_w(mult: float) -> void:
	var n: Dictionary = NUMBERS["korgath_w"]
	var origin: Vector3 = ctrl.player.global_position
	var radius: float = n["radius"] * ctrl.tree_mult(Effect.RADIUS)
	var shield_amount: int = scale_amount(n["shield"], mult, ctrl.tree_mult(Effect.SHIELD))
	ctrl.player.health.apply_shield(shield_amount, n["shield_seconds"] * ctrl.tree_mult(Effect.DURATION))
	VfxHelper.spawn_ring(ctrl.world_parent(), origin, radius, Color(0.72, 0.62, 0.55), 0.45)
	VfxHelper.spawn_floating_text(ctrl.world_parent(), origin + Vector3.UP * 0.4, "KALKAN +%d" % shield_amount, COLOR, true)
	for enemy: Enemy in ctrl.get_enemies_in_radius(origin, radius):
		enemy.health.take_damage(scale_amount(n["damage"], mult), false, false)
		if enemy.status != null:
			enemy.status.apply_slow(n["slow"], n["slow_seconds"])


func _cast_e(target_point: Vector3, mult: float) -> void:
	var n: Dictionary = NUMBERS["korgath_e"]
	var start: Vector3 = ctrl.player.global_position
	var dest: Vector3 = ctrl.resolve_dash_destination(target_point, n["range"] * ctrl.tree_mult(Effect.RANGE))
	ctrl.face_player(ctrl.flat_direction_to(dest))
	VfxHelper.spawn_ring(ctrl.world_parent(), start, 1.6, COLOR, 0.3)
	ctrl.start_dash(dest, _land_e.bind(mult))


## Güreşçi Atlayışı'nın çakılışı: çekme, hasar ve sersemletme tam yere inince.
func _land_e(mult: float) -> void:
	var n: Dictionary = NUMBERS["korgath_e"]
	var dest: Vector3 = ctrl.player.global_position
	var radius: float = n["radius"] * ctrl.tree_mult(Effect.RADIUS)
	VfxHelper.spawn_burst(ctrl.world_parent(), dest, radius, COLOR, 0.4)
	VfxHelper.spawn_ring(ctrl.world_parent(), dest, radius, COLOR, 0.45)
	var dmg: int = scale_amount(n["damage"], mult)
	for enemy: Enemy in ctrl.get_enemies_in_radius(dest, radius):
		_pull_enemy_to(enemy, dest, n["pull"])
		ctrl.heavy_blow(enemy)
		enemy.health.take_damage(dmg, false, false)
		if enemy.status != null:
			enemy.status.apply_stun(n["stun"] * ctrl.tree_mult(Effect.STUN_DURATION))


func _cast_r(target_point: Vector3, mult: float) -> void:
	var n: Dictionary = NUMBERS["korgath_r"]
	var center: Vector3 = ctrl.clamp_point_in_range(target_point, n["range"] * ctrl.tree_mult(Effect.RANGE))
	ctrl.face_player(ctrl.flat_direction_to(center))
	var radius: float = n["radius"] * ctrl.tree_mult(Effect.RADIUS)
	VfxHelper.spawn_pillar(ctrl.world_parent(), center, radius, COLOR, 0.6)
	VfxHelper.spawn_ring(ctrl.world_parent(), center, radius, COLOR, 0.6)
	var dmg: int = scale_amount(n["damage"], mult)
	for enemy: Enemy in ctrl.get_enemies_in_radius(center, radius):
		ctrl.heavy_blow(enemy)
		var previous_origin: Variant = CombatLog.swap_origin(center)
		enemy.health.take_damage(dmg, false, true)
		CombatLog.swap_origin(previous_origin)
		if enemy.status != null:
			enemy.status.apply_stun(n["stun"] * ctrl.tree_mult(Effect.STUN_DURATION))

	# Çatlak zemin
	var zone := AoeZone.new()
	zone.radius = radius
	zone.duration = n["zone_seconds"] * ctrl.tree_mult(Effect.DURATION)
	zone.tick_interval = n["interval"]
	zone.tick_damage = scale_amount(n["zone_damage"], mult)
	zone.save_dc = ctrl.get_save_dc()
	zone.ignore_armor = false
	zone.color = COLOR
	ctrl.world_parent().add_child(zone)
	zone.global_position = Vector3(center.x, 0.0, center.z)
