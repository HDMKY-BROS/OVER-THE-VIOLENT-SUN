class_name BarokOpening
extends Node3D
## Barok'un açılış sahnesi: kervan baskını onun gözünden (issue #170).
##
## Baskının kendisi (kütük, konvoy, goblinler, kaza yeri) CaravanRaid'dedir. Burada sadece Barok'a
## özel olan vardır: planlar, göz, altyazı, Solarion ve ona seslenen asker. Başka bir kahramanın
## açılışı aynı CaravanRaid'i kendi planlarıyla anlatır.
##
## Bakışlar, süreler ve yerler barok_opening.tscn'deki planlarda ve işaretlerdedir. Plan ya gözdendir
## (CinematicLook) ya da dışarıdan bir kameradandır (CinematicShot). Sahnenin başına yeni plan eklemek
## kodu değiştirmez.
##
## Harita açılınca open() çağrılır. Sahne oyun açık kaldıkça bir kez oynar. Oynamazsa ya da atlanırsa
## harita aynı son hâlde açılır (CaravanRaid.finish).
##
## Ağ notu: sahneyi sadece sunucu başlatır (multiplayer.is_server()). Görüntü her bilgisayarda yereldir.

const DEBUG_KEY: Key = KEY_O
const HERO_ID: String = "barok"
const SOLARION_FACE: float = 1.55
const SOLARION_WAIST: float = 0.95

## Oyun kapanana kadar bir kez oynar: ölünce ve ana menüden dönünce tekrarlanmaz.
static var _has_played: bool = false

@export_group("Bağlantılar")
@export var raid: CaravanRaid
@export var director: CinematicDirector
## Kahramanın başı (CinematicDirector.hero_anchor'ın altında).
@export var hero_head: Marker3D
@export var subtitles: CinematicSubtitles

@export_group("İşaretler")
@export var sequence: Node
## Gözün yeri, sahne sırasında kasadan yere taşınır.
@export var eye: Marker3D
@export var cart_eye: Marker3D
## Atlarken geçilen yer: arabanın açık arkası.
@export var cart_exit: Marker3D
## Solarion'un durduğu ve atladığı arka basamak.
@export var cart_step: Marker3D
## Atı, devrilen arabayı, konuşan askeri ve Solarion'u takip eden bakış noktaları.
@export var horse_look: Marker3D
@export var cart_look: Marker3D
@export var speaker_look: Marker3D
@export var solarion_look: Marker3D
@export var behind_speaker: Marker3D
## Askerin konuşurken baktığı yer: gözün biraz yanı.
@export var speaker_gaze: Marker3D
## Konuşan asker. Çocuğu konuşurken durduğu yer.
@export var speaker_spot: Node3D
## Solarion'un yere indiği yer.
@export var solarion_spot: Node3D
## Solarion'un koştuğu orman.
@export var solarion_exit: Node3D
## Solarion'un yere inince sırayla baktığı yerler.
@export var solarion_glances: Array[Marker3D] = []

@export_group("Ayarlar")
@export_range(0.2, 3.0, 0.05, "suffix:s") var jump_time: float = 0.95
## Solarion basamaktan atlar, Barok başını ona çevirmeye başladıktan sonra.
@export_range(0.0, 2.0, 0.05, "suffix:s") var solarion_delay: float = 0.55
@export_range(0.1, 2.0, 0.05, "suffix:s") var solarion_jump_time: float = 0.42
## Konuşan asker çarpmadan bu kadar sonra görünür: at geçene kadar yolun ortasında durmasın.
@export_range(0.0, 10.0, 0.1, "suffix:s") var speaker_delay: float = 2.2
## Barok kılıcını çeker, kamera yükselmeye başladıktan sonra.
@export_range(0.0, 2.0, 0.05, "suffix:s") var draw_delay: float = 0.55
@export_range(0.0, 2.0, 0.05, "suffix:m") var jump_height: float = 0.3
## Hazırlık bundan uzun sürerse harita sahnesiz başlar.
@export_range(0.5, 10.0, 0.5, "suffix:s") var max_prepare_time: float = 4.0

