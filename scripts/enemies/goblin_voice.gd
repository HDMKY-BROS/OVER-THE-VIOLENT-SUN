class_name GoblinVoice
extends Node
## Goblinin ağzı: saldırı, acı, ölüm ve bağırış (issue #177). Enemy, tipi goblinse kendisi ekler.
## Bir goblin aynı anda tek ses çıkarır. Ses seviyeleri ve sınırları SfxLibrary'dedir.
##
## Ağ notu: her bilgisayarda yerelde çalışır. Saldırı ve hasar düşmanın animasyon mesajından gelir;
## bağırışa her bilgisayar kendi kahramanının uzaklığına bakarak karar verir.

const ID_PREFIX: String = "goblin"

## Kahraman ilk kez bu kadar yakına gelince bağırabilir (m).
const NOTICE_DISTANCE: float = 14.0
const NOTICE_INTERVAL: float = 0.25
## Bu süre içinde fark eden goblinler tek sürü sayılır (sn).
const PACK_SECONDS: float = 20.0
const MAX_PACK_SHOUTS: int = 2
## Herhangi iki bağırış arası en az bu kadar (sn).
const SHOUT_GAP: float = 6.0

## Acı sesi: ihtimal, aynı goblinde ve bütün goblinlerde iki acı arası (sn).
const HURT_CHANCE: float = 0.4
const HURT_GAP: float = 3.0
const HURT_GAP_ALL: float = 0.5

## Kademelerin perdesi. Listede olmayan 1.
const PITCHES: Dictionary[String, float] = {
	"goblin": 1.05, "goblin_archer": 1.05, "goblin_raider": 1.05,
	"goblin_warrior": 1.0, "goblin_poisoner": 1.08, "goblin_healer": 1.12, "goblin_shieldbearer": 0.95,
	"goblin_charger": 1.0, "goblin_area_mage": 1.12,
	"goblin_veteran": 0.93,
	"goblin_chief_1": 0.9, "goblin_chief_2": 0.9, "goblin_chief_3": 0.9,
}
const ELITE_PITCH: float = 0.94
const MIN_PITCH: float = 0.9

static var _pack_started: float = -INF
static var _pack_shouts: int = 0
static var _last_shout: float = -INF
static var _last_hurt_all: float = -INF

var _enemy: Enemy
var _current: AudioManager.Voice
## İlk bakış hemen değil: saklanma bilgisi (net_hidden) istemciye de gelmiş olsun.
var _notice_timer: float = NOTICE_INTERVAL
var _last_hurt: float = -INF


static func is_goblin(archetype_id: String) -> bool:
	return archetype_id.begins_with(ID_PREFIX)


func setup(enemy: Enemy, rig: StylizedRig) -> void:
	_enemy = enemy
	if rig != null and not rig.action_triggered.is_connected(_on_rig_action):
		rig.action_triggered.connect(_on_rig_action)


func get_pitch() -> float:
	var pitch: float = PITCHES.get(_enemy.archetype_id, 1.0)
	return maxf(pitch * ELITE_PITCH, MIN_PITCH) if _enemy.is_elite else pitch


## Arada bir inler. Zamanla işleyen hasarda (yanma) Enemy bunu çağırmaz.
func hurt() -> void:
	var now: float = _get_time()
	if now - _last_hurt < HURT_GAP or now - _last_hurt_all < HURT_GAP_ALL or _is_speaking():
		return
	if AudioManager.roll() >= HURT_CHANCE:
		return
	_last_hurt = now
	_last_hurt_all = now
	_say("goblin_hurt")


## Ölünce o anki sesi kesilir, bir kez ölüm sesi çıkar.
func die() -> void:
	AudioManager.stop_voice(_current)
	_say("goblin_death")


func _on_rig_action(kind: StringName, _slot_index: int) -> void:
	if kind == &"attack" and not _is_speaking():
		_say("goblin_attack")


func _process(delta: float) -> void:
	_notice_timer -= delta
	if _notice_timer > 0.0:
		return
	_notice_timer = NOTICE_INTERVAL
	if _enemy.net_hidden or _is_cinematic() or not _is_hero_near():
		return
	set_process(false)
	_try_shout()


## Sürü kahramanı fark etti: ilk goblin bağırır, SHOUT_GAP sonra gelen bir goblin daha bağırabilir.
func _try_shout() -> void:
	var now: float = _get_time()
	if now - _pack_started > PACK_SECONDS:
		_pack_started = now
		_pack_shouts = 0
	if _pack_shouts >= MAX_PACK_SHOUTS or now - _last_shout < SHOUT_GAP:
		return
	_pack_shouts += 1
	_last_shout = now
	_say("goblin_shout")


func _say(sfx_id: String) -> void:
	_current = AudioManager.play_combat(sfx_id, _enemy.global_position, 0.0, get_pitch())


func _is_speaking() -> bool:
	return AudioManager.is_voice_playing(_current)


func _is_hero_near() -> bool:
	for node: Node in get_tree().get_nodes_in_group(&"players"):
		var hero := node as Player
		if hero != null and hero.is_locally_controlled():
			var offset: Vector3 = hero.global_position - _enemy.global_position
			return Vector2(offset.x, offset.z).length() <= NOTICE_DISTANCE
	return false


## Sinematikte sadece sahnenin kendi bağırışları duyulur.
func _is_cinematic() -> bool:
	var camera: TopDownCamera = TopDownCamera.active_camera
	return is_instance_valid(camera) and camera.is_cinematic_locked


func _get_time() -> float:
	return Time.get_ticks_msec() / 1000.0
