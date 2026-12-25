class_name ArenaMap
extends Node3D
## League of Legends / Dota 2 Arena tarzı 3D Kolezyum haritası.
##
## - El boyaması taş karo, yosun ve parlayan güneş rünü shader'lı zemin (arena_floor.gdshader)
## - ACES ton eşlemeli sıcak güneş + soğuk gölge (warm/cool) stilize ışıklandırma
## - Katmanlı kolezyum surları, payanda kuleleri, rüzgârda dalgalanan sancaklar (banner_wave.gdshader)
## - Dönen enerji girdaplı 4 doğma kapısı (portal_vortex.gdshader)
## - 4 taktik taş sütun, stilize yeşillik öbekleri, 4 ateş mangalı ve ortam köz partikülleri
## - Açılışta otomatik NavigationMesh fırınlama
##
## Co-op (karar kaydı 0005, adım 3): sahnedeki Player host'un (peer 1) kahramanıdır.
## İstemci haritayı yükleyince _client_arena_ready ile sunucuya haber verir; sunucu
## PlayerSpawner ile Players altına o oyuncunun kahramanını doğurur (adı peer id, yetkisi
## o oyuncuda) ve kahramanların NetSync'ini ona açar. Her bilgisayarda kamera, arayüz ve
## ölüm ekranı sadece kendi kahramanına (local_player) bağlıdır. Co-op'ta ölen kahraman
## COOP_REVIVE_DELAY saniye sonra sunucuda canlanır. Tek oyunculu mod değişmez.
## Adım 4: EnemySpawner, Enemies altındaki düşmanları haritayı yüklemiş istemcilere
## doğurur (Enemy.NetSync görünürlüğüyle); dalga bilgisi _relay_wave_signal ile gider.
## Adım 5: VfxHelper efektleri, mermiler ve alanlar bu düğüm üzerinden istemcilere
## gider (relay_effect, relay_node_spawn); istemcide sadece görüntü olarak oluşur.

const FLOOR_SHADER: Shader = preload("res://scenes/shaders/arena_floor.gdshader")
const PORTAL_SHADER: Shader = preload("res://scenes/shaders/portal_vortex.gdshader")
const BANNER_SHADER: Shader = preload("res://scenes/shaders/banner_wave.gdshader")

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const ENEMY_SCENE_PATH: String = "res://scenes/enemies/enemy.tscn"
const PAUSE_MENU_SCENE: PackedScene = preload("res://scenes/ui/pause_menu.tscn")
## İstemcilere iletilen WaveManager sinyalleri (arayüz bunları dinler).
const RELAYED_WAVE_SIGNALS: Array[StringName] = [
	&"wave_started", &"enemy_count_changed", &"wave_cleared", &"intermission_updated", &"kills_changed",
]
## Co-op'ta ölen kahramanın kaç saniye sonra canlanacağı.
const COOP_REVIVE_DELAY: float = 6.0
const ARENA_RADIUS: float = 25.0
const SPAWN_DISTANCE: float = 21.0
const PILLAR_POSITIONS: Array[Vector3] = [
	Vector3(9.5, 0.0, 9.5),
	Vector3(-9.5, 0.0, 9.5),
	Vector3(9.5, 0.0, -9.5),
	Vector3(-9.5, 0.0, -9.5),
]
const BRAZIER_POSITIONS: Array[Vector3] = [
	Vector3(16.0, 0.0, 16.0),
	Vector3(-16.0, 0.0, 16.0),
	Vector3(16.0, 0.0, -16.0),
	Vector3(-16.0, 0.0, -16.0),
]

@onready var player: Player = $Player
@onready var camera_rig: TopDownCamera = $TopDownCamera
@onready var death_screen: DeathScreen = $DeathScreen

var nav_region: NavigationRegion3D
var enemies_container: Node3D
var wave_manager: WaveManager
var arena_hud: ArenaHud
## Bu bilgisayarın kahramanı. Host'ta sahnedeki Player; istemcide doğunca atanır.
var local_player: Player
var players_container: Node3D
var player_spawner: MultiplayerSpawner
var enemy_spawner: MultiplayerSpawner
## Sunucuda: haritayı yüklemiş istemciler.
var _ready_peers: Array[int] = []
## İstemcide: kahraman doğmadan seçilen kahraman.
var _pending_hero_id: String = ""
var _spawn_points: Array[Vector3] = []
var _torch_lights: Array[OmniLight3D] = []
var _time: float = 0.0


