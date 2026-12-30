class_name SpellProjectile
extends Node3D
## Parlayan enerji çekirdekli, iz kuyruklu LoL tarzı 3D mermi ve delici mızrak.
##
## Ağ notu: çarpışma ve hasar hesabı sadece sunucuda çalışır (multiplayer.is_server()).
## Co-op'ta istemcide görüntü kopyası oluşur (VfxHelper.relay_node): aynı yolu izler,
## hasar vermez, hedefe / menzile varınca silinir.

var speed: float = 22.0
var max_range: float = 15.0
var hit_radius: float = 0.85
var damage: int = 30
var ignore_armor: bool = false
var target_group: String = "enemies"
var direction: Vector3 = Vector3.FORWARD
var homing_target: Node3D = null
var pierce: bool = false
var explode_radius: float = 0.0
var color: Color = Color(0.5, 0.9, 1.0)
var projectile_scale: float = 1.0
var is_skill: bool = false
## Ok mu (Veyra'nın normal saldırısı)? Sadece isabet sesini seçer.
var is_arrow: bool = false
## Normal saldırı mermisinin saldırı bonusu (issue #81). NO_ROLL: zar yok, hep isabet eder.
var attack_bonus: int = CombatStats.NO_ROLL

var chill_stacks: int = 0
var burn_dps: float = 0.0
var burn_duration: float = 0.0
var stun_duration: float = 0.0
var frozen_bonus_mult: float = 1.0
## Donma süresi çarpanı (yetenek ağacı, issue #84).
var freeze_mult: float = 1.0
## Av İşareti (issue #87): vurunca bırakılan işaretin parti hasarı ve süresi. 0: işaret yok.
var mark_bonus: float = 0.0
var mark_duration: float = 0.0
## Vurduktan sonra kaç düşmana daha sekeceği (issue #84). Hedefi sunucu seçer;
## co-op istemcisindeki görüntü kopyası sekmez, düz gider.
var bounces: int = 0

## Sekmenin yeni hedef aradığı mesafe.
const BOUNCE_RANGE: float = 8.0

var _traveled: float = 0.0
## Atanın yerinde, atış anında dumandan ıskalama ihtimali (SmokeCover). Eksi: henüz okunmadı.
var _smoke_miss: float = -1.0
var _hit_ids: Dictionary = {}
## Mermiyi atan (ölçüm için, CombatLog). Mermi varmadan silinmiş olabilir.
var _source: Variant = null
var _enemy_source: Array = []


func _ready() -> void:
	_source = CombatLog.source
	_enemy_source = CombatLog.enemy_source
	_build_visual()
	if multiplayer.is_server():
		# Konum ve yön add_child'dan sonra verilir; aynı karenin sonunda gönder.
		VfxHelper.relay_node.call_deferred(self, &"projectile")


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		_client_visual_step(delta)
		return
	if _smoke_miss < 0.0:
		# İlk karede mermi hâlâ atanın elindedir.
		_smoke_miss = SmokeCover.get_miss_chance(global_position)

	if homing_target != null:
		if not is_instance_valid(homing_target):
			queue_free()
			return
		var health := homing_target.get_node_or_null("Health") as Health
		if health != null and health.is_dead():
			queue_free()
			return
		var to_target: Vector3 = (homing_target.global_position + Vector3.UP * 0.95) - global_position
		var step: float = speed * delta
		if to_target.length() <= maxf(step, hit_radius):
			_apply_single_hit(homing_target)
			queue_free()
			return
		direction = to_target.normalized()
		global_position += direction * step
		_face_direction(direction)
		return

	var move_step: float = speed * delta
	global_position += direction * move_step
	_traveled += move_step

	if _check_linear_hits():
		queue_free()
		return

	if _traveled >= max_range:
		if explode_radius > 0.0:
			_explode_at(global_position)
		queue_free()