var _is_running: bool = false
var _speaker: StageActor
var _solarion: StageActor
var _tweens: Array[Tween] = []
## Göz Solarion'un neresine bakar (m): atlarken bütün boyu kadrajda kalsın diye beline.
var _solarion_look_height: float = SOLARION_FACE

@onready var _black: CanvasLayer = $Siyah


func _ready() -> void:
	director.starting.connect(_on_starting)
	director.shot_started.connect(_on_shot_started)
	director.ended.connect(_on_ended)
	raid.struck.connect(_on_raid_struck)
	_black.visible = not _has_played and multiplayer.is_server()


## Sunucuda çalışır: harita hazır olunca BridgeMap çağırır.
func open() -> void:
	if not multiplayer.is_server():
		return
	raid.clear_bushes()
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
	_prepare()
	# Fizik ve navmesh haritayı görsün, modeller ekran kartına yüklensin.
	for i: int in 3:
		await get_tree().physics_frame
		if not is_inside_tree():
			return true
	if Time.get_ticks_msec() - started_at > int(max_prepare_time * 1000.0):
		return false
	return director.play(sequence)


func _prepare() -> void:
	raid.prepare()
	_speaker = raid.stage.add_guest(StageActor.create_human(HumanModel.Kind.SOLDIER, "KonusanAsker"), speaker_spot)
	_speaker.hide()
	_solarion = raid.stage.add_guest(StageActor.create_hero(HeroCatalog.create_solarion()), solarion_spot)
	_solarion.get_gear().stow_weapon()
	_solarion.get_gear().set_halo(false)
	_solarion.hide()


func _start_without_scene() -> void:
	_black.hide()
	raid.start_quietly()


# --- Sahne ---

func _on_starting(started: Node) -> void:
	if started != sequence:
		return
	_is_running = true
	if not is_instance_valid(_speaker):
		# İstemcide hazırlık yok, oyuncular burada kurulur.
		_prepare()
	_black.show()
	raid.player.hide()
	var gear: HeroGear = _get_player_gear()
	if gear != null:
		gear.stow_weapon()
	raid.hold()
	eye.global_position = cart_eye.global_position
	director.eye_point = eye
	director.wait_condition = func() -> bool: return not subtitles.is_playing()


func _on_shot_started(_sequence: Node, shot: CinematicShot) -> void:
	if not _is_running:
		return
	_solarion_look_height = SOLARION_WAIST if shot.event == &"solarion_jump" else SOLARION_FACE
	match shot.event:
		&"intro":
			subtitles.play(&"intro")
		&"cut":
			_black.hide()
			subtitles.stop()
			raid.cut_rope()
		&"jump":
			_jump()
		&"solarion_jump":
			_later(solarion_delay, _drop_solarion)
		&"speaker":
			_speaker.move_along(raid.stage.find_path(_speaker.global_position, speaker_spot.get_child(0).global_position), 5.8)
		&"talk":
			_let_speaker_talk()
			subtitles.play(&"soldier")
		&"retreat":
			_speaker.pant(1.0)
			_later(0.2, raid.stage.send_away.bind(_speaker, 4.3))
			raid.stage.retreat()
		&"solarion":
			_solarion.face(eye.global_position)
			subtitles.play(&"solarion")
		&"solarion_leaves":
			_send_solarion_off()
		&"goblins":
			raid.stage.bring_first_fight()
		&"rise":
			subtitles.stop()
			# Kamera başın içinden çıkarken model görünmesin.
			raid.player.hide()
			_later(0.35, raid.player.show)
			_later(draw_delay, _draw_player_weapon.bind(true))
			raid.show_mission()


func _process(_delta: float) -> void:
	if not _is_running:
		return
	horse_look.global_position = raid.get_hero_horse_position() + Vector3.UP * 1.5
	cart_look.global_position = raid.get_crash_center()
	speaker_look.global_position = _speaker.global_position + Vector3.UP * 1.3
	solarion_look.global_position = _solarion.global_position + Vector3.UP * _solarion_look_height


func _on_raid_struck() -> void:
	if _is_running:
		_later(speaker_delay, _speaker.show)


