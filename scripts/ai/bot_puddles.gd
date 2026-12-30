class_name BotPuddles
extends RefCounted
## Test botunun zehirli birikintiyle işi (issue #189): içindeyse çıkar, yolunun üstündekinin çevresinden dolaşır.
## Hedefi içerideyse biraz bekler, sonra girer. İnsan gibi biraz geç fark eder (BotTuning, işaretlerle aynı ayar).
##
## Ağ notu: AllyBot gibi sadece sunucuda çalışır.

## Birikintinin kenarına bırakılan pay (m).
const EDGE_MARGIN: float = 0.4
const EXIT_DISTANCE: float = 0.8
## Bundan uzaktaki birikinti için yol değiştirmez, varana kadar kurur (m).
const LOOK_AHEAD: float = 5.0

var _bot: AllyBot
var _player: Player
var _tuning: BotTuning = BotTuning.get_tuning()
## Birikinti -> fark edeceği an (sn).
var _noticed_at: Dictionary[int, float] = {}
var _clock: float = 0.0
## İçerideki hedefi beklediği süre. Eksi: girmeye karar verdi, kalan süre.
var _waited: float = 0.0


func _init(bot: AllyBot, player: Player) -> void:
	_bot = bot
	_player = player


## Her düşünmede ilk çağrılır.
func observe(delta: float) -> void:
	_clock += delta
	if _bot.get_tree().get_first_node_in_group(PoisonPuddle.GROUP) == null:
		_noticed_at.clear()
		_waited = 0.0
	elif _waited < 0.0:
		_waited = minf(_waited + delta, 0.0)


## Fark ettiği birikintinin içindeyse en yakın temiz yere çıkar.
func leave() -> bool:
	if _waited < 0.0:
		return false
	for puddle: PoisonPuddle in _get_noticed():
		if puddle.contains(_player.global_position, EDGE_MARGIN * 0.5):
			_bot._walk_to(_get_exit(puddle))
			return true
	return false


## Hedefe girmeden vurulamıyorsa true: bot bir süre dışarıda bekler, sonra girer.
func must_wait_for(enemy: Enemy) -> bool:
	if _waited < 0.0 or _player._attack.is_in_range(_player, enemy) or not is_covered(enemy.global_position):
		return false
	_waited += _tuning.think_interval
	if _waited < _tuning.puddle_wait_seconds:
		return true
	_waited = -_tuning.puddle_enter_seconds
	return false


## point'e giden yolda birikinti varsa çevresindeki ara nokta, yoksa point.
func steer(point: Vector3) -> Vector3:
	if _waited < 0.0 or is_covered(point):
		return point
	var from: Vector3 = _player.global_position
	for puddle: PoisonPuddle in _get_noticed():
		var center: Vector3 = puddle.global_position
		var reach: float = puddle.diameter * 0.5 + EDGE_MARGIN
		if puddle.contains(from, EDGE_MARGIN) or _bot._flat_distance(from, center) > LOOK_AHEAD:
			continue
		var nearest: Vector2 = Geometry2D.get_closest_point_to_segment(_flat(center), _flat(from), _flat(point))
		if nearest.distance_to(_flat(center)) > reach:
			continue
		var side := Vector3(-(point.z - from.z), 0.0, point.x - from.x).normalized()
		if side.dot(from - center) < 0.0:
			side = -side
		for direction: Vector3 in [side, -side]:
			var around: Vector3 = _bot._to_ground(center + direction * (reach + EXIT_DISTANCE))
			if not is_covered(around) and not _bot._boss_tactics.is_in_danger(around):
				return around
	return point


func _get_exit(puddle: PoisonPuddle) -> Vector3:
	var outward: Vector3 = _player.global_position - puddle.global_position
	outward.y = 0.0
	outward = outward.normalized() if outward.length_squared() > 0.01 else Vector3.BACK
	var reach: float = puddle.diameter * 0.5 + EDGE_MARGIN + EXIT_DISTANCE
	for turn: float in [0.0, PI / 4.0, -PI / 4.0, PI / 2.0, -PI / 2.0, PI * 0.75, -PI * 0.75, PI]:
		var point: Vector3 = _bot._to_ground(puddle.global_position + outward.rotated(Vector3.UP, turn) * reach)
		if not is_covered(point) and not _bot._boss_tactics.is_in_danger(point):
			return point
	return _bot._to_ground(puddle.global_position + outward * reach)


func is_covered(point: Vector3) -> bool:
	return _get_noticed().any(func(puddle: PoisonPuddle) -> bool: return puddle.contains(point, EDGE_MARGIN * 0.5))


## İşaretteki gibi bazen geç fark eder.
func _get_noticed() -> Array[PoisonPuddle]:
	var result: Array[PoisonPuddle] = []
	for puddle: PoisonPuddle in PoisonPuddle.get_active(_bot.get_tree()):
		var key: int = puddle.get_instance_id()
		if not _noticed_at.has(key):
			var is_late: bool = randf() < _tuning.telegraph_mistake_chance
			_noticed_at[key] = _clock + _tuning.telegraph_reaction_seconds + (_tuning.puddle_late_seconds if is_late else 0.0)
		if _clock >= _noticed_at[key]:
			result.append(puddle)
	return result


static func _flat(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)
