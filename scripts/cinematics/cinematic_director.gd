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
## Her bilgisayarda, ilk plandan hemen önce. Sahnenin kodu eye_point'i ve işaretleri burada hazırlar.
signal starting(sequence: Node)
signal shot_started(sequence: Node, shot: CinematicShot)

## Sahne sürerken gizlenen arayüz katmanlarının (CanvasLayer) grubu.
const HUD_GROUP: StringName = &"gameplay_hud"
const SKIP_KEY: Key = KEY_SPACE
const DEBUG_KEY: Key = KEY_L
## Kamera engele bu kadar yaklaşır, içine girmez (m).
const OBSTACLE_MARGIN: float = 0.35
## Kamera ışını en fazla bu kadar karakterin içinden geçer.
const MAX_RAY_HITS: int = 8
## Gözdeyken kahramanın modeli bu katmana alınır, sinematik kamera bu katmanı görmez. Gölgesi kalır.
const HIDDEN_HERO_LAYER: int = 1 << 19
## Kamera kahramanın başına bu kadar yaklaşınca modeli gizlenir (m).
const HERO_HIDE_DISTANCE: float = 1.1

@export_group("Bağlantılar")
## Sahne sürerken bekleyen düşman doğurucular.
@export var spawners: Array[HordeSpawner] = []
## Sahne başlayınca kahramanın yerine ve yönüne gelen düğüm. Altındaki işaretler kahramana göredir
## (kahramanın önü -Z).
@export var hero_anchor: Node3D
## Debug sürümde L tuşunun oynattığı sahne.
@export var debug_sequence: Node

@export_group("Göz kamerası")
## Hareket miktarı: nefes, sallanma, sendeleme ve hedefi geçme. 0: hiç yok, 1: belirgin, 1.8: çok.
@export_range(0.0, 2.0, 0.05) var motion_amount: float = 1.0
## Kafanın en yüksek dönüş hızı.
@export_range(60.0, 720.0, 10.0, "suffix:°/s") var max_turn_speed: float = 340.0

@export_group("Süreler")
## Kameranın oyun kamerasına dönme süresi.
@export_range(0.1, 10.0, 0.1, "suffix:s") var return_time: float = 1.5
## Space bu kadar basılı tutulunca sahne atlanır.
@export_range(0.1, 5.0, 0.1, "suffix:s") var skip_hold_time: float = 1.0
## Atlanınca ekranın kararma ve açılma süresi.
@export_range(0.0, 2.0, 0.05, "suffix:s") var skip_fade_time: float = 0.25
## Sahne bittikten sonra kahraman bu kadar daha hasar almaz.
@export_range(0.0, 5.0, 0.1, "suffix:s") var protection_after: float = 1.0
## Oyun kamerası bundan uzaksa dönüşte uçmak yerine ekran kararıp açılır.
@export_range(5.0, 200.0, 1.0, "suffix:m") var max_return_distance: float = 45.0
## Emniyet: sahne beklenen süresini bu kadar aşarsa temizlik zorla çalışır, oyuncu kilitli kalmaz.
@export_range(1.0, 30.0, 0.5, "suffix:s") var timeout_margin: float = 5.0

## Göz planlarında başın durduğu yer. starting sinyalinde ayarlanır.
var eye_point: Node3D
## Sunucuda: max_wait'i olan plan bu true dönene kadar uzar. starting sinyalinde ayarlanır.
var wait_condition: Callable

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
## Kameranın birlikte gittiği düğüm. Doluysa _from_pose ona göredir.
var _carrier: Node3D
var _to_pose: Transform3D
var _pose: Transform3D

var _fov: float = 0.0
var _from_fov: float = 0.0
var _eye: CinematicEye
## İstemcide: sunucu bekleyen planı bitirdi.
var _wait_released: bool = false
## Karartma bitince sahne bu nedenle biter.
var _fade_reason: EndReason = EndReason.SKIPPED

# Temizlikte geri alınacaklar.
## Kahramanın görünen parçası -> eski katmanı. Doluysa model gizli.
var _hidden_hero_parts: Dictionary[VisualInstance3D, int] = {}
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
	var hero: Player = find_local_hero()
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
		_time_limit += shot.duration + shot.max_wait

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
	eye_point = null
	wait_condition = Callable()
	_eye = null
	starting.emit(sequence)
	_state = State.SHOTS
	# İlk plan kesmeyle başlıyorsa ekran karanlıktan açılır.
	if shots[0].move_time <= 0.0:
		_overlay.fade_to(1.0, 0.0)
		_overlay.fade_to(0.0, skip_fade_time)
	_start_shot(0)
	return true


