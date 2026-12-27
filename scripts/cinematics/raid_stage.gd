class_name RaidStage
extends Node3D
## Kervan baskınının görüntü oyuncuları (issue #170): goblinler, okçular, askerler, siviller, konuşan
## asker, Solarion ve iki at. Kim nereden çıkar, nereye gider: raid_cinematic.tscn'deki işaretler.
##
## Bir işaret başlangıç yeridir, çocukları sırayla geçtiği yerlerdir. Meta alanları:
##   tur    goblin türü (EnemyVisualBuilder) ya da "asker", "sivil"
##   gec    baskın başladıktan kaç saniye sonra koşar
##   hiz    m/s
##   son    varınca: "dovus" (rakip: hangi işaret), "ok" (ok atar), "ol" (düşer), "kork" (eğilir)
##   gidis  askerler ve siviller: çekilme başladıktan kaç saniye sonra yola çıkar. Yoksa gitmez.
##
## Ağ notu: hepsi her bilgisayarda yereldir, gruba, sayaca ve ödüle karışmaz.

const HUMANS: Dictionary[String, HumanModel.Kind] = {"asker": HumanModel.Kind.SOLDIER, "sivil": HumanModel.Kind.CIVILIAN}
const CHEST: Vector3 = Vector3(0.0, 1.1, 0.0)
const ARROW_SPEED: float = 26.0
## Çekilen goblinler çıktıkları yerin bu kadar gerisine koşar, oyun kamerasından da çıkar (m).
const FALL_BACK_EXTRA: float = 14.0
## Çekilenler en geç bu kadar sonra silinir (s).
const MAX_LEAVE_TIME: float = 20.0

@export var goblins: Node3D
@export var people: Node3D
## Sahne bitince yerlerini gerçek goblinler alır. Tek çocukları duracakları yerdir. Bu yer kahramana
## sivillerden yakın olmalı: goblin en yakındakine saldırır.
@export var first_fight: Node3D
## Konuşan asker. Çocuğu konuşurken durduğu yer.
@export var speaker_spot: Node3D
@export var solarion_spot: Node3D
## Solarion'un koştuğu orman.
@export var solarion_exit: Node3D
@export var cart_horse_spot: Node3D
@export var far_horse_spot: Node3D
## Çekilenlerin gittiği yer (köprü yönü).
@export var retreat_exit: Node3D
## Halatı kesen goblin (goblins altında).
@export var cutter: Node3D
## Gizlenen gerçek düşmanlar bu mesafededir.
@export_range(0.0, 100.0, 1.0, "suffix:m") var hide_enemies_within: float = 60.0
## Bu mesafedeki gerçek siviller eğilip korkar.
@export_range(0.0, 40.0, 1.0, "suffix:m") var cower_within: float = 16.0

var speaker: StageActor
var solarion: StageActor

var _actors: Dictionary[Node3D, StageActor] = {}
## Kadrajdan çıkınca silinecekler.
var _leaving: Array[StageActor] = []
var _leave_left: float = 0.0
var _shooters: Dictionary[StageActor, float] = {}
var _idlers: Dictionary[StageActor, float] = {}
## Eğilen gerçek siviller ve görüntü siviller -> sıradaki eğilmeye kalan süre.
var _cowering: Dictionary[Node, float] = {}
var _hidden: Array[Node3D] = []
var _tweens: Array[Tween] = []
var _arrows: Array[Node3D] = []
var _horses: Array[StageActor] = []
var _is_active: bool = false


