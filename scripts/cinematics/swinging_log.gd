class_name SwingingLog
extends Node3D
## Çamın dalına iki halatla asılı kütük: gergi halatı kesilince kopup savrulur, bir an sonra kütük kendi
## ağırlığıyla sallanır, hedefe çarpar, askı halatları kopar, kütük yere düşüp seker, dönerek son yerine
## yuvarlanır. Kopuk uçlar dalda, kütükte ve gergi ağacında kalır (issue #170). Fizik simülasyonu değildir, hep aynı yolu izler.
##
## Kütük haritadadır (CaravanWreck.ram_log), sahnedeki yeri son yeridir, çarpışma kutusu da oradadır. Ağ notu: sadece görüntüdür, her bilgisayarda yerelde çalışır.

signal struck
signal landed

enum State { RESTING, HELD, LOOSE, SWINGING, FLYING }

const GRAVITY: float = 9.8
## Kütükteki sarımların yeri, yerelde: askılar üstte, gergi altta (ram_log.glb'deki sarımlarla aynı).
const HANG_TIE: Vector3 = Vector3(0.0, 0.4, 1.22)
const TAIL_TIE: Vector3 = Vector3(0.0, -0.4, 1.55)
## Kopunca dalda ve kütükte kalan uçların boyu (m).
const BRANCH_STUBS: Array[float] = [1.05, 0.75]
const LOG_STUBS: Array[float] = [1.0, 1.3]
const TAIL_STUB: float = 1.1
const TREE_STUB: float = 0.9

## Asıldığı yer: dalın ortası.
@export var pivot: Node3D
## Dala sarılı iki düğümün altı.
@export var branch_ties: Array[Node3D] = []
## Çarpacağı yer. Savrulma bu yöne doğrudur.
@export var target: Node3D
## Gergi halatının bağlandığı yer.
@export var tie_point: Node3D
@export_group("Ayarlar")
@export_range(1.0, 10.0, 0.1, "suffix:m") var rope_length: float = 4.9
@export_range(10.0, 85.0, 1.0, "suffix:°") var pull_angle: float = 60.0
## En alt noktayı bu kadar geçince çarpar.
@export_range(0.0, 60.0, 1.0, "suffix:°") var strike_angle: float = 22.0
@export_range(0.2, 4.0, 0.05, "suffix:s") var fly_time: float = 1.3
## Halat kopunca kütük bu kadar sonra harekete geçer.
@export_range(0.0, 1.0, 0.01, "suffix:s") var loose_time: float = 0.25
## Halat, bağlı olduğu yerden bu kadar uzakta kesilir.
@export_range(0.1, 3.0, 0.05, "suffix:m") var cut_distance: float = 0.95
## Yere vurunca bu kadar seker.
@export_range(0.0, 2.0, 0.05, "suffix:m") var bounce_height: float = 0.28
## Yerde kendi ekseninde kaç tam tur döner.
@export_range(0, 3) var roll_turns: int = 1
@export_range(0.5, 5.0, 0.05, "suffix:m") var half_length: float = 1.75
@export var rope_material: Material

## Kütük modeli, uzunluğu Z ekseninde.
var body: Node3D

var _rest: Transform3D
var _state: State = State.RESTING
var _angle: float = 0.0
var _speed: float = 0.0
var _fly: float = 0.0
var _from: Transform3D
## İki askı halatı, kütükte kalan gergi parçası, ağaçta kalan parça.
var _ropes: Array[MeshInstance3D] = []
var _strands: RopeStrands
## Halat kopalı geçen süre.
var _loose: float = 0.0
var _cut_point: Vector3


func _ready() -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.035
	mesh.bottom_radius = 0.035
	mesh.height = 1.0
	mesh.radial_segments = 6
	mesh.material = rope_material
	for i: int in 4:
		var rope := MeshInstance3D.new()
		rope.mesh = mesh
		add_child(rope)
		rope.hide()
		_ropes.append(rope)
	_strands = RopeStrands.new(rope_material, 6)
	add_child(_strands)


## log_model: haritadaki kütük, son yerindeyken.
func setup(log_model: Node3D) -> void:
	body = log_model
	_rest = body.global_transform
	_strands.log_body = body
	_strands.ground_height = tie_point.global_position.y - tie_point.position.y
	settle()


func hold() -> void:
	# Haritada arabanın çocuğudur: yürüyen arabayla birlikte gitmesin.
	body.top_level = true
	_state = State.HELD
	_angle = -deg_to_rad(pull_angle)
	_speed = 0.0
	_strands.clear()
	_place_on_ropes()


## Halat koptuktan sonra çarpmaya kadar geçecek süre (s).
func get_strike_time() -> float:
	const STEP: float = 1.0 / 60.0
	var angle: float = -deg_to_rad(pull_angle)
	var angular: float = 0.0
	var time: float = loose_time
	while angle < deg_to_rad(strike_angle):
		angular += -GRAVITY / rope_length * sin(angle) * STEP
		angle += angular * STEP
		time += STEP
	return time


## Gergi halatı koptu.
func release() -> void:
	if _state == State.HELD:
		_state = State.LOOSE
		_loose = 0.0
		_cut_point = tie_point.global_position.move_toward(_get_tail(), cut_distance)


## Hemen son yerine geçer. Sahne atlandıysa kopuk uçlar da durulmuş görünür.
func settle() -> void:
	_state = State.RESTING
	body.top_level = false
	body.global_transform = _rest
	if _strands.is_empty():
		_break_ropes(false)
		_strands.rest()


