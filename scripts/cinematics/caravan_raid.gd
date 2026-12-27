class_name CaravanRaid
extends Node3D
## Kervan baskınının kendisi (issue #170): kütük, konvoy, kaza yeri, goblinler, askerler, siviller
## ve ilk dövüş. Kimin gözünden anlatıldığını bilmez.
##
## Anlatan, bir kahramanın açılış sahnesidir (şimdilik BarokOpening). Baskını adım adım o yürütür:
## prepare() -> hold() -> cut_rope() -> retreat() -> bring_first_fight() -> finish(). Kendi oyuncularını
## (konuşan asker, Solarion) stage.add_guest ile ekler. Sahne yoksa start_quietly() haritayı aynı son
## hâlde açar: öndeki araba yolda devrik, kütük dibinde, atlar kaçmış, üç goblin yaklaşıyor.
##
## Ağ notu: üç gerçek goblini sadece sunucu doğurur (multiplayer.is_server()). Gerisi görüntüdür,
## her bilgisayarda yereldir.

## Kütük öndeki arabaya çarptı, baskın başladı.
signal struck

@export_group("Bağlantılar")
@export var player: Player
## İlk üç goblini doğurur, onları kendi nüfusuna saymaz.
@export var spawner: HordeSpawner
## Haritadaki arabalar (CaravanVehicle), yoldaki sırayla. İlki kütüğün devirdiğidir (CaravanWreck).
@export var caravan: Node3D
## Arabaların ve kütüğün geçtiği yerde kalkan çalılar: katman -> kopya numaraları. Harita verisi değişmez.
@export var cleared_bushes: Dictionary[NodePath, PackedInt32Array] = {}
@export var stage: RaidStage
@export var swinging_log: SwingingLog
@export_group("Ayarlar")
## Kahramanların bindiği araba (caravan altındaki sırası, 0'dan).
@export_range(0, 20) var hero_vehicle: int = 2
@export_range(1.0, 15.0, 0.5, "suffix:s") var mission_time: float = 6.0

var _vehicles: Array[CaravanVehicle] = []
var _wreck: CaravanWreck
var _mission_tween: Tween
## Sunucuda: sahnenin sonunda ortaya çıkan gerçek goblinler.
var _first_goblins: Array[Enemy] = []

@onready var _mission: Label = $Gorev/Yazi


func _ready() -> void:
	for vehicle: Node in caravan.get_children():
		_vehicles.append(vehicle as CaravanVehicle)
	_wreck = _vehicles[0] as CaravanWreck
	swinging_log.setup(_wreck.ram_log)
	_mission.hide()


# --- Anlatanın çağırdıkları ---

func clear_bushes() -> void:
	for path: NodePath in cleared_bushes:
		for idx: int in cleared_bushes[path]:
			(get_node(path) as ScatterLayer).break_instance(idx, 0.0)


## Oyuncular yerlerine geçer, atlar koşulur, gerçek goblinler gizli doğar.
func prepare() -> void:
	stage.begin(player, _vehicles)
	if multiplayer.is_server():
		_spawn_first_goblins()


## Baskından önceki an: araba sağlam, kütük ağaçta gergin.
func hold() -> void:
	_mission.hide()
	_wreck.stand()
	swinging_log.hold()


## Goblin silahını kaldırıp halata indirir, kütük salınır, arabaya çarpınca baskın başlar.
func cut_rope() -> void:
	stage.cut_rope(_snap_rope)


## Sahnesiz ya da sahne kurulamadan başlangıç.
func start_quietly() -> void:
	stage.clear()
	if multiplayer.is_server():
		if _first_goblins.is_empty():
			_spawn_first_goblins()
		_reveal_first_goblins()
	show_mission()


## Haritanın son hâline geçer: sahne bitse de atlansa da aynı. keep_leaving: bkz. RaidStage.clear.
func finish(keep_leaving: bool) -> void:
	for landing: Signal in [swinging_log.struck, swinging_log.landed]:
		for connection: Dictionary in landing.get_connections():
			landing.disconnect(connection["callable"])
	_wreck.settle()
	swinging_log.settle()
	stage.clear(keep_leaving)
	if multiplayer.is_server():
		_reveal_first_goblins()
	if not _mission.visible:
		show_mission()


func show_mission() -> void:
	if _mission_tween != null:
		_mission_tween.kill()
	_mission.modulate.a = 0.0
	_mission.show()
	_mission_tween = create_tween()
	_mission_tween.tween_property(_mission, ^"modulate:a", 1.0, 0.5)
	_mission_tween.tween_interval(mission_time)
	_mission_tween.tween_property(_mission, ^"modulate:a", 0.0, 0.8)
	_mission_tween.tween_callback(_mission.hide)


func get_crash_center() -> Vector3:
	return _wreck.get_center()


## Kahramanların arabası ve atı.
func get_hero_vehicle() -> CaravanVehicle:
	return _vehicles[hero_vehicle]


func get_hero_horse_position() -> Vector3:
	return stage.get_horse_position(hero_vehicle)


# --- Kütük ---

func _snap_rope() -> void:
	AudioManager.play_sfx_at(self, "swing", swinging_log.tie_point.global_position, 0.0, 0.8)
	swinging_log.release()
	swinging_log.struck.connect(_on_log_struck, CONNECT_ONE_SHOT)
	swinging_log.landed.connect(_on_log_landed, CONNECT_ONE_SHOT)


func _on_log_struck() -> void:
	var at: Vector3 = _wreck.get_center()
	_wreck.knock()
	stage.scare_horses()
	for vehicle: CaravanVehicle in _vehicles:
		vehicle.shake(0.5)
	stage.raid()
	RockfallDust.puff(self, at, 1.6)
	RockfallDust.chips(self, at, 14, 6.0)
	TopDownCamera.shake_active(0.55)
	AudioManager.play_sfx_at(self, "slam", at, 4.0, 0.85, 40.0)
	AudioManager.play_sfx_at(self, "stagger_shatter", at, 0.0, 0.6, 40.0)
	struck.emit()


func _on_log_landed() -> void:
	RockfallDust.puff(self, swinging_log.body.global_position, 1.0)
	TopDownCamera.shake_active(0.3)
	AudioManager.play_sfx_at(self, "slam", swinging_log.body.global_position, 0.0, 0.7, 30.0)


# --- İlk dövüş ---

## Sunucuda çalışır: goblinler gizli doğar. Sahneden önce doğdukları için yönetmen onları bekletir.
func _spawn_first_goblins() -> void:
	for spot: Node3D in stage.get_first_fight_spots():
		var enemy: Enemy = spawner.spawn_at(EnemyArchetype.create("goblin", 1), spot.global_position)
		enemy.hide()
		_first_goblins.append(enemy)


## Sunucuda çalışır.
func _reveal_first_goblins() -> void:
	for enemy: Enemy in _first_goblins:
		if is_instance_valid(enemy):
			enemy.show()
	_first_goblins.clear()
