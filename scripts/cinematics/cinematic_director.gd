class_name CinematicDirector
extends Node3D
## Sinematik sahneleri oynatır (issue #169). Haritada bir tane bulunur, sahneler onun altındadır:
## her sahne bir düğüm, sahnenin çocukları sırayla oynayan planlardır (CinematicShot).
##
## Başlarken: girdi kilitlenir, emirler iptal olur, kahraman ve siviller hasar almaz, düşmanlar ve
## spawner'lar bekler, oyun arayüzü gizlenir, sinematik kamera oyun kamerasının yerinden devralır.
## Siviller yürümeye devam eder.
## Biterken kamera oyun kamerasının o anki yerine döner. Sonra _cleanup her şeyi eski hâline getirir.
## Bütün çıkış yolları (bitti, atlandı, kahraman öldü, haritadan çıkıldı, süre aşıldı) _cleanup'tan geçer.
##
## Oyun durdurulmaz (get_tree().paused kullanılmaz). Durdurma menüsü açılınca bu düğüm de durur,
## menüde geçen süre sayılmaz.
##
## Ağ notu: sahneyi sadece sunucu başlatır, atlar ve bitirir (multiplayer.is_server(), karar 0005).
## Haritayı yüklemiş istemciler RPC ile aynı sahneyi oynatır. Kamera, arayüz ve bantlar her
## bilgisayarda yereldir; düşman, spawner ve hasar koruması sadece sunucudadır.

enum State { IDLE, SHOTS, RETURNING, FADING_OUT }
enum EndReason { FINISHED, SKIPPED, HERO_DIED, LEFT_MAP, TIMED_OUT }

## Her bilgisayarda, kontrol oyuncuya dönmeden hemen önce yayılır. Sahnenin son hâli burada uygulanır
## (atlanınca ekran o anda karanlıktır).
signal ended(sequence: Node, reason: EndReason)

## Sahne sürerken gizlenen arayüz katmanlarının (CanvasLayer) grubu.
const HUD_GROUP: StringName = &"gameplay_hud"
const SKIP_KEY: Key = KEY_SPACE
const DEBUG_KEY: Key = KEY_L
## Kamera engele bu kadar yaklaşır, içine girmez (m).
const OBSTACLE_MARGIN: float = 0.35
## Kamera ışını en fazla bu kadar karakterin içinden geçer.
const MAX_RAY_HITS: int = 8

@export_group("Bağlantılar")
## Sahne sürerken bekleyen düşman doğurucular.
@export var spawners: Array[HordeSpawner] = []
## Sahne başlayınca kahramanın yerine ve yönüne gelen düğüm. Altındaki işaretler kahramana göredir
## (kahramanın önü -Z).
@export var hero_anchor: Node3D
## Debug sürümde L tuşunun oynattığı sahne.
@export var debug_sequence: Node

@export_group("Süreler")
## Kameranın oyun kamerasına dönme süresi.
@export_range(0.1, 10.0, 0.1, "suffix:s") var return_time: float = 1.5
## Space bu kadar basılı tutulunca sahne atlanır.
@export_range(0.1, 5.0, 0.1, "suffix:s") var skip_hold_time: float = 1.0
## Atlanınca ekranın kararma ve açılma süresi.
@export_range(0.0, 2.0, 0.05, "suffix:s") var skip_fade_time: float = 0.25
## Sahne bittikten sonra kahraman bu kadar daha hasar almaz.
@export_range(0.0, 5.0, 0.1, "suffix:s") var protection_after: float = 1.0
## Emniyet: sahne beklenen süresini bu kadar aşarsa temizlik zorla çalışır, oyuncu kilitli kalmaz.
@export_range(1.0, 30.0, 0.5, "suffix:s") var timeout_margin: float = 5.0

var _state: State = State.IDLE
var _is_server: bool = false
var _sequence: Node
var _shots: Array[CinematicShot] = []
var _shot_index: int = 0
## O anki planda ya da dönüşte geçen süre.
var _step_time: float = 0.0
## Sahnenin başından beri geçen ve en fazla geçebilecek süre.
var _total_time: float = 0.0
var _time_limit: float = 0.0
var _skip_hold: float = 0.0
## Sahne başlarken Space zaten basılıysa önce bırakılması gerekir.
var _can_hold_skip: bool = false
## Kameranın hareketinin başladığı ve gittiği yer, sarsıntı hariç.
var _from_pose: Transform3D
var _to_pose: Transform3D
var _pose: Transform3D

# Temizlikte geri alınacaklar.
var _local_hero: Player
var _locked_players: Array[Player] = []
var _protected: Array[Health] = []
var _held_enemies: Array[Enemy] = []
var _hidden_huds: Array[CanvasLayer] = []
var _game_camera: TopDownCamera

