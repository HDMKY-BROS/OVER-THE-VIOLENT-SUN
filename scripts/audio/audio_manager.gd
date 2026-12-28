class_name AudioManager
extends Node
## Karanlık gotik arka plan müziği ve savaş ses efektleri (SFX) yöneticisi.
##
## İlk çağrıda otomatik olarak sahne ağacı köküne bağlanır. Sesler ve sayılar SfxLibrary'dedir.
## Müzik ve efekt seviyesini SettingsManager kanallara uygular, burada sese ayrıca uygulanmaz.
##
## Üç yol var:
##   play_sfx     yeri olmayan ses (arayüz)
##   play_combat  savaş sesi: yönlü, uzaktaki kısık, kalabalıkta önemsiz olan elenir
##   play_sfx_at  sinematik (kaya, kapı): eski uzaklık hesabı, sınırlayıcısız kanal
##
## Ağ notu: ses her bilgisayarda yerelde çalar, ağdan gönderilmez.

## Ses başladı / elendi (ölçüm için). is_own: bu bilgisayardaki oyuncunun kendi vuruşu.
signal sfx_started(id: String, is_own: bool)
signal sfx_dropped(id: String, is_own: bool)

## Ayarlar'da müzik %100 iken müziğin seviyesi.
const MUSIC_BASE_DB: float = -12.0
## Yönlü ses iki hoparlöre bölündüğü için kaybettiği seviye (dB), geri eklenir.
const PAN_MAKEUP_DB: float = 3.0

const MUSIC_PATHS: Dictionary = {
	"dread": "res://assets/audio/music/dread.ogg",
	"boss": "res://assets/audio/music/boss.ogg",
}


## Çalan bir ses ve elenme sırası.
class Voice:
	var node: Node
	var id: String
	var priority: SfxLibrary.Priority
	## Duyulan seviye (dB), uzaklık dahil.
	var loudness: float


static var _instance: AudioManager = null

var _music_player: AudioStreamPlayer
var _current_track: String = ""
var _voices: Array[Voice] = []
## Boşta bekleyen oynatıcılar. Yetmezse yenisi açılır.
var _idle_flat: Array[AudioStreamPlayer] = []
var _idle_spatial: Array[AudioStreamPlayer3D] = []
var _last_file: Dictionary[String, int] = {}
## Kendi vuruşunun son sesi: kimlik -> (fizik karesi, seviye).
var _own_last: Dictionary[String, Vector2] = {}
var _stream_cache: Dictionary = {}
## Sesin kendi zarı: oyunun rastgele sayılarını (isabet, hasar) hiç kullanmaz.
static var _rng := RandomNumberGenerator.new()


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
	_music_player.bus = SfxLibrary.MUSIC_BUS
	_music_player.volume_db = MUSIC_BASE_DB
	# Oyun durunca efektler susar, müzik sürer.
	_music_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_music_player)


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


## Yeri olmayan ses (arayüz). pitch_base: 1'den küçük tok, büyük tiz.
static func play_sfx(sfx_id: String, volume_db: float = -6.0, pitch_base: float = 1.0) -> void:
	var mgr: AudioManager = _ensure()
	var stream: AudioStream = mgr._pick_stream(sfx_id) if mgr != null else null
	if stream == null:
		return
	volume_db += SfxLibrary.get_volume(sfx_id)
	var priority: SfxLibrary.Priority = SfxLibrary.get_priority(sfx_id)
	if not mgr._make_room(sfx_id, priority, volume_db):
		mgr.sfx_dropped.emit(sfx_id, false)
		return
	var player: AudioStreamPlayer
	if mgr._idle_flat.is_empty():
		player = AudioStreamPlayer.new()
		mgr.add_child(player)
		player.finished.connect(mgr._release.bind(player))
	else:
		player = mgr._idle_flat.pop_back()
	player.stream = stream
	player.bus = SfxLibrary.get_bus(sfx_id)
	player.volume_db = volume_db
	player.pitch_scale = pitch_base * _rng.randf_range(SfxLibrary.PITCH_JITTER.x, SfxLibrary.PITCH_JITTER.y)
	player.play()
	mgr._add_voice(player, sfx_id, priority, volume_db, false)


