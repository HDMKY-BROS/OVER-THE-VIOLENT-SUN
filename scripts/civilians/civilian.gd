class_name Civilian
extends CharacterBody3D
## Kurtarılacak sivil (issue #71). Durumlar: Saklanıyor → Takip ediyor → Kurtarıldı ya da Öldü.
##
## Ağ notu: kararların hepsi (takip, kurtarılma, can, ölüm) sadece sunucuda verilir
## (multiplayer.is_server()). Tek oyunculu modda bu bilgisayar istemcisi olmayan bir host
## olduğu için her şey yerelde çalışır. İstemciler NetSync ile gelen konumu ve durumu
## sadece gösterir. Sivilleri CivilianManager doğurur ve sayar.
##
## Çarpışma: sivil kendi katmanındadır (CIVILIAN_LAYER). Oyuncu ve düşman bu katmanı
## görmez, yani sivilin içinden geçer; sivil de oyunculara çarpmaz (collision exception).
## Kaçınma (avoidance) sadece siviller arasında çalışır, oyuncunun yolunu kesmez.

enum State { HIDING, FOLLOWING, RESCUED, DEAD }

## Durum değişince yayılır (sunucuda ve istemcide).
signal state_changed(civilian: Civilian, new_state: State)

## Fizik katmanı 5: sadece siviller. Oyuncu/düşman maskesi (1) bunu içermez.
const CIVILIAN_LAYER: int = 1 << 4
## Kaçınma katmanı 2: siviller sadece birbirinden kaçar, düşman kaçınmasına (1) karışmaz.
const CIVILIAN_AVOIDANCE_LAYER: int = 1 << 1
const NET_SYNC_PROPERTIES: PackedStringArray = [".:position", ".:rotation", ".:net_state", ".:net_vitals"]
const GRAVITY: float = 20.0
## Takip hedefi ve oyuncu araması bu sıklıkla yenilenir (saniye).
const THINK_INTERVAL: float = 0.25
## Takılma: karede bundan az yürüdüyse (60 fps'e göre, metre) "takıldı" sayılır.
const STUCK_MIN_MOVE: float = 0.01
const STUCK_AVOIDANCE_OFF_TIME: float = 0.6
const STUCK_NUDGE_TIME: float = 2.0

@export_range(1.0, 15.0, 0.5, "suffix:m") var follow_trigger_range: float = 5.0
@export_range(1.0, 10.0, 0.1, "suffix:m/s") var move_speed: float = 5.2
## Oyuncudan uzaksa bu hıza çıkar, geride kalmasın.
@export_range(1.0, 12.0, 0.1, "suffix:m/s") var catch_up_speed: float = 6.8
@export_range(1.0, 6.0, 0.1, "suffix:m") var follow_distance: float = 2.6

## Sunucuda yazılır, NetSync ile istemcilere gider.
var net_state: int = State.HIDING:
	set(value):
		var changed: bool = value != net_state
		net_state = value
		if is_node_ready() and changed:
			_apply_state_visuals()
			state_changed.emit(self, net_state as State)
## (can, en yüksek can). İstemcide can barını günceller. -1: henüz gelmedi.
var net_vitals: Vector2i = Vector2i(-1, -1):
	set(value):
		net_vitals = value
		if is_node_ready() and not multiplayer.is_server() and value.x >= 0:
			health.max_health = maxi(value.y, 1)
			health.current_health = value.x
			health.health_changed.emit(health.current_health, health.max_health)

## Hangi işaretten doğdu (ör. "CivilianSpotA"). Yönetici grubu birlikte harekete geçirir.
var spot_id: StringName = &""
## Sunucuda yönetici yazar: güvenli bölgenin merkezi, yarıçapı ve kurtarılınca beklenecek yer (toplanma noktası).
var safe_zone_center: Vector3 = Vector3.ZERO
var safe_zone_radius: float = 12.0
var rescue_stand_point: Vector3 = Vector3.ZERO

var _target_player: Node3D
var _think_timer: float = 0.0
var _follow_offset_angle: float = 0.0
var _stuck_time: float = 0.0
var _unstick_timer: float = 0.0
var _last_flat_pos: Vector3 = Vector3.ZERO
var _net_sync: MultiplayerSynchronizer
var _body_material: StandardMaterial3D

@onready var health: Health = $Health
@onready var _nav_agent: NavigationAgent3D = $NavigationAgent3D
@onready var _mesh: MeshInstance3D = $MeshInstance3D
@onready var _health_bar: Control = $HealthBar