## Sunucuda: haritayı yüklemiş istemciler.
var _ready_peers: Array[int] = []

@onready var _camera: Camera3D = $Camera3D
@onready var _overlay: CinematicOverlay = $Overlay


func _ready() -> void:
	if multiplayer.is_server():
		multiplayer.peer_disconnected.connect(func(peer_id: int) -> void: _ready_peers.erase(peer_id))
	else:
		_client_ready.rpc_id(1)


func _exit_tree() -> void:
	_cleanup(EndReason.LEFT_MAP)


func is_playing() -> bool:
	return _state != State.IDLE


## Sunucuda çalışır: sahneyi herkeste başlatır. sequence bu düğümün altında olmalı. Başka sahne
## sürüyorsa ya da ayakta kahraman yoksa başlamaz ve false döner.
func play(sequence: Node) -> bool:
	if not multiplayer.is_server() or is_playing() or sequence == null:
		return false
	if not _begin(sequence):
		return false
	for peer_id: int in _ready_peers:
		_remote_begin.rpc_id(peer_id, get_path_to(sequence))
	return true


# --- Başlangıç ---

## Her bilgisayarda çalışır.
func _begin(sequence: Node) -> bool:
	var shots: Array[CinematicShot] = []
	for child: Node in sequence.get_children():
		if child is CinematicShot:
			shots.append(child as CinematicShot)
	var hero: Player = _find_local_hero()
	var game_camera: TopDownCamera = TopDownCamera.active_camera
	if shots.is_empty() or hero == null or not is_instance_valid(game_camera):
		return false

	_is_server = multiplayer.is_server()
	_sequence = sequence
	_shots = shots
	_local_hero = hero
	_game_camera = game_camera
	_total_time = 0.0
	_skip_hold = 0.0
	_can_hold_skip = false
	_time_limit = return_time + skip_fade_time + timeout_margin
	for shot: CinematicShot in shots:
		_time_limit += shot.duration

	hero.died.connect(_on_hero_died)
	_lock_players()
	if _is_server:
		_protect_allies()
		_hold_enemies(true)
	_hide_interface()
	_take_camera()
	_overlay.fade_to(0.0, 0.0)
	_overlay.show_bars(_is_server)

	if hero_anchor != null:
		hero_anchor.global_transform = Transform3D(Basis(Vector3.UP, hero.global_rotation.y), hero.global_position)
	_state = State.SHOTS
	_start_shot(0)
	return true


## Bu bilgisayarın ayaktaki kahramanı. Ölü kahraman "players" grubunda değildir.
func _find_local_hero() -> Player:
	for node: Node in get_tree().get_nodes_in_group(&"players"):
		var player := node as Player
		if player != null and player.is_locally_controlled() and not player.health.is_dead() and not player.is_down():
			return player
	return null


func _lock_players() -> void:
	for node: Node in get_tree().get_nodes_in_group(&"players"):
		var player := node as Player
		if player != null:
			player.set_cinematic_lock(true)
			_locked_players.append(player)


## Sunucuda çalışır: kahramanlar ve siviller hasar almaz.
func _protect_allies() -> void:
	for group: StringName in [&"players", &"civilians"]:
		for node: Node in get_tree().get_nodes_in_group(group):
			var health := node.get_node_or_null(^"Health") as Health
			if health != null:
				health.set_protected(true)
				_protected.append(health)


## Sunucuda çalışır.
func _hold_enemies(value: bool) -> void:
	for spawner: HordeSpawner in spawners:
		if is_instance_valid(spawner):
			spawner.is_held = value
	if value:
		for node: Node in get_tree().get_nodes_in_group(&"enemies"):
			if node is Enemy:
				_held_enemies.append(node as Enemy)
	for enemy: Variant in _held_enemies:
		if is_instance_valid(enemy):
			(enemy as Enemy).is_held = value


func _hide_interface() -> void:
	for node: Node in get_tree().get_nodes_in_group(HUD_GROUP):
		var layer := node as CanvasLayer
		# Zaten gizli olan listeye girmez, sahne bitince de açılmaz.
		if layer != null and layer.visible:
			layer.hide()
			_hidden_huds.append(layer)
	HealthBar.is_suppressed = true
	VfxHelper.is_text_suppressed = true
	get_tree().call_group(VfxHelper.FLOATING_TEXT_GROUP, &"hide")


func _take_camera() -> void:
	_game_camera.is_cinematic_locked = true
	var source: Camera3D = _game_camera.get_camera()
	_camera.fov = source.fov
	_camera.near = source.near
	_camera.far = source.far
	_camera.cull_mask = source.cull_mask
	_pose = _get_game_pose()
	_apply_pose()
	_camera.make_current()


