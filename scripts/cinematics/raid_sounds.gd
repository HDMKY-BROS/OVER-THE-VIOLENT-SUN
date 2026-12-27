class_name RaidSounds
extends Node3D
## Kervan baskınının sesleri (issue #170): araba, halat, ahşap, ok, at, asa, alev ve uzaktaki kılıçlar.
## Kaynakları ve lisansları assets/CREDITS_CC0.md'dedir.
##
## Hepsi bir yerden gelir, uzaktaki kısık duyulur. Konuşma sürerken savaş sesi kısılır (set_ducked).
## Düğüm duraklatılabilir: durdurma menüsünde sesler de durur. Hiçbiri döngüde değildir, sahne
## bitince stop_all ya da fade_all hepsini keser.
##
## Ağ notu: sadece sestir, her bilgisayarda yerelde çalışır.

const STREAMS: Dictionary[StringName, Array] = {
	&"cart": [preload("res://assets/audio/sfx/raid/cart_creak.wav")],
	&"rope_creak": [preload("res://assets/audio/sfx/raid/rope_creak.ogg")],
	&"rope_snap": [preload("res://assets/audio/sfx/raid/rope_snap.ogg")],
	&"slam": [preload("res://assets/audio/sfx/slam.wav")],
	&"wood_break": [preload("res://assets/audio/sfx/raid/wood_break_1.ogg"), preload("res://assets/audio/sfx/raid/wood_break_2.ogg")],
	&"wood_fall": [preload("res://assets/audio/sfx/raid/wood_fall.ogg")],
	&"arrow_fly": [preload("res://assets/audio/sfx/raid/arrow_fly.wav")],
	&"arrow_hit": [preload("res://assets/audio/sfx/raid/arrow_hit.wav")],
	&"neigh": [preload("res://assets/audio/sfx/raid/horse_neigh.ogg")],
	&"gallop": [preload("res://assets/audio/sfx/raid/horse_gallop.ogg")],
	&"thud": [preload("res://assets/audio/sfx/melee_hit.wav")],
	&"swing": [preload("res://assets/audio/sfx/swing.wav")],
	&"staff": [preload("res://assets/audio/sfx/raid/staff_hit.ogg")],
	&"ignite": [preload("res://assets/audio/sfx/raid/fire_ignite.ogg")],
	&"burn": [preload("res://assets/audio/sfx/raid/fire_burn.mp3")],
	&"sunburst": [preload("res://assets/audio/sfx/explosion.mp3")],
	&"blades": [preload("res://assets/audio/sfx/raid/blade_clash_1.ogg"), preload("res://assets/audio/sfx/raid/blade_clash_2.ogg"), preload("res://assets/audio/sfx/raid/blade_clash_3.ogg")],
}
## Duyulmayacak kadar kısık (dB).
const SILENT_DB: float = -80.0
## Kameranın dibindeki ses bile bunu geçemez: üst üste binen sesler cızırdamasın.
const LOUDEST_DB: float = -5.0
const DUCK_SPEED: float = 24.0

## Konuşma sürerken savaş sesi bu kadar kısılır.
@export_range(-30.0, 0.0, 0.5, "suffix:dB") var ducked_db: float = -9.0

var _duck: float = 0.0
var _is_ducked: bool = false
## Çalan ses -> kendi seviyesi (dB).
var _levels: Dictionary[AudioStreamPlayer3D, float] = {}
## Sesin taşındığı düğüm (koşan at).
var _followed: Dictionary[AudioStreamPlayer3D, Node3D] = {}
## Kısılarak bitenler -> saniyede kaç dB.
var _fading: Dictionary[AudioStreamPlayer3D, float] = {}


## near: sesin kısılmadan duyulduğu uzaklık (m). 0: uzaklığa bakılmaz, hep aynı duyulur.
func play(id: StringName, at: Vector3, volume_db: float = 0.0, pitch: float = 1.0, near: float = 10.0) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.stream = STREAMS[id].pick_random()
	player.pitch_scale = pitch * randf_range(0.95, 1.05)
	if near > 0.0:
		player.unit_size = near
	else:
		player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	player.volume_db = SILENT_DB
	add_child(player)
	player.global_position = at
	_levels[player] = volume_db
	player.finished.connect(_remove.bind(player))
	_apply_level(player)
	player.play()
	return player


## Ses target ile birlikte gider.
func play_on(id: StringName, target: Node3D, volume_db: float = 0.0, pitch: float = 1.0, near: float = 10.0) -> AudioStreamPlayer3D:
	var player: AudioStreamPlayer3D = play(id, target.global_position, volume_db, pitch, near)
	_followed[player] = target
	return player


func fade_out(player: AudioStreamPlayer3D, seconds: float) -> void:
	if is_instance_valid(player) and _levels.has(player):
		_fading[player] = -SILENT_DB / maxf(seconds, 0.05)


func fade_all(seconds: float) -> void:
	for player: AudioStreamPlayer3D in _levels:
		fade_out(player, seconds)


## Hemen susar (sahne atlandı).
func stop_all() -> void:
	for player: AudioStreamPlayer3D in _levels.keys():
		_remove(player)
	_is_ducked = false
	_duck = 0.0


## Altyazılı konuşma sürüyor mu?
func set_ducked(value: bool) -> void:
	_is_ducked = value


func _process(delta: float) -> void:
	_duck = move_toward(_duck, ducked_db if _is_ducked else 0.0, DUCK_SPEED * delta)
	for player: AudioStreamPlayer3D in _levels.keys():
		if _followed.has(player) and is_instance_valid(_followed[player]):
			player.global_position = _followed[player].global_position
		if _fading.has(player):
			_levels[player] -= _fading[player] * delta
			if _levels[player] <= SILENT_DB:
				_remove(player)
				continue
		_apply_level(player)


func _apply_level(player: AudioStreamPlayer3D) -> void:
	var shift: float = _duck + linear_to_db(maxf(SettingsManager.sfx_volume, 0.0001))
	player.volume_db = maxf(_levels[player] + shift, SILENT_DB)
	player.max_db = clampf(LOUDEST_DB + shift, -24.0, 6.0)


func _remove(player: AudioStreamPlayer3D) -> void:
	_levels.erase(player)
	_followed.erase(player)
	_fading.erase(player)
	player.stop()
	player.queue_free()