func _ready() -> void:
	var pause_menu: Node = PAUSE_MENU_SCENE.instantiate()
	add_child(pause_menu)
	# İlk çocuk: Esc'i açık ekranlar ve yetenek hedefleme önce görsün.
	move_child(pause_menu, 0)
	_build_environment_and_lighting()
	_build_arena_geometry()
	_build_ambient_embers()
	_build_navigation()

	enemies_container = Node3D.new()
	enemies_container.name = "Enemies"
	add_child(enemies_container)

	wave_manager = WaveManager.new()
	wave_manager.name = "WaveManager"
	add_child(wave_manager)
	wave_manager.setup(_spawn_points, enemies_container, player)

	if camera_rig != null:
		camera_rig.map_bounds_min = Vector2(-24.0, -24.0)
		camera_rig.map_bounds_max = Vector2(24.0, 24.0)

	player.controls_locked = true

	arena_hud = ArenaHud.new()
	arena_hud.name = "ArenaHud"
	add_child(arena_hud)
	arena_hud.hero_confirmed.connect(_on_hero_confirmed)

	_setup_coop()
	if multiplayer.is_server():
		local_player = player
		arena_hud.bind(player, wave_manager)
	else:
		# İstemci: kendi kahramanı doğana kadar arayüz ve ölüm ekranı kimseye bağlı değil.
		death_screen.bind_player(null)
		_notify_arena_ready.call_deferred()


func _process(delta: float) -> void:
	_time += delta
	for i: int in _torch_lights.size():
		var l: OmniLight3D = _torch_lights[i]
		if is_instance_valid(l):
			l.light_energy = 3.2 + sin(_time * 6.5 + float(i) * 1.7) * 0.45 + sin(_time * 13.0 + float(i)) * 0.2


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("wave_start_now") and wave_manager != null and wave_manager.in_intermission:
		get_viewport().set_input_as_handled()
		wave_manager.skip_intermission()


func _on_hero_confirmed(hero_id: String) -> void:
	if not multiplayer.is_server():
		# İstemci: seçim sunucuya emir olarak gider.
		_pending_hero_id = hero_id
		_confirm_client_hero()
		return
	player.apply_hero(HeroCatalog.get_by_id(hero_id), true)
	player.controls_locked = false
	VfxHelper.spawn_pillar(self, player.global_position, 2.1, player.arpg_hero_data.accent_color, 0.6)
	wave_manager.start_horde()


# --- Co-op (karar kaydı 0005, adım 3) ---

func _setup_coop() -> void:
	players_container = Node3D.new()
	players_container.name = "Players"
	add_child(players_container)

	player_spawner = MultiplayerSpawner.new()
	player_spawner.name = "PlayerSpawner"
	player_spawner.spawn_function = _spawn_coop_player
	add_child(player_spawner)
	player_spawner.spawn_path = player_spawner.get_path_to(players_container)
	player_spawner.spawned.connect(_on_coop_player_spawned)

	add_to_group(VfxHelper.RELAY_GROUP)

	enemy_spawner = MultiplayerSpawner.new()
	enemy_spawner.name = "EnemySpawner"
	enemy_spawner.add_spawnable_scene(ENEMY_SCENE_PATH)
	add_child(enemy_spawner)
	enemy_spawner.spawn_path = enemy_spawner.get_path_to(enemies_container)

	if multiplayer.is_server():
		player.died.connect(_on_coop_player_died.bind(player))
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
		enemies_container.child_entered_tree.connect(_on_enemy_added)
		for signal_name: StringName in RELAYED_WAVE_SIGNALS:
			wave_manager.connect(signal_name, _forward_wave_signal.bind(signal_name))


## Sunucuda ve istemcilerde çalışır (MultiplayerSpawner): data = oyuncunun peer id'si.
func _spawn_coop_player(data: Variant) -> Node:
	var peer_id: int = int(data)
	var p := PLAYER_SCENE.instantiate() as Player
	p.name = str(peer_id)
	p.set_multiplayer_authority(peer_id)
	var index: int = players_container.get_child_count() + 1
	p.position = Vector3(cos(index * 2.1) * 2.5, 0.0, sin(index * 2.1) * 2.5)
	if multiplayer.is_server():
		p.died.connect(_on_coop_player_died.bind(p))
	return p


