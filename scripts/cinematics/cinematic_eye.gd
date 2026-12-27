class_name CinematicEye
extends RefCounted
## Kahramanın gözü: başın dönüşünü ve bedenin hareketini hesaplar (issue #169).
##
## Dönüş bir yaydır: hızlı başlar, hedefi hafifçe geçer, geri oturur. Hızı sınırlıdır.
## Beden: nefes, ağırlık değiştirme, sendeleme, çömelme. Baş, durduğu yerden MAX_OFFSET'ten
## fazla uzaklaşmaz. Hepsi amount ile büyür ya da küçülür.
##
## Ağ notu: sadece görüntüdür, her bilgisayarda yerelde çalışır.

const MAX_OFFSET: float = 0.5
const MAX_ROLL: float = deg_to_rad(3.0)
const MAX_PITCH: float = deg_to_rad(80.0)
## Yaylar kare hızından bağımsız olsun diye bu adımla hesaplanır (s).
const SUBSTEP: float = 1.0 / 120.0
const STEP_PACE: float = 5.0
const CROUCH_PACE: float = 6.0
const ROLL_PACE: float = 7.0
## İrkilme: başın ilk hızı (yukarı-aşağı rad/s, yana yatma rad/s, çökme m/s).
const FLINCH_PITCH: float = 2.6
const FLINCH_ROLL: float = 1.0
const FLINCH_DROP: float = 1.6
## Baş sallama: iki küçük eğilme, ikincisi daha hafif.
const NOD_TIME: float = 0.9
const NOD_PITCH: float = 0.1
## Yorgun -> panik (energy 0 -> 1).
const BREATH_RATE: Vector2 = Vector2(0.55, 1.0)
const BREATH_HEIGHT: Vector2 = Vector2(0.085, 0.06)
const BREATH_PITCH: Vector2 = Vector2(0.026, 0.02)
const SWAY_HEAD: Vector2 = Vector2(0.03, 0.055)
const SWAY_RATE: Vector2 = Vector2(0.5, 1.5)
## Ağırlığın bir ayaktan öbürüne geçmesi (m) ve hızı (1/s).
const SHIFT_SIZE: float = 0.13
const SHIFT_RATE: float = 0.33

## Hareket miktarı: 0 sabit kamera, 1 belirgin, 1.8 çok hareketli.
var amount: float = 1.0
## rad/s
var max_turn_speed: float = deg_to_rad(340.0)

var _look: CinematicLook
## Bu plana bakalı geçen süre.
var _look_time: float = 0.0
var _yaw: float = 0.0
var _pitch: float = 0.0
var _yaw_speed: float = 0.0
var _pitch_speed: float = 0.0
var _roll: float = 0.0
var _roll_speed: float = 0.0
var _step: Vector2 = Vector2.ZERO
var _step_speed: Vector2 = Vector2.ZERO
var _step_target: Vector2 = Vector2.ZERO
var _drop: float = 0.0
var _drop_speed: float = 0.0
var _energy: float = 0.0
var _breath: float = 0.0
var _sway_time: float = 0.0
var _shift_time: float = 0.0
var _noise := FastNoiseLite.new()


## Sahnenin ilk göz planında: baş zaten hedefe bakıyordur, savrularak başlamaz.
func start(look: CinematicLook, home: Vector3) -> void:
	_noise.frequency = 1.0
	var angles: Vector2 = _get_angles(home, look)
	_yaw = angles.x
	_pitch = angles.y
	_energy = look.energy
	set_look(look, home)


func set_look(look: CinematicLook, home: Vector3) -> void:
	_look = look
	_look_time = 0.0
	# Sendeleme dünyada sabit bir yöne olsun, baş dönünce beden de dönmesin.
	var yaw: float = _get_angles(home, look).x
	_step_target = look.step.rotated(-yaw)
	if look.flinch:
		_pitch_speed -= FLINCH_PITCH * amount
		_roll_speed += FLINCH_ROLL * amount
		_drop_speed += FLINCH_DROP * amount