# --- Oynatma ---

func _process(delta: float) -> void:
	if _state == State.IDLE:
		return
	# Emniyet süresi en başta: aşağıda bir şey takılsa da çalışır.
	_total_time += delta
	if _total_time > _time_limit:
		push_warning("CinematicDirector: sahne süresini aştı, zorla bitirildi.")
		_end(EndReason.TIMED_OUT)
		return
	_step_time += delta
	match _state:
		State.SHOTS:
			var shot: CinematicShot = _shots[_shot_index]
			_move_camera(shot.move_time)
			if _step_time >= shot.duration:
				_advance_shot()
		State.RETURNING:
			# Oyun kamerasının yeri her karede okunur, devrederken sıçrama olmaz.
			_to_pose = _get_game_pose()
			_move_camera(return_time)
			if _step_time >= return_time:
				_end(EndReason.FINISHED)
		State.FADING_OUT:
			_apply_pose()
			if _step_time >= skip_fade_time:
				_end(EndReason.SKIPPED)
	if _state == State.SHOTS or _state == State.RETURNING:
		_update_skip(delta)


func _start_shot(index: int) -> void:
	_shot_index = index
	_step_time = 0.0
	_from_pose = _pose
	_to_pose = _get_shot_pose(_shots[index])


func _advance_shot() -> void:
	if _shot_index + 1 < _shots.size():
		_start_shot(_shot_index + 1)
		return
	_state = State.RETURNING
	_step_time = 0.0
	_from_pose = _pose
	_overlay.hide_bars(false)


func _move_camera(move_time: float) -> void:
	var weight: float = 1.0 if move_time <= 0.0 else smoothstep(0.0, 1.0, _step_time / move_time)
	_pose = _from_pose.interpolate_with(_to_pose, weight)
	_apply_pose()


## Sarsıntı oyun kamerasından okunur: TopDownCamera.shake_active çağıran herkes burada da görünür.
func _apply_pose() -> void:
	_camera.global_transform = _pose.translated(_game_camera.get_shake_offset())


func _get_game_pose() -> Transform3D:
	return _game_camera.get_camera().global_transform.translated(-_game_camera.get_shake_offset())


func _get_shot_pose(shot: CinematicShot) -> Transform3D:
	if shot.camera_point == null or shot.look_at_point == null:
		push_warning("CinematicDirector: %s planının işaretleri eksik, kamera yerinde kaldı." % shot.name)
		return _pose
	var eye: Vector3 = shot.camera_point.global_position
	if shot.clear_from != null:
		eye = _pull_out_of_obstacle(shot.clear_from.global_position, eye)
	var direction: Vector3 = shot.look_at_point.global_position - eye
	if direction.cross(Vector3.UP).length_squared() < 0.0001:
		return Transform3D(_pose.basis, eye)
	return Transform3D(Basis.looking_at(direction), eye)


## from ile eye arasında sabit bir engel varsa kamerayı engelin önüne alır. Karakterler engel sayılmaz.
func _pull_out_of_obstacle(from: Vector3, eye: Vector3) -> Vector3:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var direction: Vector3 = from.direction_to(eye)
	var query := PhysicsRayQueryParameters3D.create(from, eye + direction * OBSTACLE_MARGIN)
	var exclude: Array[RID] = []
	for i: int in MAX_RAY_HITS:
		query.exclude = exclude
		var hit: Dictionary = space.intersect_ray(query)
		if hit.is_empty():
			return eye
		if not hit["collider"] is CharacterBody3D:
			var distance: float = from.distance_to(hit["position"]) - OBSTACLE_MARGIN
			return from + direction * maxf(distance, 0.0)
		exclude.append(hit["rid"])
	return eye


# --- Girdi ---

## Yerelde çalışır: sahne sürerken bütün tuş ve tıklamaları burada keser, oyunun hiçbir yerine geçmez.
## Esc geçer (durdurma menüsü). Menü açıkken istemcide de menünün düğmeleri çalışsın diye karışmaz.
func _input(event: InputEvent) -> void:
	if not is_playing() or event is InputEventMouseMotion or event.is_action(&"ui_cancel"):
		return
	if PauseMenu.is_open(get_tree()):
		return
	get_viewport().set_input_as_handled()


## Sunucuda çalışır: Space basılı tutulunca sahne atlanır. Olaydan değil tuşun durumundan okunur.
func _update_skip(delta: float) -> void:
	if not _is_server:
		return
	if not Input.is_physical_key_pressed(SKIP_KEY):
		_can_hold_skip = true
		_skip_hold = 0.0
	elif _can_hold_skip:
		_skip_hold += delta
	_overlay.set_skip_progress(_skip_hold / skip_hold_time)
	if _skip_hold < skip_hold_time:
		return
	_fade_out()
	for peer_id: int in _ready_peers:
		_remote_fade_out.rpc_id(peer_id)


