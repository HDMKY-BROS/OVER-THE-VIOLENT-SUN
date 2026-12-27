class_name RockfallStage
extends Node3D
## Kaya sahnesinin görüntü oyuncuları: koşan siviller ve askerler, meydandaki dövüş, üstümüze
## gelen goblinler, kayalıktaki goblinler, fıçı ve meşale (issue #169). Kaç kişi ve nerede olduğu
## sahnedeki işaretlerden okunur (rockfall_cinematic.tscn).
##
## Kadrajda kimse birden belirmesin ya da kaybolmasın diye oyuncular kamera başka yere bakarken
## doğar ve silinir. Gerçek düşmanlar da öyle gizlenir ve aynı yerde, aynı canla geri gelir.
##
## Ağ notu: hepsi her bilgisayarda yereldir, oyunun doğrusunu değiştirmez.

## İşaretin adındaki goblin türü bu meta alanından okunur.
const GOBLIN_META: StringName = &"goblin"
const DEFAULT_GOBLIN: String = "goblin"
const TORCH_SCENE: PackedScene = preload("res://assets/models/props/Torch.glb")
## Kadraj kontrolünde karakterin göğüs hizası.
const SHOUTS: PackedStringArray = ["goblin_shout_1", "goblin_shout_2", "goblin_shout_3", "goblin_shout_4"]
const CHEST: Vector3 = Vector3(0.0, 1.0, 0.0)

## Göze göre yerleşen işaretler. Önü (-Z) meydana bakar.
@export var around_eye: Node3D
## Çocukları başlangıç yerleri, onların "Dur" çocuğu duracakları yer.
@export var charging_goblins: Node3D
## Çocukları başlangıç yerleri, "Yan" çocuğu kameranın yanından geçtikleri yer.
@export var passing_civilians: Node3D
@export var passing_soldiers: Node3D
@export var duel_soldiers: Node3D
@export var duel_goblins: Node3D
## Kayalığın kenarı. Çocukların "Geri" çocuğu patlamada kaçtıkları yer, "Son" çocuğu patlamadan
## sonra geldikleri yer. İlki fitili yakar.
@export var ledge_goblins: Node3D
@export var barrel: Node3D
@export var fuse_light: OmniLight3D
@export var blast_light: OmniLight3D
@export var gate_point: Node3D

@export_group("Ayarlar")
@export_range(1.0, 12.0, 0.1, "suffix:m/s") var goblin_speed: float = 6.2
@export_range(1.0, 12.0, 0.1, "suffix:m/s") var runner_speed: float = 5.6
## Kadrajdaki düşman bundan yakınsa önü kapatmasın diye silikleşir.
@export_range(0.0, 15.0, 0.5, "suffix:m") var clear_radius: float = 4.0
## Bu mesafeye kadar olan gerçek düşmanlar kadrajdan çıkınca gizlenir.
@export_range(0.0, 80.0, 1.0, "suffix:m") var clear_view_distance: float = 45.0
## Kadrajdaki düşman bu sürede silikleşir.
@export_range(0.05, 2.0, 0.05, "suffix:s") var fade_time: float = 0.35
## Kafa kayalığa dönene kadar gizlenenler geri gelmez: dönerken kadraja girmesinler.
@export_range(0.0, 2.0, 0.05, "suffix:s") var head_turn_time: float = 0.5

var _eye: Vector3
var _exit_points: Array[Vector3] = []
var _chargers: Array[StageActor] = []
var _runners: Array[StageActor] = []
var _duel_men: Array[StageActor] = []
var _duel_foes: Array[StageActor] = []
var _ledge: Array[StageActor] = []
## Bir sonraki fırsatta (kadraj dışında) silinecekler.
var _leaving: Array[StageActor] = []
## Gizlenmek için kadrajdan çıkmayı bekleyenler.
var _waiting: Array[Node3D] = []
var _hidden: Array[Node3D] = []
var _fades: Dictionary[Node3D, Tween] = {}
var _is_active: bool = false
var _is_returning: bool = false
var _return_delay: float = 0.0
var _fuse_burning: bool = false
var _strike_left: float = 0.0
var _fuse_sound: AudioStreamPlayer3D


func _ready() -> void:
	barrel.hide()
	fuse_light.hide()
	blast_light.hide()