## İstemcide çalışır: haritayı yükledi, sunucudan kahramanını ister.
func _notify_arena_ready() -> void:
	_client_arena_ready.rpc_id(1)


## Sunucuda çalışır: istemci haritayı yükledi. Kahramanını doğurur ve durumları ona açar.
@rpc("any_peer", "call_remote", "reliable")
func _client_arena_ready() -> void:
	if not multiplayer.is_server():
		return
	var peer_id: int = multiplayer.get_remote_sender_id()
	if peer_id in _ready_peers:
		return
	_ready_peers.append(peer_id)
	var new_player := player_spawner.spawn(peer_id) as Player
	for p: Player in _all_players():
		p.set_net_visible_for(peer_id, true)
	for other: int in _ready_peers:
		new_player.set_net_visible_for(other, true)
	for e: Enemy in _all_enemies():
		e.set_net_visible_for(peer_id, true)


func _all_enemies() -> Array[Enemy]:
	var list: Array[Enemy] = []
	for child: Node in enemies_container.get_children():
		if child is Enemy and not child.is_queued_for_deletion():
			list.append(child as Enemy)
	return list


## Sunucuda: yeni düşman hazır olunca haritayı yüklemiş oyunculara açılır (doğar).
func _on_enemy_added(node: Node) -> void:
	var e := node as Enemy
	if e == null:
		return
	e.ready.connect(func() -> void:
		for peer_id: int in _ready_peers:
			e.set_net_visible_for(peer_id, true), CONNECT_ONE_SHOT)


## Sunucuda: WaveManager sinyalini haritayı yüklemiş istemcilere iletir.
## bind ile gelen ad en sondadır; önündekiler sinyalin kendi değerleridir.
func _forward_wave_signal(a0: Variant = null, a1: Variant = null, a2: Variant = null, a3: Variant = null, a4: Variant = null) -> void:
	var raw: Array = [a0, a1, a2, a3, a4]
	var name_index: int = -1
	for i: int in raw.size():
		if raw[i] is StringName:
			name_index = i
	if name_index < 0:
		return
	var signal_name: StringName = raw[name_index]
	var args: Array = raw.slice(0, name_index)
	for peer_id: int in _relay_peers():
		_relay_wave_signal.rpc_id(peer_id, signal_name, args)


## Sunucuda: haritayı yüklemiş ve hâlâ bağlı oyuncular.
func _relay_peers() -> Array[int]:
	var connected: PackedInt32Array = multiplayer.get_peers()
	var list: Array[int] = []
	for peer_id: int in _ready_peers:
		if peer_id in connected:
			list.append(peer_id)
	return list


## Sunucuda: VfxHelper efektini istemcilere iletir.
func relay_effect(method: StringName, args: Array) -> void:
	for peer_id: int in _relay_peers():
		_show_effect.rpc_id(peer_id, method, args)


## Sunucuda: mermi / alan görüntüsünü istemcilere iletir (kind: projectile, aoe).
func relay_node_spawn(kind: StringName, props: Dictionary) -> void:
	for peer_id: int in _relay_peers():
		_show_node_spawn.rpc_id(peer_id, kind, props)


## İstemcide çalışır, sadece sunucu çağırabilir: efekti oluşturur.
@rpc("authority", "call_remote", "unreliable")
func _show_effect(method: StringName, args: Array) -> void:
	if multiplayer.is_server():
		return
	VfxHelper.play_relayed(self, method, args)


## İstemcide çalışır, sadece sunucu çağırabilir: merminin / alanın görüntü kopyasını oluşturur.
## Kopya hasar vermez (SpellProjectile / AoeZone hasarı sadece sunucuda hesaplar).
@rpc("authority", "call_remote", "reliable")
func _show_node_spawn(kind: StringName, props: Dictionary) -> void:
	if multiplayer.is_server():
		return
	var node: Node3D
	match kind:
		&"projectile":
			node = SpellProjectile.new()
		&"aoe":
			node = AoeZone.new()
		_:
			return
	for key: Variant in props:
		var key_text: String = str(key)
		if key_text.begins_with("@path:"):
			node.set(key_text.trim_prefix("@path:"), get_node_or_null(props[key] as NodePath))
		elif not key_text.begins_with("@"):
			node.set(key_text, props[key])
	add_child(node)
	if props.has("@transform"):
		node.global_transform = props["@transform"]