## Bu bilgisayarın ayaktaki kahramanı. Ölü kahraman "players" grubunda değildir.
func find_local_hero() -> Player:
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
	_camera.cull_mask = source.cull_mask & ~HIDDEN_HERO_LAYER
	_fov = source.fov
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
			_update_fov(shot.fov, shot.fov_delay, shot.fov_time)
			if shot is CinematicLook:
				_update_look(shot as CinematicLook, delta)
			else:
				if _carrier != null:
					_to_pose = _get_shot_pose(shot)
				_move_camera(shot.move_time)
			if _is_shot_over(shot):
				_advance_shot()
		State.RETURNING:
			# Oyun kamerasının yeri her karede okunur, devrederken sıçrama olmaz.
			_to_pose = _get_game_pose()
			_update_fov(0.0, 0.0, return_time)
			_move_camera(return_time)
			if _step_time >= return_time:
				_end(EndReason.FINISHED)
		State.FADING_OUT:
			_apply_pose()
			if _step_time >= skip_fade_time:
				_end(_fade_reason)
	if not is_playing():
		return
	_update_hero_visibility()
	if _state == State.SHOTS or _state == State.RETURNING:
		_update_skip(delta)


func _start_shot(index: int) -> void:
	_shot_index = index
	_step_time = 0.0
	_wait_released = false
	_carrier = null
	_from_pose = _pose
	_from_fov = _fov
	var shot: CinematicShot = _shots[index]
	shot_started.emit(_sequence, shot)
	if not shot is CinematicLook:
		_eye = null
		_to_pose = _get_shot_pose(shot)
		if shot.start_point != null:
			_from_pose = _aim(shot.start_point.global_position, shot.look_at_point.global_position)
		_carrier = shot.carrier
		if _carrier != null:
			_from_pose = _carrier.global_transform.affine_inverse() * _from_pose
		return
	var look := shot as CinematicLook
	if _eye != null:
		_eye.set_look(look, eye_point.global_position)
		return
	_eye = CinematicEye.new()
	_eye.amount = motion_amount
	_eye.max_turn_speed = deg_to_rad(max_turn_speed)
	_eye.start(look, eye_point.global_position)


## Bekleyen planı sunucu bitirir. İstemci haberi bekler, gelmezse emniyet payıyla kendisi geçer.
func _is_shot_over(shot: CinematicShot) -> bool:
	if _step_time < shot.duration:
		return false
	if shot.max_wait <= 0.0:
		return true
	if not _is_server:
		return _wait_released or _step_time >= shot.duration + shot.max_wait + 1.0
	if wait_condition.is_valid() and not wait_condition.call() and _step_time < shot.duration + shot.max_wait:
		return false
	for peer_id: int in _ready_peers:
		_remote_release_wait.rpc_id(peer_id)
	return true


func _advance_shot() -> void:
	if _shot_index + 1 < _shots.size():
		_start_shot(_shot_index + 1)
		return
	if _pose.origin.distance_to(_get_game_pose().origin) > max_return_distance:
		_fade_out(EndReason.FINISHED)
		return
	_state = State.RETURNING
	_step_time = 0.0
	_carrier = null
	_from_pose = _pose
	_from_fov = _fov
	_overlay.hide_bars(false)


func _move_camera(move_time: float) -> void:
	var weight: float = 1.0 if move_time <= 0.0 else smoothstep(0.0, 1.0, _step_time / move_time)
	var from: Transform3D = _from_pose if _carrier == null else _carrier.global_transform * _from_pose
	_pose = from.interpolate_with(_to_pose, weight)
	_apply_pose()


## Göz planı: ilk planda kamera eski yerinden, varsa via_point'in (omuz) yanından geçerek göze iner.
func _update_look(look: CinematicLook, delta: float) -> void:
	var home: Vector3 = eye_point.global_position
	var pose: Transform3D = _eye.advance(delta, home)
	pose.origin = _pull_out_of_obstacle(home, pose.origin)
	if _step_time < look.move_time:
		var weight: float = smoothstep(0.0, 1.0, _step_time / look.move_time)
		var origin: Vector3 = _from_pose.origin.lerp(pose.origin, weight)
		if look.camera_point != null:
			var via: Vector3 = _pull_out_of_obstacle(home, look.camera_point.global_position)
			origin = _from_pose.origin.lerp(via, weight).lerp(via.lerp(pose.origin, weight), weight)
		pose = Transform3D(_from_pose.basis.slerp(pose.basis, weight), origin)
	_pose = pose
	_apply_pose()


