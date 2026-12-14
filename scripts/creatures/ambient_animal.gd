class_name AmbientAnimal
extends Node3D
## Ortamı canlandıran zararsız hayvan (ör. geyik).
##
## Boştayken yerinde durur, otlar ya da kısa mesafe gezinir. "players" veya
## "enemies" grubundan biri alert_radius içine girince kısa bir an irkilir
## (şok), sonra tehditten uzağa dörtnala kaçar. Asla saldırmaz, çarpışması yoktur
## (kimsenin yolunu kesmez). Hareket navmesh üzerindeki yol noktalarını izler,
## bu yüzden ağaçların içinden geçmez.
##
## Ağ notu: karar ve hareket yalnızca sunucuda hesaplanır (multiplayer.is_server()).
## Tek oyunculu modda is_server() true döner. Henüz istemciye senkron yok; hayvanlar
## sadece görsel süs olduğu için oyunun doğrusunu etkilemez.

## Görsel model sahnesi (Quaternius hayvanı, "AnimalArmature|..." animasyonlu).
@export var model_scene: PackedScene = preload("res://assets/models/enemies/Stag.glb")
## Modelin ölçeği. Stag.glb yaklaşık 5.4 m yüksek, 0.4 ile ~2.2 m olur.
@export_range(0.05, 3.0, 0.01) var model_scale: float = 0.4
## Bu yarıçap içinde bir oyuncu ya da düşman varsa hayvan kaçar.
@export_range(1.0, 40.0, 0.5, "suffix:m") var alert_radius: float = 12.0
## Tehdit bundan yakınsa irkilmeden doğrudan kaçar.
@export_range(0.0, 20.0, 0.5, "suffix:m") var panic_radius: float = 5.0
## Kaçarken gidilmeye çalışılan mesafe.
@export_range(4.0, 60.0, 0.5, "suffix:m") var flee_distance: float = 22.0
@export_range(1.0, 20.0, 0.1, "suffix:m/s") var flee_speed: float = 9.0
@export_range(0.2, 6.0, 0.1, "suffix:m/s") var wander_speed: float = 1.4
## Boşta gezinirken başlangıç noktasından en fazla bu kadar uzaklaşır.
@export_range(0.0, 30.0, 0.5, "suffix:m") var wander_radius: float = 6.0
## İrkilme (şok) süresi.
@export_range(0.0, 3.0, 0.05, "suffix:s") var startle_time: float = 0.55

const ANIM_IDLE: Array[StringName] = [&"AnimalArmature|Idle", &"AnimalArmature|Idle_2", &"AnimalArmature|Idle_Headlow"]
const ANIM_EAT: StringName = &"AnimalArmature|Eating"
const ANIM_WALK: StringName = &"AnimalArmature|Walk"
const ANIM_GALLOP: StringName = &"AnimalArmature|Gallop"
const ANIM_STARTLE: Array[StringName] = [&"AnimalArmature|Idle_HitReact_Left", &"AnimalArmature|Idle_HitReact_Right"]
const THREAT_GROUPS: Array[StringName] = [&"players", &"enemies"]
## Tehdit taraması her karede değil, bu aralıkla yapılır (performans).
const SCAN_INTERVAL: float = 0.25
const TURN_SPEED: float = 8.0

enum State { IDLE, WANDER, STARTLED, FLEE }

var _state: State = State.IDLE
var _state_time: float = 0.0
var _scan_timer: float = 0.0
var _home: Vector3
var _path: PackedVector3Array = PackedVector3Array()
var _path_index: int = 0
var _threat_pos: Vector3
var _anim: AnimationPlayer
var _model: Node3D
var _current_anim: StringName = &""
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = hash(name) ^ hash(global_position)
	_home = global_position
	_model = model_scene.instantiate() as Node3D
	_model.scale = Vector3.ONE * model_scale
	add_child(_model)
	var players := _model.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		_anim = players[0] as AnimationPlayer
		_anim.animation_finished.connect(_on_animation_finished)
	_enter_idle()
	# Hepsi aynı karede taramasın.
	_scan_timer = _rng.randf() * SCAN_INTERVAL


## Sunucuda çalışır: tehdit kontrolü ve hareket.
func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	_state_time -= delta
	_scan_timer -= delta
	if _scan_timer <= 0.0:
		_scan_timer = SCAN_INTERVAL
		_scan_threats()

	match _state:
		State.IDLE:
			if _state_time <= 0.0:
				if _rng.randf() < 0.45 and wander_radius > 0.5:
					_enter_wander()
				else:
					_enter_idle()
		State.WANDER:
			if _follow_path(wander_speed, delta) or _state_time <= 0.0:
				_enter_idle()
		State.STARTLED:
			_face_towards(_threat_pos, delta)
			if _state_time <= 0.0:
				_enter_flee()
		State.FLEE:
			if _follow_path(flee_speed, delta) or _state_time <= 0.0:
				_home = global_position
				_enter_idle()