## Herkes başlangıç yerine konur. center: sahnenin ortası.
func begin(center: Vector3) -> void:
	clear()
	_is_active = true
	for root: Node3D in [goblins, people, first_fight]:
		for spot: Node3D in _spots(root):
			_actors[spot] = _add(_create(spot), spot)
	speaker = _add(StageActor.create_human(HumanModel.Kind.SOLDIER, "KonusanAsker"), speaker_spot)
	solarion = _add(StageActor.create_hero(HeroCatalog.create_solarion()), solarion_spot)
	solarion.hide()
	_horses.append(_add(StageActor.create_horse(Color(0.85, 0.72, 0.6)), cart_horse_spot))
	_horses.append(_add(StageActor.create_horse(Color(0.45, 0.4, 0.38)), far_horse_spot))
	for node: Node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy != null and enemy.visible and enemy.global_position.distance_to(center) < hide_enemies_within:
			enemy.hide()
			_hidden.append(enemy)
	for node: Node in get_tree().get_nodes_in_group(&"civilians"):
		if (node as Node3D).global_position.distance_to(center) < cower_within:
			_cowering[node] = randf_range(0.0, 1.5)


## Gerçek üç goblinin ortaya çıkacağı yerler.
func get_first_fight_spots() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for spot: Node3D in _spots(first_fight):
		out.append(spot.get_child(0) as Node3D)
	return out


func cut_rope() -> void:
	_actors[cutter].strike()


func get_horse_position() -> Vector3:
	return _horses[0].global_position if not _horses.is_empty() else cart_horse_spot.global_position


## Kütük çarptı: koşumdaki at irkilir, sonra kaçar.
func scare_horse(from: Vector3) -> void:
	_horses[0].startle(0.3, from)
	_horses[0].strike()
	_later(0.3, _run_away.bind(_horses[0], cart_horse_spot, 9.5))


## Goblinler ağaçlardan fırlar, askerler karşılar, siviller kaçışır.
func raid() -> void:
	for root: Node3D in [goblins, people]:
		for spot: Node3D in _spots(root):
			_later(spot.get_meta(&"gec", 0.0), _enter.bind(spot))
	_later(4.0, _run_away.bind(_horses[1], far_horse_spot, 8.5))


## Solarion kasadan yanımıza atlar.
func drop_solarion(from: Vector3, time: float) -> void:
	solarion.show()
	var to: Vector3 = solarion_spot.global_position
	var hop: Callable = func(weight: float) -> void:
		solarion.global_position = from.lerp(to, weight) + Vector3.UP * sin(weight * PI) * 0.35
	_track(create_tween()).tween_method(hop, 0.0, 1.0, time)


func bring_speaker() -> void:
	speaker.move_along(_path(speaker.global_position, speaker_spot.get_child(0).global_position), 5.8)


## Konuşurken point'e bakar, nefes nefesedir. Bir an arkasına (behind) döner.
func let_speaker_talk(point: Vector3, behind: Vector3) -> void:
	speaker.face(point)
	speaker.pant(2.6)
	for delay: float in [3.3, 6.9]:
		_later(delay, speaker.face.bind(behind))
		_later(delay + 0.85, speaker.face.bind(point))


## Askerler ve siviller köprü yönüne koşar, goblinler ağaçlara çekilir.
func retreat() -> void:
	speaker.pant(1.0)
	_later(0.2, _leave.bind(speaker, 4.6))
	for spot: Node3D in _spots(people):
		if spot.has_meta(&"gidis"):
			_later(spot.get_meta(&"gidis"), _leave.bind(_actors[spot], spot.get_meta(&"gidis_hizi", 4.2)))
	_leave_left = MAX_LEAVE_TIME
	for spot: Node3D in _spots(goblins):
		_later(randf_range(0.2, 1.7), _fall_back.bind(spot))


func bring_first_fight() -> void:
	for spot: Node3D in _spots(first_fight):
		_later(spot.get_meta(&"gec", 0.0), _enter.bind(spot))


func send_solarion_off() -> void:
	solarion.move_along(_path(solarion.global_position, solarion_exit.global_position), 5.6)


