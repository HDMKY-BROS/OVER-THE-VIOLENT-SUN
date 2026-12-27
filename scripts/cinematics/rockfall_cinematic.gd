class_name RockfallCinematic
extends Node3D
## Kaya düşmesi sahnesi (issue #169): kahramanın gözünden geçidin kapanışı.
##
## Bakışlar ve süreler rockfall_cinematic.tscn'deki planlardadır. Planın event'i gelince burası
## geçidi (GateSequence), görüntü oyuncularını (RockfallStage) ve sarsıntıyı yönetir.
## Kahraman geçitten uzaksa göz planları yerine sabit kameralı kısa sahne oynar.
## Kahramanın gözünün önü kapalıysa göz, meydandaki sabit işarette durur. Kahraman ışınlanmaz.
##
## Ağ notu: sahneyi sunucu başlatır, kayaları sadece sunucu düşürür. Görüntü her bilgisayarda yerel.

@export_group("Bağlantılar")
@export var director: CinematicDirector
@export var gate: GateSequence
@export var stage: RockfallStage
## Kahramanın başı ve omzunun arkası (CinematicDirector.hero_anchor'ın altında).
@export var hero_head: Marker3D
@export var hero_shoulder: Marker3D

@export_group("Sahneler")
@export var eye_sequence: Node
@export var far_sequence: Node

@export_group("İşaretler")
## Kahramanın önü kapalıysa gözün durduğu yer.
@export var fallback_eye: Marker3D
## Gözün görmesi gereken yerler. Biri kapalıysa fallback_eye kullanılır.
@export var must_see: Array[Marker3D] = []
## Kayaları takip eden bakış noktası, sahne sırasında taşınır.
@export var rock_look: Marker3D
@export var barrel_point: Node3D
## Koşanların kaya hattının doğusunda gittiği yer.
@export var exit_point: Node3D

@export_group("Ayarlar")
## Kahraman geçitten bundan uzaksa göz planları atlanır.
@export_range(5.0, 200.0, 1.0, "suffix:m") var eye_max_distance: float = 40.0
## Gerçek sivil azsa bu sayıya görüntü sivillerle tamamlanır, en az 2 tanesi hep koşar.
@export_range(0, 8) var runner_count: int = 4
@export_range(0.5, 20.0, 0.5) var rock_follow_speed: float = 5.0
## Patlamadan ne kadar sonra kayalar kopar.
@export_range(0.0, 2.0, 0.05, "suffix:s") var rock_delay: float = 0.2
## Uzak sahne daha kısadır: kayalar 7. saniyeden önce düşmesin diye daha geç kopar.
@export_range(0.0, 2.0, 0.05, "suffix:s") var far_rock_delay: float = 0.8
## Patlamadan ne kadar sonra toz dalgası yola çıkar ve kaç saniyede göze varır.
@export_range(0.0, 6.0, 0.05, "suffix:s") var wave_delay: float = 2.05
@export_range(0.2, 3.0, 0.05, "suffix:s") var wave_time: float = 0.8
## Toz dalgası gözden en fazla bu kadar uzakta başlar.
@export_range(3.0, 40.0, 0.5, "suffix:m") var wave_distance: float = 13.0

var _is_running: bool = false
var _is_following_rocks: bool = false
## Patlamadan beri geçen süre. Eksi: henüz patlamadı.
var _since_blast: float = -1.0
var _wave_sent: bool = false
var _rock_delay_now: float = 0.0


func _ready() -> void:
	director.starting.connect(_on_starting)
	director.shot_started.connect(_on_shot_started)
	director.ended.connect(_on_ended)


func is_playing() -> bool:
	return _is_running


## Sunucuda çalışır. Ayakta kahraman yoksa false döner, olay sahnesiz sürer.
func play() -> bool:
	var hero: Player = director.find_local_hero()
	if hero == null:
		return false
	var distance: float = hero.global_position.distance_to(gate.global_position)
	return director.play(eye_sequence if distance <= eye_max_distance else far_sequence)


