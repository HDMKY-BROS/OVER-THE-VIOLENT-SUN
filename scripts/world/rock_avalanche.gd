class_name RockAvalanche
extends RefCounted
## Kaya düşmesinin düzensiz akışı (issue #169): hangi kaya ne zaman ve nasıl düşer.
## Önce iki küçük taş, sonra ana kütle birden, ardından düzensiz artçılar. İki kaya havada
## çarpışır, biri yamaçta takılıp sonra kopar, biri yere çarpınca taşlara parçalanır.
##
## Rastgelelik sabit tohumludur: her bilgisayarda ve her seferinde aynı düşüş oynar,
## kayalar hep sahnedeki yerlerinde durur.

const SEED: int = 169
## Ölçeği bundan küçük olan kaya "küçük taş" sayılır.
const STONE_SCALE: float = 2.0
## Haber veren iki küçük taş, ana kütle ve artçıların kopma anları (saniye).
const HERALD_TIMES: Array[float] = [0.0, 0.26]
const MASS_TIME: float = 0.42
const UPPER_TIME: float = 0.66
const AFTERSHOCK_TIMES: Array[float] = [0.92, 1.27]
const BREAKER_TIME: float = 0.72
const STUCK_TIME: float = 0.95
## Kenarda dağıldıkları alan: batıya az, doğuya çok, çünkü batıda oyuncu var (metre).
const LAUNCH_FROM: Vector3 = Vector3(-3.0, -3.0, -1.8)
const LAUNCH_TO: Vector3 = Vector3(4.6, 0.8, 1.0)
## Yamaca çok yakın duran kaya da birkaç metre yuvarlansın: yamaçtaki yeri doğuya kaydırılır.
const MIN_ROLL_DISTANCE: float = 4.5
## Havada çarpışma, yamaçla yer arasındaki yolun bu kadarında olur.
const CLASH_AT: float = 0.45
const BREAKER_SCALE: float = 3.4

var rocks: Array[RollingRock] = []
## Yere çarpınca parçalanan kaya. Sahnedeki kayalardan biri değildir, sadece görüntüdür.
var breaker: RollingRock

var _launch: Vector3
var _slope: Vector3
var _random := RandomNumberGenerator.new()


## Konumlar kayaların ebeveynine göre. rests: kaya -> son yeri. stuck_point: takılan kayanın
## durduğu yer. breaker_node: parçalanacak kaya, break_point: yere çarptığı yer.
func _init(rests: Dictionary, launch: Vector3, slope: Vector3, stuck_point: Vector3, breaker_node: Node3D, break_point: Vector3) -> void:
	_random.seed = SEED
	_launch = launch
	_slope = slope
	var stones: Array[Node3D] = []
	var lower: Array[Node3D] = []
	var upper: Array[Node3D] = []
	for rock: Node3D in rests:
		var rest: Transform3D = rests[rock]
		if rest.basis.get_scale().y < STONE_SCALE:
			stones.append(rock)
		elif rest.origin.y > 1.0:
			upper.append(rock)
		else:
			lower.append(rock)
	# Yolun öbür ucuna gidenler önce: kayalar yerine oturmuş olanların içinden geçmesin.
	var by_distance := func(a: Node3D, b: Node3D) -> bool:
		return absf(rests[a].origin.z - slope.z) > absf(rests[b].origin.z - slope.z)
	lower.sort_custom(by_distance)
	upper.sort_custom(by_distance)
	stones.sort_custom(func(a: Node3D, b: Node3D) -> bool: return rests[a].basis.get_scale().y < rests[b].basis.get_scale().y)

	for i: int in lower.size():
		_add(lower[i], rests[lower[i]], MASS_TIME + _random.randf_range(0.0, 0.2), _random_style(1.0))
	var last: int = upper.size() - 1
	for i: int in upper.size():
		var style: RollingRock.Style = _random_style(1.0)
		var delay: float = UPPER_TIME + _random.randf_range(0.0, 0.3)
		if i == last:
			style.stuck_time = STUCK_TIME
			_add(upper[i], rests[upper[i]], MASS_TIME + 0.08, style, stuck_point)
			continue
		if last - i <= AFTERSHOCK_TIMES.size():
			delay = AFTERSHOCK_TIMES[AFTERSHOCK_TIMES.size() - (last - i)]
		_add(upper[i], rests[upper[i]], delay, style)
	if upper.size() > 2:
		_clash(upper[0], upper[1], rests)

	if breaker_node != null:
		var end := Transform3D(Basis.from_euler(Vector3(0.7, 1.3, 0.4)).scaled(Vector3.ONE * BREAKER_SCALE), break_point)
		var style: RollingRock.Style = _random_style(1.0)
		style.shatters = true
		breaker = _add(breaker_node, end, BREAKER_TIME, style)
	for i: int in stones.size():
		var style: RollingRock.Style = _random_style(1.7)
		if i < HERALD_TIMES.size() or breaker == null:
			_add(stones[i], rests[stones[i]], HERALD_TIMES[mini(i, 1)] + _random.randf_range(0.0, 0.05), style)
			continue
		style.skips_slope = true
		style.hops = 1 + i % 2
		var burst: Vector3 = break_point + Vector3.UP * (0.8 + 0.4 * i)
		rocks.append(RollingRock.new(stones[i], rests[stones[i]], burst, burst, breaker.end_time, style))


