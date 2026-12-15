class_name VeyraSkills
extends Node
## Veyra'nın yeteneklerinin ne yaptığı (davranış). Sayıların bir kısmı
## (bekleme, mana, menzil, alan) veyra_data.tres içindeki SkillData'dadır,
## hasar gibi yeteneğe özel değerler burada Inspector'dan ayarlanır.
##
## Yetenek sırası: 0 P Kara Kırağı (pasif), 1 Q Delici Kırağı,
## 2 W Karanlık Tipi, 3 E Ayaz Sıçraması, 4 R Güneş Söndüren.
##
## Kahraman (Hero.request_skill) mana ve bekleme süresini kontrol eder,
## sonra cast() çağırır. Buz etkileri StatusEffects bileşenindedir.
##
## Ağ notu: cast() ve tüm hasar sadece sunucuda çalışır (multiplayer.is_server()).
## Sunucu, yeteneğin görüntüsünü _show_cast RPC'si ile istemcilere de çizdirir.

@export_group("Q Delici Kırağı")
@export_range(0, 1000, 5) var spear_damage: int = 90
@export_range(1.0, 60.0, 1.0, "suffix:m/s") var spear_speed: float = 26.0
@export_range(0, 3) var spear_chill: int = 2

@export_group("W Karanlık Tipi")
@export_range(0.5, 10.0, 0.5, "suffix:s") var storm_duration: float = 3.0
@export_range(0, 500, 1) var storm_damage_per_tick: int = 15

@export_group("E Ayaz Sıçraması")
@export_range(0.05, 1.0, 0.05, "suffix:s") var leap_time: float = 0.25
@export_range(0.5, 6.0, 0.25, "suffix:m") var trap_radius: float = 2.5
@export_range(0.0, 6.0, 0.25, "suffix:m") var trap_push: float = 2.0

@export_group("R Güneş Söndüren")
@export_range(1, 15) var volley_arrows: int = 7
@export_range(0, 1000, 5) var volley_damage: int = 110
@export_range(0.0, 2.0, 0.05) var volley_frozen_bonus: float = 0.5

@onready var hero: Hero = get_parent() as Hero


func _ready() -> void:
	# P Kara Kırağı: normal saldırılar Ayaz yükü bırakır.
	# Not: alt düğümler üstten önce hazır olur, hero._attack henüz boş olabilir.
	var attack := hero.get_node_or_null("MeleeAttack") as RangedAttack
	if attack != null:
		attack.attacked.connect(_on_basic_attack_hit)


## Sunucuda çalışır: yeteneği uygular. Uygulanamadıysa false döner.
func cast(skill_index: int, target_point: Vector3) -> bool:
	if not multiplayer.is_server():
		return false
	var skill: SkillData = hero.get_skill(skill_index)
	if skill == null:
		return false
	var origin: Vector3 = hero.global_position
	var direction: Vector3 = CombatQuery.flat_direction(origin, target_point, -hero.global_basis.z)
	hero.face_towards(direction)

	var storm_center: Vector3 = _clamp_to_range(origin, target_point, skill.cast_range)
	match skill.skill_id:
		&"delici_kiragi":
			_spawn_projectile(direction, skill.cast_range, skill.area_radius + 0.4, spear_damage, spear_chill, true, 0.0, spear_speed, 1.8)
		&"karanlik_tipi":
			_spawn_storm(storm_center, skill.area_radius)
		&"ayaz_sicramasi":
			_leap(direction, skill.cast_range)
		&"gunes_sonduren":
			_volley(direction, skill.cast_range, skill.cone_angle)
		_:
			return false
	_show_cast.rpc(skill_index, origin, direction, storm_center)
	return true


## İstemcide çalışır: sunucuda yetenek kullanıldı, görüntüsünü burada da çiz.
## Mızrak, ok yelpazesi ve fırtına hasarı sadece sunucuda verir
## (FrostProjectile / FrostStorm içinde multiplayer.is_server()), burada sadece görünürler.
## Sıçramanın yer değiştirmesi kahramanın konumuyla gelir; burada sadece kapan görüntüsü var.
@rpc("any_peer", "call_remote", "reliable")
func _show_cast(skill_index: int, origin: Vector3, direction: Vector3, storm_center: Vector3) -> void:
	if multiplayer.is_server() or multiplayer.get_remote_sender_id() != 1:
		return
	var skill: SkillData = hero.get_skill(skill_index)
	if skill == null:
		return
	hero.face_towards(direction)
	match skill.skill_id:
		&"delici_kiragi":
			_spawn_projectile(direction, skill.cast_range, skill.area_radius + 0.4, spear_damage, spear_chill, true, 0.0, spear_speed, 1.8)
		&"karanlik_tipi":
			_spawn_storm(storm_center, skill.area_radius)
		&"ayaz_sicramasi":
			_spawn_trap_visual(origin)
		&"gunes_sonduren":
			_volley(direction, skill.cast_range, skill.cone_angle)


## Sunucuda çalışır: buz vuruşu. Donmuşsa ek hasar, sonra Ayaz yükü.
func frost_hit(enemy: Enemy, damage: int, chill: int, frozen_bonus: float) -> void:
	if not is_instance_valid(enemy) or enemy.health.is_dead():
		return
	var effects: StatusEffects = StatusEffects.get_or_create(enemy)
	var amount: int = damage
	if effects.is_frozen():
		amount = roundi(damage * (1.0 + frozen_bonus))
	damage_enemy(enemy, amount, true)
	if is_instance_valid(enemy) and not enemy.health.is_dead():
		effects.add_chill(chill, hero)


