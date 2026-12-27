class_name RaidStage
extends Node3D
## Kervan baskınının görüntü oyuncuları (issue #170): goblinler, okçular, askerler, siviller ve arabaların
## atları. Kim nereden çıkar, nereye gider: caravan_raid.tscn'deki işaretler. Anlatan sahne kendi
## oyuncularını (ör. Barok'un gördüğü Solarion) add_guest ile ekler.
##
## Bir işaret başlangıç yeridir, çocukları sırayla geçtiği yerlerdir. Meta alanları:
##   tur    goblin türü (EnemyVisualBuilder) ya da "asker", "sivil"
##   gec    baskın başladıktan kaç saniye sonra koşar
##   hiz    m/s
##   son    varınca: "dovus" (rakip: hangi işaret), "ok" (ok atar), "ol" (düşer), "kork" (eğilir)
##   gidis  askerler ve siviller: çekilme başladıktan kaç saniye sonra yola çıkar. Yoksa gitmez.
##   serit  giderken yolun ne kadar yanından koşar (m, + sağ): kalabalık tek sıra olmasın
##   silah  elinde satır taşır (halatı kesen goblin)
##   erken  goblin asker gelmeden ormana döner (bkz. withdraw_early)
## Atların işaretleri arabalarla aynı sıradadır: ilk çocuk ok ucunun önü, gerisi kaçtığı yol. "gec"
## kütük çarptıktan kaç saniye sonra koşumu kopardığıdır.
##
##   yuru   baskından önce kervanla yürüdüğü yer: Vector3(araba sırası, arabanın sağına, arkasına). Yoksa
##          yolculukta görünmez. yuru_<olay>: sadece o planda geçerli yeri
##   kolla  yürürken yol kenarını kollar: Vector2(ilk bakıştan önceki süre, ilk yan: 1 sağ, -1 sol)
## Sürücülerin işaretleri de arabalarla aynı sıradadır, yeri sıradan atlayıp indiği yerdir.
##
## Ağ notu: hepsi her bilgisayarda yereldir, gruba, sayaca ve ödüle karışmaz.

const HUMANS: Dictionary[String, HumanModel.Kind] = {"asker": HumanModel.Kind.SOLDIER, "sivil": HumanModel.Kind.CIVILIAN}
const CHEST: Vector3 = Vector3(0.0, 1.1, 0.0)
## Gövdenin kadraja girip girmediği bu noktalardan anlaşılır, biraz payla.
const BODY_CORNERS: Array[Vector3] = [
	Vector3(0.0, 1.0, 0.0), Vector3(0.0, -0.3, 0.0), Vector3(0.0, 2.2, 0.0),
	Vector3(1.0, 1.0, 0.0), Vector3(-1.0, 1.0, 0.0), Vector3(0.0, 1.0, 1.0), Vector3(0.0, 1.0, -1.0),
]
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
## Koşanların tozu: kaç saniyede bir, kameraya en az ve en çok kaç metrede.
const DUST_INTERVAL: float = 0.14
const DUST_RANGE: Vector2 = Vector2(6.0, 38.0)
## Goblinin halata inen vuruşu (StylizedRig.play_step): ağır kalkar, hızla iner.
const ROPE_CUT: Dictionary = {"clip": "1H_Melee_Attack_Jump_Chop", "start": 0.15, "impact": 0.58, "end": 0.95, "windup": 1.0, "recovery": 0.7, "ease": 1.3}
## Rakibi olmayan goblin silahını sallamaz, meydan okur.
const TAUNT: Dictionary = {"clip": "Taunt", "start": 0.0, "impact": 0.5, "end": 1.0, "windup": 0.8, "recovery": 0.8}
## Dövüşenler bundan uzaktaki rakibe vurmaz (m).
const FIGHT_REACH: float = 2.2
## Sürücünün sıradan yere atlaması (s).
const DRIVER_HOP: float = 0.5
const HORSE_COLORS: Array[Color] = [Color(0.85, 0.72, 0.6), Color(0.45, 0.4, 0.38), Color(0.95, 0.8, 0.62), Color(0.62, 0.5, 0.42), Color(0.75, 0.68, 0.62)]