## Bir kare ilerletir ve başın yeni pozunu verir. home: başın durduğu yer.
func advance(delta: float, home: Vector3) -> Transform3D:
	var angles: Vector2 = _get_angles(home, _look)
	var damping: float = lerpf(1.0, 0.6, minf(amount, 1.4))
	var steps: int = maxi(ceili(delta / SUBSTEP), 1)
	var dt: float = delta / steps
	for i: int in steps:
		_yaw_speed += (_look.pace * _look.pace * angle_difference(_yaw, angles.x) - 2.0 * damping * _look.pace * _yaw_speed) * dt
		_pitch_speed += (_look.pace * _look.pace * (angles.y - _pitch) - 2.0 * damping * _look.pace * _pitch_speed) * dt
		var turn := Vector2(_yaw_speed, _pitch_speed).limit_length(max_turn_speed)
		_yaw_speed = turn.x
		_pitch_speed = turn.y
		_yaw += _yaw_speed * dt
		_pitch += _pitch_speed * dt
		_step_speed += (STEP_PACE * STEP_PACE * (_step_target * amount - _step) - 1.5 * STEP_PACE * _step_speed) * dt
		_step += _step_speed * dt
		_drop_speed += (CROUCH_PACE * CROUCH_PACE * (_look.crouch * amount - _drop) - 1.4 * CROUCH_PACE * _drop_speed) * dt
		_drop += _drop_speed * dt
		_roll_speed += (-ROLL_PACE * ROLL_PACE * _roll - 1.4 * ROLL_PACE * _roll_speed) * dt
		_roll += _roll_speed * dt

	_look_time += delta
	_energy = move_toward(_energy, _look.energy, delta * 1.5)
	_breath += delta * TAU * lerpf(BREATH_RATE.x, BREATH_RATE.y, _energy)
	_sway_time += delta * lerpf(SWAY_RATE.x, SWAY_RATE.y, _energy)
	_shift_time += delta * SHIFT_RATE
	# Nefes alış kısa, veriş uzun.
	var breath: float = sin(_breath + 0.45 * sin(_breath))
	var sway: float = lerpf(SWAY_HEAD.x, SWAY_HEAD.y, _energy) * amount

	var offset := Vector3(_step.x, 0.0, _step.y)
	offset += Vector3(sin(_shift_time * TAU), 0.0, 0.6 * sin(_shift_time * TAU * 0.61 + 1.0)) * SHIFT_SIZE * amount
	offset.y += breath * lerpf(BREATH_HEIGHT.x, BREATH_HEIGHT.y, _energy) * amount
	# Adım atarken baş alçalır.
	offset.y -= minf(_step_speed.length() * 0.06, 0.08) + _drop
	var yaw: float = _yaw + _noise.get_noise_2d(_sway_time, 0.0) * sway * 2.0
	var pitch: float = _pitch + _noise.get_noise_2d(_sway_time, 50.0) * sway * 2.0
	pitch += breath * lerpf(BREATH_PITCH.x, BREATH_PITCH.y, _energy) * amount - _get_nod()
	var basis := Basis.from_euler(Vector3(clampf(pitch, -MAX_PITCH, MAX_PITCH), yaw, clampf(_roll, -MAX_ROLL, MAX_ROLL)))
	return Transform3D(basis, home + offset.normalized() * MAX_OFFSET * tanh(offset.length() / MAX_OFFSET))


func _get_nod() -> float:
	var weight: float = (_look_time - _look.nod_delay) / NOD_TIME
	if _look.nod_delay <= 0.0 or weight <= 0.0 or weight >= 1.0:
		return 0.0
	return absf(sin(weight * TAU)) * NOD_PITCH * (1.0 if weight < 0.5 else 0.5)


## x: sağa-sola (yaw), y: yukarı-aşağı (pitch).
func _get_angles(home: Vector3, look: CinematicLook) -> Vector2:
	var to: Vector3 = look.look_at_point.global_position - home
	return Vector2(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