## İstemcide çalışır, sadece sunucu çağırabilir: dalga sinyalini yerelde yayar (arayüz için).
@rpc("authority", "call_remote", "reliable")
func _relay_wave_signal(signal_name: StringName, args: Array) -> void:
	if multiplayer.is_server() or not signal_name in RELAYED_WAVE_SIGNALS:
		return
	wave_manager.emit_signal.callv([signal_name] + args)


## Sunucuda: oyuncu ayrıldı, kahramanı silinir (istemcilerden de kalkar).
func _on_peer_disconnected(peer_id: int) -> void:
	_ready_peers.erase(peer_id)
	var p := players_container.get_node_or_null(str(peer_id))
	if p != null:
		p.queue_free()


func _all_players() -> Array[Player]:
	var list: Array[Player] = [player]
	for child: Node in players_container.get_children():
		if child is Player:
			list.append(child as Player)
	return list


## İstemcide: kendi kahramanı doğunca kamera, arayüz ve ölüm ekranı ona bağlanır.
func _on_coop_player_spawned(node: Node) -> void:
	if multiplayer.is_server() or node.name != str(multiplayer.get_unique_id()):
		return
	local_player = node as Player
	local_player.controls_locked = true
	if camera_rig != null:
		camera_rig.target = local_player
	arena_hud.bind(local_player, wave_manager)
	death_screen.bind_player(local_player)
	_confirm_client_hero()


## İstemcide: seçilen kahramanı sunucuya bildirir ve kontrolleri açar.
func _confirm_client_hero() -> void:
	if local_player == null or _pending_hero_id.is_empty():
		return
	local_player._send_switch_hero_order(_pending_hero_id)
	local_player.controls_locked = false
	_pending_hero_id = ""


## Sunucuda: co-op'ta ölen kahraman bir süre sonra canlanır. Tek oyunculuda ölüm ekranı
## haritayı baştan başlatır, burada bir şey yapılmaz.
func _on_coop_player_died(p: Player) -> void:
	if multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		return
	# false: oyun durmuşken (PauseMenu) süre ilerlemez.
	get_tree().create_timer(COOP_REVIVE_DELAY, false).timeout.connect(func() -> void:
		if is_instance_valid(p):
			p.revive())


func _build_environment_and_lighting() -> void:
	# Ana sıcak güneş ışığı (LoL sıcak anahtar ışık)
	var sun := DirectionalLight3D.new()
	sun.name = "ViolentSun"
	sun.light_color = Color(1.0, 0.86, 0.68)
	sun.light_energy = 1.65
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.rotation_degrees = Vector3(-52.0, -34.0, 0.0)
	add_child(sun)

	# Karşı açıdan yumuşak soğuk mavi-mor dolgu ışığı (LoL sıcak/soğuk derinlik kontrastı)
	var cool_fill := DirectionalLight3D.new()
	cool_fill.name = "CoolSkyFill"
	cool_fill.light_color = Color(0.42, 0.56, 0.96)
	cool_fill.light_energy = 0.52
	cool_fill.shadow_enabled = false
	cool_fill.rotation_degrees = Vector3(-35.0, 145.0, 0.0)
	add_child(cool_fill)

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.09, 0.11, 0.22)
	sky_mat.sky_horizon_color = Color(0.46, 0.25, 0.18)
	sky_mat.ground_bottom_color = Color(0.06, 0.07, 0.11)
	sky_mat.ground_horizon_color = Color(0.22, 0.16, 0.17)
	sky_mat.sun_angle_max = 30.0

	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.08
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.36, 0.38, 0.54)
	env.ambient_light_energy = 0.65
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.14
	env.glow_hdr_threshold = 1.05
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.04

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)


