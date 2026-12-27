class_name RaidStage
extends Node3D
## Kervan baskınının görüntü oyuncuları (issue #170): goblinler, okçular, askerler, siviller, konuşan
## asker, Solarion ve arabaların atları. Kim nereden çıkar, nereye gider: raid_cinematic.tscn'deki işaretler.
##
## Bir işaret başlangıç yeridir, çocukları sırayla geçtiği yerlerdir. Meta alanları:
##   tur    goblin türü (EnemyVisualBuilder) ya da "asker", "sivil"
##   gec    baskın başladıktan kaç saniye sonra koşar
##   hiz    m/s
##   son    varınca: "dovus" (rakip: hangi işaret), "ok" (ok atar), "ol" (düşer), "kork" (eğilir)
##   gidis  askerler ve siviller: çekilme başladıktan kaç saniye sonra yola çıkar. Yoksa gitmez.
## Atların işaretleri arabalarla aynı sıradadır: ilk çocuk ok ucunun önü, gerisi kaçtığı yol. "gec"
## kütük çarptıktan kaç saniye sonra koşumu kopardığıdır.
##
## Ağ notu: hepsi her bilgisayarda yereldir, gruba, sayaca ve ödüle karışmaz.

const HUMANS: Dictionary[String, HumanModel.Kind] = {"asker": HumanModel.Kind.SOLDIER, "sivil": HumanModel.Kind.CIVILIAN}
const CHEST: Vector3 = Vector3(0.0, 1.1, 0.0)
const ARROW_SPEED: float = 26.0
## Çekilen goblinler çıktıkları yerin bu kadar gerisine koşar, oyun kamerasından da çıkar (m).
const FALL_BACK_EXTRA: float = 14.0
## Çekilenler en geç bu kadar sonra silinir (s).
const MAX_LEAVE_TIME: float = 20.0
## Yürüyenler birbirinin içinden geçmesin diye korunan uzaklık (m).
const PERSONAL_SPACE: float = 1.0
const PLAYER_SPACE: float = 1.6
const HORSE_SPACE: float = 1.7
const PUSH_SPEED: float = 6.0
const HORSE_SPEED: float = 9.0
## Çekilenler sahne sürerken bu uzaklıkta ve kadraj dışındaysa gizlenir (m).
const FAR_AWAY: float = 22.0
const HORSE_COLORS: Array[Color] = [Color(0.85, 0.72, 0.6), Color(0.45, 0.4, 0.38), Color(0.95, 0.8, 0.62), Color(0.62, 0.5, 0.42), Color(0.75, 0.68, 0.62)]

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
@export var horse_paths: Node3D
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
## Oyuncunun kahramanı ve yakındaki gerçek siviller: yürüyenler etraflarından dolaşır.
var _obstacles: Array[Node3D] = []
var _hidden: Array[Node3D] = []
var _tweens: Array[Tween] = []
var _arrows: Array[Node3D] = []
var _horses: Array[StageActor] = []
var _vehicles: Array[CaravanVehicle] = []
var _is_active: bool = false


## Herkes başlangıç yerine konur, atlar arabalara koşulur. player: sahnenin ortasındaki kahraman.
func begin(player: Node3D, vehicles: Array[CaravanVehicle]) -> void:
	clear()
	_is_active = true
	var center: Vector3 = player.global_position
	_obstacles = [player]
	for root: Node3D in [goblins, people, first_fight]:
		for spot: Node3D in _spots(root):
			_actors[spot] = _add(_create(spot), spot)
	speaker = _add(StageActor.create_human(HumanModel.Kind.SOLDIER, "KonusanAsker"), speaker_spot)
	# At geçene kadar yolun ortasında durmasın.
	speaker.hide()
	solarion = _add(StageActor.create_hero(HeroCatalog.create_solarion()), solarion_spot)
	solarion.get_gear().stow_weapon()
	solarion.get_gear().set_halo(false)
	solarion.hide()
	_vehicles = vehicles
	for i: int in vehicles.size():
		_horses.append(_add(StageActor.create_horse(HORSE_COLORS[i % HORSE_COLORS.size()]), vehicles[i].horse_spot))
		vehicles[i].hitch(_horses[i])
	for node: Node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy != null and enemy.visible and enemy.global_position.distance_to(center) < hide_enemies_within:
			enemy.hide()
			_hidden.append(enemy)
	for node: Node in get_tree().get_nodes_in_group(&"civilians"):
		if (node as Node3D).global_position.distance_to(center) < cower_within:
			_cowering[node] = randf_range(0.0, 1.5)
			_obstacles.append(node as Node3D)


## Gerçek üç goblinin ortaya çıkacağı yerler.
func get_first_fight_spots() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for spot: Node3D in _spots(first_fight):
		out.append(spot.get_child(-1) as Node3D)
	return out


func cut_rope() -> void:
	_actors[cutter].strike()


## Bizim arabamızın atı.
func get_horse_position() -> Vector3:
	return _horses[1].global_position


## Kütük çarptı: atlar şahlanır, koşumu koparıp kaçar.
func scare_horses() -> void:
	var paths: Array[Node3D] = _spots(horse_paths)
	for i: int in _horses.size():
		var delay: float = paths[i].get_meta(&"gec", 0.5)
		if delay > 0.0:
			_later(maxf(delay - 0.45, 0.0), _horses[i].strike)
			_later(delay, _run_away.bind(i, paths[i]))
		else:
			_run_away(i, paths[i])