## Kontrol oyuncuya dönüyor. keep_leaving: yolda uzaklaşanlar kadrajdan çıkana kadar kalır.
func clear(keep_leaving: bool = false) -> void:
	for tween: Tween in _tweens:
		tween.kill()
	_tweens.clear()
	for actor: Variant in _actors.values() + _horses + [speaker, solarion]:
		if is_instance_valid(actor) and not (keep_leaving and actor in _leaving):
			_leaving.erase(actor)
			(actor as Node).queue_free()
	for arrow: Node3D in _arrows:
		arrow.queue_free()
	for enemy: Variant in _hidden:
		if is_instance_valid(enemy):
			(enemy as Node3D).show()
	_actors.clear()
	_horses.clear()
	_arrows.clear()
	_hidden.clear()
	_shooters.clear()
	_idlers.clear()
	_cowering.clear()
	speaker = null
	solarion = null
	_is_active = false


# --- Hareket ---

func _process(delta: float) -> void:
	if not _leaving.is_empty():
		_leave_left -= delta
		for actor: StageActor in _leaving.duplicate():
			if _leave_left <= 0.0 or (not _is_active and not _is_in_frame(actor)):
				_leaving.erase(actor)
				actor.queue_free()
	if not _is_active:
		return
	for archer: StageActor in _shooters:
		_shooters[archer] -= delta
		if _shooters[archer] <= 0.0 and not archer.is_moving():
			_shooters[archer] = randf_range(1.3, 2.4)
			_shoot(archer, _pick_target())
	for goblin: StageActor in _idlers:
		_idlers[goblin] -= delta
		if _idlers[goblin] <= 0.0 and not goblin.is_moving():
			_idlers[goblin] = randf_range(0.8, 1.7)
			goblin.strike()
	for node: Variant in _cowering:
		if not is_instance_valid(node):
			continue
		_cowering[node] -= delta
		if _cowering[node] <= 0.0:
			var time: float = randf_range(2.0, 3.2)
			_cowering[node] = time + randf_range(0.0, 0.5)
			if node is StageActor:
				(node as StageActor).cower(time)
			else:
				((node as Node).get_node(^"Model") as HumanModel).play_action(HumanModel.DUCK_CLIP, HumanModel.DUCK_LENGTH / time)


func _enter(spot: Node3D) -> void:
	var actor: StageActor = _actors[spot]
	var path := PackedVector3Array()
	var from: Vector3 = actor.global_position
	for point: Node3D in _spots(spot):
		path.append_array(_path(from, point.global_position))
		from = point.global_position
	actor.arrived.connect(_on_arrived.bind(spot), CONNECT_ONE_SHOT)
	if path.is_empty():
		_on_arrived(spot)
	else:
		actor.move_along(path, spot.get_meta(&"hiz", 5.5))


func _on_arrived(spot: Node3D) -> void:
	var actor: StageActor = _actors.get(spot)
	if actor == null:
		return
	match String(spot.get_meta(&"son", "")):
		"dovus":
			var foe: StageActor = _actors.get(people.get_node(spot.get_meta(&"rakip") as String) as Node3D)
			actor.fight(foe, randf_range(0.0, 0.4))
			foe.stop()
			foe.fight(actor, randf_range(0.3, 0.8))
		"ok":
			actor.face(people.global_position)
			_shooters[actor] = randf_range(0.1, 0.8)
		"ol":
			actor.die()
		"kork":
			_cowering[actor] = 0.0
		_:
			if actor.is_goblin():
				actor.face(speaker_spot.get_child(0).global_position)
				_idlers[actor] = randf_range(0.2, 1.0)


func _leave(actor: StageActor, speed: float) -> void:
	_cowering.erase(actor)
	actor.move_along(_path(actor.global_position, retreat_exit.global_position), speed * randf_range(0.95, 1.05))
	_leaving.append(actor)


func _fall_back(spot: Node3D) -> void:
	var goblin: StageActor = _actors[spot]
	_shooters.erase(goblin)
	_idlers.erase(goblin)
	var back: Vector3 = speaker_spot.global_position.direction_to(spot.global_position) * FALL_BACK_EXTRA
	goblin.move_along(_path(goblin.global_position, spot.global_position + back), randf_range(5.0, 6.4))