@export var goblins: Node3D
@export var people: Node3D
## Sahne bitince yerlerini gerçek goblinler alır. Tek çocukları duracakları yerdir. Bu yer kahramana
## sivillerden yakın olmalı: goblin en yakındakine saldırır.
@export var first_fight: Node3D
## Sahnenin sonunda ormandan çıkıp Solarion'un yaktığı goblinler: sadece görüntü.
@export var second_wave: Node3D
@export var horse_paths: Node3D
@export var drivers: Node3D
## Çekilenlerin gittiği yer (köprü yönü). Çocukları yolda sırayla geçtikleri yerlerdir.
@export var retreat_exit: Node3D
## Halatı kesen goblin (goblins altında).
@export var cutter: Node3D
@export var sounds: RaidSounds
## Gizlenen gerçek düşmanlar bu mesafededir.
@export_range(0.0, 100.0, 1.0, "suffix:m") var hide_enemies_within: float = 60.0
## Bu mesafedeki gerçek siviller eğilip korkar.
@export_range(0.0, 40.0, 1.0, "suffix:m") var cower_within: float = 16.0

var _actors: Dictionary[Node3D, StageActor] = {}
## Anlatan sahnenin eklediği oyuncular.
var _guests: Array[StageActor] = []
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
## Kaçtığı yolun sonuna varan atlar, kadrajdan çıkınca gizlenir.
var _strays: Array[StageActor] = []
## Baskından önce gizlenen gerçek siviller: yanlarından yürüyen kervan geçer.
var _waiting: Array[Node3D] = []
## Ormana dönenler, kadrajdan çıkınca gizlenir.
var _withdrawn: Array[StageActor] = []
## Görünmek için kadrajın başka yöne bakmasını bekleyenler.
var _unseen: Array[StageActor] = []
var _clash_left: float = 0.0
var _dust_left: float = 0.0
var _vehicles: Array[CaravanVehicle] = []
var _is_active: bool = false


## Herkes başlangıç yerine konur, atlar arabalara koşulur. player: sahnenin ortasındaki kahraman.
func begin(player: Node3D, vehicles: Array[CaravanVehicle]) -> void:
	clear()
	_is_active = true
	var center: Vector3 = player.global_position
	_obstacles = [player]
	for root: Node3D in [goblins, people, drivers, first_fight, second_wave]:
		for spot: Node3D in _spots(root):
			_actors[spot] = _add(_create(spot), spot)
			_actors[spot].visible = root != first_fight and root != second_wave
	_vehicles = vehicles
	for i: int in mini(vehicles.size(), _spots(horse_paths).size()):
		_horses.append(_add(StageActor.create_horse(HORSE_COLORS[i % HORSE_COLORS.size()]), vehicles[i].horse_spot))
		vehicles[i].hitch(_horses[i], _actors[_spots(drivers)[i]].sit_and_drive())
	for node: Node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy != null and enemy.visible and enemy.global_position.distance_to(center) < hide_enemies_within:
			enemy.hide()
			_hidden.append(enemy)
	for node: Node in get_tree().get_nodes_in_group(&"civilians"):
		if (node as Node3D).global_position.distance_to(center) < cower_within:
			_cowering[node] = randf_range(0.0, 1.5)
			_waiting.append(node as Node3D)
			(node as Node3D).hide()
			_obstacles.append(node as Node3D)


## Anlatan sahnenin kendi oyuncusu: yerine konur, ötekiler etrafından dolaşır, clear() siler.
func add_guest(actor: StageActor, spot: Node3D) -> StageActor:
	_guests.append(_add(actor, spot))
	return actor


func is_active() -> bool:
	return _is_active


## Gerçek üç goblinin ortaya çıkacağı yerler.
func get_first_fight_spots() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for spot: Node3D in _spots(first_fight):
		out.append(spot.get_child(-1) as Node3D)
	return out