func _build_arena_geometry() -> void:
	var geom_root := Node3D.new()
	geom_root.name = "ArenaGeometry"
	add_child(geom_root)

	# 1. El boyaması shader'lı ana arena zemini (NavMesh kaynağı)
	var floor_body := StaticBody3D.new()
	floor_body.name = "ArenaFloor"
	floor_body.add_to_group("navigation_source")
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	geom_root.add_child(floor_body)

	var floor_col := CollisionShape3D.new()
	var floor_shape := CylinderShape3D.new()
	floor_shape.radius = ARENA_RADIUS + 1.0
	floor_shape.height = 1.0
	floor_col.shape = floor_shape
	floor_body.add_child(floor_col)

	var floor_shader_mat := ShaderMaterial.new()
	floor_shader_mat.shader = FLOOR_SHADER
	floor_shader_mat.set_shader_parameter("arena_radius", ARENA_RADIUS)

	var floor_mesh := MeshInstance3D.new()
	var floor_cyl := CylinderMesh.new()
	floor_cyl.top_radius = ARENA_RADIUS + 1.2
	floor_cyl.bottom_radius = ARENA_RADIUS + 1.8
	floor_cyl.height = 1.0
	floor_cyl.radial_segments = 64
	floor_mesh.mesh = floor_cyl
	floor_mesh.material_override = floor_shader_mat
	floor_body.add_child(floor_mesh)

	# Dış ortam zemini (kamera köşeye kayınca boşluk görünmesin — koyu kolezyum avlusu)
	var outer_ground := MeshInstance3D.new()
	var outer_plane := CylinderMesh.new()
	outer_plane.top_radius = 64.0
	outer_plane.bottom_radius = 64.0
	outer_plane.height = 0.6
	outer_plane.radial_segments = 32
	var outer_mat := StylizedRig.make_unit_material(Color(0.10, 0.13, 0.18), Color(0.28, 0.36, 0.55), 0.05, 0.9, Color.BLACK, 0.0, 0.15)
	outer_ground.mesh = outer_plane
	outer_ground.material_override = outer_mat
	outer_ground.position = Vector3(0.0, -1.2, 0.0)
	geom_root.add_child(outer_ground)

	# Stilize mimari materyaller
	var stone_wall_mat := StylizedRig.make_unit_material(Color(0.26, 0.25, 0.30), Color(0.85, 0.68, 0.45), 0.1, 0.72, Color.BLACK, 0.0, 0.35)
	var dark_stone_mat := StylizedRig.make_unit_material(Color(0.16, 0.17, 0.22), Color(0.55, 0.62, 0.82), 0.15, 0.78, Color.BLACK, 0.0, 0.28)
	var bronze_mat := StylizedRig.make_unit_material(Color(0.76, 0.54, 0.24), Color(1.0, 0.9, 0.6), 0.65, 0.30, Color.BLACK, 0.0, 0.5)
	var rune_gold_mat := StylizedRig.make_unit_material(Color(1.0, 0.68, 0.22), Color.WHITE, 0.2, 0.2, Color(1.0, 0.55, 0.14), 2.4, 0.8)
	var grass_mat := StylizedRig.make_unit_material(Color(0.18, 0.44, 0.26), Color(0.42, 0.85, 0.46), 0.0, 0.65, Color.BLACK, 0.0, 0.45)

	# 2. Çevre kolezyum surları, payanda kuleleri, tribün kademeleri ve dalgalanan sancaklar
	var walls_root := Node3D.new()
	walls_root.name = "ColiseumWalls"
	walls_root.add_to_group("navigation_source")
	geom_root.add_child(walls_root)

	var banner_mat := ShaderMaterial.new()
	banner_mat.shader = BANNER_SHADER

	var segments: int = 16
	var seg_width: float = 2.0 * ARENA_RADIUS * tan(PI / float(segments)) + 0.65
	for i: int in segments:
		var angle: float = TAU * float(i) / float(segments)
		var wall_pos := Vector3(cos(angle) * ARENA_RADIUS, 0.0, sin(angle) * ARENA_RADIUS)
		var wall_body := StaticBody3D.new()
		wall_body.position = wall_pos
		wall_body.rotation.y = -angle + PI * 0.5
		walls_root.add_child(wall_body)

		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(seg_width, 4.0, 2.0)
		col.shape = shape
		col.position = Vector3(0.0, 2.0, 0.0)
		wall_body.add_child(col)

		# Ana sur gövdesi
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(seg_width, 3.6, 1.9)
		mesh.mesh = box
		mesh.material_override = stone_wall_mat
		mesh.position = Vector3(0.0, 1.8, 0.0)
		wall_body.add_child(mesh)

		# Alt taş kaide + üst bronz pervaz
		var plinth := MeshInstance3D.new()
		var p_box := BoxMesh.new()
		p_box.size = Vector3(seg_width + 0.1, 0.6, 2.35)
		plinth.mesh = p_box
		plinth.material_override = dark_stone_mat
		plinth.position = Vector3(0.0, 0.3, 0.0)
		wall_body.add_child(plinth)

		var cap := MeshInstance3D.new()
		var c_box := BoxMesh.new()
		c_box.size = Vector3(seg_width + 0.2, 0.32, 2.2)
		cap.mesh = c_box
		cap.material_override = bronze_mat
		cap.position = Vector3(0.0, 3.72, 0.0)
		wall_body.add_child(cap)

		# Dış tribün basamakları (kolezyum hissi)
		for tier: int in 2:
			var stand := MeshInstance3D.new()
			var s_box := BoxMesh.new()
			s_box.size = Vector3(seg_width + 1.8 + float(tier) * 1.4, 2.2, 2.8)
			stand.mesh = s_box
			stand.material_override = dark_stone_mat if tier == 0 else stone_wall_mat
			stand.position = Vector3(0.0, 4.4 + float(tier) * 1.7, 2.4 + float(tier) * 2.5)
			wall_body.add_child(stand)

		# Köşe payanda kulesi
		var buttress := MeshInstance3D.new()
		var b_box := BoxMesh.new()
		b_box.size = Vector3(1.5, 4.8, 2.4)
		buttress.mesh = b_box
		buttress.material_override = dark_stone_mat
		buttress.position = Vector3(seg_width * 0.5, 2.4, 0.0)
		wall_body.add_child(buttress)

		var finial := MeshInstance3D.new()
		var f_sphere := SphereMesh.new()
		f_sphere.radius = 0.34
		f_sphere.height = 0.68
		finial.mesh = f_sphere
		finial.material_override = bronze_mat
		finial.position = Vector3(seg_width * 0.5, 5.0, 0.0)
		wall_body.add_child(finial)

		# Kapı olmayan surlara rüzgârda dalgalanan kolezyum sancağı as!
		if i % 4 != 0:
			var banner := MeshInstance3D.new()
			var b_plane := PlaneMesh.new()
			b_plane.size = Vector2(1.5, 2.6)
			b_plane.subdivide_depth = 8
			b_plane.orientation = PlaneMesh.FACE_Z
			banner.mesh = b_plane
			banner.material_override = banner_mat
			banner.position = Vector3(0.0, 2.25, -1.08)
			banner.rotation_degrees = Vector3(0.0, 180.0, 0.0)
			banner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			wall_body.add_child(banner)

	# 3. 4 Taktik Arena Sütunu + diplerinde stilize LoL yeşillik/çalı öbekleri
	var pillars_root := Node3D.new()
	pillars_root.name = "ArenaPillars"
	pillars_root.add_to_group("navigation_source")
	geom_root.add_child(pillars_root)

	for idx: int in PILLAR_POSITIONS.size():
		var p_pos: Vector3 = PILLAR_POSITIONS[idx]
		var pillar := StaticBody3D.new()
		pillar.name = "Pillar%d" % (idx + 1)
		pillar.position = p_pos
		pillars_root.add_child(pillar)

		var p_col := CollisionShape3D.new()
		var p_shape := CylinderShape3D.new()
		p_shape.radius = 1.4
		p_shape.height = 4.6
		p_col.shape = p_shape
		p_col.position = Vector3(0.0, 2.3, 0.0)
		pillar.add_child(p_col)

		# Kademeli taş kaide
		var base1 := MeshInstance3D.new()
		var b1 := CylinderMesh.new()
		b1.top_radius = 1.68
		b1.bottom_radius = 1.85
		b1.height = 0.45
		b1.radial_segments = 8
		base1.mesh = b1
		base1.material_override = dark_stone_mat
		base1.position = Vector3(0.0, 0.225, 0.0)
		pillar.add_child(base1)

		var base2 := MeshInstance3D.new()
		var b2 := CylinderMesh.new()
		b2.top_radius = 1.48
		b2.bottom_radius = 1.56
		b2.height = 0.35
		b2.radial_segments = 8
		base2.mesh = b2
		base2.material_override = bronze_mat
		base2.position = Vector3(0.0, 0.60, 0.0)
		pillar.add_child(base2)

		# Ana yivli sütun gövdesi
		var shaft := MeshInstance3D.new()
		var sh := CylinderMesh.new()
		sh.top_radius = 1.15
		sh.bottom_radius = 1.32
		sh.height = 3.5
		sh.radial_segments = 8
		shaft.mesh = sh
		shaft.material_override = stone_wall_mat
		shaft.position = Vector3(0.0, 2.45, 0.0)
		pillar.add_child(shaft)

		# Üst başlık + parlayan güneş kristali
		var capital := MeshInstance3D.new()
		var cap_m := CylinderMesh.new()
		cap_m.top_radius = 1.55
		cap_m.bottom_radius = 1.25
		cap_m.height = 0.55
		cap_m.radial_segments = 8
		capital.mesh = cap_m
		capital.material_override = bronze_mat
		capital.position = Vector3(0.0, 4.35, 0.0)
		pillar.add_child(capital)

		var rune_ring := MeshInstance3D.new()
		var rt := TorusMesh.new()
		rt.inner_radius = 1.12
		rt.outer_radius = 1.30
		rune_ring.mesh = rt
		rune_ring.material_override = rune_gold_mat
		rune_ring.position = Vector3(0.0, 3.85, 0.0)
		pillar.add_child(rune_ring)

		var crystal := MeshInstance3D.new()
		var cr := BoxMesh.new()
		cr.size = Vector3(0.62, 0.95, 0.62)
		crystal.mesh = cr
		crystal.material_override = rune_gold_mat
		crystal.position = Vector3(0.0, 5.15, 0.0)
		crystal.rotation_degrees = Vector3(18.0, 45.0, 18.0)
		pillar.add_child(crystal)

		# Sütun dibine stilize LoL yeşillik / çalı öbekleri (görsel zenginlik)
		_add_foliage_cluster(geom_root, p_pos + Vector3(1.55, 0.0, 0.65), grass_mat)
		_add_foliage_cluster(geom_root, p_pos + Vector3(-1.4, 0.0, -0.9), grass_mat)

	# 4. 4 Dönen Enerji Girdaplı Doğma Kapısı
	var gate_dirs: Array[Vector3] = [
		Vector3(0.0, 0.0, -1.0),
		Vector3(0.0, 0.0, 1.0),
		Vector3(1.0, 0.0, 0.0),
		Vector3(-1.0, 0.0, 0.0),
	]
	_spawn_points.clear()
	for i: int in gate_dirs.size():
		var dir: Vector3 = gate_dirs[i]
		_spawn_points.append(dir * SPAWN_DISTANCE)
		_build_spawn_gate(geom_root, dir * (ARENA_RADIUS - 1.15), dir, dark_stone_mat, bronze_mat)

	# 5. 4 Köşe Ateş Mangalı + titreyen meşale ışığı + yükselen kıvılcımlar
	for b_pos: Vector3 in BRAZIER_POSITIONS:
		_build_brazier(geom_root, b_pos, dark_stone_mat, bronze_mat, rune_gold_mat)
		_add_foliage_cluster(geom_root, b_pos + Vector3(1.2, 0.0, -0.8), grass_mat)