func _check_linear_hits() -> bool:
	for node: Node in get_tree().get_nodes_in_group(target_group):
		var target_3d := node as Node3D
		if target_3d == null or not is_instance_valid(target_3d):
			continue
		var id: int = target_3d.get_instance_id()
		if _hit_ids.has(id):
			continue
		var health := target_3d.get_node_or_null("Health") as Health
		if health == null or health.is_dead():
			continue
		var offset: Vector3 = target_3d.global_position - global_position
		offset.y = 0.0
		if offset.length() <= hit_radius:
			_hit_ids[id] = true
			if explode_radius > 0.0:
				_explode_at(global_position, target_3d)
				return true
			_apply_single_hit(target_3d)
			if bounces > 0 and _bounce():
				return false
			if not pierce:
				return true
	return false


## Sunucuda çalışır: mermiyi vurulmamış en yakın hedefe çevirir. Hedef yoksa false.
func _bounce() -> bool:
	var nearest: Vector3 = Vector3.ZERO
	var nearest_distance: float = BOUNCE_RANGE
	for node: Node in get_tree().get_nodes_in_group(target_group):
		var target_3d := node as Node3D
		if target_3d == null or _hit_ids.has(target_3d.get_instance_id()):
			continue
		var health := target_3d.get_node_or_null("Health") as Health
		if health == null or health.is_dead():
			continue
		var offset: Vector3 = target_3d.global_position - global_position
		offset.y = 0.0
		if offset.length() < nearest_distance:
			nearest_distance = offset.length()
			nearest = offset
	if nearest == Vector3.ZERO:
		return false
	bounces -= 1
	direction = nearest.normalized()
	# Yeni hedefe varacak kadar yolu kalsın.
	_traveled = minf(_traveled, max_range - nearest_distance - 1.0)
	_face_direction(direction)
	return true


## direct_target: merminin çarptığı. Ona hasar merminin yönünden, çevredekilere patlamanın merkezinden gelir.
func _explode_at(center: Vector3, direct_target: Node3D = null) -> void:
	VfxHelper.spawn_burst(get_parent(), center, explode_radius, color, 0.35)
	VfxHelper.spawn_ring(get_parent(), Vector3(center.x, 0.0, center.z), explode_radius, color, 0.42)
	VfxHelper.spawn_sparks(get_parent(), center, color, 8, explode_radius * 0.7)
	for node: Node in get_tree().get_nodes_in_group(target_group):
		var target_3d := node as Node3D
		if target_3d == null or not is_instance_valid(target_3d):
			continue
		var health := target_3d.get_node_or_null("Health") as Health
		if health == null or health.is_dead():
			continue
		var offset: Vector3 = target_3d.global_position - center
		offset.y = 0.0
		if offset.length() <= explode_radius:
			_apply_single_hit(target_3d, null if target_3d == direct_target else center)


## origin: hasarın geldiği yer (CombatLog.hit_origin). null: merminin geldiği yön.
func _apply_single_hit(target_3d: Node3D, origin: Variant = null) -> void:
	var health := target_3d.get_node_or_null("Health") as Health
	if health == null or not health.can_be_hit():
		return
	var previous: Node = CombatLog.swap_source(_source)
	# Yoğun dumanda sadece normal saldırı ıskalar, yetenek ıskalamaz.
	var is_lost_in_smoke: bool = not is_skill and SmokeCover.roll_miss(_smoke_miss, target_3d)
	if is_lost_in_smoke or not CombatStats.roll_hit(attack_bonus, target_3d):
		CombatLog.swap_source(previous)
		return
	var status := target_3d.get_node_or_null("StatusEffects") as StatusEffectComponent
	var final_dmg: int = damage
	var is_crit: bool = false
	var was_frozen: bool = status != null and status.is_frozen()

	if was_frozen and frozen_bonus_mult > 1.0:
		final_dmg = roundi(float(damage) * frozen_bonus_mult)
		is_crit = true

	var previous_enemy: Array = CombatLog.swap_enemy(_enemy_source)
	if target_3d.has_method("take_damage"):
		# Sivil (issue #77): kurtarılma kontrolü, sayaç ve hasar yazısı kendi take_damage'inde.
		target_3d.call("take_damage", final_dmg, ignore_armor, is_crit)
	else:
		var previous_sound: HitSound.Kind = HitSound.swap(HitSound.Kind.ARROW if is_arrow else HitSound.Kind.DEFAULT)
		var previous_origin: Variant = CombatLog.swap_origin(target_3d.global_position - direction * 2.0 if origin == null else origin)
		health.take_damage(final_dmg, ignore_armor, is_crit)
		CombatLog.swap_origin(previous_origin)
		HitSound.swap(previous_sound)
	CombatLog.swap_enemy(previous_enemy)

	if status != null and is_instance_valid(target_3d):
		if is_skill and was_frozen:
			status.try_trigger_shatter(0)
		if chill_stacks > 0:
			status.apply_chill(chill_stacks, freeze_mult)
		if burn_dps > 0.0 and burn_duration > 0.0:
			status.apply_burn(burn_dps, burn_duration)
		if stun_duration > 0.0:
			status.apply_stun(stun_duration)
		status.apply_mark(mark_bonus, mark_duration)
	CombatLog.swap_source(previous)

	VfxHelper.spawn_burst(get_parent(), target_3d.global_position, 0.48 * projectile_scale, color, 0.2)
	VfxHelper.spawn_sparks(get_parent(), target_3d.global_position + Vector3.UP * 0.8, color, 4, 1.2)


