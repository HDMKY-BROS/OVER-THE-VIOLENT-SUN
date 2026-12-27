class_name CaravanConvoy
extends Node3D
## Baskından önce yolda yürüyen kervan (issue #170): arabalar, atları, sürücüleri ve yanlarındaki yayalar.
## Kimin gözünden anlatıldığını bilmez, CaravanRaid kullanır.
##
## Arabaların haritadaki yeri yolculuğun son yeridir. place() herkesi yolda geriye alır, kervan oradan
## yürüyerek gelir. brake() kütük çarpınca çağrılır: öndeki ve kahramanın arabası o an tam yerindedir,
## ötekiler son yarım metrede sırayla durur. settle() herkesi hemen haritadaki yerine koyar.
##
## Yol ve hız caravan_raid.tscn'dedir. Haritanın başından önce kalan arabalar gizlenir. Buna sadece
## place() karar verir: kadrajda kimse belirip kaybolmaz.
##
## Ağ notu: sadece görüntüdür, her bilgisayarda yerelde çalışır.

## Herkes bu karedeki yerine geçti: arabanın içindekiler onunla birlikte taşınır.
signal moved

enum State { RESTING, WALKING, BRAKING }

## Arabanın sallanması (radyan, metre). Yola bağlıdır: araba durunca durur, kesmede kopmaz.
const SWAY_ROLL: float = 0.010
const SWAY_PITCH: float = 0.007
const SWAY_HEIGHT: float = 0.008
## Durmadan önce sallanma bu kadar yolda söner (m).
const SWAY_FADE: float = 0.5
## Yolun dışında duran araba, son bu kadar metrede yoldan çıkar.
const VEER_LENGTH: float = 6.0
## Araba yolda dümdüz gider, haritadaki küçük eğikliğini son bu kadar metrede alır.
const TURN_LENGTH: float = 3.0
## Yayalar yürürken yolun ortasından en çok bu kadar uzaktadır (m).
const ROADSIDE: float = 2.7
## Yoldan bundan uzakta bekleyenler çarpmadan önce yürümez, yerinde durur (m).
const FAR_SIDE: float = 8.0

## Yolda giden bir araba ya da yaya.
class Rider:
	var node: Node3D
	## Haritadaki yeri.
	var rest: Transform3D
	## Yoldaki son yeri (m) ve yolun ortasından uzaklığı (sağ +).
	var goal: float = 0.0
	var side: float = 0.0
	## Yürürken yolun ortasından uzaklığı.
	var road_side: float = 0.0
	## Kervanın önündekinden bu kadar fazla yolu var (m).
	var lag: float = 0.0
	## Kalan yolu (m).
	var left: float = 0.0
	var velocity: float = 0.0
	var brake_delay: float = 0.0
	## Yolun hesabı ile gerçek yeri arasındaki fark, son yerinde.
	var shift: Vector3 = Vector3.ZERO
	var turn: float = 0.0
	## Arabanın tekerleklerinin haritadaki duruşu.
	var wheels: Array[Transform3D] = []

@export_range(0.5, 2.0, 0.05, "suffix:m/s") var speed: float = 1.25
## Yolun noktaları, batıdan doğuya. İlk ikisi haritanın dışındadır: ikinciye varmamış olan görünmez.
@export var road: Node3D
## Araba sırası -> yürürken yolun ortasından uzaklığı (m, + sağ). Yazılmayan, haritadaki şeridinde gider.
## Kahramanın arabasının arkasındaki, açık arkadan görünsün diye onun şeridine alınır.
@export var road_sides: Dictionary[int, float] = {}
## Kütük çarpınca arabaların durma süresi ve sıradakinin gecikmesi.
@export_range(0.2, 3.0, 0.05, "suffix:s") var brake_time: float = 0.8
@export_range(0.0, 0.5, 0.01, "suffix:s") var brake_step: float = 0.06

