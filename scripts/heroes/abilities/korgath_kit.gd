class_name KorgathKit
extends HeroAbilityKit
## Korgath'ın (dövüşçü / güreşçi, issue #110) Öfke pasifi ve Q / W / E / R yetenekleri.
##
## Ağ notu: yetenekler ve pasif sadece sunucuda çalışır (HeroAbilityController kontrol eder).

const MAX_RAGE: int = 5
const RAGE_POWER: float = 1.25
const RAGE_HEAL: float = 0.08
const COLOR := Color(0.95, 0.42, 0.16)
## StatusEffectComponent geri itme hızını saniyede bu oranla söndürür: gidilen yol = hız / 9.
const KNOCKBACK_DECAY: float = 9.0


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


## Ağır vuruşta kısa kamera sarsıntısı: sadece bu bilgisayardaki oyuncunun ekranı (botlar hariç).
func _shake_camera(amount: float) -> void:
	if ctrl.player.is_locally_controlled():
		TopDownCamera.shake_active(amount)


func _cast_q(target_point: Vector3, mult: float) -> void:
	var dir: Vector3 = ctrl.flat_direction_to(target_point)
	ctrl.face_player(dir)
	var origin: Vector3 = ctrl.player.global_position
	var reach: float = 4.5 * ctrl.tree_mult(Effect.RADIUS)
	var front: Vector3 = origin + dir * 1.6
	VfxHelper.spawn_beam(ctrl.world_parent(), origin + dir * reach, front, 1.8, COLOR, 0.3)
	VfxHelper.spawn_burst(ctrl.world_parent(), front, 2.0, COLOR, 0.35)
	_shake_camera(0.14)

	var dmg: int = roundi(85.0 * mult)
	for enemy: Enemy in ctrl.get_enemies_in_radius(origin, reach):
		var to_enemy: Vector3 = enemy.global_position - origin
		to_enemy.y = 0.0
		if to_enemy.length_squared() < 0.01 or dir.dot(to_enemy.normalized()) >= 0.35:
			_pull_enemy_to(enemy, front, 0.8)
			ctrl.heavy_blow(enemy)
			enemy.health.take_damage(dmg, false, false)
			if enemy.status != null:
				enemy.status.apply_stun(0.8 * ctrl.tree_mult(Effect.STUN_DURATION))


func _cast_w(mult: float) -> void:
	var origin: Vector3 = ctrl.player.global_position
	var radius: float = 4.5 * ctrl.tree_mult(Effect.RADIUS)
	var shield_amount: int = roundi(160.0 * mult * ctrl.tree_mult(Effect.SHIELD))
	ctrl.player.health.apply_shield(shield_amount, 4.0 * ctrl.tree_mult(Effect.DURATION))
	VfxHelper.spawn_ring(ctrl.world_parent(), origin, radius, Color(0.72, 0.62, 0.55), 0.45)
	VfxHelper.spawn_floating_text(ctrl.world_parent(), origin + Vector3.UP * 0.4, "KALKAN +%d" % shield_amount, COLOR, true)
	for enemy: Enemy in ctrl.get_enemies_in_radius(origin, radius):
		enemy.health.take_damage(roundi(55.0 * mult), false, false)
		if enemy.status != null:
			enemy.status.apply_slow(0.3, 2.5)


func _cast_e(target_point: Vector3, mult: float) -> void:
	var start: Vector3 = ctrl.player.global_position
	var dest: Vector3 = ctrl.resolve_dash_destination(target_point, 8.0 * ctrl.tree_mult(Effect.RANGE))
	ctrl.face_player(ctrl.flat_direction_to(dest))
	VfxHelper.spawn_beam(ctrl.world_parent(), start, dest, 1.0, COLOR, 0.3)
	ctrl.teleport_player(dest)

	var radius: float = 3.4 * ctrl.tree_mult(Effect.RADIUS)
	VfxHelper.spawn_burst(ctrl.world_parent(), dest, radius, COLOR, 0.4)
	VfxHelper.spawn_ring(ctrl.world_parent(), dest, radius, COLOR, 0.45)
	_shake_camera(0.22)
	var dmg: int = roundi(75.0 * mult)
	for enemy: Enemy in ctrl.get_enemies_in_radius(dest, radius):
		_pull_enemy_to(enemy, dest, 0.4)
		ctrl.heavy_blow(enemy)
		enemy.health.take_damage(dmg, false, false)
		if enemy.status != null:
			enemy.status.apply_stun(1.0 * ctrl.tree_mult(Effect.STUN_DURATION))


func _cast_r(target_point: Vector3, mult: float) -> void:
	var center: Vector3 = ctrl.clamp_point_in_range(target_point, 7.5 * ctrl.tree_mult(Effect.RANGE))
	ctrl.face_player(ctrl.flat_direction_to(center))
	var radius: float = 5.5 * ctrl.tree_mult(Effect.RADIUS)
	VfxHelper.spawn_pillar(ctrl.world_parent(), center, radius, COLOR, 0.6)
	VfxHelper.spawn_ring(ctrl.world_parent(), center, radius, COLOR, 0.6)
	_shake_camera(0.34)
	var dmg: int = roundi(175.0 * mult)
	for enemy: Enemy in ctrl.get_enemies_in_radius(center, radius):
		ctrl.heavy_blow(enemy)
		enemy.health.take_damage(dmg, false, true)
		if enemy.status != null:
			enemy.status.apply_stun(1.8 * ctrl.tree_mult(Effect.STUN_DURATION))

	# Çatlak zemin
	var zone := AoeZone.new()
	zone.radius = radius
	zone.duration = 4.0 * ctrl.tree_mult(Effect.DURATION)
	zone.tick_interval = 0.5
	zone.tick_damage = roundi(28.0 * mult)
	zone.save_dc = ctrl.get_save_dc()
	zone.ignore_armor = false
	zone.color = COLOR
	ctrl.world_parent().add_child(zone)
	zone.global_position = Vector3(center.x, 0.0, center.z)
