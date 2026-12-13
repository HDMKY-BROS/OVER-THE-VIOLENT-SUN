class_name Enemy
extends CharacterBody3D
## Horde düşmanı: yakın dövüş creep, hızlı yaratık, menzilli büyücü, golem veya arena bossu.
##
## En yakın oyuncuyu bulur ve NavigationAgent3D ile ona doğru yürür,
## engellerin etrafından dolaşır. Menzile girince yakın dövüş ya da menzilli
## saldırı yapar. Boss düşmanlar belirli aralıklarla uyarı halkalı alan darbesi vurur.
##
## Ağ notu: hareket, durum etkileri ve hasar yalnızca sunucuda hesaplanır
## (multiplayer.is_server()).

signal killed(enemy: Enemy, gold_reward: int, xp_reward: int)

## Düşmanın yürüme hızı.
@export_range(0.5, 20.0, 0.1, "suffix:m/s") var move_speed: float = 3.5

## Düşmanın yeni yöne ne kadar çabuk döndüğü. Büyüdükçe daha keskin döner.
@export_range(1.0, 30.0, 0.5) var turn_speed: float = 10.0

## Hedef oyuncunun yeri ve en yakın oyuncu bu aralıkla yeniden belirlenir.
@export_range(0.05, 2.0, 0.05, "suffix:s") var repath_interval: float = 0.2

@onready var _nav_agent: NavigationAgent3D = $NavigationAgent3D
@onready var _attack: MeleeAttack = $MeleeAttack
@onready var _mesh: MeshInstance3D = $MeshInstance3D
@onready var _health_bar: HealthBar = get_node_or_null("HealthBar") as HealthBar
@onready var health: Health = $Health

var status: StatusEffectComponent
var archetype_id: String = "melee"
var display_name: String = "Kül Sürüngeni"
var is_ranged: bool = false
var is_boss: bool = false
var gold_reward: int = 12
var xp_reward: int = 20

var _base_color: Color = Color(0.9, 0.15, 0.15)
var _accent_color: Color = Color(1.0, 0.45, 0.2)
var _rig: StylizedRig
var _target: Player
var _repath_timer: float = 0.0
var _ranged_cooldown: float = 0.0
var _boss_slam_timer: float = 4.5
var _pending_archetype: EnemyArchetype = null


func _ready() -> void:
	add_to_group("enemies")
	_ensure_status_component()

	# Başta hedef düşmanın kendi yeri olsun, yoksa (0,0,0)'a yürümeye kalkar.
	_nav_agent.target_position = global_position
	_nav_agent.velocity_computed.connect(_on_velocity_computed)
	health.died.connect(_on_died)
	health.damaged.connect(_on_damaged)

	if _pending_archetype != null:
		_apply_archetype_internal(_pending_archetype)
		_pending_archetype = null
	else:
		_rig = EnemyVisualBuilder.apply_enemy_visuals(self, _mesh, EnemyArchetype.create("melee", 1))


## Düşmanı verilen arketipe göre yapılandırır (spawn öncesi veya sonrası çağrılabilir).
func configure_archetype(archetype: EnemyArchetype) -> void:
	if not is_node_ready():
		_pending_archetype = archetype
		return
	_apply_archetype_internal(archetype)


func _apply_archetype_internal(a: EnemyArchetype) -> void:
	archetype_id = a.id
	display_name = a.display_name
	move_speed = a.move_speed
	is_ranged = a.is_ranged
	is_boss = a.is_boss
	gold_reward = a.gold_reward
	xp_reward = a.xp_reward
	_base_color = a.base_color
	_accent_color = a.accent_color

	scale = Vector3.ONE * a.body_scale
	_attack.damage = a.damage
	_attack.attack_speed = a.attack_speed
	_attack.attack_range = a.attack_range
	health.configure(a.max_health, a.armor, false)

	_rig = EnemyVisualBuilder.apply_enemy_visuals(self, _mesh, a)

	if _health_bar != null:
		_health_bar.height = 1.95 * a.body_scale
		if is_boss:
			_health_bar.size = Vector2(104.0, 12.0)
			_health_bar.fill_color = Color(1.0, 0.42, 0.12)
		elif archetype_id == "golem":
			_health_bar.size = Vector2(76.0, 9.0)


