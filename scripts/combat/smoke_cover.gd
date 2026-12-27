class_name SmokeCover
extends Node3D
## Yoğun dumanda ıska (issue #169): saldıran ya da hedef dumanın içindeyse normal saldırı
## boşa gidebilir. Kahraman ve düşman için aynı kuraldır, yetenekler etkilenmez.
##
## Haritada SmokeCover yoksa ya da dumanı bittiyse hiçbir şey yapmaz: varsayılanı kapalıdır.
## Stat sistemindeki isabet zarından (CombatStats) bağımsızdır.
##
## Ağ notu: zar sadece sunucuda atılır (multiplayer.is_server()).

## Duman en yoğunken ıskalama ihtimali.
@export_range(0.0, 1.0, 0.05) var miss_chance: float = 0.6
## Dumanın kapladığı yarıçap. Kenarına doğru seyrelir.
@export_range(1.0, 80.0, 0.5, "suffix:m") var reach: float = 40.0

## Yarıçapın bu oranına kadar duman tam yoğundur.
const DENSE_PART: float = 0.72

## 1: en yoğun, 0: duman yok.
var density: float = 0.0
## Dumanın şu ana kadar yayıldığı yarıçap.
var front: float = 0.0

static var _active: Array[SmokeCover] = []


func _exit_tree() -> void:
	_active.erase(self)


## Bu noktada saldırının ıskalama ihtimali (0..1). Duman yoksa 0.
static func get_miss_chance(point: Vector3) -> float:
	var chance: float = 0.0
	for cover: SmokeCover in _active:
		chance = maxf(chance, cover._chance_at(point))
	return chance


## Sunucuda çalışır: zarı atar. from_chance: saldıranın bulunduğu yerdeki ihtimal.
## Iska olursa yazısını gösterir ve true döner.
static func roll_miss(from_chance: float, target: Node3D) -> bool:
	if _active.is_empty() or target == null or not target.multiplayer.is_server():
		return false
	if randf() >= maxf(from_chance, get_miss_chance(target.global_position)):
		return false
	CombatLog.report_roll(target, false)
	CombatStats.show_miss(target)
	return true


func _set_density(value: float) -> void:
	density = value
	if value <= 0.0:
		_active.erase(self)
	elif not _active.has(self):
		_active.append(self)


func _chance_at(point: Vector3) -> float:
	var away := Vector2(point.x - global_position.x, point.z - global_position.z).length()
	var edge: float = minf(front, reach)
	return miss_chance * density * (1.0 - smoothstep(edge * DENSE_PART, maxf(edge, 0.01), away))
