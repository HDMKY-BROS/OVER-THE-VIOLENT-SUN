class_name AoeZone
extends Node3D
## LoL tarzı dönen rün halkalı, süreli veya gecikmeli 3D alan büyüsü.
##
## Ağ notu: hasar, çekme, sersemletme ve iyileştirme yalnızca sunucuda hesaplanır.
## Co-op'ta istemcide görüntü kopyası oluşur (VfxHelper.relay_node), süresi bitince silinir.

const SPELL_ZONE_SHADER: Shader = preload("res://scenes/shaders/spell_zone.gdshader")

var radius: float = 4.0
var duration: float = 3.0
var delay_before_hit: float = 0.0
var tick_interval: float = 0.5
var tick_damage: int = 25
var burst_damage: int = 0
var ignore_armor: bool = true
var target_group: String = "enemies"
var color: Color = Color(1.0, 0.5, 0.15)
var is_skill: bool = true

var chill_per_tick: int = 0
## Donma süresi ve donmuş hedefe hasar çarpanları (yetenek ağacı, issue #84).
var freeze_mult: float = 1.0
var frozen_bonus_mult: float = 1.0
var burn_dps: float = 0.0
var burn_duration: float = 0.0
var stun_on_burst: float = 0.0
var pull_strength: float = 0.0
var heal_per_tick: int = 0
var heal_target: Node3D = null
## Parti desteği: true ise heal_per_tick alandaki bütün ayaktaki kahramanlara da uygulanır.
var heal_allies: bool = false
## Alandaki ayaktaki kahramanlara vuruş başına verilen mana.
var mana_per_tick_allies: int = 0
## Vurulan düşmana her vuruşta yavaşlatma ve Av İşareti (issue #111). 0: yok.
var slow_percent: float = 0.0
var slow_duration: float = 1.0
var mark_bonus: float = 0.0
var mark_duration: float = 2.0
var spawn_sun_orb: bool = false
var spawn_pillar_on_burst: bool = false
## Ref kurtarmasının zorluğu (issue #81). 0: kurtarma yok, hep tam hasar.
var save_dc: int = 0

var _elapsed: float = 0.0
var _tick_accum: float = 0.0
var _burst_done: bool = false
## Süreli alanda her hedef bir kez kurtarma dener: hedef kimliği -> başarılı mı.
var _tick_saves: Dictionary = {}
## Alanı açan (ölçüm için, CombatLog). Alan bitmeden silinmiş olabilir.
var _source: Variant = null
var _enemy_source: Array = []
## Tekrarlayan hasarın vuruş sesini çıkarmış olduğu hedefler (instance id): sonrakiler sessizdir.
var _sounded_ids: Dictionary[int, bool] = {}
var _decal_mat: ShaderMaterial
var _sun_orb: MeshInstance3D
var _sun_halo: MeshInstance3D


func _ready() -> void:
	_source = CombatLog.source
	_enemy_source = CombatLog.enemy_source
	_build_visual()
	if multiplayer.is_server():
		VfxHelper.relay_node.call_deferred(self, &"aoe")
	if delay_before_hit <= 0.0 and tick_damage > 0:
		_tick_accum = tick_interval


func _physics_process(delta: float) -> void:
	_elapsed += delta
	_animate_visual(delta)

	if not multiplayer.is_server():
		# İstemci: sadece görüntü; sunucudaki süre dolunca silinir.
		if _elapsed >= (delay_before_hit if delay_before_hit > 0.0 else duration):
			queue_free()
		return

	if delay_before_hit > 0.0:
		if not _burst_done and _elapsed >= delay_before_hit:
			_burst_done = true
			_apply_burst()
			queue_free()
		return

	if pull_strength > 0.0:
		_pull_targets(delta)

	_tick_accum += delta
	while _tick_accum >= tick_interval:
		_tick_accum -= tick_interval
		_apply_tick()

	if _elapsed >= duration:
		if burst_damage > 0:
			_apply_burst()
		queue_free()