## Atları, sürücüleri ve yayaları kervana verir.
func join(convoy: CaravanConvoy) -> void:
	var seated: Array[StageActor] = []
	for spot: Node3D in _spots(drivers):
		seated.append(_actors[spot])
	var walking: Dictionary[StageActor, Node3D] = {}
	for spot: Node3D in _spots(people):
		walking[_actors[spot]] = spot
	convoy.board(_horses, seated, walking)


## Yolculuk sürerken pusudakiler görünmez, araba yanlarından geçer.
func hide_ambush() -> void:
	for spot: Node3D in _spots(goblins):
		_actors[spot].hide()


## Yayaların yolculuktaki yerleri (bkz. "yuru"). event: planın olayı.
func get_formation(event: StringName) -> Dictionary[StageActor, Vector3]:
	var out: Dictionary[StageActor, Vector3] = {}
	for spot: Node3D in _spots(people):
		if spot.has_meta(&"yuru"):
			out[_actors[spot]] = spot.get_meta("yuru_" + event, spot.get_meta(&"yuru"))
	return out


## Askerler yürürken ormanı kollar, her biri kendi zamanında (bkz. "kolla").
func keep_watch() -> void:
	for spot: Node3D in _spots(people):
		if spot.has_meta(&"kolla"):
			var watch: Vector2 = spot.get_meta(&"kolla")
			_actors[spot].keep_watch(watch.x, watch.y)


## Baskın yerindeki gerçek siviller ve pusudaki goblinler ortaya çıkar. Kesmenin arkasında çağrılır.
func show_waiting() -> void:
	for spot: Node3D in _spots(goblins):
		if _actors.has(spot):
			_actors[spot].show()
	for node: Node3D in _waiting:
		if is_instance_valid(node):
			node.show()
	_waiting.clear()


## Sürücüler arabalarından atlayıp kaçar. until_strike: çarpmaya kalan süre. "gec" çarpmaya göredir,
## öndekinin eksidir: kütüğü görünce son anda atlar.
func drop_drivers(convoy: CaravanConvoy, until_strike: float) -> void:
	var spots: Array[Node3D] = _spots(drivers)
	for i: int in spots.size():
		var jump: Callable = func() -> void:
			convoy.drop_driver(i)
			_actors[spots[i]].hop_down(spots[i].global_position, DRIVER_HOP, _enter.bind(spots[i]))
		_later(until_strike + float(spots[i].get_meta(&"gec", 0.5)), jump)


## Goblin silahını kaldırıp halata indirir. on_hit: silah halata değdiği an. Sonra bir adım geri
## çekilir ve kütüğü izler.
func cut_rope(on_hit: Callable) -> void:
	var goblin: StageActor = _actors[cutter]
	goblin.perform(ROPE_CUT)
	_later(float(ROPE_CUT["windup"]), on_hit)
	_later(float(ROPE_CUT["windup"]) + 0.3, goblin.face.bind(_vehicles[0].global_position))


## Arabanın atı.
func get_horse_position(vehicle: int) -> Vector3:
	return _horses[vehicle].global_position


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
	for root: Node3D in [goblins, people]:
		for spot: Node3D in _spots(root):
			_later(spot.get_meta(&"gec", 0.0), _enter.bind(spot))


## "erken" işaretli goblinler ormana döner: konuşma sürerken o yanda kimse beklemez.
func withdraw_early() -> void:
	for spot: Node3D in _spots(goblins):
		if spot.has_meta(&"erken"):
			_fall_back(spot)
			_withdrawn.append(_actors[spot])


## İkinci dalga ağaçların arasından koşar.
func send_second_wave() -> void:
	for spot: Node3D in _spots(second_wave):
		_actors[spot].show()
		_later(spot.get_meta(&"gec", 0.0), _enter.bind(spot))


