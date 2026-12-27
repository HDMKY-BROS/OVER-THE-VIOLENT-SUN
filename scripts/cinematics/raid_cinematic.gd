class_name RaidCinematic
extends Node3D
## Kervan baskını: büyük haritanın açılış sahnesi (issue #170).
##
## Bakışlar, süreler ve yerler raid_cinematic.tscn'deki planlarda ve işaretlerdedir. Planın event'i
## gelince burası kütüğü (SwingingLog), kervanı (CaravanVehicle, CaravanWreck), görüntü oyuncularını (RaidStage) ve
## altyazıyı (CinematicSubtitles) yönetir. Sahnenin başına yeni plan eklemek kodu değiştirmez.
##
## Harita açılınca open() çağrılır. Sahne oyun açık kaldıkça bir kez oynar. Oynamazsa ya da
## atlanırsa harita aynı son hâlde açılır: öndeki araba yolda devrik, kütük dibinde, atlar kaçmış, üç goblin
## yaklaşıyor. Bu son hâl haritanın kendi hâlidir, sahne sadece başta onu geri alır.
##
## Ağ notu: sahneyi ve üç gerçek goblini sadece sunucu başlatır (multiplayer.is_server()).
## Görüntü her bilgisayarda yereldir.

const DEBUG_KEY: Key = KEY_O
const HERO_ID: String = "barok"

## Oyun kapanana kadar bir kez oynar: ölünce ve ana menüden dönünce tekrarlanmaz.
static var _has_played: bool = false

@export_group("Bağlantılar")
@export var director: CinematicDirector
@export var player: Player
## İlk üç goblini doğurur, onları kendi nüfusuna saymaz.
@export var spawner: HordeSpawner
## Kahramanın başı (CinematicDirector.hero_anchor'ın altında).
@export var hero_head: Marker3D
## Haritadaki arabalar (CaravanVehicle), yoldaki sırayla. İlki kütüğün devirdiğidir (CaravanWreck).
@export var caravan: Node3D
## Arabaların ve kütüğün geçtiği yerde kalkan çalılar: katman -> kopya numaraları. Harita verisi değişmez.
@export var cleared_bushes: Dictionary[NodePath, PackedInt32Array] = {}
@export var stage: RaidStage
@export var swinging_log: SwingingLog
@export var subtitles: CinematicSubtitles

@export_group("İşaretler")
@export var sequence: Node
## Gözün yeri, sahne sırasında kasadan yere taşınır.
@export var eye: Marker3D
@export var cart_eye: Marker3D
## Atlarken geçilen yer: arabanın açık arkası.
@export var cart_exit: Marker3D
## Solarion'un atladığı arka basamak.
@export var cart_step: Marker3D
## Atı, devrilen arabayı, konuşan askeri ve Solarion'u takip eden bakış noktaları.
@export var horse_look: Marker3D
@export var cart_look: Marker3D
@export var speaker_look: Marker3D
@export var solarion_look: Marker3D
@export var behind_speaker: Marker3D
## Askerin konuşurken baktığı yer: gözün biraz yanı.
@export var speaker_gaze: Marker3D

@export_group("Ayarlar")
## Halatın kesilmesi, plan başladıktan sonra.
@export_range(0.0, 2.0, 0.05, "suffix:s") var cut_delay: float = 0.45
@export_range(0.2, 3.0, 0.05, "suffix:s") var jump_time: float = 0.95
## Barok kılıcını çeker, kamera yükselmeye başladıktan sonra.
@export_range(0.0, 2.0, 0.05, "suffix:s") var draw_delay: float = 0.55
@export_range(0.0, 2.0, 0.05, "suffix:m") var jump_height: float = 0.3
## Hazırlık bundan uzun sürerse harita sahnesiz başlar.
@export_range(0.5, 10.0, 0.5, "suffix:s") var max_prepare_time: float = 4.0
@export_range(1.0, 15.0, 0.5, "suffix:s") var mission_time: float = 6.0

var _is_running: bool = false
var _vehicles: Array[CaravanVehicle] = []
var _wreck: CaravanWreck
var _tweens: Array[Tween] = []
var _mission_tween: Tween
## Sunucuda: sahnenin sonunda ortaya çıkan gerçek goblinler.
var _first_goblins: Array[Enemy] = []