func _build_spawn_gate(parent: Node3D, pos: Vector3, outward_dir: Vector3, stone_mat: Material, bronze_mat: Material) -> void:
	var gate := Node3D.new()
	gate.position = pos
	gate.rotation.y = atan2(-outward_dir.x, -outward_dir.z)
	parent.add_child(gate)

	for side: float in [-2.2, 2.2]:
		var post := MeshInstance3D.new()
		var p_box := BoxMesh.new()
		p_box.size = Vector3(1.05, 5.2, 1.35)
		post.mesh = p_box
		post.material_override = stone_mat
		post.position = Vector3(side, 2.6, 0.0)
		gate.add_child(post)

		var trim := MeshInstance3D.new()
		var t_box := BoxMesh.new()
		t_box.size = Vector3(1.22, 0.42, 1.52)
		trim.mesh = t_box
		trim.material_override = bronze_mat
		trim.position = Vector3(side, 5.2, 0.0)
		gate.add_child(trim)

	var lintel := MeshInstance3D.new()
	var l_box := BoxMesh.new()
	l_box.size = Vector3(5.8, 0.95, 1.55)
	lintel.mesh = l_box
	lintel.material_override = bronze_mat
	lintel.position = Vector3(0.0, 5.3, 0.0)
	gate.add_child(lintel)

	# Dönen enerji girdabı (portal_vortex.gdshader)
	var portal := MeshInstance3D.new()
	var portal_plane := PlaneMesh.new()
	portal_plane.size = Vector2(3.8, 4.4)
	portal_plane.orientation = PlaneMesh.FACE_Z
	var portal_mat := ShaderMaterial.new()
	portal_mat.shader = PORTAL_SHADER
	portal.mesh = portal_plane
	portal.material_override = portal_mat
	portal.position = Vector3(0.0, 2.35, -0.15)
	portal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gate.add_child(portal)

	var portal_light := OmniLight3D.new()
	portal_light.light_color = Color(1.0, 0.30, 0.14)
	portal_light.light_energy = 2.2
	portal_light.omni_range = 10.0
	portal_light.position = Vector3(0.0, 2.4, -1.2)
	gate.add_child(portal_light)