## Güneş sütunu indi: ikinci dalga savrulur, yanar, sonra tüter.
func burn_second_wave(center: Vector3) -> void:
	for spot: Node3D in _spots(second_wave):
		var goblin: StageActor = _actors[spot]
		var away: Vector3 = (goblin.global_position - center) * Vector3(1.0, 0.0, 1.0)
		if away.length() < 0.3:
			away = -goblin.get_heading()
		goblin.launch(away.normalized() * randf_range(2.6, 3.8), randf_range(0.8, 1.05), 1.0)
		burn(goblin, randf_range(1.9, 2.4))


## Yerde yatanlar silikleşip kaybolur: kontrol dönünce haritada gövde kalmaz.
func fade_fallen(seconds: float) -> void:
	for actor: StageActor in _actors.values():
		if actor.is_dead():
			actor.fade_away(seconds)


## Goblinin üstünde seconds boyunca alev, ardından ince duman.
func burn(goblin: StageActor, seconds: float) -> void:
	RockfallDust.flames(goblin, goblin.global_position + Vector3.UP * 0.6).stop_after(seconds)
	_later(seconds * 0.7, func() -> void: RockfallDust.smolder(goblin, goblin.global_position + Vector3.UP * 0.25))


## Askerler ve siviller köprü yönüne koşar, goblinler ağaçlara çekilir.
func retreat() -> void:
	for spot: Node3D in _spots(people) + _spots(drivers):
		if spot.has_meta(&"gidis"):
			_later(spot.get_meta(&"gidis"), send_away.bind(_actors[spot], spot.get_meta(&"gidis_hizi", 4.2), spot.get_meta(&"serit", 0.0)))
	_leave_left = MAX_LEAVE_TIME
	# Dövüşen goblin rakibinden önce geri çekilir, ötekiler sırayla: yollar kesişmesin.
	var order: int = 0
	for spot: Node3D in _spots(goblins):
		if _actors[spot] in _withdrawn:
			continue
		_withdrawn.append(_actors[spot])
		if spot.get_meta(&"son", "") == "dovus":
			_fall_back(spot)
		else:
			_later(0.5 + 0.2 * order, _fall_back.bind(spot))
			order += 1


## Son üç goblin ağaçların arkasında yerini alır, henüz koşmaz.
func show_first_fight() -> void:
	for spot: Node3D in _spots(first_fight):
		show_unseen(_actors[spot])


## Kadraj ona bakmadığı ilk anda görünür olur: kimse göz önünde belirmesin.
func show_unseen(actor: StageActor) -> void:
	_unseen.append(actor)


func bring_first_fight() -> void:
	for spot: Node3D in _spots(first_fight):
		_actors[spot].show()
		_later(spot.get_meta(&"gec", 0.0), _enter.bind(spot))


## Kontrol oyuncuya dönüyor. keep_leaving: yolda uzaklaşanlar kadrajdan çıkana kadar kalır.
func clear(keep_leaving: bool = false) -> void:
	for tween: Tween in _tweens:
		tween.kill()
	_tweens.clear()
	for actor: Variant in _actors.values() + _horses + _guests:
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
	show_waiting()
	_actors.clear()
	_horses.clear()
	_strays.clear()
	_arrows.clear()
	_hidden.clear()
	_shooters.clear()
	_idlers.clear()
	_cowering.clear()
	_obstacles.clear()
	_guests.clear()
	_withdrawn.clear()
	_unseen.clear()
	_is_active = false


# --- Hareket ---

func _process(delta: float) -> void:
	if not _leaving.is_empty():
		_leave_left -= delta
		for actor: StageActor in _leaving.duplicate():
			var is_far: bool = _is_active and actor.global_position.distance_to(_obstacles[0].global_position) > FAR_AWAY
			if _leave_left <= 0.0 or ((is_far or not _is_active) and not is_in_frame(actor)):
				_leaving.erase(actor)
				# Sahne sürerken silinmez, clear() siler: bakış noktaları onu izliyor olabilir.
				if _is_active:
					actor.hide()
				else:
					actor.queue_free()
	if not _is_active:
		return
	_keep_apart(delta)
	_kick_dust(delta)
	_clash_far_blades(delta)
	for actor: StageActor in _unseen.duplicate():
		if not is_in_frame(actor):
			actor.show()
			_unseen.erase(actor)
	for horse: StageActor in _strays:
		if horse.visible and not is_in_frame(horse):
			horse.hide()
	for goblin: StageActor in _withdrawn:
		if goblin.is_visible_in_tree() and goblin.is_moving() and not is_in_frame(goblin):
			goblin.hide()
	for archer: StageActor in _shooters:
		_shooters[archer] -= delta
		if _shooters[archer] <= 0.0 and not archer.is_moving():
			_shooters[archer] = randf_range(1.3, 2.4)
			_shoot(archer, _pick_target())
	for goblin: StageActor in _idlers:
		_idlers[goblin] -= delta
		if _idlers[goblin] <= 0.0 and not goblin.is_moving():
			_idlers[goblin] = randf_range(2.6, 4.5)
			goblin.perform(TAUNT)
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