func get_end_time() -> float:
	var end: float = 0.0
	for rock: RollingRock in rocks:
		end = maxf(end, rock.end_time)
	return end


func _add(rock: Node3D, rest: Transform3D, delay: float, style: RollingRock.Style, stuck_point: Vector3 = Vector3.INF) -> RollingRock:
	var from: Vector3 = _launch + Vector3(
		_random.randf_range(LAUNCH_FROM.x, LAUNCH_TO.x),
		_random.randf_range(LAUNCH_FROM.y, LAUNCH_TO.y),
		_random.randf_range(LAUNCH_FROM.z, LAUNCH_TO.z))
	var hit: Vector3 = _slope + Vector3((from.x - _launch.x) * 0.8, _random.randf_range(-0.9, 0.9), 0.0)
	var across: float = absf(rest.origin.z - hit.z)
	if across < MIN_ROLL_DISTANCE:
		hit.x = maxf(hit.x, rest.origin.x + sqrt(MIN_ROLL_DISTANCE ** 2 - across ** 2))
		from.x = hit.x
	if stuck_point.is_finite():
		hit = stuck_point
		from.x = stuck_point.x
	var rolling := RollingRock.new(rock, rest, from, hit, delay, style)
	rocks.append(rolling)
	return rolling


func _random_style(wildness: float) -> RollingRock.Style:
	var style := RollingRock.Style.new()
	style.launch_time = _random.randf_range(0.38, 0.72)
	style.loft = _random.randf_range(0.0, 0.16)
	style.hops = _random.randi_range(1, 2 if wildness <= 1.0 else 3)
	style.pace = _random.randf_range(0.95, 1.35)
	style.spin = _random.randf_range(0.6, 1.8)
	style.swerve = _random.randf_range(-0.32, 0.32) * wildness
	return style


## İki kaya düşerken aynı anda aynı yerde olur, çarpışıp iki yana açılır.
func _clash(first: Node3D, second: Node3D, rests: Dictionary) -> void:
	var a: RollingRock = _find(first)
	var b: RollingRock = _find(second)
	var middle: Vector3 = _slope.lerp((rests[first].origin + rests[second].origin) * 0.5, CLASH_AT)
	middle.y = maxf(middle.y, 0.0) + 2.0
	# Kendi yerine yakın olan o yanda kalsın, çarpışmadan sonra yolları kesişmesin.
	var side: Vector3 = Vector3(0.35, 0.0, signf(rests[first].origin.z - rests[second].origin.z)).normalized()
	var gap: float = (a.radius + b.radius) * 0.45
	for pair: Array in [[a, first, 1.0], [b, second, -1.0]]:
		var old: RollingRock = pair[0]
		var style: RollingRock.Style = _random_style(1.0)
		style.hops = 1
		style.loft = 0.0
		style.clash_point = middle + side * gap * float(pair[2])
		rocks.erase(old)
		_add(pair[1], rests[pair[1]], old.start_time, style)
	a = _find(first)
	b = _find(second)
	b.shift_time(a.get_clash_time() - b.get_clash_time())


func _find(node: Node3D) -> RollingRock:
	for rock: RollingRock in rocks:
		if rock.node == node:
			return rock
	return null