func _build_brazier(parent: Node3D, pos: Vector3, stone_mat: Material, bronze_mat: Material, flame_mat: Material) -> void:
	var brazier := Node3D.new()
	brazier.position = pos
	parent.add_child(brazier)

	var base := MeshInstance3D.new()
	var b_cyl := CylinderMesh.new()
	b_cyl.top_radius = 0.72
	b_cyl.bottom_radius = 0.95
	b_cyl.height = 0.55
	b_cyl.radial_segments = 8
	base.mesh = b_cyl
	base.material_override = stone_mat
	base.position = Vector3(0.0, 0.275, 0.0)
	brazier.add_child(base)

	var bowl := MeshInstance3D.new()
	var bowl_cyl := CylinderMesh.new()
	bowl_cyl.top_radius = 0.95
	bowl_cyl.bottom_radius = 0.45
	bowl_cyl.height = 0.85
	bowl_cyl.radial_segments = 8
	bowl.mesh = bowl_cyl
	bowl.material_override = bronze_mat
	bowl.position = Vector3(0.0, 0.95, 0.0)
	brazier.add_child(bowl)

	var flame := MeshInstance3D.new()
	var f_sphere := SphereMesh.new()
	f_sphere.radius = 0.54
	f_sphere.height = 1.25
	flame.mesh = f_sphere
	flame.material_override = flame_mat
	flame.position = Vector3(0.0, 1.55, 0.0)
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	brazier.add_child(flame)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.58, 0.18)
	light.light_energy = 3.2
	light.omni_range = 15.5
	light.position = Vector3(0.0, 2.5, 0.0)
	brazier.add_child(light)
	_torch_lights.append(light)