## İstemcide çalışır: sadece görüntü, hasar yok.
func _client_visual_step(delta: float) -> void:
	if homing_target != null:
		if not is_instance_valid(homing_target):
			queue_free()
			return
		var to_target: Vector3 = (homing_target.global_position + Vector3.UP * 0.95) - global_position
		var step: float = speed * delta
		if to_target.length() <= maxf(step, hit_radius):
			queue_free()
			return
		direction = to_target.normalized()
		global_position += direction * step
		_face_direction(direction)
		return
	var move_step: float = speed * delta
	global_position += direction * move_step
	_traveled += move_step
	if _traveled >= max_range:
		queue_free()
		return
	if pierce:
		return
	for node: Node in get_tree().get_nodes_in_group(target_group):
		var target_3d := node as Node3D
		if target_3d == null:
			continue
		var offset: Vector3 = target_3d.global_position - global_position
		offset.y = 0.0
		if offset.length() <= hit_radius + 0.4:
			queue_free()
			return


func _build_visual() -> void:
	var core_mat := StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.albedo_color = color.lerp(Color.WHITE, 0.55)

	var aura_mat := StandardMaterial3D.new()
	aura_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	aura_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	aura_mat.albedo_color = Color(color.r, color.g, color.b, 0.65)

	if pierce:
		# Keskin buz mızrağı / ok + parlak enerji izi
		var lance := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.02
		cone.bottom_radius = 0.22 * projectile_scale
		cone.height = 1.7 * projectile_scale
		cone.material = core_mat
		lance.mesh = cone
		lance.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		lance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(lance)

		var trail := MeshInstance3D.new()
		var t_cyl := CylinderMesh.new()
		t_cyl.top_radius = 0.34 * projectile_scale
		t_cyl.bottom_radius = 0.02
		t_cyl.height = 2.1 * projectile_scale
		t_cyl.material = aura_mat
		trail.mesh = t_cyl
		trail.position = Vector3(0.0, 0.0, 1.15 * projectile_scale)
		trail.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(trail)
	else:
		# Parlak çekirdekli enerji küresi + halesi + iz kuyruğu
		var core := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 0.20 * projectile_scale
		sp.height = 0.40 * projectile_scale
		sp.material = core_mat
		core.mesh = sp
		core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(core)

		var aura := MeshInstance3D.new()
		var sp2 := SphereMesh.new()
		sp2.radius = 0.36 * projectile_scale
		sp2.height = 0.72 * projectile_scale
		sp2.material = aura_mat
		aura.mesh = sp2
		aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(aura)

		var tail := MeshInstance3D.new()
		var t_cone := CylinderMesh.new()
		t_cone.top_radius = 0.22 * projectile_scale
		t_cone.bottom_radius = 0.02
		t_cone.height = 1.25 * projectile_scale
		t_cone.material = aura_mat
		tail.mesh = t_cone
		tail.position = Vector3(0.0, 0.0, 0.65 * projectile_scale)
		tail.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(tail)

	_face_direction(direction)


func _face_direction(dir: Vector3) -> void:
	var flat: Vector3 = Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() > 0.0001:
		rotation.y = atan2(-flat.x, -flat.z)
