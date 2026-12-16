class_name CivilianManager
extends Node3D
## Görev 1 "Sivilleri kurtar" için sivil yöneticisi (issue #71).
##
## - CivilianSpots altındaki her işarette (Marker3D) "civilian_count" metadata'sı kadar sivil doğurur.
##   Kişi sayısı işaretin Inspector'ında Metadata > civilian_count ile ayarlanır. Toplam buradan hesaplanır.
## - Kurtarılan ve ölen sivilleri sayar, ekrana "Kurtarılan X/Y · Ölen Z/10" yazar.
## - Ölen sayısı death_limit'i aşarsa görev başarısız olur; herkesin hesabı kapanınca
##   (kurtarılan + ölen = toplam) "Siviller güvende" yazar ve civilians_done sinyalini verir.
## - Debug sürümde K tuşu en yakın sivile hasar verir (sadece test için).
##
## Ağ notu: sivillerin doğması, hareketi ve sayaç sadece sunucuda hesaplanır
## (multiplayer.is_server()). Siviller MultiplayerSpawner + NetSync ile, sayaç RPC ile
## istemcilere gider. İstemci sadece gösterir. Tek oyunculu modda host istemcisizdir.

enum Result { IN_PROGRESS, FAILED, SUCCESS }

## Bütün siviller kurtarıldı ya da öldü ve görev başarısız olmadı (her bilgisayarda yayılır).
signal civilians_done
## Ölen sayısı sınırı aştı (her bilgisayarda yayılır).
signal mission_failed
## Sayaç değişti (her bilgisayarda yayılır).
signal counts_changed(rescued: int, total: int, dead: int, death_limit: int)

const CIVILIAN_SCENE_PATH: String = "res://scenes/civilians/civilian.tscn"
const SPOT_COUNT_META: StringName = &"civilian_count"
## Debug test tuşu: en yakın sivile verilen hasar (sivilin canı 100, iki basışta ölür).
const DEBUG_DAMAGE_KEY: Key = KEY_K
const DEBUG_DAMAGE: int = 50

## Sivil işaretlerinin kabı (bridge_01'de CivilianSpots).
@export var spots_root: Node3D
## Güvenli bölgenin merkezi: J geçidinin ağzı (bridge_01'de MapMarkers/SafeZone).
@export var safe_zone: Node3D
@export_range(2.0, 40.0, 0.5, "suffix:m") var safe_zone_radius: float = 12.0
## Kurtarılan sivillerin yürüyüp bekleyeceği toplanma noktası. Kaya hattının (RockfallTrigger)
## doğusunda olmalı, kurtarılan hiçbir sivil kaya hattının batısında beklemesin
## (bridge_01'de MapMarkers/CivilianRallyPoint).
@export var rescue_point: Node3D
## Ölüm sınırı: bu sayıdan FAZLA sivil ölürse görev başarısız. Tek ayar yeri burası.
@export_range(0, 100, 1) var death_limit: int = 10

var total: int = 0
var rescued_count: int = 0
var dead_count: int = 0
var result: Result = Result.IN_PROGRESS

var _container: Node3D
var _spawner: MultiplayerSpawner
var _ready_peers: Array[int] = []

@onready var _counter: CivilianCounter = $CivilianCounter


func _ready() -> void:
	total = _count_from_spots()
	_container = Node3D.new()
	_container.name = "Civilians"
	add_child(_container)

	_spawner = MultiplayerSpawner.new()
	_spawner.name = "CivilianSpawner"
	_spawner.add_spawnable_scene(CIVILIAN_SCENE_PATH)
	add_child(_spawner)
	_spawner.spawn_path = _spawner.get_path_to(_container)

	if multiplayer.is_server():
		_spawn_all()
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	else:
		# İstemci: haritayı yükledim, sivilleri ve sayacı gönder.
		_client_ready.rpc_id(1)
	_refresh_hud()


## Her işaretin "civilian_count" değerini toplar.
func _count_from_spots() -> int:
	var sum: int = 0
	if spots_root == null:
		push_warning("CivilianManager: spots_root atanmamış, sivil doğmayacak.")
		return 0
	for spot: Node in spots_root.get_children():
		if not spot is Node3D:
			continue
		if not spot.has_meta(SPOT_COUNT_META):
			push_warning("CivilianManager: %s işaretinde civilian_count yok, 0 sayıldı." % spot.name)
			continue
		sum += maxi(int(spot.get_meta(SPOT_COUNT_META)), 0)
	return sum


## Sunucuda çalışır: her işaretin etrafına o işaretin sayısı kadar sivil koyar.
func _spawn_all() -> void:
	if spots_root == null:
		return
	var scene := load(CIVILIAN_SCENE_PATH) as PackedScene
	for spot: Node in spots_root.get_children():
		var spot_3d := spot as Node3D
		if spot_3d == null or not spot_3d.has_meta(SPOT_COUNT_META):
			continue
		var count: int = maxi(int(spot_3d.get_meta(SPOT_COUNT_META)), 0)
		for i: int in count:
			var civ := scene.instantiate() as Civilian
			civ.name = "%s_%d" % [spot_3d.name, i]
			civ.spot_id = spot_3d.name
			# Grup, işaretin etrafında küçük bir halka halinde saklanır.
			var angle: float = TAU * float(i) / float(maxi(count, 1))
			var radius: float = 0.0 if count == 1 else 1.4 + 0.3 * float(i % 2)
			civ.position = to_local(spot_3d.global_position) + Vector3(cos(angle) * radius, 0.3, sin(angle) * radius)
			civ.safe_zone_radius = safe_zone_radius
			if safe_zone != null:
				civ.safe_zone_center = safe_zone.global_position
			civ.rescue_stand_point = _rescue_stand_point(_container.get_child_count())
			civ.state_changed.connect(_on_civilian_state_changed)
			_container.add_child(civ, true)
			for peer_id: int in _ready_peers:
				civ.set_net_visible_for(peer_id, true)