## Sunucuda çalışır: hasar verir. Yetenek hasarı donmuş hedefi parçalar.
func damage_enemy(enemy: Enemy, amount: int, is_skill: bool) -> void:
	var effects: StatusEffects = StatusEffects.find(enemy)
	var was_frozen: bool = effects != null and effects.is_frozen()
	hero.deal_damage(enemy, amount)
	if is_skill and was_frozen and is_instance_valid(effects):
		effects.notify_skill_damage()


func _on_basic_attack_hit(target: Node3D) -> void:
	var enemy := target as Enemy
	if enemy != null and is_instance_valid(enemy) and not enemy.health.is_dead():
		StatusEffects.get_or_create(enemy).add_chill(1, hero)


func _spawn_projectile(direction: Vector3, distance: float, radius: float, damage: int, chill: int, pierce: bool, frozen_bonus: float, speed: float, length: float) -> void:
	var projectile := FrostProjectile.new()
	projectile.skills = self
	projectile.direction = direction
	projectile.max_distance = distance
	projectile.hit_radius = radius
	projectile.damage = damage
	projectile.chill_stacks = chill
	projectile.pierce = pierce
	projectile.frozen_bonus = frozen_bonus
	projectile.speed = speed
	projectile.length = length
	_world().add_child(projectile)
	projectile.global_position = hero.global_position + Vector3.UP * 1.0 + direction * 0.6


func _spawn_storm(center: Vector3, radius: float) -> void:
	var storm := FrostStorm.new()
	storm.skills = self
	storm.radius = radius
	storm.duration = storm_duration
	storm.damage_per_tick = storm_damage_per_tick
	_world().add_child(storm)
	storm.global_position = Vector3(center.x, hero.global_position.y, center.z)


## E: hedef yöne sıçrar, çıktığı yerde iten ve donduran buz kapanı patlar.
func _leap(direction: Vector3, distance: float) -> void:
	var start: Vector3 = hero.global_position

	# Kapan: yakındaki düşmanları it ve dondur (3 yük = donma).
	for enemy: Enemy in CombatQuery.enemies_in_radius(get_tree(), start, trap_radius):
		var push_dir: Vector3 = CombatQuery.flat_direction(start, enemy.global_position, -direction)
		var push_tween := enemy.create_tween()
		push_tween.tween_property(enemy, "global_position", enemy.global_position + push_dir * trap_push, 0.2)
		StatusEffects.get_or_create(enemy).add_chill(StatusEffects.MAX_STACKS, hero)
	_spawn_trap_visual(start)

	# Duvara girmesin: önü kapalıysa engelden biraz önce dur.
	var from: Vector3 = start + Vector3.UP * 0.9
	var query := PhysicsRayQueryParameters3D.create(from, from + direction * distance)
	query.exclude = [hero.get_rid()]
	var hit: Dictionary = hero.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and not (hit["collider"] is Enemy):
		distance = maxf(from.distance_to(hit["position"]) - 0.6, 0.0)
	var end: Vector3 = start + direction * distance

	hero.stop_orders()
	var tween := hero.create_tween()
	tween.tween_property(hero, "global_position", end, leap_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_callback(hero.stop_orders)


## R: koni şeklinde ok yelpazesi.
func _volley(direction: Vector3, distance: float, cone_degrees: float) -> void:
	var count: int = maxi(volley_arrows, 1)
	var half: float = deg_to_rad(cone_degrees) * 0.5
	for i: int in count:
		var t: float = 0.5 if count == 1 else float(i) / (count - 1)
		var angle: float = lerpf(-half, half, t)
		var dir: Vector3 = direction.rotated(Vector3.UP, angle)
		_spawn_projectile(dir, distance, 0.8, volley_damage, 1, false, volley_frozen_bonus, 30.0, 1.1)


func _clamp_to_range(origin: Vector3, point: Vector3, max_range: float) -> Vector3:
	var offset: Vector3 = point - origin
	offset.y = 0.0
	if offset.length() > max_range:
		offset = offset.normalized() * max_range
	return origin + offset


## Yetenek nesneleri haritaya eklenir, kahraman ölse de uçuşlarını bitirsin.
func _world() -> Node:
	return hero.get_parent()


## Görüntü: kapan yerinde fırlayıp sönen buz kristalleri.
func _spawn_trap_visual(center: Vector3) -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0.7, 0.9, 1.0, 0.9)
	for i: int in 9:
		var shard := MeshInstance3D.new()
		var mesh := PrismMesh.new()
		mesh.size = Vector3(0.35, randf_range(0.8, 1.6), 0.35)
		mesh.material = material
		shard.mesh = mesh
		shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_world().add_child(shard)
		var angle: float = TAU * i / 9.0
		shard.global_position = center + Vector3(cos(angle), 0.0, sin(angle)) * randf_range(0.3, trap_radius * 0.7)
		shard.rotation = Vector3(randf_range(-0.4, 0.4), randf() * TAU, randf_range(-0.4, 0.4))
		shard.scale = Vector3(1, 0.1, 1)
		var tween := shard.create_tween()
		tween.tween_property(shard, "scale", Vector3.ONE, 0.12)
		tween.tween_interval(0.5)
		tween.tween_property(shard, "scale", Vector3(0.2, 0.05, 0.2), 0.3)
		tween.tween_callback(shard.queue_free)