## Koşanların ayağından kalkan toz: sırayla birinin ardında küçük bir bulut. Kameraya yakın olanda
## çıkmaz, konuşanın yüzünü kapatmasın.
func _kick_dust(delta: float) -> void:
	_dust_left -= delta
	if _dust_left > 0.0:
		return
	_dust_left = DUST_INTERVAL
	var camera: Camera3D = get_viewport().get_camera_3d()
	var runners: Array[StageActor] = []
	for actor: StageActor in _actors.values():
		if actor.is_moving() and actor.is_visible_in_tree() and is_in_frame(actor):
			var distance: float = actor.global_position.distance_to(camera.global_position)
			if distance > DUST_RANGE.x and distance < DUST_RANGE.y:
				runners.append(actor)
	if not runners.is_empty():
		RockfallDust.puff(self, (runners.pick_random() as StageActor).global_position, 0.5)


## Dövüşenlerin kılıç sesleri, geldikleri yerden.
func _clash_far_blades(delta: float) -> void:
	_clash_left -= delta
	if _clash_left > 0.0:
		return
	_clash_left = randf_range(0.35, 1.1)
	var fighters: Array[StageActor] = []
	for actor: StageActor in _actors.values():
		if actor.is_goblin() and actor.get_foe() != null and not actor.is_moving():
			fighters.append(actor)
	if not fighters.is_empty():
		sounds.play(&"blades", (fighters.pick_random() as StageActor).global_position + CHEST, -8.0, 0.95, 7.0)


## Yürüyenleri yakınlarındakilerden yana iter. Duranlar yerinden oynamaz, atlar yolundan sapmaz.
func _keep_apart(delta: float) -> void:
	# Herkes -> çevresinde korunan uzaklık.
	var bodies: Dictionary[Node3D, float] = {}
	for group: Array in [_obstacles, _actors.values(), _leaving, _guests]:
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
		path.append_array(find_path(from, point.global_position))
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
			actor.fight(foe, randf_range(0.0, 0.4), FIGHT_REACH)
			if not foe.is_moving():
				foe.fight(actor, randf_range(0.3, 0.8), FIGHT_REACH)
		"ok":
			actor.face(people.global_position)
			_shooters[actor] = randf_range(0.1, 0.8)
		"ol":
			actor.die()
		"kork":
			_cowering[actor] = 0.0
		_:
			if actor.is_goblin():
				actor.face(_obstacles[0].global_position)
				if spot.get_parent() != first_fight:
					_idlers[actor] = randf_range(0.2, 1.0)
			else:
				# Rakibi önce varmışsa onu bekliyordur.
				for goblin: StageActor in _actors.values():
					if goblin.get_foe() == actor:
						actor.fight(goblin, randf_range(0.2, 0.6), FIGHT_REACH)