func _add_foliage_cluster(parent: Node3D, pos: Vector3, grass_mat: Material) -> void:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)
	var offsets: Array[Vector3] = [
		Vector3(0.0, 0.26, 0.0),
		Vector3(0.32, 0.20, 0.18),
		Vector3(-0.28, 0.22, -0.15),
	]
	var radii: Array[float] = [0.42, 0.32, 0.34]
	for i: int in offsets.size():
		var tuft := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = radii[i]
		sp.height = radii[i] * 1.45
		sp.radial_segments = 8
		sp.rings = 6
		tuft.mesh = sp
		tuft.material_override = grass_mat
		tuft.position = offsets[i]
		tuft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(tuft)


func _build_ambient_embers() -> void:
	var embers := GPUParticles3D.new()
	embers.name = "ArenaEmbers"
	embers.amount = 90
	embers.lifetime = 5.5
	embers.preprocess = 3.0
	embers.visibility_aabb = AABB(Vector3(-28, -2, -28), Vector3(56, 14, 56))

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(23.0, 0.5, 23.0)
	pm.direction = Vector3(0.25, 1.0, 0.1)
	pm.spread = 22.0
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 1.6
	pm.gravity = Vector3(0.0, 0.25, 0.0)
	pm.scale_min = 0.08
	pm.scale_max = 0.18
	embers.process_material = pm

	var dot := SphereMesh.new()
	dot.radius = 0.5
	dot.height = 1.0
	dot.radial_segments = 6
	dot.rings = 4
	var dot_mat := StandardMaterial3D.new()
	dot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dot_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	dot_mat.albedo_color = Color(1.0, 0.72, 0.28, 0.85)
	dot.material = dot_mat
	embers.draw_pass_1 = dot
	embers.position = Vector3(0.0, 0.4, 0.0)
	add_child(embers)


func _build_navigation() -> void:
	nav_region = NavigationRegion3D.new()
	nav_region.name = "NavigationRegion3D"
	var nav_mesh := NavigationMesh.new()
	nav_mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav_mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	nav_mesh.geometry_source_group_name = &"navigation_source"
	nav_mesh.agent_height = 2.0
	nav_mesh.agent_radius = 0.5
	nav_mesh.agent_max_climb = 0.25
	nav_region.navigation_mesh = nav_mesh
	add_child(nav_region)
	nav_region.bake_navigation_mesh(false)