## target 0: oyun kamerasının açısı.
func _update_fov(target: float, delay: float, time: float) -> void:
	var to: float = target if target > 0.0 else _game_camera.get_camera().fov
	var weight: float = 1.0 if time <= 0.0 else smoothstep(0.0, 1.0, (_step_time - delay) / time)
	_fov = lerpf(_from_fov, to, weight if _step_time >= delay else 0.0)
	_camera.fov = _fov


## Kamera başın içindeyken kahramanın modeli kadraja girmez.
func _update_hero_visibility() -> void:
	if not is_instance_valid(_local_hero) or hero_anchor == null:
		return
	var head: Vector3 = hero_anchor.global_position
	head.y = _pose.origin.y
	var is_inside: bool = _eye != null and _pose.origin.distance_to(head) < HERO_HIDE_DISTANCE \
			and absf(_pose.origin.y - hero_anchor.global_position.y) < 2.6
	if is_inside == _hidden_hero_parts.is_empty():
		_set_hero_hidden(is_inside)


func _set_hero_hidden(value: bool) -> void:
	if value:
		for node: Node in _local_hero.find_children("*", "VisualInstance3D", true, false):
			var part := node as VisualInstance3D
			if not part is Light3D:
				_hidden_hero_parts[part] = part.layers
				part.layers = HIDDEN_HERO_LAYER
		return
	for part: Variant in _hidden_hero_parts:
		if is_instance_valid(part):
			(part as VisualInstance3D).layers = _hidden_hero_parts[part]
	_hidden_hero_parts.clear()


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
	return _aim(eye, shot.look_at_point.global_position)


func _aim(eye: Vector3, at: Vector3) -> Transform3D:
	var direction: Vector3 = at - eye
	if direction.cross(Vector3.UP).length_squared() < 0.0001:
		return Transform3D(_pose.basis, eye)
	return Transform3D(Basis.looking_at(direction), eye)


## from ile eye arasında sabit bir engel varsa kamerayı engelin önüne alır.
func _pull_out_of_obstacle(from: Vector3, eye: Vector3) -> Vector3:
	var direction: Vector3 = from.direction_to(eye)
	var distance: float = find_obstacle(from, eye + direction * OBSTACLE_MARGIN)
	return eye if distance < 0.0 else from + direction * maxf(distance - OBSTACLE_MARGIN, 0.0)


## İki nokta arasındaki ilk sabit engelin from'a uzaklığı, engel yoksa -1. Karakterler engel sayılmaz.
func find_obstacle(from: Vector3, to: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	var exclude: Array[RID] = []
	for i: int in MAX_RAY_HITS:
		query.exclude = exclude
		var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			return -1.0
		if not hit["collider"] is CharacterBody3D:
			return from.distance_to(hit["position"])
		exclude.append(hit["rid"])
	return -1.0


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


## Her bilgisayarda çalışır: ekran kararır, sonra sahne bu nedenle biter.
func _fade_out(reason: EndReason = EndReason.SKIPPED) -> void:
	_state = State.FADING_OUT
	_fade_reason = reason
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
	var state_before: State = _state
	_state = State.IDLE
	ended.emit(_sequence, reason)

	if is_instance_valid(_game_camera):
		_game_camera.is_cinematic_locked = false
		if _game_camera.is_inside_tree():
			_game_camera.get_camera().make_current()
	for layer: Variant in _hidden_huds:
		if is_instance_valid(layer):
			(layer as CanvasLayer).show()
	_set_hero_hidden(false)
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
	_eye = null

	if reason == EndReason.LEFT_MAP:
		return
	var is_dark: bool = reason == EndReason.SKIPPED or state_before == State.FADING_OUT
	_overlay.hide_bars(is_dark or reason != EndReason.FINISHED)
	_overlay.fade_to(0.0, skip_fade_time if is_dark else 0.0)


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
func _remote_release_wait() -> void:
	_wait_released = true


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
