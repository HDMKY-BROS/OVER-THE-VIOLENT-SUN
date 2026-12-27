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
## Solarion'un asasını yandan savurup gobline indirdiği vuruş (StylizedRig.play_step).
const STAFF_BLOW: Dictionary = {"clip": "skill_w", "start": 0.33, "impact": 0.445, "end": 0.6, "windup": 0.3, "recovery": 0.55}
## Barok'a kalkan satır: tepede bekler, inemeden Solarion yetişir.
const RAISED_CLEAVER: Dictionary = {"clip": "1H_Melee_Attack_Jump_Chop", "start": 0.2, "impact": 0.42, "end": 0.46, "windup": 0.65, "recovery": 2.5, "ease": 1.0}
## Kor Sıçraması'nın renkleri (SolarionKit).
const FLAME: Color = Color(1.0, 0.38, 0.18)
const SPARK: Color = Color(1.0, 0.6, 0.2)
## Yere düşen goblin en az bu kadar yatar, sonra kamera başka yöne bakarken kaybolur (s).
const BODY_TIME: float = 3.0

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
## Barok'a arkadan saldıran goblin. Çocuğu vurmaya kalktığı yer.
@export var attacker_spot: Node3D
@export var attacker_look: Marker3D
## Solarion'un ona vururken durduğu yer.
@export var rescue_spot: Marker3D
## Solarion'un tetikte beklerken sırayla baktığı yerler.
@export var solarion_glances: Array[Marker3D] = []

@export_group("Ayarlar")
@export_range(0.2, 3.0, 0.05, "suffix:s") var jump_time: float = 0.95
## Solarion basamaktan atlar, Barok başını ona çevirmeye başladıktan sonra.
@export_range(0.0, 2.0, 0.05, "suffix:s") var solarion_delay: float = 0.55
@export_range(0.1, 2.0, 0.05, "suffix:s") var solarion_jump_time: float = 0.42
## Solarion arkadaki goblini bu kadar sonra görür (08_Atlayis başladıktan sonra).
@export_range(0.0, 5.0, 0.05, "suffix:s") var notice_delay: float = 1.9
## Gördükten bu kadar sonra asası gobline değer.
@export_range(1.3, 4.0, 0.05, "suffix:s") var blow_delay: float = 1.5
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
var _attacker: StageActor
## Goblin düşeli geçen süre. Düşmediyse -1.
var _body_time: float = -1.0
var _is_solarion_watching: bool = false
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
	_attacker = raid.stage.add_guest(StageActor.create_goblin("goblin"), attacker_spot)
	_attacker.hold_cleaver()
	_attacker.hide()
	_body_time = -1.0
	_is_solarion_watching = false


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
			_later(maxf(notice_delay - 1.3, 0.0), _sneak_up)
			_later(notice_delay, _rescue_barok)
		&"rescue_talk":
			_solarion.face(eye.global_position)
			_solarion.set_steady(true)
			subtitles.play(&"rescue")
		&"lookout":
			_solarion.set_steady(false)
			_solarion.move_along(PackedVector3Array([solarion_spot.global_position]), 2.6)
			_is_solarion_watching = true
			_later(1.0, _watch_around.bind(0))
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
			_is_solarion_watching = false
			_solarion.face(eye.global_position)
			_solarion.set_steady(true)
			raid.stage.show_first_fight()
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


func _process(delta: float) -> void:
	if not _is_running:
		return
	horse_look.global_position = raid.get_hero_horse_position() + Vector3.UP * 1.5
	cart_look.global_position = raid.get_crash_center()
	speaker_look.global_position = _speaker.global_position + Vector3.UP * 1.3
	solarion_look.global_position = _solarion.global_position + Vector3.UP * _solarion_look_height
	attacker_look.global_position = _attacker.global_position + Vector3.UP * (1.0 if _body_time < 0.0 else 0.55)
	if _body_time >= 0.0:
		_body_time += delta
		if _body_time > BODY_TIME and not raid.stage.is_in_frame(_attacker):
			_attacker.hide()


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

## Basamaktan yere atlar: dizleri kırılır, doğrulur, Barok'a bakar.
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
	_later(solarion_jump_time + 0.2, _solarion.face.bind(hero_head.global_position))
	_later(solarion_jump_time + 0.3, _solarion.set_steady.bind(true))


## Goblin Barok'un arkasından yaklaşır, dibinde satırını kaldırır.
func _sneak_up() -> void:
	_attacker.show()
	_attacker.face(raid.player.global_position)
	_attacker.arrived.connect(_attacker.perform.bind(RAISED_CLEAVER), CONNECT_ONE_SHOT)
	_attacker.move_along(PackedVector3Array([attacker_spot.get_child(0).global_position]), 4.6)


## Bakışı Barok'un arkasına kayar, asasını çeker, yanından geçip gobline indirir.
func _rescue_barok() -> void:
	var goblin_at: Vector3 = attacker_spot.get_child(0).global_position
	_solarion.set_steady(false)
	_solarion.face(goblin_at)
	_solarion.get_gear().draw_weapon(true)
	_later(0.5, _solarion.move_along.bind(PackedVector3Array([rescue_spot.global_position]), 6.2))
	_later(blow_delay - float(STAFF_BLOW["windup"]), _solarion.perform.bind(STAFF_BLOW))
	_later(blow_delay, _burn_attacker)


## Asa değdi: kısa alev, goblin tutuşur, geriye savrulup düşer.
func _burn_attacker() -> void:
	_body_time = 0.0
	var from: Vector3 = _attacker.global_position
	var away: Vector3 = (from - raid.player.global_position).normalized() + (from - _solarion.global_position).normalized() * 0.6
	var to: Vector3 = StageActor.snap_to_ground(get_world_3d(), from + away.normalized() * 1.9)
	var fly: Callable = func(weight: float) -> void:
		_attacker.global_position = from.lerp(to, weight) + Vector3.UP * sin(weight * PI) * 0.4
	_attacker.die()
	_track(create_tween()).tween_method(fly, 0.0, 1.0, 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	# İstemciye VfxHelper gönderir, sahne orada da oynadığı için iki kez görünmesin.
	if multiplayer.is_server():
		VfxHelper.spawn_burst(self, from, 0.34, FLAME, 0.16)
		VfxHelper.spawn_sparks(self, from + Vector3.UP * 0.2, SPARK, 8, 1.1)
	RockfallDust.flames(_attacker, from + Vector3.UP * 0.6).stop_after(1.7)
	_later(1.2, func() -> void: RockfallDust.smolder(_attacker, _attacker.global_position + Vector3.UP * 0.25))
	TopDownCamera.shake_active(0.2)
	AudioManager.play_sfx_at(self, "melee_hit", from, 0.0, 0.8)


## Tetikte: gözü sırayla çevrede.
func _watch_around(index: int) -> void:
	if not _is_solarion_watching:
		return
	_solarion.face(solarion_glances[index % solarion_glances.size()].global_position)
	_later(randf_range(1.3, 2.1), _watch_around.bind(index + 1))


## Gideceği yöne döner, elindeki asayı kaldırıp çemberini yakar, sonra koşar.
func _send_solarion_off() -> void:
	var path: PackedVector3Array = raid.stage.find_path(_solarion.global_position, solarion_exit.global_position)
	_solarion.set_steady(false)
	_later(0.5, _solarion.face.bind(path[1]))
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