## Sunucuda çalışır: hedefi günceller, durum etkilerini ve saldırıları yürütür.
func _physics_process(delta: float) -> void:
	_update_visual_tint()

	if not multiplayer.is_server():
		return

	if _ranged_cooldown > 0.0:
		_ranged_cooldown -= delta

	# Geri itme (knockback) varsa uygula.
	var kb: Vector3 = status.get_knockback_velocity()
	if kb.length_squared() > 0.05:
		velocity = kb
		move_and_slide()
		return

	# Donmuş veya sersemlemişse hareket ve saldırı durur.
	if status.is_immobilized():
		velocity = Vector3.ZERO
		if _nav_agent.avoidance_enabled:
			_nav_agent.velocity = Vector3.ZERO
		return

	_repath_timer -= delta
	if _repath_timer <= 0.0:
		_repath_timer = repath_interval
		_target = _find_nearest_player()
		if _target != null:
			_nav_agent.target_position = _target.global_position

	# Oyuncu öldüyse ya da silindiyse hedefi bırak.
	if _target != null and (not is_instance_valid(_target) or _target.health.is_dead()):
		_target = null

	# Boss özel yeteneği: belirli aralıklarla uyarı halkalı alan darbesi.
	if is_boss and _target != null:
		_boss_slam_timer -= delta
		if _boss_slam_timer <= 0.0 and global_position.distance_to(_target.global_position) <= 11.0:
			_boss_slam_timer = 5.5
			_spawn_boss_slam(_target.global_position)

	var desired_velocity: Vector3 = Vector3.ZERO
	if _target != null and _attack.is_in_range(self, _target):
		_face(_target.global_position - global_position, delta)
		if is_ranged:
			_try_ranged_attack(_target)
		else:
			if _attack.try_attack(_target.health) and _rig != null:
				_rig.trigger_attack_anim()
	elif _target != null and not _nav_agent.is_navigation_finished():
		var direction: Vector3 = _nav_agent.get_next_path_position() - global_position
		direction.y = 0.0
		if direction.length_squared() > 0.0001:
			var current_speed: float = move_speed * status.get_speed_multiplier()
			desired_velocity = direction.normalized() * current_speed

	# Kaçınma açıksa güvenli hız velocity_computed sinyaliyle gelir.
	if _nav_agent.avoidance_enabled:
		_nav_agent.velocity = desired_velocity
	else:
		_on_velocity_computed(desired_velocity)


## Sunucuda çalışır: menzilli büyücü creep mermisi fırlatır.
func _try_ranged_attack(target_player: Player) -> void:
	if _ranged_cooldown > 0.0 or target_player == null or target_player.health.is_dead():
		return
	_ranged_cooldown = 1.0 / maxf(_attack.attack_speed, 0.1)
	if _rig != null:
		_rig.trigger_attack_anim()
	var proj := SpellProjectile.new()
	proj.speed = 15.0
	proj.max_range = _attack.attack_range + 4.0
	proj.hit_radius = 0.75
	proj.damage = _attack.damage
	proj.target_group = "players"
	proj.homing_target = target_player
	proj.color = _accent_color
	proj.projectile_scale = 0.85
	var dir: Vector3 = target_player.global_position - global_position
	dir.y = 0.0
	proj.direction = dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
	get_parent().add_child(proj)
	proj.global_position = global_position + Vector3.UP * 1.1


## Sunucuda çalışır: boss için 1.0 sn uyarı halkalı kaçınılabilir alan darbesi oluşturur.
func _spawn_boss_slam(target_pos: Vector3) -> void:
	if _rig != null:
		_rig.trigger_cast_anim()
	var zone := AoeZone.new()
	zone.radius = 4.2
	zone.delay_before_hit = 1.05
	zone.burst_damage = roundi(float(_attack.damage) * 1.8)
	zone.ignore_armor = false
	zone.target_group = "players"
	zone.color = Color(1.0, 0.22, 0.12)
	zone.is_skill = false
	zone.spawn_pillar_on_burst = true
	get_parent().add_child(zone)
	zone.global_position = Vector3(target_pos.x, 0.0, target_pos.z)
	VfxHelper.spawn_floating_text(get_parent(), global_position + Vector3.UP * 1.5, "GÜNEŞ DARBESİ!", Color(1.0, 0.55, 0.15), true)