func _on_starting(sequence: Node) -> void:
	if sequence != eye_sequence and sequence != far_sequence:
		return
	_is_running = true
	_is_following_rocks = false
	_since_blast = -1.0
	_wave_sent = false
	_rock_delay_now = rock_delay if sequence == eye_sequence else far_rock_delay
	rock_look.global_position = barrel_point.global_position
	director.wait_condition = gate.is_east_clear
	var uses_hero_eye: bool = sequence == eye_sequence and _can_see_from(hero_head.global_position)
	director.eye_point = hero_head if uses_hero_eye else fallback_eye
	# Toz dalgası sadece göz sahnesinde gelir.
	_wave_sent = sequence != eye_sequence
	if sequence == eye_sequence:
		(eye_sequence.get_child(0) as CinematicShot).camera_point = hero_shoulder if uses_hero_eye else null
	var exits: Array[Vector3] = []
	for i: int in 6:
		exits.append(exit_point.global_position + Vector3(i % 2, 0.0, i - 2.5) * 1.3)
	stage.begin(director.eye_point.global_position, exits)
	if sequence == eye_sequence:
		stage.hide_real_ones()


func _on_shot_started(sequence: Node, shot: CinematicShot) -> void:
	if not _is_running:
		return
	match shot.event:
		&"hold_line":
			gate.call_retreat(stage.gate_point.global_position)
			stage.enter_plaza(maxi(runner_count - _count_civilians_behind(), 2))
			stage.fade_blockers()
		&"fuse":
			stage.light_fuse()
		&"blast":
			stage.blast()
			_since_blast = 0.0
			if gate.mountain_break != null:
				gate.mountain_break.cover()
			RockfallDust.blast(self, barrel_point.global_position)
			TopDownCamera.shake_active(0.8)
			AudioManager.play_sfx_at(self, "explosion", barrel_point.global_position, 5.0, 0.9, 40.0)
		&"rocks":
			_is_following_rocks = true
			gate.drop_rocks_now()
		&"closed":
			_is_following_rocks = false
			stage.return_to_ledge()
			if sequence == far_sequence:
				gate.start_lingering_dust(false)
				gate.start_ground_smoke()
		&"leave":
			gate.start_lingering_dust(false)
			stage.leave_plaza()
			stage.return_hidden()


func _process(delta: float) -> void:
	if _is_running and _since_blast >= 0.0:
		_since_blast += delta
		if _since_blast >= _rock_delay_now:
			gate.drop_rocks_now()
		if _since_blast >= wave_delay and not _wave_sent:
			_wave_sent = true
			_send_wave()
			gate.start_ground_smoke()
	if _is_following_rocks:
		rock_look.global_position = rock_look.global_position.lerp(gate.get_falling_point(), 1.0 - exp(-rock_follow_speed * delta))


## Kontrol oyuncuya dönmeden hemen önce. Yarıda kalan olay son hâline gelir.
func _on_ended(_sequence: Node, reason: CinematicDirector.EndReason) -> void:
	if not _is_running:
		return
	_is_running = false
	_is_following_rocks = false
	stage.clear()
	if reason != CinematicDirector.EndReason.LEFT_MAP:
		gate.finish_now()
		gate.settle_dust()


## Kayaların tozu gözün üstünden geçer ve ekranı kaplar.
func _send_wave() -> void:
	var eye: Vector3 = director.eye_point.global_position
	var from: Vector3 = gate.rocks_root.global_position
	from.y = eye.y
	RockfallDust.wave(self, eye + (from - eye).limit_length(wave_distance), eye, wave_time)


## Göz buradan önemli yerleri görüyor mu. Karakterler engel sayılmaz.
func _can_see_from(eye: Vector3) -> bool:
	for point: Marker3D in must_see:
		if director.find_obstacle(eye, point.global_position) >= 0.0:
			return false
	return true


## Kurtarılmış, geçide koşan ve henüz gözün arkasında ya da yanında olan gerçek siviller.
func _count_civilians_behind() -> int:
	var eye: Vector3 = director.eye_point.global_position
	var to_gate: Vector3 = eye.direction_to(stage.gate_point.global_position)
	var count: int = 0
	for node: Node in get_tree().get_nodes_in_group(&"civilians"):
		var to: Vector3 = (node as Node3D).global_position - eye
		if to.length() < 12.0 and to.dot(to_gate) < 3.0:
			count += 1
	return count