func _apply_tick() -> void:
	if heal_per_tick > 0 and is_instance_valid(heal_target):
		var offset: Vector3 = heal_target.global_position - global_position
		offset.y = 0.0
		if offset.length() <= radius:
			var h := heal_target.get_node_or_null("Health") as Health
			# Yerdeki kahraman kendi alanıyla bedavaya kalkmasın (issue #147).
			if h != null and not h.is_dead() and not h.is_lying():
				var gained: int = h.heal(heal_per_tick)
				if gained > 0:
					VfxHelper.spawn_floating_text(get_parent(), heal_target.global_position, "+%d" % gained, Color(0.35, 0.95, 0.45))

	_support_allies()

	if tick_damage <= 0:
		return

	VfxHelper.spawn_ring(get_parent(), global_position, radius * 0.95, color, 0.35)
	for node: Node in get_tree().get_nodes_in_group(target_group):
		var target_3d := node as Node3D
		if target_3d == null or not is_instance_valid(target_3d):
			continue
		var offset: Vector3 = target_3d.global_position - global_position
		offset.y = 0.0
		if offset.length() > radius:
			continue
		_hit_target(target_3d, tick_damage, false)


## Sunucuda çalışır: alandaki müttefiklere can ve mana verir. Ölü ve yere düşmüş kahraman almaz.
func _support_allies() -> void:
	if not multiplayer.is_server():
		return
	var heals: bool = heal_allies and heal_per_tick > 0
	if not heals and mana_per_tick_allies <= 0:
		return
	for node: Node in get_tree().get_nodes_in_group("players"):
		var p := node as Player
		if p == null or p.health.is_dead() or p.is_down():
			continue
		var offset: Vector3 = p.global_position - global_position
		offset.y = 0.0
		if offset.length() > radius:
			continue
		# heal_target canını _apply_tick içinde zaten aldı, ikinci kez verilmez.
		if heals and p != heal_target:
			var gained: int = p.health.heal(heal_per_tick)
			if gained > 0:
				VfxHelper.spawn_floating_text(get_parent(), p.global_position, "+%d" % gained, Color(0.35, 0.95, 0.45))
		if mana_per_tick_allies > 0 and p.abilities != null:
			p.abilities.restore_mana(float(mana_per_tick_allies))


func _apply_burst() -> void:
	TopDownCamera.shake_active(0.34 if spawn_pillar_on_burst else 0.18)
	if spawn_pillar_on_burst:
		VfxHelper.spawn_pillar(get_parent(), global_position, radius, color, 0.55)
	else:
		VfxHelper.spawn_burst(get_parent(), global_position, radius, color, 0.45)
	VfxHelper.spawn_ring(get_parent(), global_position, radius * 1.08, color, 0.5)
	VfxHelper.spawn_sparks(get_parent(), global_position, color, 10, radius * 0.6)

	if target_group == "enemies":
		for b_node: Node in get_tree().get_nodes_in_group("breakables"):
			var bp := b_node as BreakableProp
			if bp != null and is_instance_valid(bp):
				var bo: Vector3 = bp.global_position - global_position
				bo.y = 0.0
				if bo.length() <= radius + 0.8:
					bp.shatter()

	var dmg: int = burst_damage if burst_damage > 0 else tick_damage
	for node: Node in get_tree().get_nodes_in_group(target_group):
		var target_3d := node as Node3D
		if target_3d == null or not is_instance_valid(target_3d):
			continue
		var offset: Vector3 = target_3d.global_position - global_position
		offset.y = 0.0
		if offset.length() > radius:
			continue
		_hit_target(target_3d, dmg, true)