## Her bilgisayarda çalışır.
func _fade_out() -> void:
	_state = State.FADING_OUT
	_step_time = 0.0
	_overlay.fade_to(1.0, skip_fade_time)


func _on_hero_died() -> void:
	_end(EndReason.HERO_DIED)


# --- Bitiş ---

## Sunucu herkeste bitirir. İstemci normal bitişte sunucuyu bekler; kahramanının ölümünde ve
## emniyet süresinde kendisi de çıkar.
func _end(reason: EndReason) -> void:
	if not is_playing():
		return
	if not _is_server:
		if reason == EndReason.HERO_DIED or reason == EndReason.TIMED_OUT:
			_cleanup(reason)
		return
	_cleanup(reason)
	for peer_id: int in _ready_peers:
		_remote_end.rpc_id(peer_id, reason)


## Her bilgisayarda çalışır: sahnenin değiştirdiği her şeyi geri alır. Tek temizlik yeri burasıdır.
## Haritadan çıkarken de çağrılır, bu yüzden silinmiş düğümlere dokunmaz.
func _cleanup(reason: EndReason) -> void:
	if not is_playing():
		return
	_state = State.IDLE
	ended.emit(_sequence, reason)

	if is_instance_valid(_game_camera):
		_game_camera.is_cinematic_locked = false
		if _game_camera.is_inside_tree():
			_game_camera.get_camera().make_current()
	for layer: Variant in _hidden_huds:
		if is_instance_valid(layer):
			(layer as CanvasLayer).show()
	HealthBar.is_suppressed = false
	VfxHelper.is_text_suppressed = false

	if _is_server:
		_hold_enemies(false)
		for health: Variant in _protected:
			if is_instance_valid(health):
				var is_hero: bool = (health as Health).get_parent() is Player
				(health as Health).set_protected(false, protection_after if is_hero else 0.0)
	for player: Variant in _locked_players:
		if is_instance_valid(player):
			(player as Player).set_cinematic_lock(false)
	if is_instance_valid(_local_hero) and _local_hero.died.is_connected(_on_hero_died):
		_local_hero.died.disconnect(_on_hero_died)

	_locked_players.clear()
	_protected.clear()
	_held_enemies.clear()
	_hidden_huds.clear()
	_local_hero = null
	_game_camera = null
	_sequence = null
	_shots = []

	if reason == EndReason.LEFT_MAP:
		return
	_overlay.hide_bars(reason != EndReason.FINISHED)
	_overlay.fade_to(0.0, skip_fade_time if reason == EndReason.SKIPPED else 0.0)


# --- Ağ ---

## Sunucuda çalışır: istemci haritayı yükledi, bundan sonraki sahneler ona da gider.
@rpc("any_peer", "call_remote", "reliable")
func _client_ready() -> void:
	if not multiplayer.is_server():
		return
	var peer_id: int = multiplayer.get_remote_sender_id()
	if not peer_id in _ready_peers:
		_ready_peers.append(peer_id)


## İstemcide çalışır, sadece sunucu çağırabilir.
@rpc("authority", "call_remote", "reliable")
func _remote_begin(sequence_path: NodePath) -> void:
	var sequence: Node = get_node_or_null(sequence_path)
	if sequence != null and not is_playing():
		_begin(sequence)


@rpc("authority", "call_remote", "reliable")
func _remote_fade_out() -> void:
	if is_playing():
		_fade_out()


@rpc("authority", "call_remote", "reliable")
func _remote_end(reason: EndReason) -> void:
	_cleanup(reason)


# --- Debug test tuşu (sadece debug sürümde) ---

## Yerelde çalışır: L deneme sahnesini oynatır. Sahne sürerken L buraya gelmez (_input keser).
func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build() or debug_sequence == null:
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.physical_keycode != DEBUG_KEY:
		return
	var camera: TopDownCamera = TopDownCamera.active_camera
	if camera == null or camera.is_menu_open():
		return
	get_viewport().set_input_as_handled()
	if multiplayer.is_server():
		play(debug_sequence)
	else:
		_debug_request.rpc_id(1)


## Sunucuda çalışır: istemcinin debug isteği. Sunucu da debug sürüm değilse yok sayılır.
@rpc("any_peer", "call_remote", "reliable")
func _debug_request() -> void:
	if multiplayer.is_server() and OS.is_debug_build():
		play(debug_sequence)
