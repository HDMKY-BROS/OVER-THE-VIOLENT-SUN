class_name AudioManager
extends Node
## Karanlık gotik arka plan müziği ve savaş ses efektleri (SFX) yöneticisi.
##
## İlk çağrıda otomatik olarak sahne ağacı köküne bağlanır; Ana Menü'deki Master
## ses kapatma düğmesiyle otomatik uyumludur. Müzik ve efekt seviyesi SettingsManager'dan gelir.

## Ayarlar'da müzik %100 iken müziğin seviyesi.
const MUSIC_BASE_DB: float = -12.0
## Bu ses seviyesinin altı kapalı sayılır.
const MUTE_THRESHOLD: float = 0.001

const MUSIC_PATHS: Dictionary = {
	"dread": "res://assets/audio/music/dread.ogg",
	"boss": "res://assets/audio/music/boss.ogg",
}

const SFX_PATHS: Dictionary = {
	"melee_hit": "res://assets/audio/sfx/melee_hit.wav",
	"swing": "res://assets/audio/sfx/swing.wav",
	"slam": "res://assets/audio/sfx/slam.wav",
	"stagger_shatter": "res://assets/audio/sfx/stagger_shatter.wav",
	"player_hurt": "res://assets/audio/sfx/player_hurt.wav",
	"minion_die": "res://assets/audio/sfx/minion_die.wav",
	"victory_sting": "res://assets/audio/sfx/victory_sting.wav",
	"ui_click": "res://assets/audio/sfx/ui_click.wav",
	"explosion": "res://assets/audio/sfx/explosion.mp3",
	"fuse": "res://assets/audio/sfx/fuse.ogg",
	"goblin_shout_1": "res://assets/audio/sfx/goblin_shout_1.wav",
	"goblin_shout_2": "res://assets/audio/sfx/goblin_shout_2.wav",
	"goblin_shout_3": "res://assets/audio/sfx/goblin_shout_3.wav",
	"goblin_shout_4": "res://assets/audio/sfx/goblin_shout_4.wav",
}

static var _instance: AudioManager = null

var _music_player: AudioStreamPlayer
var _current_track: String = ""
var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_index: int = 0
var _stream_cache: Dictionary = {}


static func _ensure() -> AudioManager:
	if _instance != null and is_instance_valid(_instance):
		return _instance
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	_instance = AudioManager.new()
	_instance.name = "AudioManager"
	tree.root.add_child(_instance)
	return _instance


func _ready() -> void:
	_music_player = AudioStreamPlayer.new()
	_music_player.bus = &"Master"
	# Oyun durunca efektler susar, müzik sürer.
	_music_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_music_player)

	for i: int in 12:
		var p := AudioStreamPlayer.new()
		p.bus = &"Master"
		add_child(p)
		_sfx_pool.append(p)

	SettingsManager.changed.connect(apply_volumes)
	apply_volumes()


## Çalan müziğin seviyesini ayarlara uydurur. Efektler seviyeyi çalarken okur (play_sfx).
func apply_volumes() -> void:
	var volume: float = SettingsManager.music_volume
	_music_player.volume_db = -80.0 if volume <= MUTE_THRESHOLD else MUSIC_BASE_DB + linear_to_db(volume)


func _exit_tree() -> void:
	_stream_cache.clear()
	if _instance == self:
		_instance = null


static func play_music(track_id: String) -> void:
	var mgr: AudioManager = _ensure()
	if mgr == null or mgr._current_track == track_id:
		return
	var path: String = MUSIC_PATHS.get(track_id, "")
	if path.is_empty() or not ResourceLoader.exists(path):
		return
	var stream: AudioStream = mgr._load_stream(path)
	if stream == null:
		return
	var ogg := stream as AudioStreamOggVorbis
	if ogg != null:
		ogg.loop = true
	mgr._current_track = track_id
	mgr._music_player.stream = stream
	mgr._music_player.play()


static func stop_music() -> void:
	if _instance != null and is_instance_valid(_instance):
		_instance._current_track = ""
		_instance._music_player.stop()


## pitch_base: 1'den küçük tok, büyük tiz.
static func play_sfx(sfx_id: String, volume_db: float = -6.0, pitch_base: float = 1.0) -> void:
	var sfx_volume: float = SettingsManager.sfx_volume
	if sfx_volume <= MUTE_THRESHOLD:
		return
	var mgr: AudioManager = _ensure()
	if mgr == null or mgr._sfx_pool.is_empty():
		return
	var path: String = SFX_PATHS.get(sfx_id, "")
	if path.is_empty() or not ResourceLoader.exists(path):
		return
	var stream: AudioStream = mgr._load_stream(path)
	if stream == null:
		return
	var player: AudioStreamPlayer = mgr._sfx_pool[mgr._sfx_index]
	mgr._sfx_index = (mgr._sfx_index + 1) % mgr._sfx_pool.size()
	player.stream = stream
	player.volume_db = volume_db + linear_to_db(sfx_volume)
	player.pitch_scale = pitch_base * randf_range(0.94, 1.07)
	player.play()


## Bir noktadan gelen (yönlü) efekt. parent silinince ses de susar. Bitince kendini siler.
## hearing_size: sesin kısılmadan duyulduğu uzaklık (metre). Çalınamazsa null döner.
static func play_sfx_at(parent: Node, sfx_id: String, at: Vector3, volume_db: float = 0.0, pitch_base: float = 1.0, hearing_size: float = 18.0) -> AudioStreamPlayer3D:
	var sfx_volume: float = SettingsManager.sfx_volume
	var mgr: AudioManager = _ensure()
	var path: String = SFX_PATHS.get(sfx_id, "")
	if sfx_volume <= MUTE_THRESHOLD or mgr == null or path.is_empty() or not ResourceLoader.exists(path):
		return null
	var player := AudioStreamPlayer3D.new()
	player.stream = mgr._load_stream(path)
	player.bus = &"Master"
	player.volume_db = volume_db + linear_to_db(sfx_volume)
	player.pitch_scale = pitch_base * randf_range(0.9, 1.12)
	player.unit_size = hearing_size
	player.max_db = 6.0
	parent.add_child(player)
	player.global_position = at
	player.finished.connect(player.queue_free)
	player.play()
	return player


func _load_stream(path: String) -> AudioStream:
	if _stream_cache.has(path):
		return _stream_cache[path] as AudioStream
	var res: AudioStream = load(path) as AudioStream
	if res != null:
		_stream_cache[path] = res
	return res