## Köprü yönüne koşar, kadrajdan çıkınca kaybolur. lane: bkz. "serit".
func send_away(actor: StageActor, speed: float, lane: float = 0.0) -> void:
	_cowering.erase(actor)
	var from: Vector3 = actor.global_position
	var goal: Vector3 = retreat_exit.global_position
	var ahead: Vector3 = from.direction_to(goal)
	var path := PackedVector3Array()
	for point: Node3D in _spots(retreat_exit) + [retreat_exit]:
		var forward: Vector3 = from.direction_to(point.global_position)
		# Geride kalan noktaya dönmez.
		if (point.global_position - from).dot(ahead) < 1.0:
			continue
		var to: Vector3 = point.global_position + forward.cross(Vector3.UP).normalized() * lane
		path.append_array(find_path(from, to))
		from = to
	actor.move_along(path, speed * randf_range(0.98, 1.02))
	_leaving.append(actor)


## Anlatanın oyuncusu gider: sahne bitse de kadrajdan çıkana kadar koşar.
func leave_to(actor: StageActor, goal: Vector3, speed: float) -> void:
	actor.move_along(find_path(actor.global_position, goal), speed)
	_leaving.append(actor)
	_leave_left = MAX_LEAVE_TIME


func _fall_back(spot: Node3D) -> void:
	var goblin: StageActor = _actors[spot]
	_shooters.erase(goblin)
	_idlers.erase(goblin)
	if goblin.get_foe() != null:
		goblin.get_foe().stop_fighting()
	var back: Vector3 = _obstacles[0].global_position.direction_to(spot.global_position) * FALL_BACK_EXTRA
	# Geldiği açık yoldan döner, çalılara dalmaz.
	var stops: Array[Vector3] = []
	for point: Node3D in _spots(spot).slice(0, -1):
		stops.push_front(point.global_position)
	stops.append(spot.global_position + back)
	var path := PackedVector3Array()
	var from: Vector3 = goblin.global_position
	for stop: Vector3 in stops:
		path.append_array(find_path(from, stop))
		from = stop
	goblin.move_along(path, randf_range(5.6, 5.9))


## Koşumu koparır, işaretin çocuklarından geçerek uzaklaşır, yolun sonunda kadrajdan çıkınca gizlenir.
func _run_away(index: int, spot: Node3D) -> void:
	var horse: StageActor = _horses[index]
	_vehicles[index].release()
	var path := PackedVector3Array()
	for point: Node3D in _spots(spot):
		path.append(point.global_position)
	horse.arrived.connect(_strays.append.bind(horse), CONNECT_ONE_SHOT)
	horse.move_along(path, HORSE_SPEED)
	var pitch: float = 0.92 + 0.07 * index
	sounds.play_on(&"neigh", horse, 0.0, pitch, 9.0)
	var hooves: AudioStreamPlayer3D = sounds.play_on(&"gallop", horse, 4.0, pitch, 9.0)
	horse.arrived.connect(sounds.fade_out.bind(hooves, 0.6), CONNECT_ONE_SHOT)
	# Koşum kopunca bir bulut, sonra toynakların ardında iz.
	RockfallDust.puff(self, horse.global_position, 1.0)
	var trail: RockfallDust = RockfallDust.trail(horse, 0.9)
	trail.position = Vector3(0.0, 0.3, 0.9)
	trail.emitting = true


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
	sounds.play(&"arrow_fly", from, 0.0, 1.0, 9.0)
	var tween: Tween = _track(create_tween())
	tween.tween_method(fly, 0.0, 1.0, time)
	tween.tween_callback(func() -> void: sounds.play(&"arrow_hit", to, 0.0, 1.0, 7.0))


# --- Yardımcılar ---

func _create(spot: Node3D) -> StageActor:
	var kind: String = spot.get_meta(&"tur", "goblin")
	if HUMANS.has(kind):
		return StageActor.create_human(HUMANS[kind], String(spot.name))
	var goblin: StageActor = StageActor.create_goblin(kind)
	if spot.has_meta(&"silah"):
		goblin.hold_cleaver()
	return goblin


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
func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var path: PackedVector3Array = NavigationServer3D.map_get_path(get_world_3d().navigation_map, from, to, true)
	return path if not path.is_empty() else PackedVector3Array([to])


func is_in_frame(node: Node3D) -> bool:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return false
	for corner: Vector3 in BODY_CORNERS:
		if camera.is_position_in_frustum(node.global_position + corner):
			return true
	return false