func _hit_target(target_3d: Node3D, dmg: int, is_burst: bool) -> void:
	var health := target_3d.get_node_or_null("Health") as Health
	if health == null or not health.can_be_hit():
		return
	var status := target_3d.get_node_or_null("StatusEffects") as StatusEffectComponent
	var was_frozen: bool = status != null and status.is_frozen()

	if was_frozen:
		dmg = roundi(float(dmg) * frozen_bonus_mult)
	var final_dmg: int = dmg
	if _is_saved(target_3d, is_burst):
		final_dmg = maxi(roundi(float(dmg) * StatRules.get_rules().saved_damage_multiplier), 1)
	var previous: Node = CombatLog.swap_source(_source)
	var previous_enemy: Array = CombatLog.swap_enemy(_enemy_source)
	var is_repeat: bool = not is_burst and _sounded_ids.has(target_3d.get_instance_id())
	_sounded_ids[target_3d.get_instance_id()] = true
	var previous_sound: HitSound.Kind = HitSound.swap(HitSound.Kind.TICK if is_repeat else HitSound.Kind.DEFAULT)
	var previous_origin: Variant = CombatLog.swap_origin(global_position)
	health.take_damage(final_dmg, ignore_armor, is_burst and final_dmg >= 100)
	CombatLog.swap_origin(previous_origin)
	HitSound.swap(previous_sound)
	CombatLog.swap_enemy(previous_enemy)

	if status != null and is_instance_valid(target_3d):
		if is_skill and was_frozen:
			status.try_trigger_shatter(0)
		if chill_per_tick > 0:
			status.apply_chill(chill_per_tick, freeze_mult)
		if burn_dps > 0.0 and burn_duration > 0.0:
			status.apply_burn(burn_dps, burn_duration)
		status.apply_slow(slow_percent, slow_duration)
		status.apply_mark(mark_bonus, mark_duration)
		if is_burst and stun_on_burst > 0.0:
			status.apply_stun(stun_on_burst)
	CombatLog.swap_source(previous)


## Sunucuda çalışır: hedef Ref kurtarmasını başardı mı? Patlama için yeni zar atılır.
func _is_saved(target_3d: Node3D, is_burst: bool) -> bool:
	if save_dc <= 0:
		return false
	if is_burst:
		return CombatStats.roll_ref_save(save_dc, target_3d)
	var id: int = target_3d.get_instance_id()
	if not _tick_saves.has(id):
		_tick_saves[id] = CombatStats.roll_ref_save(save_dc, target_3d)
	return _tick_saves[id]


func _pull_targets(delta: float) -> void:
	for node: Node in get_tree().get_nodes_in_group(target_group):
		var body := node as CharacterBody3D
		if body == null or not is_instance_valid(body):
			continue
		var offset: Vector3 = global_position - body.global_position
		offset.y = 0.0
		var dist: float = offset.length()
		if dist <= radius and dist > 0.6:
			body.global_position += offset.normalized() * pull_strength * delta


func _build_visual() -> void:
	var decal := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(radius * 2.0, radius * 2.0)
	_decal_mat = ShaderMaterial.new()
	_decal_mat.shader = SPELL_ZONE_SHADER
	_decal_mat.set_shader_parameter("zone_color", color)
	_decal_mat.set_shader_parameter("fill_progress", 0.05 if delay_before_hit > 0.0 else 0.92)
	_decal_mat.set_shader_parameter("opacity", 0.92)
	_decal_mat.set_shader_parameter("spin_speed", 2.0 if pull_strength > 0.0 else 1.2)
	decal.mesh = plane
	decal.material_override = _decal_mat
	decal.position = Vector3(0.0, 0.08, 0.0)
	decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(decal)

	if spawn_sun_orb:
		_sun_orb = MeshInstance3D.new()
		var orb := SphereMesh.new()
		orb.radius = 1.25
		orb.height = 2.5
		var orb_mat := StandardMaterial3D.new()
		orb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		orb_mat.albedo_color = Color(1.0, 0.72, 0.22)
		orb.material = orb_mat
		_sun_orb.mesh = orb
		_sun_orb.position = Vector3(0.0, 2.8, 0.0)
		_sun_orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_sun_orb)

		_sun_halo = MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 1.6
		torus.outer_radius = 1.85
		var halo_mat := StandardMaterial3D.new()
		halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		halo_mat.albedo_color = Color(1.0, 0.35, 0.08)
		torus.material = halo_mat
		_sun_halo.mesh = torus
		_sun_halo.position = Vector3(0.0, 2.8, 0.0)
		_sun_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_sun_halo)


func _animate_visual(delta: float) -> void:
	if delay_before_hit > 0.0 and _decal_mat != null:
		var progress: float = clampf(_elapsed / delay_before_hit, 0.05, 1.0)
		_decal_mat.set_shader_parameter("fill_progress", progress)
	if _sun_orb != null:
		var pulse: float = 1.0 + sin(_elapsed * 10.0) * 0.14
		_sun_orb.scale = Vector3.ONE * pulse
	if _sun_halo != null:
		_sun_halo.rotate_y(delta * 3.5)
		_sun_halo.rotate_x(delta * 1.8)