@onready var _black: CanvasLayer = $Siyah
@onready var _mission: Label = $Gorev/Yazi


func _ready() -> void:
	director.starting.connect(_on_starting)
	director.shot_started.connect(_on_shot_started)
	director.ended.connect(_on_ended)
	for vehicle: Node in caravan.get_children():
		_vehicles.append(vehicle as CaravanVehicle)
	_wreck = _vehicles[0] as CaravanWreck
	swinging_log.setup(_wreck.ram_log)
	_mission.hide()
	_black.visible = not _has_played and multiplayer.is_server()


## Sunucuda çalışır: harita hazır olunca BridgeMap çağırır.
func open() -> void:
	if not multiplayer.is_server():
		return
	_clear_bushes()
	if _has_played:
		_start_without_scene()
		return
	_has_played = true
	if not await _prepare_and_play():
		_start_without_scene()


## Siyah ekranın altında oyuncuları kurar ve sahneyi başlatır.
func _prepare_and_play() -> bool:
	var started_at: int = Time.get_ticks_msec()
	_black.show()
	stage.begin(player, _vehicles)
	_spawn_first_goblins()
	# Fizik ve navmesh haritayı görsün, modeller ekran kartına yüklensin.
	for i: int in 3:
		await get_tree().physics_frame
		if not is_inside_tree():
			return true
	if Time.get_ticks_msec() - started_at > int(max_prepare_time * 1000.0):
		return false
	return director.play(sequence)


func _start_without_scene() -> void:
	stage.clear()
	_black.hide()
	if _first_goblins.is_empty():
		_spawn_first_goblins()
	_reveal_first_goblins()
	_show_mission()


# --- Sahne ---

func _on_starting(started: Node) -> void:
	if started != sequence:
		return
	_is_running = true
	if stage.speaker == null:
		# İstemcide hazırlık yok, oyuncular burada kurulur.
		stage.begin(player, _vehicles)
	_black.show()
	_mission.hide()
	player.hide()
	var gear: HeroGear = _get_player_gear()
	if gear != null:
		gear.stow_weapon()
	_wreck.stand()
	swinging_log.hold()
	eye.global_position = cart_eye.global_position
	director.eye_point = eye
	director.wait_condition = func() -> bool: return not subtitles.is_playing()


func _on_shot_started(_sequence: Node, shot: CinematicShot) -> void:
	if not _is_running:
		return
	match shot.event:
		&"intro":
			subtitles.play(&"intro")
		&"cut":
			_black.hide()
			subtitles.stop()
			stage.cut_rope()
			_later(cut_delay, _cut_rope)
		&"jump":
			_jump()
		&"speaker":
			stage.bring_speaker()
		&"talk":
			stage.let_speaker_talk(speaker_gaze.global_position, behind_speaker.global_position)
			subtitles.play(&"soldier")
		&"retreat":
			stage.retreat()
		&"solarion":
			stage.solarion.face(eye.global_position)
			subtitles.play(&"solarion")
		&"solarion_leaves":
			stage.send_solarion_off()
		&"goblins":
			stage.bring_first_fight()
		&"rise":
			subtitles.stop()
			# Kamera başın içinden çıkarken model görünmesin.
			player.hide()
			_later(0.35, player.show)
			_later(draw_delay, _draw_player_weapon.bind(true))
			_show_mission()


func _process(_delta: float) -> void:
	if not _is_running:
		return
	horse_look.global_position = stage.get_horse_position() + Vector3.UP * 1.5
	cart_look.global_position = _wreck.get_center()
	speaker_look.global_position = stage.speaker.global_position + Vector3.UP * 1.3
	solarion_look.global_position = stage.solarion.global_position + Vector3.UP * 1.55


func _cut_rope() -> void:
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


func _on_log_landed() -> void:
	RockfallDust.puff(self, swinging_log.body.global_position, 1.0)
	TopDownCamera.shake_active(0.3)
	AudioManager.play_sfx_at(self, "slam", swinging_log.body.global_position, 0.0, 0.7, 30.0)