func _ready() -> void:
	add_to_group("civilians")
	collision_layer = CIVILIAN_LAYER
	collision_mask = 1
	_nav_agent.avoidance_layers = CIVILIAN_AVOIDANCE_LAYER
	_nav_agent.avoidance_mask = CIVILIAN_AVOIDANCE_LAYER
	_nav_agent.max_speed = catch_up_speed
	_nav_agent.velocity_computed.connect(_on_velocity_computed)
	_nav_agent.target_position = global_position
	# Herkes aynı noktaya toplanmasın: her sivil oyuncunun arkasında biraz farklı yerde durur.
	_follow_offset_angle = randf_range(-0.9, 0.9)
	follow_distance += randf_range(-0.4, 0.8)
	_body_material = (_mesh.mesh.surface_get_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
	_mesh.material_override = _body_material
	_setup_net_sync()
	if multiplayer.is_server():
		health.died.connect(_on_died)
	elif net_vitals.x >= 0:
		net_vitals = net_vitals
	_apply_state_visuals()


func get_state() -> State:
	return net_state as State


func is_alive() -> bool:
	return net_state != State.DEAD


## Sunucuda çalışır: sivile hasar verir. Kurtarılmış ya da ölü sivil hasar almaz.
## Düşmanlar ileride bunu kullanacak (taraf sistemi ayrı iş). Verilen hasarı döndürür.
func take_damage(amount: int, ignore_armor: bool = false, is_critical: bool = false) -> int:
	if not multiplayer.is_server():
		return 0
	if net_state == State.RESCUED or net_state == State.DEAD:
		return 0
	var dealt: int = health.take_damage(amount, ignore_armor, is_critical)
	net_vitals = Vector2i(health.current_health, health.max_health)
	# Hasar yazısı sivillerin kabına değil yöneticiye eklenir: kap MultiplayerSpawner'ın
	# izlediği yer, oraya sivil dışında bir şey konmamalı.
	var fx_root: Node = get_parent().get_parent() if get_parent() != null else null
	if dealt > 0 and fx_root != null:
		VfxHelper.spawn_floating_text(fx_root, global_position + Vector3.UP * 2.0, str(dealt), Color(1.0, 0.55, 0.35), true)
	return dealt


## Sunucuda çalışır: saklanan sivili en yakın oyuncuyu takip etmeye başlatır.
func start_following(player: Node3D = null) -> void:
	if not multiplayer.is_server() or net_state != State.HIDING:
		return
	_target_player = player if player != null else _find_nearest_player(INF)
	net_state = State.FOLLOWING
	_think_timer = 0.0


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	if net_state == State.DEAD:
		return

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	_think_timer -= delta
	if _think_timer <= 0.0:
		_think_timer = THINK_INTERVAL
		_think()

	if net_state == State.HIDING or _nav_agent.is_navigation_finished():
		_stuck_time = 0.0
		_on_velocity_computed(Vector3.ZERO)
		return

	var next_point: Vector3 = _nav_agent.get_next_path_position()
	var to_next: Vector3 = next_point - global_position
	to_next.y = 0.0
	var speed: float = move_speed
	if _target_player != null and global_position.distance_to(_target_player.global_position) > 9.0:
		speed = catch_up_speed
	var desired: Vector3 = to_next.normalized() * speed if to_next.length() > 0.05 else Vector3.ZERO
	_update_stuck(delta, desired, to_next)
	# Takıldıysa kaçınmayı kısa süre bırakıp doğrudan yol noktasına yürür.
	if _nav_agent.avoidance_enabled and _unstick_timer <= 0.0:
		_nav_agent.velocity = desired
	else:
		_on_velocity_computed(desired)


## Sunucuda çalışır: kalabalıkta kaçınma sivili bir köşeye (ör. köprü korkuluğu) itip
## sıkıştırırsa bunu fark eder. Önce kaçınmayı kapatır, yine çıkamazsa biraz ileri iter.
func _update_stuck(delta: float, desired: Vector3, to_next: Vector3) -> void:
	_unstick_timer = maxf(_unstick_timer - delta, 0.0)
	var flat_pos := Vector3(global_position.x, 0.0, global_position.z)
	if desired.length_squared() < 0.01 or flat_pos.distance_to(_last_flat_pos) > STUCK_MIN_MOVE * delta * 60.0:
		_stuck_time = 0.0
	else:
		_stuck_time += delta
	_last_flat_pos = flat_pos
	if _stuck_time >= STUCK_NUDGE_TIME:
		global_position += to_next.normalized() * minf(0.4, to_next.length()) + Vector3.UP * 0.1
		_stuck_time = 0.0
	elif _stuck_time >= STUCK_AVOIDANCE_OFF_TIME and _unstick_timer <= 0.0:
		_unstick_timer = 1.0


## Sunucuda çalışır: kimi takip edeceğine, kurtarılıp kurtarılmadığına karar verir.
func _think() -> void:
	_ignore_player_collisions()
	match net_state:
		State.HIDING:
			var near: Node3D = _find_nearest_player(follow_trigger_range)
			if near != null:
				start_following(near)
		State.FOLLOWING:
			if _is_in_safe_zone():
				_become_rescued()
				return
			# Hep en yakın (yaşayan) oyuncuyu takip eder.
			var nearest: Node3D = _find_nearest_player(INF)
			if nearest != null:
				_target_player = nearest
			if _target_player == null or not is_instance_valid(_target_player):
				_nav_agent.target_position = global_position
				return
			var player_pos: Vector3 = _target_player.global_position
			var away: Vector3 = global_position - player_pos
			away.y = 0.0
			if away.length() <= follow_distance + 0.4:
				_nav_agent.target_position = global_position
				return
			# Oyuncunun önüne geçmesin: oyuncuyla kendi arasındaki tarafta, biraz yana kayık durur.
			var dir: Vector3 = away.normalized().rotated(Vector3.UP, _follow_offset_angle)
			_nav_agent.target_position = player_pos + dir * follow_distance
		State.RESCUED:
			pass


func _on_velocity_computed(safe_velocity: Vector3) -> void:
	if not multiplayer.is_server() or net_state == State.DEAD:
		return
	velocity.x = safe_velocity.x
	velocity.z = safe_velocity.z
	move_and_slide()
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if flat.length_squared() > 0.2:
		rotation.y = lerp_angle(rotation.y, atan2(flat.x, flat.z), 0.2)
	net_vitals = Vector2i(health.current_health, health.max_health)


func _is_in_safe_zone() -> bool:
	var d := global_position - safe_zone_center
	d.y = 0.0
	return d.length() <= safe_zone_radius


## Sunucuda çalışır: güvenli bölgeye (geçit ağzı) girdi, geçidin içinden toplanma noktasına yürüyüp orada bekler.
func _become_rescued() -> void:
	_target_player = null
	net_state = State.RESCUED
	_nav_agent.target_position = rescue_stand_point


func _on_died() -> void:
	_target_player = null
	_nav_agent.target_position = global_position
	_nav_agent.avoidance_enabled = false
	velocity = Vector3.ZERO
	net_vitals = Vector2i(0, health.max_health)
	net_state = State.DEAD


## Sunucuda çalışır: "players" grubundaki, menzil içindeki en yakın yaşayan oyuncu.
func _find_nearest_player(max_range: float) -> Node3D:
	var best: Node3D = null
	var best_d: float = max_range * max_range if max_range < INF else INF
	for node: Node in get_tree().get_nodes_in_group("players"):
		var p := node as Node3D
		if p == null:
			continue
		var h := p.get_node_or_null("Health") as Health
		if h != null and h.is_dead():
			continue
		var d: float = global_position.distance_squared_to(p.global_position)
		if d <= best_d:
			best_d = d
			best = p
	return best


## Sivil oyunculara çarpıp onları itmesin (co-op'ta sonradan gelen oyuncular da dahil).
func _ignore_player_collisions() -> void:
	for node: Node in get_tree().get_nodes_in_group("players"):
		var body := node as PhysicsBody3D
		if body != null and not get_collision_exceptions().has(body):
			add_collision_exception_with(body)


## Her bilgisayarda çalışır: duruma göre renk ve duruş.
func _apply_state_visuals() -> void:
	if _body_material == null:
		return
	match net_state:
		State.HIDING:
			_body_material.albedo_color = Color(0.93, 0.89, 0.72)
		State.FOLLOWING:
			_body_material.albedo_color = Color(1.0, 0.95, 0.75)
		State.RESCUED:
			_body_material.albedo_color = Color(0.78, 0.95, 0.72)
		State.DEAD:
			_body_material.albedo_color = Color(0.35, 0.33, 0.32)
	var dead: bool = net_state == State.DEAD
	# Ölen sivil yere yatar, çarpışması kapanır, can barı gizlenir.
	_mesh.rotation.x = deg_to_rad(90.0) if dead else 0.0
	_mesh.position.y = 0.3 if dead else 0.8
	_health_bar.visible = not dead
	_health_bar.process_mode = Node.PROCESS_MODE_DISABLED if dead else Node.PROCESS_MODE_INHERIT
	if dead:
		collision_layer = 0
		collision_mask = 0
		remove_from_group("civilians")


## NetSync: kimseye görünmez başlar; CivilianManager haritayı yükleyen oyunculara açar.
## Görünür olduğu oyuncuya sivil de doğar (MultiplayerSpawner). Yetki her zaman sunucuda.
func _setup_net_sync() -> void:
	var config := SceneReplicationConfig.new()
	for prop: String in NET_SYNC_PROPERTIES:
		var path := NodePath(prop)
		config.add_property(path)
		config.property_set_replication_mode(path, SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	_net_sync = MultiplayerSynchronizer.new()
	_net_sync.name = "NetSync"
	_net_sync.public_visibility = false
	_net_sync.replication_config = config
	add_child(_net_sync)
	_net_sync.set_multiplayer_authority(1)


## Sunucuda çalışır: bu sivil (ve durumu) peer_id'ye gönderilsin mi.
func set_net_visible_for(peer_id: int, net_visible: bool) -> void:
	if multiplayer.is_server() and _net_sync != null:
		_net_sync.set_visibility_for(peer_id, net_visible)