## Kurtarılanlar toplanma noktasında küçük bir ızgarada dursun, üst üste binmesin.
func _rescue_stand_point(index: int) -> Vector3:
	var center: Vector3 = rescue_point.global_position if rescue_point != null else (safe_zone.global_position if safe_zone != null else global_position)
	var col: int = index % 5
	var row: int = index / 5
	return center + Vector3((col - 2) * 1.4, 0.0, (row - 2) * 1.4)


## Sunucuda çalışır: bir sivil harekete geçince aynı işaretteki grup da peşine takılır.
func _on_civilian_state_changed(civ: Civilian, new_state: Civilian.State) -> void:
	if not multiplayer.is_server():
		return
	if new_state == Civilian.State.FOLLOWING:
		for other: Node in _container.get_children():
			var c := other as Civilian
			if c != null and c != civ and c.spot_id == civ.spot_id and c.get_state() == Civilian.State.HIDING:
				c.start_following()
	_recount()


## Sunucuda çalışır: sayacı ve sonucu yeniden hesaplar, istemcilere gönderir.
func _recount() -> void:
	var rescued: int = 0
	var dead: int = 0
	for node: Node in _container.get_children():
		var c := node as Civilian
		if c == null:
			continue
		match c.get_state():
			Civilian.State.RESCUED:
				rescued += 1
			Civilian.State.DEAD:
				dead += 1
	var new_result: Result = result
	if result == Result.IN_PROGRESS:
		if dead > death_limit:
			new_result = Result.FAILED
		elif rescued + dead >= total and total > 0:
			new_result = Result.SUCCESS
	_apply_counts(rescued, dead, total, death_limit, new_result)
	for peer_id: int in _ready_peers:
		_sync_counts.rpc_id(peer_id, rescued, dead, total, death_limit, new_result)


## Her bilgisayarda çalışır: sayıları yazar, sonuç ilk kez değiştiyse sinyali verir.
func _apply_counts(rescued: int, dead: int, new_total: int, limit: int, new_result: int) -> void:
	var old_result: Result = result
	rescued_count = rescued
	dead_count = dead
	total = new_total
	death_limit = limit
	result = new_result as Result
	_refresh_hud()
	counts_changed.emit(rescued_count, total, dead_count, death_limit)
	if old_result == Result.IN_PROGRESS:
		if result == Result.FAILED:
			mission_failed.emit()
		elif result == Result.SUCCESS:
			civilians_done.emit()


func _refresh_hud() -> void:
	if _counter != null:
		_counter.show_counts(rescued_count, total, dead_count, death_limit, result)


## İstemcide çalışır: sunucunun sayacı geldi. Sadece sunucudan (peer 1) kabul edilir.
@rpc("authority", "call_remote", "reliable")
func _sync_counts(rescued: int, dead: int, new_total: int, limit: int, new_result: int) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	_apply_counts(rescued, dead, new_total, limit, new_result)


## Sunucuda çalışır: istemci haritayı yükledi. Sivilleri ona açar ve sayacı gönderir.
@rpc("any_peer", "call_remote", "reliable")
func _client_ready() -> void:
	if not multiplayer.is_server():
		return
	var peer_id: int = multiplayer.get_remote_sender_id()
	if peer_id in _ready_peers:
		return
	_ready_peers.append(peer_id)
	for node: Node in _container.get_children():
		var c := node as Civilian
		if c != null:
			c.set_net_visible_for(peer_id, true)
	_sync_counts.rpc_id(peer_id, rescued_count, dead_count, total, death_limit, result)


func _on_peer_disconnected(peer_id: int) -> void:
	_ready_peers.erase(peer_id)


# --- Debug test tuşu (sadece debug sürümde) ---

## Yerelde çalışır: K tuşu. Debug sürüm değilse hiçbir şey yapmaz.
func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build():
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.keycode != DEBUG_DAMAGE_KEY:
		return
	get_viewport().set_input_as_handled()
	if multiplayer.is_server():
		_damage_nearest_civilian(multiplayer.get_unique_id())
	else:
		_debug_damage_request.rpc_id(1)


## Sunucuda çalışır: istemcinin debug isteği. Sunucu da debug sürüm değilse yok sayılır.
@rpc("any_peer", "call_remote", "reliable")
func _debug_damage_request() -> void:
	if not multiplayer.is_server() or not OS.is_debug_build():
		return
	_damage_nearest_civilian(multiplayer.get_remote_sender_id())


## Sunucuda çalışır: isteyen oyuncunun kahramanına en yakın (kurtarılmamış, yaşayan) sivile hasar verir.
func _damage_nearest_civilian(peer_id: int) -> void:
	var origin_node: Node3D = null
	for node: Node in get_tree().get_nodes_in_group("players"):
		var p := node as Node3D
		if p == null:
			continue
		if origin_node == null or p.get_multiplayer_authority() == peer_id:
			origin_node = p
			if p.get_multiplayer_authority() == peer_id:
				break
	if origin_node == null:
		return
	var best: Civilian = null
	var best_d: float = INF
	for node: Node in _container.get_children():
		var c := node as Civilian
		if c == null or c.get_state() == Civilian.State.DEAD or c.get_state() == Civilian.State.RESCUED:
			continue
		var d: float = c.global_position.distance_squared_to(origin_node.global_position)
		if d < best_d:
			best_d = d
			best = c
	if best != null:
		best.take_damage(DEBUG_DAMAGE, true)