## Dünyadaki savaş sesi. Seviyesini kameranın yüksekliği değil, kahramana ya da ekranın ortasına olan
## yatay uzaklık belirler (get_hearing_distance); sağı solu kameranın baktığı yöne göredir.
## is_own: bu bilgisayardaki oyuncunun kendi vuruşu, hiç elenmez. Tek darbe çok düşmana vurursa
## o karedeki ilk (ya da daha yüksek) ses korunur, kalanı sınıra uyar.
## Çalan sesi döner (stop_voice için), elendiyse null.
static func play_combat(sfx_id: String, at: Vector3, volume_db: float = -6.0, pitch_base: float = 1.0, is_own: bool = false) -> Voice:
	var mgr: AudioManager = _ensure()
	var stream: AudioStream = mgr._pick_stream(sfx_id) if mgr != null else null
	if stream == null:
		return null
	volume_db += SfxLibrary.get_volume(sfx_id)
	var priority: SfxLibrary.Priority = SfxLibrary.get_priority(sfx_id)
	if is_own and priority != SfxLibrary.Priority.ALWAYS:
		var frame: float = float(Engine.get_physics_frames())
		var last: Vector2 = mgr._own_last.get(sfx_id, Vector2(-1.0, 0.0))
		if last.x == frame and last.y >= volume_db:
			priority = SfxLibrary.Priority.HIGH
			is_own = false
		else:
			mgr._own_last[sfx_id] = Vector2(frame, volume_db)
			priority = SfxLibrary.Priority.ALWAYS
	var distance: float = mgr.get_hearing_distance(at)
	var loss: float = SfxLibrary.get_distance_loss(distance)
	if priority == SfxLibrary.Priority.ALWAYS:
		loss = maxf(loss, -SfxLibrary.ALWAYS_MAX_LOSS)
	elif distance > SfxLibrary.FAR_DISTANCE:
		mgr.sfx_dropped.emit(sfx_id, is_own)
		return null
	var loudness: float = volume_db + loss
	if not mgr._make_room(sfx_id, priority, loudness):
		mgr.sfx_dropped.emit(sfx_id, is_own)
		return null
	var player: AudioStreamPlayer3D
	if mgr._idle_spatial.is_empty():
		player = AudioStreamPlayer3D.new()
		# Uzaklığı biz hesaplıyoruz: Godot'nunki yukarıdaki kameraya göre olurdu.
		player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		player.attenuation_filter_cutoff_hz = 20500.0  # Tiz kesme kapalı.
		player.max_db = 6.0
		mgr.add_child(player)
		player.finished.connect(mgr._release.bind(player))
	else:
		player = mgr._idle_spatial.pop_back()
	player.stream = stream
	player.bus = SfxLibrary.get_bus(sfx_id)
	player.volume_db = loudness + PAN_MAKEUP_DB
	player.pitch_scale = pitch_base * _rng.randf_range(SfxLibrary.PITCH_JITTER.x, SfxLibrary.PITCH_JITTER.y)
	player.global_position = at
	player.play()
	return mgr._add_voice(player, sfx_id, priority, loudness, is_own)


## Sesi yarıda keser. Zaten bittiyse bir şey yapmaz.
static func stop_voice(voice: Voice) -> void:
	if is_voice_playing(voice):
		voice.node.call(&"stop")
		_instance._release(voice.node)


static func is_voice_playing(voice: Voice) -> bool:
	return voice != null and is_instance_valid(_instance) and _instance._voices.has(voice)


## 0 ile 1 arası, sadece ses kararları için.
static func roll() -> float:
	return _rng.randf()


## Sinematikte bir noktadan gelen (yönlü) efekt. parent silinince ses de susar. Bitince kendini siler.
## Sınırlayıcıdan geçmez, elenmez. hearing_size: sesin kısılmadan duyulduğu uzaklık (metre).
## Çalınamazsa null döner.
static func play_sfx_at(parent: Node, sfx_id: String, at: Vector3, volume_db: float = 0.0, pitch_base: float = 1.0, hearing_size: float = 18.0) -> AudioStreamPlayer3D:
	var mgr: AudioManager = _ensure()
	var stream: AudioStream = mgr._pick_stream(sfx_id) if mgr != null else null
	if stream == null:
		return null
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.bus = SfxLibrary.CINEMATIC_BUS
	player.volume_db = volume_db
	player.pitch_scale = pitch_base * _rng.randf_range(0.9, 1.12)
	player.unit_size = hearing_size
	player.max_db = 6.0
	parent.add_child(player)
	player.global_position = at
	player.finished.connect(player.queue_free)
	player.play()
	return player