var _state: State = State.RESTING
var _curve := Curve3D.new()
var _entry: float = 0.0
var _vehicles: Array[Rider] = []
var _walkers: Array[Rider] = []
## Araba sırası -> atı ve sürücüsü. Kaçmaya başlayan listeden çıkar.
var _horses: Dictionary[int, StageActor] = {}
var _drivers: Dictionary[int, StageActor] = {}


func _ready() -> void:
	# Arabalar kameradan ve oyunculardan önce yerine geçsin.
	process_priority = -20
	set_process(false)
	var points: Array[Node] = road.get_children()
	for i: int in points.size():
		var before: Vector3 = (points[maxi(i - 1, 0)] as Node3D).global_position
		var after: Vector3 = (points[mini(i + 1, points.size() - 1)] as Node3D).global_position
		var handle: Vector3 = (after - before) / 6.0
		_curve.add_point((points[i] as Node3D).global_position, -handle, handle)
	_entry = _curve.get_closest_offset((points[1] as Node3D).global_position)


## vehicles: haritadaki sırayla. on_time: çarpma anında tam yerinde olanlar.
func setup(vehicles: Array[CaravanVehicle], on_time: Array[int]) -> void:
	for i: int in vehicles.size():
		var rider: Rider = _create_rider(vehicles[i], vehicles[i].global_transform)
		for wheel: Node3D in vehicles[i].wheels:
			rider.wheels.append(wheel.transform)
		rider.road_side = road_sides.get(i, rider.side)
		if not i in on_time:
			rider.brake_delay = brake_step * i
			rider.lag = speed * (rider.brake_delay + brake_time * 0.5)
		_vehicles.append(rider)


func is_moving() -> bool:
	return _state != State.RESTING


## Atlar ve sürücüler arabalarla, yayalar yanlarında gider. people: yaya -> çarpma anındaki yeri.
func board(horses: Array[StageActor], drivers: Array[StageActor], people: Dictionary[StageActor, Node3D]) -> void:
	_horses.clear()
	_drivers.clear()
	_walkers.clear()
	for i: int in horses.size():
		_horses[i] = horses[i]
	for i: int in drivers.size():
		_drivers[i] = drivers[i]
	for actor: StageActor in people:
		_walkers.append(_create_rider(actor, Transform3D(people[actor].global_basis, actor.global_position)))


## Kervanı yolda distance metre geriye koyar, oradan yürümeye başlar. formation: yayaların yolculuktaki
## yeri, Vector3(araba sırası, arabanın sağına, arkasına). Boşsa çarpma anında yerlerine varırlar,
## doluysa listede olmayanlar görünmez.
func place(distance: float, formation: Dictionary[StageActor, Vector3] = {}) -> void:
	if _state == State.RESTING:
		_start()
	_state = State.WALKING
	for rider: Rider in _vehicles:
		rider.left = distance + rider.lag
		rider.velocity = speed
		_show(rider, _is_on_map(rider))
	for walker: Rider in _walkers:
		var actor := walker.node as StageActor
		_rest_walker(walker)
		if formation.has(actor):
			var spot: Vector3 = formation[actor]
			var beside: Rider = _vehicles[int(spot.x)]
			walker.goal = beside.goal - spot.z
			walker.side = beside.road_side + spot.y
			walker.road_side = walker.side
			walker.lag = beside.lag
			walker.shift = Vector3.ZERO
			walker.turn = 0.0
		walker.left = distance + walker.lag
		if formation.is_empty() and absf(walker.side) > FAR_SIDE:
			walker.left = 0.0
			actor.halt()
		actor.visible = _is_on_map(walker) and (formation.is_empty() or formation.has(actor))
	for i: int in _drivers:
		_drivers[i].visible = _vehicles[i].node.visible
	for i: int in _horses:
		_horses[i].visible = _vehicles[i].node.visible
	_advance(0.0)


