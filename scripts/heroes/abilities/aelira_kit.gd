class_name AeliraKit
extends HeroAbilityKit
## Aelira'nın (destek, issue #111) Av İşareti pasifi ve Q / W / E / R yetenekleri.
## İşaretin sayıları HeroAbilityController'dadır, çünkü Player da okur.
##
## Ağ notu: yetenekler ve pasif sadece sunucuda çalışır (HeroAbilityController kontrol eder).

## Yeteneklerin sayıları: hem yetenek hem açıklama metni (issue #145) buradan okur.
## damage, shield ve heal yetenek gücüyle büyür (pasif hariç). Uzunluklar metre, süreler saniye, oranlar 0.3 = %30.
const NUMBERS: Dictionary[String, Dictionary] = {
	"aelira_q": {
		"damage": 65.0, "heal": 95.0, "self_heal": 48.0, "range": 14.0, "width": 1.6, "slow": 0.3, "slow_seconds": 2.5,
		"cleanse_seconds": 10.0,
	},
	"aelira_w": {"shield": 180.0, "shield_seconds": 4.0, "damage": 35.0, "range": 12.0, "radius": 4.5, "knockback": 10.0},
	"aelira_e": {
		"damage": 22.0, "interval": 0.5, "zone_seconds": 3.5, "range": 13.0, "radius": 4.0, "slow": 0.4, "mana": 10,
	},
	"aelira_r": {
		"shield": 150.0, "shield_seconds": 4.0, "damage": 85.0, "range": 12.0, "radius": 6.5, "knockback": 11.0, "stun": 1.2,
		"heal": 36.0, "heal_interval": 0.5, "zone_seconds": 5.0,
	},
}
const COLOR := Color(0.32, 0.90, 0.64)

## İyileştirme ya da kalkan verdi: sonraki normal saldırı işaret bırakır.
var _mark_ready: bool = false


func get_numbers() -> Dictionary[String, Dictionary]:
	return NUMBERS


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


## Arınma (issue #189): ağaçta seçilen etkileri taşıyanlardan imlece en yakın olanı temizler. Temizleyecek kimse
## yoksa beklemesi başlamaz.
func _cleanse_one(touched: Array[Player], target_point: Vector3) -> void:
	if ctrl.cleanse_left > 0.0:
		return
	var kinds: Array[HeroStatusEffects.Kind] = ctrl.get_cleanses()
	var best: Player = null
	for ally: Player in touched:
		if ally.effects == null or not kinds.any(ally.effects.is_active):
			continue
		if best == null or ctrl.flat_dist(ally.global_position, target_point) < ctrl.flat_dist(best.global_position, target_point):
			best = ally
	if best == null:
		return
	for kind: HeroStatusEffects.Kind in kinds:
		best.effects.cleanse(kind)
	ctrl.cleanse_left = NUMBERS["aelira_q"]["cleanse_seconds"]


## Alandaki ayaktaki müttefiklere kalkan verir.
func _shield_allies(center: Vector3, radius: float, amount: int, duration: float) -> void:
	for ally: Player in ctrl.get_standing_allies():
		if ctrl.flat_dist(ally.global_position, center) <= radius:
			_mark_ready = true
			ally.health.apply_shield(amount, duration)
			VfxHelper.spawn_floating_text(ctrl.world_parent(), ally.global_position + Vector3.UP * 0.4, "KALKAN +%d" % amount, COLOR, true)


func _cast_q(target_point: Vector3, mult: float) -> void:
	var n: Dictionary = NUMBERS["aelira_q"]
	var dir: Vector3 = ctrl.flat_direction_to(target_point)
	ctrl.face_player(dir)
	var start: Vector3 = ctrl.player.global_position
	var end: Vector3 = start + dir * n["range"] * ctrl.tree_mult(Effect.RANGE)
	var width: float = n["width"] * ctrl.tree_mult(Effect.RADIUS)
	VfxHelper.spawn_beam(ctrl.world_parent(), start, end, width, Color(0.45, 0.96, 0.70), 0.35)

	var heal_mult: float = mult * ctrl.tree_mult(Effect.HEAL)
	var touched: Array[Player] = []
	for ally: Player in ctrl.get_standing_allies():
		var closest: Vector3 = ctrl.closest_point_on_segment_xz(ally.global_position, start, end)
		if ally != ctrl.player and ctrl.flat_dist(ally.global_position, closest) <= width:
			touched.append(ally)
			_heal(ally, scale_amount(n["heal"], heal_mult))
	if touched.is_empty() and not ctrl.player.is_down():
		touched.append(ctrl.player)
		_heal(ctrl.player, scale_amount(n["self_heal"], heal_mult))
	_cleanse_one(touched, target_point)

	for enemy: Enemy in ctrl.get_all_alive_enemies():
		var closest: Vector3 = ctrl.closest_point_on_segment_xz(enemy.global_position, start, end)
		if ctrl.flat_dist(enemy.global_position, closest) <= width:
			enemy.health.take_damage(scale_amount(n["damage"], mult), true, false)
			if enemy.status != null:
				enemy.status.apply_slow(n["slow"], n["slow_seconds"])