## Sunucuda çalışır: kaçınmadan gelen güvenli hızla düşmanı yürütür.
func _on_velocity_computed(safe_velocity: Vector3) -> void:
	if not multiplayer.is_server():
		return
	if status != null and (status.is_immobilized() or status.get_knockback_velocity().length_squared() > 0.05):
		return

	safe_velocity.y = 0.0
	velocity = safe_velocity
	move_and_slide()

	if safe_velocity.length_squared() < 0.01:
		return
	_face(safe_velocity, get_physics_process_delta_time())


## Düşmanı verilen yöne yumuşakça çevirir. Kapsülün önü -Z yönüdür.
func _face(direction: Vector3, delta: float) -> void:
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		return
	var target_yaw: float = atan2(-direction.x, -direction.z)
	var turn_weight: float = 1.0 - exp(-turn_speed * delta)
	rotation.y = lerp_angle(rotation.y, target_yaw, turn_weight)


## Sunucuda çalışır: canı biten düşman ödül sinyali yayar ve sahneden silinir.
func _on_died() -> void:
	remove_from_group("enemies")
	VfxHelper.spawn_burst(get_parent(), global_position, 0.7 * scale.x, _accent_color, 0.3)
	killed.emit(self, gold_reward, xp_reward)
	queue_free()


func _on_damaged(amount: int, is_critical: bool) -> void:
	if _rig != null:
		_rig.trigger_hit_flash()
	var color: Color = Color(1.0, 0.85, 0.25) if is_critical else Color(1.0, 0.96, 0.9)
	var text: String = "-%d!" % amount if is_critical else "-%d" % amount
	VfxHelper.spawn_floating_text(get_parent(), global_position, text, color, is_critical)


## Sunucuda çalışır: donmuş düşman parçalanınca çevredeki düşmanlara buz patlaması vurur.
func _on_shattered(origin: Vector3, radius: float, shatter_damage: int) -> void:
	if not multiplayer.is_server():
		return
	VfxHelper.spawn_burst(get_parent(), origin, radius, Color(0.5, 0.92, 1.0), 0.35)
	VfxHelper.spawn_ring(get_parent(), origin, radius, Color(0.65, 0.96, 1.0), 0.45)
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var other := node as Enemy
		if other == null or other == self or not is_instance_valid(other) or other.health.is_dead():
			continue
		var offset: Vector3 = other.global_position - origin
		offset.y = 0.0
		if offset.length() <= radius:
			other.health.take_damage(shatter_damage, true, true)
			if other.status != null:
				other.status.apply_chill(1)


func _on_status_popup(text: String, color: Color) -> void:
	VfxHelper.spawn_floating_text(get_parent(), global_position + Vector3.UP * 0.4, text, color, true)


## Sunucuda çalışır: "players" grubundaki en yakın oyuncuyu döndürür, yoksa null.
func _find_nearest_player() -> Player:
	var nearest: Player = null
	var nearest_distance: float = INF
	for node: Node in get_tree().get_nodes_in_group("players"):
		var player := node as Player
		if player == null or player.health.is_dead():
			continue
		var distance: float = global_position.distance_squared_to(player.global_position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = player
	return nearest


func _ensure_status_component() -> void:
	status = get_node_or_null("StatusEffects") as StatusEffectComponent
	if status == null:
		status = StatusEffectComponent.new()
		status.name = "StatusEffects"
		add_child(status)
	status.shattered.connect(_on_shattered)
	status.status_popup.connect(_on_status_popup)


func _update_visual_tint() -> void:
	if _rig == null or status == null:
		return
	_rig.set_status_tint(status.get_visual_tint())