## Kütük öndeki arabaya çarptı: öndeki ve kahramanın arabası yerinde, ötekiler sırayla durur.
func brake() -> void:
	if _state != State.WALKING:
		return
	_state = State.BRAKING
	for rider: Rider in _vehicles:
		if rider.lag <= 0.0:
			_stop(rider)
		else:
			rider.left = rider.lag
	for walker: Rider in _walkers:
		walker.left = 0.0
		_place_walker(walker)
		(walker.node as StageActor).halt()
	_walkers.clear()


## Hemen haritadaki yerlerine geçerler. Sahne bitse, atlansa, hiç oynamasa da son hâl aynıdır.
func settle() -> void:
	if _state == State.RESTING:
		return
	_state = State.RESTING
	set_process(false)
	for rider: Rider in _vehicles:
		_stop(rider)
		var vehicle := rider.node as CaravanVehicle
		vehicle.set_solid(true)
		for i: int in rider.wheels.size():
			vehicle.wheels[i].transform = rider.wheels[i]
	_horses.clear()
	_drivers.clear()
	_walkers.clear()


## Sürücüyü ve dizginleri gizler: araba içinden çekilen planlarda kamera onların yerindedir.
func hide_driver(vehicle: int, is_hidden: bool) -> void:
	if _drivers.has(vehicle):
		_drivers[vehicle].visible = not is_hidden
	(_vehicles[vehicle].node as CaravanVehicle).show_reins(not is_hidden)


## Sürücü arabadan ayrılıyor, artık taşınmaz.
func drop_driver(vehicle: int) -> void:
	_drivers.erase(vehicle)


## Arabanın sallanmayan yeri: kamera sallantının sadece bir kısmını alsın.
func get_still_transform(vehicle: int) -> Transform3D:
	return _get_pose(_vehicles[vehicle])


func _process(delta: float) -> void:
	_advance(delta)


func _start() -> void:
	set_process(true)
	for rider: Rider in _vehicles:
		(rider.node as CaravanVehicle).set_solid(false)
	for i: int in _horses:
		_horses[i].march(speed, 0.37 * i)
	for i: int in _walkers.size():
		(_walkers[i].node as StageActor).march(speed, 0.61 * i)


func _advance(delta: float) -> void:
	for i: int in _vehicles.size():
		var rider: Rider = _vehicles[i]
		var before: float = rider.left
		if _state == State.BRAKING and rider.left > 0.0:
			rider.brake_delay -= delta
			if rider.brake_delay <= 0.0:
				rider.velocity -= speed / brake_time * delta
		# Yavaşlarken hesap birkaç santim artarsa araba ağır ağır tamamlar.
		rider.left = maxf(rider.left - maxf(rider.velocity, 0.12) * delta, 0.0)
		if rider.left <= 0.0:
			if before > 0.0:
				_stop(rider)
		else:
			var weight: float = minf(rider.left / SWAY_FADE, 1.0)
			rider.node.global_transform = _get_pose(rider) * _get_sway(rider, i, weight)
			(rider.node as CaravanVehicle).roll(before - rider.left)
		_carry_team(i)
	for walker: Rider in _walkers:
		walker.left = maxf(walker.left - speed * delta, 0.0)
		_place_walker(walker)
	moved.emit()


func _stop(rider: Rider) -> void:
	rider.left = 0.0
	rider.velocity = 0.0
	rider.node.global_transform = rider.rest
	rider.node.show()
	_carry_team(_vehicles.find(rider))


## Atı ve sürücüyü arabayla taşır.
func _carry_team(index: int) -> void:
	var rider: Rider = _vehicles[index]
	var vehicle := rider.node as CaravanVehicle
	if _horses.has(index):
		var horse: StageActor = _horses[index]
		if not is_instance_valid(horse) or horse.is_moving():
			_horses.erase(index)
		else:
			horse.carry(_get_pose(rider) * vehicle.horse_spot.transform)
			horse.set_march_speed(rider.velocity if _state == State.BRAKING else speed)
			if rider.left <= 0.0 and _state == State.BRAKING:
				horse.halt()
	if _drivers.has(index):
		_drivers[index].carry(vehicle.global_transform * vehicle.driver_spot.transform)