## eye: kameranın duracağı baş. exits: koşanların gideceği yer (kaya hattının doğusu).
func begin(eye: Vector3, exits: Array[Vector3]) -> void:
	_is_active = true
	_is_returning = false
	_eye = eye
	_exit_points = exits
	around_eye.global_position = StageActor.snap_to_ground(get_world_3d(), eye)
	_spawn_ledge()


## Kamera geçide bakarken arkada kalanlar yerlerini alır. runner_count: görüntü sivil sayısı.
func enter_plaza(runner_count: int) -> void:
	var exit_index: int = 0
	for spot: Node3D in _spots(passing_civilians).slice(0, runner_count):
		_spawn_runner(spot, HumanModel.Kind.CIVILIAN, exit_index)
		exit_index += 1
	for spot: Node3D in _spots(passing_soldiers):
		_spawn_runner(spot, HumanModel.Kind.SOLDIER, exit_index)
		exit_index += 1
	_spawn_duel()
	for spot: Node3D in _spots(charging_goblins):
		var goblin: StageActor = _add(StageActor.create_goblin(_goblin_id(spot)), spot.global_position)
		goblin.face(_eye)
		goblin.move_along(_path(goblin.global_position, (spot.get_node(^"Dur") as Node3D).global_position), goblin_speed * randf_range(0.92, 1.08))
		goblin.arrived.connect(goblin.strike)
		_chargers.append(goblin)
	# Üstümüze gelirken sırayla bağırırlar.
	for i: int in _chargers.size():
		_shout(_chargers[i], 0.5 + 0.45 * i)


func light_fuse() -> void:
	_fuse_burning = true
	fuse_light.show()
	_fuse_sound = _play_fuse()
	_shout(_ledge.back(), 0.7)


## Patlama: herkes irkilir, sonra kaçışır ya da geri çekilir.
func blast() -> void:
	_fuse_burning = false
	_stop_fuse_sound()
	fuse_light.hide()
	barrel.hide()
	blast_light.show()
	var flash: Tween = blast_light.create_tween()
	flash.tween_property(blast_light, "light_energy", 0.0, 0.7).from(24.0).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	flash.tween_callback(blast_light.hide)

	var from: Vector3 = barrel.global_position
	for goblin: StageActor in _chargers + _duel_foes:
		goblin.startle(randf_range(0.35, 1.0), from)
		var away: Vector3 = goblin.global_position - _eye
		away.y = 0.0
		away = away.normalized().rotated(Vector3.UP, randf_range(-0.6, 0.6)) * randf_range(16.0, 24.0)
		goblin.move_along(_path(goblin.global_position, goblin.global_position + away), goblin_speed * randf_range(0.95, 1.2))
	for i: int in mini(_chargers.size(), 3):
		_shout(_chargers[i], 0.35 + 0.2 * i, 1.35)
	for man: StageActor in _duel_men:
		man.startle(randf_range(0.9, 1.4), from)
		var back: Vector3 = man.global_position.direction_to(gate_point.global_position) * randf_range(2.0, 3.5)
		man.move_along(_path(man.global_position, man.global_position + back), 2.2)
	for i: int in _ledge.size():
		var spot: Node3D = _spots(ledge_goblins)[i]
		_ledge[i].startle(randf_range(0.0, 0.15), from)
		_ledge[i].move_along(PackedVector3Array([(spot.get_node(^"Geri") as Node3D).global_position]), 6.5)


## Goblinler kenara geri gelir ve aşağı bakar.
func return_to_ledge() -> void:
	for i: int in _ledge.size():
		var spot: Node3D = _spots(ledge_goblins)[i]
		# Kenarın bir kısmı koptu: "Son" işareti olan, oyuğun yanındaki sağlam yere gelir.
		var place: Node3D = spot.get_node_or_null(^"Son") as Node3D
		_ledge[i].move_along(PackedVector3Array([(place if place != null else spot).global_position]), 3.0 + 0.4 * i)
		_ledge[i].face(_eye)
		_shout(_ledge[i], 1.6 + 0.4 * i)
	_strike_left = 2.0


## Kamera yukarı bakarken yerdekiler toplanır, gerçek düşmanlar geri gelir.
func leave_plaza() -> void:
	_leaving.append_array(_chargers + _runners + _duel_foes + _duel_men)
	_chargers.clear()
	_runners.clear()
	_duel_foes.clear()
	_duel_men.clear()