## Göz arabanın açık arkasından çıkıp başlangıç noktasındaki kahramanın başına iner. Solarion hemen
## arkadan, basamaktan atlar.
func _jump() -> void:
	var from: Vector3 = eye.global_position
	var move: Callable = func(weight: float) -> void:
		var out: Vector3 = from.lerp(cart_exit.global_position, weight)
		out = out.lerp(cart_exit.global_position.lerp(hero_head.global_position, weight), weight)
		eye.global_position = out + Vector3.UP * sin(weight * PI) * jump_height
	var tween: Tween = _track(create_tween())
	tween.tween_method(move, 0.0, 1.0, jump_time)
	tween.tween_callback(_land)
	_later(jump_time * 0.8, stage.drop_solarion.bind(cart_step.global_position, 0.5))
	_later(jump_time * 0.4, _vehicles[1].shake.bind(0.8))


func _land() -> void:
	player.show()
	TopDownCamera.shake_active(0.25)
	AudioManager.play_sfx_at(self, "melee_hit", player.global_position, -8.0, 0.7)


## Kontrol oyuncuya dönmeden hemen önce: atlansa da bitse de aynı son hâl.
func _on_ended(_sequence: Node, reason: CinematicDirector.EndReason) -> void:
	if not _is_running:
		return
	_is_running = false
	for tween: Tween in _tweens:
		tween.kill()
	_tweens.clear()
	if reason == CinematicDirector.EndReason.LEFT_MAP:
		return
	for landing: Signal in [swinging_log.struck, swinging_log.landed]:
		for connection: Dictionary in landing.get_connections():
			landing.disconnect(connection["callable"])
	subtitles.stop()
	_black.hide()
	_wreck.settle()
	swinging_log.settle()
	stage.clear(reason == CinematicDirector.EndReason.FINISHED)
	player.show()
	if reason != CinematicDirector.EndReason.FINISHED:
		_draw_player_weapon(false)
	if multiplayer.is_server():
		_reveal_first_goblins()
	if not _mission.visible:
		_show_mission()


func _draw_player_weapon(animated: bool) -> void:
	var gear: HeroGear = _get_player_gear()
	if gear != null:
		gear.draw_weapon(animated)


## Sadece silahı sırta asılabilen kahramanlarda vardır (Barok, Solarion).
func _get_player_gear() -> HeroGear:
	var rig := player.get_node_or_null(^"HeroVisuals") as StylizedRig
	return rig.gear if rig != null else null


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


func _clear_bushes() -> void:
	for path: NodePath in cleared_bushes:
		for idx: int in cleared_bushes[path]:
			(get_node(path) as ScatterLayer).break_instance(idx, 0.0)


# --- Yardımcılar ---

func _show_mission() -> void:
	if _mission_tween != null:
		_mission_tween.kill()
	_mission.modulate.a = 0.0
	_mission.show()
	_mission_tween = create_tween()
	_mission_tween.tween_property(_mission, ^"modulate:a", 1.0, 0.5)
	_mission_tween.tween_interval(mission_time)
	_mission_tween.tween_property(_mission, ^"modulate:a", 0.0, 0.8)
	_mission_tween.tween_callback(_mission.hide)


func _later(delay: float, action: Callable) -> void:
	var tween: Tween = _track(create_tween())
	tween.tween_interval(maxf(delay, 0.01))
	tween.tween_callback(action)


func _track(tween: Tween) -> Tween:
	_tweens.append(tween)
	return tween


# --- Debug test tuşu (sadece debug sürümde) ---

## Sunucuda çalışır: O sahneyi baştan oynatır. Sahne sürerken O buraya gelmez (yönetmen keser).
func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not OS.is_debug_build() or key == null or not key.pressed or key.echo or key.physical_keycode != DEBUG_KEY:
		return
	if not multiplayer.is_server() or director.is_playing() or _black.visible or director.find_local_hero() == null:
		return
	get_viewport().set_input_as_handled()
	if player.arpg_hero_data.id != HERO_ID:
		player.apply_hero(HeroCatalog.get_by_id(HERO_ID))
	if not await _prepare_and_play():
		_start_without_scene()