func _place_walker(walker: Rider) -> void:
	(walker.node as StageActor).carry(_get_pose(walker))


func _create_rider(node: Node3D, rest: Transform3D) -> Rider:
	var rider := Rider.new()
	rider.node = node
	rider.rest = rest
	_measure(rider)
	return rider


func _rest_walker(walker: Rider) -> void:
	walker.lag = 0.0
	_measure(walker)
	walker.road_side = clampf(walker.side, -ROADSIDE, ROADSIDE)
	# Yaya hep gittiği yöne bakar.
	walker.turn = 0.0


## Haritadaki yerin yoldaki karşılığı.
func _measure(rider: Rider) -> void:
	rider.shift = Vector3.ZERO
	rider.turn = 0.0
	rider.goal = _curve.get_closest_offset(rider.rest.origin)
	var on_road: Transform3D = _sample(rider.goal)
	rider.side = (rider.rest.origin - on_road.origin).dot(on_road.basis.x)
	rider.road_side = rider.side
	rider.shift = rider.rest.origin - (on_road.origin + on_road.basis.x * rider.side)
	rider.turn = angle_difference(_get_yaw(on_road.basis), _get_yaw(rider.rest.basis))


func _is_on_map(rider: Rider) -> bool:
	return rider.goal - rider.left > _entry


func _show(rider: Rider, is_shown: bool) -> void:
	rider.node.visible = is_shown


## Yolda o noktanın yeri, önü -Z. Yolun başından öncesi dümdüz uzar.
func _sample(offset: float) -> Transform3D:
	var at: float = clampf(offset, 0.05, _curve.get_baked_length() - 0.05)
	var from: Vector3 = _curve.sample_baked(at - 0.05, true)
	var ahead: Vector3 = from.direction_to(_curve.sample_baked(at + 0.05, true))
	return Transform3D(Basis.looking_at(ahead), _curve.sample_baked(at, true) + ahead * (offset - at))


## Kalan yoluna göre sallanmayan yeri.
func _get_pose(rider: Rider) -> Transform3D:
	if rider.left <= 0.0 and not rider.node is StageActor:
		return rider.rest
	var on_road: Transform3D = _sample(rider.goal - rider.left)
	var veer: float = sin(minf(rider.left / VEER_LENGTH, 1.0) * PI * 0.5)
	var at: Vector3 = on_road.origin + on_road.basis.x * lerpf(rider.side, rider.road_side, veer)
	at += rider.shift * (1.0 - veer)
	# Yoldan çıkan araba gittiği yöne bakar, son yönünü yolun sonunda alır.
	var slope: float = (rider.side - rider.road_side) * cos(minf(rider.left / VEER_LENGTH, 1.0) * PI * 0.5) * PI * 0.5 / VEER_LENGTH
	var last_slope: float = (rider.side - rider.road_side) * PI * 0.5 / VEER_LENGTH
	var yaw: float = _get_yaw(on_road.basis) - atan(slope)
	if not rider.node is StageActor:
		yaw += (rider.turn + atan(last_slope)) * (1.0 - smoothstep(0.0, TURN_LENGTH, rider.left))
	at.y = rider.rest.origin.y
	return Transform3D(Basis(Vector3.UP, yaw), at)


func _get_yaw(basis_from: Basis) -> float:
	return basis_from.get_euler().y


## Taş yolda ağır ağır yalpalar. Her arabanınki farklıdır.
func _get_sway(rider: Rider, index: int, weight: float) -> Transform3D:
	var at: float = rider.goal - rider.left + index * 7.3
	var roll: float = (sin(at * 2.3) + 0.6 * sin(at * 5.1 + 1.0)) * SWAY_ROLL
	var pitch: float = (sin(at * 1.7 + 2.0) + 0.5 * sin(at * 6.3)) * SWAY_PITCH
	var lift: float = absf(sin(at * 3.1)) * SWAY_HEIGHT
	return Transform3D(Basis.from_euler(Vector3(pitch, 0.0, roll) * weight), Vector3.UP * lift * weight)