## Sahne bitti: görüntü oyuncuları silinir, gerçek düşmanlar olduğu yerde ve canda görünür.
func clear() -> void:
	_is_active = false
	_stop_fuse_sound()
	for actor: StageActor in _chargers + _runners + _duel_men + _duel_foes + _ledge + _leaving:
		if is_instance_valid(actor):
			actor.queue_free()
	for list: Array[StageActor] in [_chargers, _runners, _duel_men, _duel_foes, _ledge, _leaving]:
		list.clear()
	for enemy: Variant in _hidden:
		if is_instance_valid(enemy):
			_restore(enemy as Node3D)
	_hidden.clear()
	_waiting.clear()
	_fades.clear()
	_fuse_burning = false
	for node: Node3D in [barrel, fuse_light, blast_light]:
		if is_instance_valid(node):
			node.hide()


# --- Gerçek düşmanlar ---

## Çevredeki gerçek düşmanları gizler: yanlarında sahne goblinleri koşarken donuk durmasınlar.
## Her biri kadrajdan çıktığı anda kaybolur (_process).
func hide_real_ones() -> void:
	for node: Node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy != null and enemy.global_position.distance_to(_eye) < clear_view_distance:
			_waiting.append(enemy)
	# Kahramanın arkasında bekleyen (henüz kurtarılmamış) siviller de önü kapatmasın.
	for node: Node in get_tree().get_nodes_in_group(&"civilians"):
		var civilian := node as Civilian
		if civilian != null and civilian.get_state() != Civilian.State.RESCUED and civilian.global_position.distance_to(_eye) < clear_radius * 2.0:
			_waiting.append(civilian)


## Kamera göze indi: hâlâ kadrajda olup önünü kapatacak kadar yakın olanlar silikleşir.
func fade_blockers() -> void:
	var still_waiting: Array[Node3D] = []
	for node: Variant in _waiting:
		if not is_instance_valid(node):
			continue
		if (node as Node3D).global_position.distance_to(_eye) < clear_radius:
			_hidden.append(node)
			_fade_out(node as Node3D)
		else:
			still_waiting.append(node)
	_waiting = still_waiting


func _hide_waiting() -> void:
	var still_waiting: Array[Node3D] = []
	for node: Variant in _waiting:
		if not is_instance_valid(node):
			continue
		if _is_in_frame(node as Node3D):
			still_waiting.append(node)
		else:
			_hidden.append(node)
			(node as Node3D).hide()
	_waiting = still_waiting


## Kamera yukarı bakıyor: gizlenenler kadrajdan çıktıkları anda geri gelir (_process).
## Kalan olursa sahne bitince görünür (clear).
func return_hidden() -> void:
	_waiting.clear()
	_is_returning = true
	_return_delay = head_turn_time


func _return_hidden_out_of_frame() -> void:
	var still_hidden: Array[Node3D] = []
	for node: Variant in _hidden:
		if not is_instance_valid(node):
			continue
		if _is_in_frame(node as Node3D):
			still_hidden.append(node)
		else:
			_restore(node as Node3D)
	_hidden = still_hidden


func _restore(node: Node3D) -> void:
	if _fades.has(node):
		_fades[node].kill()
		_fades.erase(node)
	_set_fade(0.0, node)
	node.show()


func _fade_out(node: Node3D) -> void:
	if _fades.has(node):
		_fades[node].kill()
	var tween: Tween = node.create_tween()
	_fades[node] = tween
	tween.tween_method(_set_fade.bind(node), 0.0, 1.0, fade_time)
	tween.tween_callback(node.hide)


func _set_fade(value: float, node: Node3D) -> void:
	for part: Node in node.find_children("*", "GeometryInstance3D", true, false):
		(part as GeometryInstance3D).transparency = value


# --- Sesler ---

## Goblin bir süre sonra bağırır. pitch: 1'den büyük korkmuş gibi tiz.
func _shout(goblin: StageActor, delay: float, pitch: float = 1.0) -> void:
	var tween: Tween = goblin.create_tween()
	tween.tween_interval(delay)
	tween.tween_callback(func() -> void: AudioManager.play_sfx_at(goblin, SHOUTS[randi() % SHOUTS.size()], goblin.global_position + CHEST, -3.0, pitch))