## Sesin yeri, bu bilgisayardaki kahramana ya da ekranın ortasındaki zemine ne kadar uzak (m, yatay)?
## Küçük olan sayılır: kamera uzağa kaydırılınca hem bakılan yer hem kahramanın yanı duyulur.
func get_hearing_distance(at: Vector3) -> float:
	var point := Vector2(at.x, at.z)
	var nearest: float = INF
	for node: Node in get_tree().get_nodes_in_group(&"players"):
		var hero := node as Player
		if hero != null and hero.is_locally_controlled():
			nearest = point.distance_to(Vector2(hero.global_position.x, hero.global_position.z))
			break
	var camera: TopDownCamera = TopDownCamera.active_camera
	if is_instance_valid(camera) and camera.is_inside_tree():
		var view: Rect2 = camera.get_ground_view_rect()
		if view.has_area():
			nearest = minf(nearest, point.distance_to(view.get_center()))
	# Kahraman da kamera da yoksa (test sahnesi) kısma.
	return nearest if nearest != INF else 0.0


# --- Oynatıcılar ve sınır ---

func _add_voice(player: Node, id: String, priority: SfxLibrary.Priority, loudness: float, is_own: bool) -> Voice:
	var voice := Voice.new()
	voice.node = player
	voice.id = id
	voice.priority = priority
	voice.loudness = loudness
	_voices.append(voice)
	sfx_started.emit(id, is_own)
	return voice


## Yeni sese yer var mı? Doluysa önce önemsiz, sonra kısık (uzak) olan susar. En zayıfı yeni sesse false.
func _make_room(id: String, priority: SfxLibrary.Priority, loudness: float) -> bool:
	if priority == SfxLibrary.Priority.ALWAYS:
		return true
	var same: Array[Voice] = []
	var all: Array[Voice] = []
	for voice: Voice in _voices:
		if voice.priority == SfxLibrary.Priority.ALWAYS:
			continue
		all.append(voice)
		if voice.id == id:
			same.append(voice)
	var crowd: Array[Voice] = []
	if same.size() >= SfxLibrary.get_max(id):
		crowd = same
	elif all.size() >= SfxLibrary.MAX_VOICES:
		crowd = all
	else:
		return true
	var weakest: Voice = crowd[0]
	for voice: Voice in crowd:
		if voice.priority < weakest.priority or (voice.priority == weakest.priority and voice.loudness < weakest.loudness):
			weakest = voice
	if weakest.priority > priority or (weakest.priority == priority and weakest.loudness >= loudness):
		return false
	sfx_dropped.emit(weakest.id, false)
	weakest.node.call(&"stop")
	_release(weakest.node)
	return true


## Ses bitti: oynatıcı yeniden kullanılır.
func _release(player: Node) -> void:
	for i: int in _voices.size():
		if _voices[i].node == player:
			_voices.remove_at(i)
			if player is AudioStreamPlayer3D:
				_idle_spatial.append(player as AudioStreamPlayer3D)
			else:
				_idle_flat.append(player as AudioStreamPlayer)
			return


## Kimliğin dosyalarından biri, bir öncekinden farklı. Kimlik ya da dosya yoksa null.
func _pick_stream(id: String) -> AudioStream:
	if not SfxLibrary.SOUNDS.has(id):
		return null
	var files: Array = SfxLibrary.SOUNDS[id]["files"]
	var index: int = _rng.randi() % files.size()
	if files.size() > 1 and _last_file.get(id, -1) == index:
		index = (index + 1 + _rng.randi() % (files.size() - 1)) % files.size()
	_last_file[id] = index
	var path: String = files[index]
	return _load_stream(path) if ResourceLoader.exists(path) else null


func _load_stream(path: String) -> AudioStream:
	if _stream_cache.has(path):
		return _stream_cache[path] as AudioStream
	var res: AudioStream = load(path) as AudioStream
	if res != null:
		_stream_cache[path] = res
	return res