## Göz arabanın açık arkasından çıkıp başlangıç noktasındaki kahramanın başına iner.
func _jump() -> void:
	var from: Vector3 = eye.global_position
	var move: Callable = func(weight: float) -> void:
		var out: Vector3 = from.lerp(cart_exit.global_position, weight)
		out = out.lerp(cart_exit.global_position.lerp(hero_head.global_position, weight), weight)
		eye.global_position = out + Vector3.UP * sin(weight * PI) * jump_height
	var tween: Tween = _track(create_tween())
	tween.tween_method(move, 0.0, 1.0, jump_time)
	tween.tween_callback(_land)
	_later(jump_time * 0.4, raid.get_hero_vehicle().shake.bind(0.8))


func _land() -> void:
	raid.player.show()
	TopDownCamera.shake_active(0.25)
	AudioManager.play_sfx_at(self, "melee_hit", raid.player.global_position, -8.0, 0.7)
	# Barok önüne bakarken Solarion arabadan çıkıp basamağa basar, başını tavanın altından eğer.
	_solarion.global_position = cart_step.global_position
	_solarion.bend_knees(0.3)
	_solarion.show()


# --- Solarion ---

## Basamaktan yere atlar: dizleri kırılır, doğrulur, etrafına bakar.
func _drop_solarion() -> void:
	var from: Vector3 = _solarion.global_position
	var to: Vector3 = StageActor.snap_to_ground(get_world_3d(), solarion_spot.global_position)
	var hop: Callable = func(weight: float) -> void:
		_solarion.global_position = from.lerp(to, weight) + Vector3.UP * sin(weight * PI) * 0.22
		_solarion.bend_knees(lerpf(0.3, 0.05, sin(weight * PI)))
	var tween: Tween = _track(create_tween())
	tween.tween_method(hop, 0.0, 1.0, solarion_jump_time)
	tween.tween_callback(raid.get_hero_vehicle().shake.bind(0.6))
	tween.tween_method(_solarion.bend_knees, 0.3, 0.42, 0.10).set_ease(Tween.EASE_OUT)
	tween.tween_method(_solarion.bend_knees, 0.42, 0.0, 0.55).set_trans(Tween.TRANS_SINE)
	for glance: Marker3D in solarion_glances:
		tween.tween_callback(_solarion.face.bind(glance.global_position))
		tween.tween_interval(0.5)


## Gideceği yöne döner, asasını sırtından alır, kaldırıp çemberini yakar, sonra koşar.
func _send_solarion_off() -> void:
	var path: PackedVector3Array = raid.stage.find_path(_solarion.global_position, solarion_exit.global_position)
	_later(0.5, _solarion.face.bind(path[1]))
	_later(0.6, _solarion.get_gear().draw_weapon.bind(true))
	_later(1.3, _solarion.gesture.bind("solarion_r"))
	_later(1.45, _solarion.get_gear().set_halo.bind(true, true))
	_later(2.6, _solarion.move_along.bind(path, 5.6))


# --- Konuşan asker ---

## Barok'a bakar, nefes nefesedir. Bir an arkasına döner.
func _let_speaker_talk() -> void:
	_speaker.face(speaker_gaze.global_position)
	_speaker.pant(2.6)
	for delay: float in [3.3, 6.9]:
		_later(delay, _speaker.face.bind(behind_speaker.global_position))
		_later(delay + 0.85, _speaker.face.bind(speaker_gaze.global_position))


# --- Bitiş ---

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
	subtitles.stop()
	_black.hide()
	raid.finish(reason == CinematicDirector.EndReason.FINISHED)
	raid.player.show()
	if reason != CinematicDirector.EndReason.FINISHED:
		_draw_player_weapon(false)


func _draw_player_weapon(animated: bool) -> void:
	var gear: HeroGear = _get_player_gear()
	if gear != null:
		gear.draw_weapon(animated)


## Sadece silahı sırta asılabilen kahramanlarda vardır (Barok, Solarion).
func _get_player_gear() -> HeroGear:
	var rig := raid.player.get_node_or_null(^"HeroVisuals") as StylizedRig
	return rig.gear if rig != null else null


# --- Yardımcılar ---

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
	if raid.player.arpg_hero_data.id != HERO_ID:
		raid.player.apply_hero(HeroCatalog.get_by_id(HERO_ID))
	if not await _prepare_and_play():
		_start_without_scene()
