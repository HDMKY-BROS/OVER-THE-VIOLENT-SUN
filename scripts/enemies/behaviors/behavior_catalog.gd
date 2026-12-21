class_name BehaviorCatalog
extends RefCounted
## Davranış profillerinin listesi ve tiplerin varsayılan eşleşmesi (issue #86).
## Yeni profil: EnemyBehavior'dan türeyen bir script yaz, NAMES ve create'e ekle.

const RUNNER: StringName = &"runner"
const FLANKER: StringName = &"flanker"
const KEEP_DISTANCE: StringName = &"keep_distance"
const WALL: StringName = &"wall"
const SWARM: StringName = &"swarm"
const AMBUSHER: StringName = &"ambusher"

const NAMES: Dictionary[StringName, String] = {
	RUNNER: "Koşucu",
	FLANKER: "Kuşatıcı",
	KEEP_DISTANCE: "Mesafe koruyan",
	WALL: "Duvar",
	SWARM: "Sürü",
	AMBUSHER: "Pusucu",
}

## Düşman tipi -> profil. Burada olmayan tip (melee, boss'lar) eskisi gibi davranır.
const DEFAULTS: Dictionary[String, StringName] = {
	"runner": RUNNER,
	"goblin": FLANKER,
	"ranged": KEEP_DISTANCE,
	"goblin_archer": KEEP_DISTANCE,
	"golem": WALL,
	"spider": SWARM,
	"stalker": AMBUSHER,
}


## Bilinmeyen ya da boş ad: null, yani eski davranış.
static func create(behavior_id: StringName) -> EnemyBehavior:
	match behavior_id:
		RUNNER:
			return EnemyBehavior.new()
		FLANKER:
			return FlankerBehavior.new()
		KEEP_DISTANCE:
			return KeepDistanceBehavior.new()
		WALL:
			return WallBehavior.new()
		SWARM:
			return SwarmBehavior.new()
		AMBUSHER:
			return AmbusherBehavior.new()
	return null