func _scan_threats() -> void:
	var nearest_sq: float = alert_radius * alert_radius
	var found: bool = false
	for group: StringName in THREAT_GROUPS:
		for node: Node in get_tree().get_nodes_in_group(group):
			var n3d := node as Node3D
			if n3d == null:
				continue
			var d_sq: float = global_position.distance_squared_to(n3d.global_position)
			if d_sq < nearest_sq:
				nearest_sq = d_sq
				_threat_pos = n3d.global_position
				found = true
	if not found:
		return
	if _state == State.FLEE:
		# Kaçarken tehdit yine yaklaştıysa yeni yön seç.
		if _path_index >= _path.size() - 2:
			_enter_flee()
		return
	if _state == State.STARTLED:
		return
	if nearest_sq < panic_radius * panic_radius or startle_time <= 0.0:
		_enter_flee()
	else:
		_state = State.STARTLED
		_state_time = startle_time
		_play(ANIM_STARTLE[_rng.randi() % ANIM_STARTLE.size()], false)


func _enter_idle() -> void:
	_state = State.IDLE
	_state_time = _rng.randf_range(3.0, 8.0)
	if _rng.randf() < 0.4:
		_play(ANIM_EAT)
	else:
		_play(ANIM_IDLE[_rng.randi() % ANIM_IDLE.size()])


func _enter_wander() -> void:
	var ang: float = _rng.randf() * TAU
	var target: Vector3 = _home + Vector3(cos(ang), 0.0, sin(ang)) * _rng.randf_range(1.5, wander_radius)
	if not _build_path(target):
		_enter_idle()
		return
	_state = State.WANDER
	_state_time = 10.0
	_play(ANIM_WALK)


func _enter_flee() -> void:
	var away: Vector3 = global_position - _threat_pos
	away.y = 0.0
	if away.length_squared() < 0.01:
		away = Vector3(_rng.randf_range(-1.0, 1.0), 0.0, _rng.randf_range(-1.0, 1.0))
	away = away.normalized()
	# Düz geriye kaçamıyorsa (ağaç, nehir) biraz sağa/sola açılarak dene.
	for spread: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6]:
		var dir: Vector3 = away.rotated(Vector3.UP, spread + _rng.randf_range(-0.2, 0.2))
		if _build_path(global_position + dir * flee_distance) and _path.size() > 1:
			var end_dist: float = _path[_path.size() - 1].distance_to(_threat_pos)
			if end_dist > global_position.distance_to(_threat_pos) + 3.0:
				_state = State.FLEE
				_state_time = flee_distance / flee_speed + 3.0
				_play(ANIM_GALLOP)
				return
	# Kaçacak yer yok: yerinde irkilmeye devam et.
	_state = State.STARTLED
	_state_time = 1.0


## Navmesh üzerinde hedefe giden yolu hesaplar. Navmesh yoksa düz çizgi kullanır.
func _build_path(target: Vector3) -> bool:
	var map: RID = get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) == 0:
		_path = PackedVector3Array([global_position, target])
	else:
		var to: Vector3 = NavigationServer3D.map_get_closest_point(map, target)
		_path = NavigationServer3D.map_get_path(map, global_position, to, true)
	_path_index = 1
	return _path.size() > 1


## Yol boyunca ilerler. Yolun sonuna gelince true döner.
func _follow_path(speed: float, delta: float) -> bool:
	if _path_index >= _path.size():
		return true
	var target: Vector3 = _path[_path_index]
	var to: Vector3 = target - global_position
	var step: float = speed * delta
	if to.length() <= step:
		global_position = target
		_path_index += 1
		return _path_index >= _path.size()
	global_position += to.normalized() * step
	_face_towards(target, delta)
	return false


func _face_towards(point: Vector3, delta: float) -> void:
	var flat: Vector3 = point - global_position
	flat.y = 0.0
	if flat.length_squared() < 0.0001:
		return
	# Quaternius hayvanları +Z yönüne bakar.
	var target_yaw: float = atan2(flat.x, flat.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(TURN_SPEED * delta, 0.0, 1.0))


func _play(anim_name: StringName, loop: bool = true) -> void:
	if _anim == null or not _anim.has_animation(anim_name):
		return
	_current_anim = anim_name if loop else &""
	_anim.play(anim_name, 0.2)


## Döngüsüz içe aktarılan animasyonları elle tekrar başlatır.
func _on_animation_finished(_anim_name: StringName) -> void:
	if _current_anim != &"":
		_anim.play(_current_anim)