func _cast_w(target_point: Vector3, mult: float) -> void:
	var n: Dictionary = NUMBERS["aelira_w"]
	var center: Vector3 = ctrl.clamp_point_in_range(target_point, n["range"] * ctrl.tree_mult(Effect.RANGE))
	ctrl.face_player(ctrl.flat_direction_to(center))
	var radius: float = n["radius"] * ctrl.tree_mult(Effect.RADIUS)
	VfxHelper.spawn_burst(ctrl.world_parent(), center, radius, COLOR, 0.4)
	VfxHelper.spawn_ring(ctrl.world_parent(), center, radius, COLOR, 0.5)
	_shield_allies(center, radius, scale_amount(n["shield"], mult, ctrl.tree_mult(Effect.SHIELD)), n["shield_seconds"] * ctrl.tree_mult(Effect.DURATION))
	for enemy: Enemy in ctrl.get_enemies_in_radius(center, radius):
		var previous_origin: Variant = CombatLog.swap_origin(center)
		enemy.health.take_damage(scale_amount(n["damage"], mult), true, false)
		CombatLog.swap_origin(previous_origin)
		if enemy.status != null:
			enemy.status.apply_knockback(enemy.global_position - center, n["knockback"] * ctrl.tree_mult(Effect.KNOCKBACK))


func _cast_e(target_point: Vector3, mult: float) -> void:
	var n: Dictionary = NUMBERS["aelira_e"]
	var center: Vector3 = ctrl.clamp_point_in_range(target_point, n["range"] * ctrl.tree_mult(Effect.RANGE))
	ctrl.face_player(ctrl.flat_direction_to(center))
	var zone := AoeZone.new()
	zone.radius = n["radius"] * ctrl.tree_mult(Effect.RADIUS)
	zone.duration = n["zone_seconds"] * ctrl.tree_mult(Effect.DURATION)
	zone.tick_interval = n["interval"]
	zone.tick_damage = scale_amount(n["damage"], mult)
	zone.save_dc = ctrl.get_save_dc()
	zone.mana_per_tick_allies = n["mana"]
	zone.slow_percent = n["slow"]
	zone.mark_bonus = HeroAbilityController.AELIRA_MARK_BONUS
	zone.color = COLOR
	ctrl.world_parent().add_child(zone)
	zone.global_position = Vector3(center.x, 0.0, center.z)


func _cast_r(target_point: Vector3, mult: float) -> void:
	var n: Dictionary = NUMBERS["aelira_r"]
	var center: Vector3 = ctrl.clamp_point_in_range(target_point, n["range"] * ctrl.tree_mult(Effect.RANGE))
	ctrl.face_player(ctrl.flat_direction_to(center))
	var radius: float = n["radius"] * ctrl.tree_mult(Effect.RADIUS)
	var color := Color(0.35, 0.95, 0.68)
	VfxHelper.spawn_pillar(ctrl.world_parent(), center, radius, color, 0.6)
	VfxHelper.spawn_ring(ctrl.world_parent(), center, radius, color, 0.6)
	_shield_allies(center, radius, scale_amount(n["shield"], mult, ctrl.tree_mult(Effect.SHIELD)), n["shield_seconds"])
	for enemy: Enemy in ctrl.get_enemies_in_radius(center, radius):
		var previous_origin: Variant = CombatLog.swap_origin(center)
		enemy.health.take_damage(scale_amount(n["damage"], mult), true, false)
		CombatLog.swap_origin(previous_origin)
		if enemy.status != null:
			enemy.status.apply_knockback(enemy.global_position - center, n["knockback"] * ctrl.tree_mult(Effect.KNOCKBACK))
			enemy.status.apply_stun(n["stun"] * ctrl.tree_mult(Effect.STUN_DURATION))

	# Şafak sunağı
	var zone := AoeZone.new()
	zone.radius = radius
	zone.duration = n["zone_seconds"] * ctrl.tree_mult(Effect.DURATION)
	zone.tick_interval = n["heal_interval"]
	zone.tick_damage = 0
	zone.heal_allies = true
	zone.heal_per_tick = scale_amount(n["heal"], mult, ctrl.tree_mult(Effect.HEAL))
	zone.color = color
	ctrl.world_parent().add_child(zone)
	zone.global_position = Vector3(center.x, 0.0, center.z)