## İşaretin çocuklarından geçerek uzaklaşır, yolun sonunda gizlenir.
func _run_away(horse: StageActor, spot: Node3D, speed: float) -> void:
	var path := PackedVector3Array()
	for point: Node3D in _spots(spot):
		path.append(point.global_position)
	horse.arrived.connect(horse.hide, CONNECT_ONE_SHOT)
	horse.move_along(path, speed)


# --- Oklar ---

## Okların düştüğü yer: dövüşenlerin ya da kaçanların yanı.
func _pick_target() -> Vector3:
	var spots: Array[Node3D] = _spots(people)
	var near: StageActor = _actors[spots.pick_random()]
	return near.global_position + Vector3(randf_range(-1.6, 1.6), 0.0, randf_range(-1.6, 1.6))


func _shoot(archer: StageActor, target: Vector3) -> void:
	archer.face(target)
	archer.strike()
	_later(0.3, _fly_arrow.bind(archer, target))


func _fly_arrow(archer: StageActor, target: Vector3) -> void:
	var arrow := ArrowModel.new()
	arrow.length = 0.9
	arrow.shaft_radius = 0.016
	arrow.shaft_color = Color(0.3, 0.2, 0.12)
	arrow.head_color = Color(0.35, 0.33, 0.3)
	arrow.fletching_color = Color(0.7, 0.62, 0.45)
	arrow.glow = 0.0
	add_child(arrow)
	_arrows.append(arrow)
	var from: Vector3 = archer.global_position + CHEST
	var to: Vector3 = StageActor.snap_to_ground(get_world_3d(), target)
	var time: float = from.distance_to(to) / ARROW_SPEED
	var height: float = from.distance_to(to) * 0.09
	var last: Array[Vector3] = [from]
	var fly: Callable = func(weight: float) -> void:
		var at: Vector3 = from.lerp(to, weight) + Vector3.UP * sin(weight * PI) * height
		if at.distance_squared_to(last[0]) > 0.0001:
			arrow.look_at_from_position(at, at + (at - last[0]))
		last[0] = at
	AudioManager.play_sfx_at(self, "swing", from, -8.0, 1.5)
	var tween: Tween = _track(create_tween())
	tween.tween_method(fly, 0.0, 1.0, time)
	tween.tween_callback(func() -> void: AudioManager.play_sfx_at(self, "melee_hit", to, -12.0, 1.5))


# --- Yardımcılar ---

func _create(spot: Node3D) -> StageActor:
	var kind: String = spot.get_meta(&"tur", "goblin")
	if HUMANS.has(kind):
		return StageActor.create_human(HUMANS[kind], String(spot.name))
	return StageActor.create_goblin(kind)


func _add(actor: StageActor, spot: Node3D) -> StageActor:
	add_child(actor)
	actor.global_position = StageActor.snap_to_ground(get_world_3d(), spot.global_position)
	# HumanModel'in önü +Z, StylizedRig'in önü -Z. İşaretin önü -Z.
	actor.global_rotation.y = spot.global_rotation.y + (0.0 if actor.has_node(^"EnemyRig") or actor.has_node(^"HeroVisuals") else PI)
	actor.face(actor.global_position - spot.global_basis.z * 5.0)
	return actor


func _later(delay: float, action: Callable) -> void:
	var tween: Tween = _track(create_tween())
	tween.tween_interval(maxf(delay, 0.01))
	tween.tween_callback(action)


func _track(tween: Tween) -> Tween:
	_tweens.append(tween)
	return tween


func _spots(root: Node3D) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for child: Node in root.get_children():
		if child is Node3D:
			out.append(child as Node3D)
	return out


## Yol navmesh'ten gelir: ağaç, araba ve kayaların içinden geçmezler.
func _path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var path: PackedVector3Array = NavigationServer3D.map_get_path(get_world_3d().navigation_map, from, to, true)
	return path if not path.is_empty() else PackedVector3Array([to])


func _is_in_frame(node: Node3D) -> bool:
	var camera: Camera3D = get_viewport().get_camera_3d()
	return camera != null and camera.is_position_in_frustum(node.global_position + CHEST)