## Fitil sesi kısa, yandığı sürece tekrar eder.
func _play_fuse() -> AudioStreamPlayer3D:
	var sound: AudioStreamPlayer3D = AudioManager.play_sfx_at(self, "fuse", fuse_light.global_position, 6.0, 1.0, 26.0)
	if sound != null:
		sound.finished.disconnect(sound.queue_free)
		sound.finished.connect(sound.play)
	return sound


func _stop_fuse_sound() -> void:
	if is_instance_valid(_fuse_sound):
		_fuse_sound.queue_free()
	_fuse_sound = null


# --- Oyuncular ---

func _process(delta: float) -> void:
	if not _is_active:
		return
	_hide_waiting()
	_return_delay -= delta
	if _is_returning and _return_delay <= 0.0:
		_return_hidden_out_of_frame()
	for actor: StageActor in _leaving.duplicate():
		if not _is_in_frame(actor):
			_leaving.erase(actor)
			actor.queue_free()
	if _fuse_burning:
		fuse_light.light_energy = randf_range(2.0, 5.0)
	# Fitili yakan goblin meşaleyi fıçıya uzatır, diğerleri kenarda coşar.
	_strike_left -= delta
	if _strike_left <= 0.0 and not _ledge.is_empty():
		_strike_left = randf_range(0.35, 0.7)
		var who: StageActor = _ledge[0] if _fuse_burning and randf() < 0.5 else _ledge.pick_random()
		if not who.is_moving():
			who.strike()


func _spawn_ledge() -> void:
	barrel.show()
	for spot: Node3D in _spots(ledge_goblins):
		var goblin: StageActor = _add(StageActor.create_goblin(_goblin_id(spot)), spot.global_position)
		goblin.face(barrel.global_position if _ledge.is_empty() else _eye)
		_ledge.append(goblin)
	var torch := TORCH_SCENE.instantiate() as Node3D
	_ledge[0].add_child(torch)
	torch.position = Vector3(0.45, 0.75, -0.35)
	torch.rotation_degrees.x = -25.0
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.6, 0.25)
	glow.light_energy = 3.0
	glow.omni_range = 7.0
	torch.add_child(glow)
	glow.position.y = 0.8


func _spawn_runner(spot: Node3D, kind: HumanModel.Kind, index: int) -> void:
	var runner: StageActor = _add(StageActor.create_human(kind, String(spot.name)), spot.global_position)
	var beside: Vector3 = (spot.get_node(^"Yan") as Node3D).global_position
	var path: PackedVector3Array = _path(runner.global_position, beside)
	path.append_array(_path(beside, _exit_points[index % _exit_points.size()]))
	runner.move_along(path, runner_speed * randf_range(0.93, 1.1))
	runner.face(gate_point.global_position)
	_runners.append(runner)


func _spawn_duel() -> void:
	for spot: Node3D in _spots(duel_soldiers):
		_duel_men.append(_add(StageActor.create_human(HumanModel.Kind.SOLDIER, String(spot.name)), spot.global_position))
	for spot: Node3D in _spots(duel_goblins):
		_duel_foes.append(_add(StageActor.create_goblin(_goblin_id(spot)), spot.global_position))
	for i: int in _duel_foes.size():
		_duel_foes[i].fight(_duel_men[i % _duel_men.size()], randf_range(0.1, 0.8))
	for i: int in _duel_men.size():
		_duel_men[i].fight(_duel_foes[i], randf_range(0.0, 0.5))


func _add(actor: StageActor, at: Vector3) -> StageActor:
	add_child(actor)
	actor.global_position = StageActor.snap_to_ground(get_world_3d(), at)
	return actor


func _spots(root: Node3D) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for child: Node in root.get_children():
		if child is Node3D:
			out.append(child as Node3D)
	return out


func _goblin_id(spot: Node3D) -> String:
	return spot.get_meta(GOBLIN_META, DEFAULT_GOBLIN)


## Yol navmesh'ten gelir: ağaç ve kayaların içinden geçmezler.
func _path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var path: PackedVector3Array = NavigationServer3D.map_get_path(get_world_3d().navigation_map, from, to, true)
	return path if not path.is_empty() else PackedVector3Array([to])


func _is_in_frame(node: Node3D) -> bool:
	var camera: Camera3D = get_viewport().get_camera_3d()
	return camera != null and camera.is_position_in_frustum(node.global_position + CHEST)