## Goblinler ağaçlardan fırlar, askerler karşılar, siviller kaçışır.
func raid() -> void:
	_later(2.2, speaker.show)
	for root: Node3D in [goblins, people]:
		for spot: Node3D in _spots(root):
			_later(spot.get_meta(&"gec", 0.0), _enter.bind(spot))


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
	_later(0.2, _leave.bind(speaker, 4.3))
	for spot: Node3D in _spots(people):
		if spot.has_meta(&"gidis"):
			_later(spot.get_meta(&"gidis"), _leave.bind(_actors[spot], spot.get_meta(&"gidis_hizi", 4.2)))
	_leave_left = MAX_LEAVE_TIME
	# Dövüşen goblin rakibinden önce geri çekilir, ötekiler sırayla: yollar kesişmesin.
	var order: int = 0
	for spot: Node3D in _spots(goblins):
		if spot.get_meta(&"son", "") == "dovus":
			_fall_back(spot)
		else:
			_later(0.5 + 0.2 * order, _fall_back.bind(spot))
			order += 1


func bring_first_fight() -> void:
	for spot: Node3D in _spots(first_fight):
		_later(spot.get_meta(&"gec", 0.0), _enter.bind(spot))


## Gideceği yöne döner, asasını sırtından alır, kaldırıp çemberini yakar, sonra koşar.
func send_solarion_off() -> void:
	var path: PackedVector3Array = _path(solarion.global_position, solarion_exit.global_position)
	_later(0.5, solarion.face.bind(path[1]))
	_later(0.6, solarion.get_gear().draw_weapon.bind(true))
	_later(1.3, solarion.gesture.bind("solarion_r"))
	_later(1.45, solarion.get_gear().set_halo.bind(true, true))
	_later(2.6, solarion.move_along.bind(path, 5.6))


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
	for vehicle: CaravanVehicle in _vehicles:
		vehicle.release()
	_vehicles = []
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
	_obstacles.clear()
	speaker = null
	solarion = null
	_is_active = false


# --- Hareket ---

func _process(delta: float) -> void:
	if not _leaving.is_empty():
		_leave_left -= delta
		for actor: StageActor in _leaving.duplicate():
			var is_far: bool = _is_active and actor.global_position.distance_to(_obstacles[0].global_position) > FAR_AWAY
			if _leave_left <= 0.0 or ((is_far or not _is_active) and not _is_in_frame(actor)):
				_leaving.erase(actor)
				# Sahne sürerken silinmez, clear() siler: bakış noktaları onu izliyor olabilir.
				if _is_active:
					actor.hide()
				else:
					actor.queue_free()
	if not _is_active:
		return
	_keep_apart(delta)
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


## Yürüyenleri yakınlarındakilerden yana iter. Duranlar yerinden oynamaz, atlar yolundan sapmaz.
func _keep_apart(delta: float) -> void:
	# Herkes -> çevresinde korunan uzaklık.
	var bodies: Dictionary[Node3D, float] = {}
	for group: Array in [_obstacles, _actors.values(), _leaving, [speaker, solarion]]:
		for other: Variant in group:
			if is_instance_valid(other) and (other as Node3D).is_visible_in_tree():
				bodies[other as Node3D] = PERSONAL_SPACE
	bodies[_obstacles[0]] = PLAYER_SPACE
	for horse: StageActor in _horses:
		if horse.is_visible_in_tree():
			bodies[horse] = HORSE_SPACE
	for body: Node3D in bodies:
		var actor := body as StageActor
		if actor == null or not actor.is_moving() or bodies[actor] == HORSE_SPACE:
			continue
		for other: Node3D in bodies:
			if other == actor:
				continue
			var away: Vector3 = (actor.global_position - other.global_position) * Vector3(1.0, 0.0, 1.0)
			var space: float = bodies[other]
			if away.length() < space:
				# Tam karşıdan geliyorsa yana kaysın.
				var side: Vector3 = actor.get_heading().cross(Vector3.UP)
				side *= 1.0 if side.dot(away) >= 0.0 else -1.0
				actor.global_position += (away.normalized() * 0.4 + side).normalized() * PUSH_SPEED * (1.2 - away.length() / space) * delta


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
	actor.move_along(_path(actor.global_position, retreat_exit.global_position), speed * randf_range(0.98, 1.02))
	_leaving.append(actor)


func _fall_back(spot: Node3D) -> void:
	var goblin: StageActor = _actors[spot]
	_shooters.erase(goblin)
	_idlers.erase(goblin)
	var back: Vector3 = speaker_spot.global_position.direction_to(spot.global_position) * FALL_BACK_EXTRA
	goblin.move_along(_path(goblin.global_position, spot.global_position + back), randf_range(5.6, 5.9))


## Koşumu koparır, işaretin çocuklarından geçerek uzaklaşır, yolun sonunda gizlenir.
func _run_away(index: int, spot: Node3D) -> void:
	var horse: StageActor = _horses[index]
	_vehicles[index].release()
	var path := PackedVector3Array()
	for point: Node3D in _spots(spot):
		path.append(point.global_position)
	horse.arrived.connect(horse.hide, CONNECT_ONE_SHOT)
	horse.move_along(path, HORSE_SPEED)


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