func _process(delta: float) -> void:
	match _state:
		State.LOOSE:
			_loose += delta
			if _loose >= loose_time:
				_state = State.SWINGING
			_place_on_ropes()
		State.SWINGING:
			_loose += delta
			_speed += -GRAVITY / rope_length * sin(_angle) * delta
			_angle += _speed * delta
			_place_on_ropes()
			if _angle >= deg_to_rad(strike_angle):
				_state = State.FLYING
				_fly = 0.0
				_from = body.global_transform
				_break_ropes(true)
				struck.emit()
		State.FLYING:
			_fly += delta / fly_time
			if _fly >= 1.0:
				settle()
				landed.emit()
				return
			_place_in_air()


## Yatay kalarak sallanır: iki halat da aynı boyda.
func _place_on_ropes() -> void:
	var direction: Vector3 = target.global_position - pivot.global_position
	direction.y = 0.0
	direction = direction.normalized()
	var at: Vector3 = pivot.global_position + direction * sin(_angle) * rope_length + Vector3.DOWN * cos(_angle) * rope_length
	body.global_transform = Transform3D(Basis.looking_at(direction), at)
	for i: int in 2:
		_stretch(_ropes[i], branch_ties[i].global_position, body.global_transform * _get_hang_tie(i))
	if _state == State.HELD:
		_stretch(_ropes[2], _get_tail(), tie_point.global_position)
		_ropes[3].hide()
	else:
		_whip()


## Gergi halatının kütükteki ucu.
func _get_tail() -> Vector3:
	return body.global_transform * TAIL_TIE


## Öndeki (0) ve arkadaki (1) askının kütükteki yeri. Kütüğün önü -Z.
func _get_hang_tie(index: int) -> Vector3:
	return HANG_TIE * Vector3(1.0, 1.0, -1.0 if index == 0 else 1.0)


## Bütün halatlar kopar, uçları kalır. is_taut: çarpma anı, uçlar gergin yerinden savrulur.
func _break_ropes(is_taut: bool) -> void:
	for rope: MeshInstance3D in _ropes:
		rope.hide()
	for i: int in 2:
		var from: Vector3 = branch_ties[i].global_position
		var down: Vector3 = from.direction_to(body.global_transform * _get_hang_tie(i)) if is_taut else Vector3.DOWN
		# Gerginlik boşalınca uçlar bağlı oldukları yere doğru sıçrar.
		var side: Vector3 = body.global_basis.x * (2.5 if i == 0 else -2.0)
		_strands.add(branch_ties[i], Vector3.ZERO, BRANCH_STUBS[i], down, side - down * 4.0 if is_taut else Vector3.ZERO)
		# Kütüğün üstündeki uç dik dengede kalmasın, yana devrilsin.
		_strands.add(body, _get_hang_tie(i), LOG_STUBS[i], side - down, side + down * 2.0 if is_taut else Vector3.ZERO)
	_strands.add(body, TAIL_TIE, TAIL_STUB, Vector3.DOWN, Vector3.ZERO)
	# Boyu yere kadar olan yükseklikten uzun: yana doğru serilir.
	_strands.add(tie_point, Vector3.ZERO, TREE_STUB, tie_point.global_position.direction_to(pivot.global_position) * Vector3(1.0, 0.0, 1.0), Vector3.ZERO)


## Kopan halat: uzun parça gerginliğin boşalmasıyla kütüğe doğru savrulup sarkar, ağaçtaki kısa parça
## yere düşer.
func _whip() -> void:
	var tail: Vector3 = _get_tail()
	var snap: float = 1.0 - exp(-_loose * 9.0)
	var back: Vector3 = _cut_point - tail
	var length: float = back.length()
	# Uç önce yukarı savrulur, sonra aşağı düşer.
	var side: Vector3 = back.cross(Vector3.UP).normalized()
	var end: Vector3 = back.normalized().lerp(Vector3.DOWN, clampf(_loose * 1.6 - 0.15, 0.0, 0.85)).normalized()
	end += side * sin(_loose * 13.0) * 0.3 * exp(-_loose * 2.0) + Vector3.UP * sin(minf(_loose * 11.0, PI)) * 0.22
	_stretch(_ropes[2], tail, tail + end.normalized() * length * lerpf(1.0, 0.62, snap))
	var tie: Vector3 = tie_point.global_position
	var stub: Vector3 = _cut_point - tie
	var fall: float = clampf(_loose * 3.2, 0.0, 1.0)
	var low: Vector3 = Vector3(stub.x, 0.0, stub.z).normalized() * stub.length() * 0.45 + Vector3.DOWN * stub.length() * 0.75
	_stretch(_ropes[3], tie, tie + stub.lerp(low, fall * fall) - side * sin(fall * PI) * 0.3)


func _place_in_air() -> void:
	# Çarpma onu durdurur: önce olduğu yere düşer, sonra arabanın dibine yuvarlanır.
	var weight: float = smoothstep(0.2, 1.0, _fly)
	var at: Vector3 = _from.origin.lerp(_rest.origin, weight)
	# Düşer, sonra giderek küçülen iki sekme.
	if _fly < 0.4:
		at.y = lerpf(_from.origin.y, _rest.origin.y, pow(_fly / 0.4, 2.0))
	elif _fly < 0.75:
		at.y = _rest.origin.y + sin((_fly - 0.4) / 0.35 * PI) * bounce_height
	else:
		at.y = _rest.origin.y + sin((_fly - 0.75) / 0.25 * PI) * bounce_height * 0.25
	var turn: Quaternion = _from.basis.get_rotation_quaternion().slerp(_rest.basis.get_rotation_quaternion(), weight)
	var roll := Quaternion(Vector3.BACK, TAU * roll_turns * ease(_fly, 0.5))
	body.global_transform = Transform3D(Basis(turn * roll), at)


func _stretch(rope: MeshInstance3D, from: Vector3, to: Vector3) -> void:
	rope.show()
	rope.global_transform = RopeStrands.get_segment(from, to)
