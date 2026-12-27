class_name GateSequence
extends Node3D
## J geçidinin düzeni ve kaya düşmesi olayı (issue #73). bridge_01'de GecitDuzeni düğümü.
##
## Geçitteki bütün noktalar bu düğümün altındadır (batıdan doğuya):
##   WestReturnPoint     geçit önü meydanında bir nokta: geçidin içinde kalan oyuncu buraya ışınlanır
##   GateMouth           barikat ve askerler (görünüşleri human_model.gd)
##   SafeZone            güvenli bölgenin merkezi: sivil buraya girince kurtarılır (CivilianManager)
##   PlayerBlockZone     sadece oyuncuları durduran alan ve görünmez duvar (player_block_zone.gd)
##   RockfallTrigger     kaya hattı: Rocks (görünen kayalar), RockBody (kayaların çarpışması),
##                       EastSide (kaya hattı ve doğusu: kapanınca orada kalan oyuncu ışınlanır)
##   SoldierRallyPoint   askerlerin çekildiği yer (kaya hattının doğusu)
##   CivilianRallyPoint  kurtarılan sivillerin beklediği yer (kaya hattının doğusu)
## Grup taşınınca ya da döndürülünce hepsi birlikte gider, tek bir nokta da ayrı taşınabilir.
## Kodda koordinat yok: her yer bu düğümlerden okunur. Kayaların durduğu yer, editörde
## Rocks altındaki kayaların yeridir; oyun başlayınca gizlenir, düşünce oraya iner.
##
## Olay sırası (CivilianManager.civilians_done ile başlar):
##   1. HOLDING: "Arkayı tutun!" denir, askerler toplanma noktasına çekilir. Sinematik (cinematic)
##      oynuyorsa bunların ve kayaların zamanını o verir. Oynayamıyorsa (ör. kahraman ölü) kayalar,
##      askerler ve kurtarılan siviller kaya hattını geçince ya da hold_limit dolunca düşer.
##      PlayerBlockZone bu sırada da açıktır.
##   2. FALLING: kayalar kenardan (rocks_come_from) kopar, yamaca (slope_point) çarpar, sekerek
##      ve yuvarlanarak yerine oturur (rolling_rock.gd). Toz: rockfall_dust.gd.
##   3. Kaya hattının doğusundaki oyuncu batıya ışınlanır, kayaların çarpışması açılır, navmesh
##      yeniden hesaplanır, sonra PlayerBlockZone kapanır (CLOSED).
##   Kapandıktan sonra da EastSide'a giren oyuncu batıya ışınlanır (atılma/ışınlanma yetenekleriyle
##   kayaların üstünden geçilmesin).
## HordeSpawner'da ekstra dalga çağıran bir yöntem yok, bu yüzden bekleme sırasında dalga eklenmedi.
##
## Debug sürümde J: kayaları hemen, sahnesiz düşürür. Shift+J: olayı sinematikle baştan başlatır
## (siviller bitmiş gibi). İkisi de sadece geçit açıkken çalışır, kapanan geçit geri açılmaz.
##
## Ağ notu: olayı sadece sunucu (host) yönetir (multiplayer.is_server()). Aşama değişince sunucu
## haritayı yüklemiş herkese RPC gönderir, herkes aynı anda görür. Sonradan katılan oyuncu o anki
## aşamayı alır (geçit kapandıysa kapalı görür). Işınlama ve itme sadece sunucuda yapılır; çarpışma
## ve navmesh her bilgisayarda aynı şekilde güncellenir. Tek oyunculu mod istemcisiz bir host'tur.

enum Phase { OPEN, HOLDING, FALLING, CLOSED }

## Aşama değişti (her bilgisayarda yayılır).
signal phase_changed(new_phase: Phase)
## Yeni navmesh devreye girdi (her bilgisayarda yayılır).
signal navigation_rebaked

const DEBUG_KEY: Key = KEY_J
const BLOCK_LINE: String = "Diğerlerini kurtarmalısın!"
const HOLD_LINE: String = "Arkayı tutun!"
## Askerin sözü en fazla bu sıklıkla çıkar (saniye).
const SPEECH_COOLDOWN: float = 3.0
const SPEECH_TIME: float = 2.4
## Söz, askerin ayağından bu kadar yukarıda çıkar (m).
const SOLDIER_SPEECH_HEIGHT: float = 2.7
## Kamera bundan yakınsa söz balonu küçülür (m).
const SPEECH_FULL_SIZE_DISTANCE: float = 14.0
const BANNER_TIME: float = 4.0
## Kapandıktan sonra kaya hattının doğusu bu sıklıkla kontrol edilir (saniye).
const GUARD_INTERVAL: float = 0.25
## Kayaların fizik katmanı (1): oyuncu, düşman ve sivil bu katmanı görür.
const ROCK_LAYER: int = 1
const NAV_GROUP: StringName = &"navigation_source"
## Aynı anda ışınlanan oyuncular üst üste binmesin: aralarındaki mesafe.
const TELEPORT_SPACING: float = 1.6

@export_group("Bağlantılar")
@export var civilian_manager: CivilianManager
@export var navigation_region: NavigationRegion3D
@export var block_zone: PlayerBlockZone
## Görünen kayaların kabı (RockfallTrigger/Rocks). Her çocuk bir kaya.
@export var rocks_root: Node3D
## Kayaların çarpışması (RockfallTrigger/RockBody). Kayalar düşene kadar kapalı.
@export var rock_body: StaticBody3D
## Kaya hattı ve doğusu (RockfallTrigger/EastSide/CollisionShape3D, kutu).
@export var east_side: CollisionShape3D
## Askerler (GateMouth/Soldiers).
@export var soldiers_root: Node3D
@export var soldier_rally_point: Node3D
## Işınlanan oyuncunun gittiği yer (geçit önü meydanı).
@export var west_return_point: Node3D
## Askerlerin tarafında bir nokta (CivilianRallyPoint). Navmesh yeniden hesaplanınca bu tarafın
## parçası da silinmez. Oyuncunun tarafı west_return_point'ten bulunur.
@export var east_keep_point: Node3D
## Kayaların koptuğu kenar ve yamaçta ilk çarptıkları yer. Kayalar buradan doğuya dağılır,
## böylece batıdaki oyuncunun üstünden geçmez. Biri boşsa kayalar doğrudan yerinde belirir.
@export var rocks_come_from: Node3D
@export var slope_point: Node3D
## Bir kayanın düşmeden önce takıldığı yer ve parçalanan kayanın yere çarptığı yer.
@export var stuck_point: Node3D
@export var break_point: Node3D
## Parçalanan kayanın modeli. Boşsa hiçbir kaya parçalanmaz.
@export var breaker_scene: PackedScene
## Patlamayla dağın kenarında açılan oyuk. Boşsa dağ değişmez.
@export var mountain_break: MountainBreak
## Yere yayılan duman ve dumanda ıska kuralı. Boşsa ikisi de yok.
@export var ground_smoke: GroundSmoke
## Kaya düşmesi sahnesi. Boşsa olay sahnesiz oynar.
@export var cinematic: RockfallCinematic

@export_group("Ayarlar")
## Sahnesiz olayda kayalar en geç bu kadar sonra düşer, geride kalanlar toplanma noktasına alınır.
@export_range(0.0, 60.0, 0.5, "suffix:s") var hold_limit: float = 9.0
@export_range(0.5, 10.0, 0.1, "suffix:m/s") var soldier_walk_speed: float = 4.0

var phase: Phase = Phase.OPEN

var _hold_left: float = 0.0
var _fall_left: float = 0.0
var _closing: bool = false
var _guard_timer: float = 0.0
var _speech_cooldown: float = 0.0
var _ready_peers: Array[int] = []
## Kaya -> sahnedeki (durduğu) yerel transform.
var _rock_rest: Dictionary = {}
## Yuvarlanan kayalar. Hepsi durunca boşalır.
var _rolling: Array[RollingRock] = []
var _roll_time: float = 0.0
var _breaker: Node3D
var _trails: Dictionary[RollingRock, RockfallDust] = {}
var _lingering: Array[RockfallDust] = []
var _creeping: RockfallDust
## Kalan toz bir kez dağılır.
var _dust_done: bool = false
var _dust_mesh: QuadMesh
## Asker -> çekileceği yer (dünya konumu). Boşsa askerler henüz çekilmedi.
var _soldier_targets: Dictionary = {}
var _soldier_tween: Tween
var _nav_rebake_started: bool = false
var _bake_task: int = -1
var _bake_mesh: NavigationMesh
var _bake_done: Callable
var _banner: Label
var _banner_tween: Tween


func _ready() -> void:
	_dust_mesh = RockfallDust.get_shared_mesh()
	if rocks_root != null:
		for rock: Node3D in _rocks():
			_rock_rest[rock] = rock.transform
			rock.visible = false
	_set_rocks_solid(false)
	_build_banner()
	if block_zone != null:
		block_zone.player_blocked.connect(_on_player_blocked)
	if civilian_manager != null:
		civilian_manager.civilians_done.connect(_on_civilians_done)
	else:
		push_warning("GateSequence: civilian_manager atanmamış, kaya düşmesi sadece J tuşuyla başlar.")
	if multiplayer.is_server():
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	else:
		# İstemci: haritayı yükledim, geçidin o anki hâlini gönder.
		_client_ready.rpc_id(1)


func _exit_tree() -> void:
	# Arka plandaki navmesh işi bitmeden düğüm silinmesin.
	if _bake_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_bake_task)
		_bake_task = -1


func _physics_process(delta: float) -> void:
	if _bake_task >= 0 and WorkerThreadPool.is_task_completed(_bake_task):
		_finish_rebake()
	if not multiplayer.is_server():
		return
	# Buradan sonrası sadece sunucuda çalışır.
	_speech_cooldown = maxf(_speech_cooldown - delta, 0.0)
	match phase:
		Phase.HOLDING:
			if cinematic != null and cinematic.is_playing():
				return
			_hold_left -= delta
			if _hold_left <= 0.0 or is_east_clear():
				_set_phase(Phase.FALLING, 0.0, false)
		Phase.FALLING:
			_fall_left -= delta
			if _fall_left <= 0.0 and not _closing:
				_close_pass()
		Phase.CLOSED:
			_guard_timer -= delta
			if _guard_timer <= 0.0:
				_guard_timer = GUARD_INTERVAL
				_teleport_east_players()


## Sunucuda çalışır: olayı başlatır (askerler çekilir, bekleme başlar). Geçit açıksa çalışır.
func start_sequence() -> void:
	if not multiplayer.is_server() or phase != Phase.OPEN:
		return
	if cinematic != null:
		cinematic.play()
	_set_phase(Phase.HOLDING, hold_limit, false)


## Sunucuda çalışır: kayaları beklemeden hemen düşürür (debug tuşu).
func drop_rocks_now() -> void:
	if not multiplayer.is_server() or phase == Phase.FALLING or phase == Phase.CLOSED:
		return
	_set_phase(Phase.FALLING, 0.0, false)


## Sunucuda çalışır: olayı animasyonsuz son hâline getirir (sahne atlandı ya da yarıda kesildi).
## Kayaların çarpışması dönmeden önce açılmış olur; navmesh arka planda biter.
func finish_now() -> void:
	if not multiplayer.is_server() or phase == Phase.CLOSED or _closing:
		return
	_set_phase(Phase.FALLING, 0.0, true)
	_close_pass()


## Askerlerin ve kurtarılan sivillerin hepsi kaya hattının doğusuna geçti mi.
func is_east_clear() -> bool:
	for soldier: Node3D in _soldiers():
		if not _is_past_rocks(soldier.global_position):
			return false
	return _late_civilians().is_empty()


## Söz balonu çıkar ve askerler çekilmeye başlar (her bilgisayarda kendi gösterir).
## near: sözü buna en yakın asker söyler.
func call_retreat(near: Vector3 = Vector3.INF) -> void:
	_show_speech(HOLD_LINE, _soldier_speech_pos(near), false)
	_retreat_soldiers(false)


## Hareket eden kayaların ortası. Hepsi durduysa kaya hattının ortası.
func get_falling_point() -> Vector3:
	var sum := Vector3.ZERO
	var count: int = 0
	for rolling: RollingRock in _rolling:
		if rolling.weight > 0.2 and rolling.is_moving(_roll_time):
			sum += rolling.node.global_position
			count += 1
	return sum / count if count > 0 else rocks_root.global_position + Vector3.UP * 1.8


func _on_civilians_done() -> void:
	if multiplayer.is_server():
		start_sequence()


# --- Aşamalar ---

## Sunucuda çalışır: aşamayı kendinde uygular ve haritayı yüklemiş herkese gönderir.
func _set_phase(new_phase: Phase, hold_left: float, instant: bool) -> void:
	_apply_phase(new_phase, hold_left, instant)
	for peer_id: int in _ready_peers:
		_sync_phase.rpc_id(peer_id, new_phase, hold_left, instant)


## Her bilgisayarda çalışır: aşamanın görüntüsünü ve çarpışmasını uygular.
## instant: animasyonsuz (sonradan katılan oyuncu o anki hâli hemen görür).
func _apply_phase(new_phase: Phase, hold_left: float, instant: bool) -> void:
	var old: Phase = phase
	phase = new_phase
	_hold_left = hold_left
	match new_phase:
		Phase.HOLDING:
			# Sinematik oynuyorsa sözün ve çekilmenin zamanını o verir.
			if cinematic == null or not cinematic.is_playing():
				if instant:
					_retreat_soldiers(true)
				else:
					call_retreat()
					_show_banner(HOLD_LINE)
		Phase.FALLING:
			_retreat_soldiers(true)
			_pull_late_civilians()
			_fall_left = _drop_rocks(instant)
			if mountain_break != null:
				mountain_break.break_open(instant)
			# Sahnede dumanın ne zaman yola çıkacağını sahne verir.
			if not instant and (cinematic == null or not cinematic.is_playing()):
				start_ground_smoke()
		Phase.CLOSED:
			_retreat_soldiers(true)
			_place_rocks_at_rest()
			if mountain_break != null:
				mountain_break.break_open(true)
			# Sahnesiz düştüyse toz burada başlar ve dağılır, sahnede zamanını sahne verir.
			if old == Phase.FALLING and (cinematic == null or not cinematic.is_playing()) and not _dust_done:
				settle_dust()
			_set_rocks_solid(true)
			_rebake_navigation()
			if block_zone != null:
				block_zone.set_active(false)
	if old != new_phase:
		phase_changed.emit(new_phase)


## Sunucuda çalışır: kayalar yere indi. Doğuda kalanı ışınla, çarpışmayı aç, navmesh'i yeniden
## hesapla; bitince PlayerBlockZone'u kapat (CLOSED aşaması).
func _close_pass() -> void:
	_closing = true
	_place_rocks_at_rest()
	_teleport_east_players()
	_set_rocks_solid(true)
	_rebake_navigation(_set_phase.bind(Phase.CLOSED, 0.0, false))


## Nokta kaya hattını doğuya (east_keep_point yönüne) geçti mi.
func _is_past_rocks(world_pos: Vector3) -> bool:
	if rock_body == null or east_keep_point == null:
		return true
	var east: Vector3 = rock_body.global_position.direction_to(east_keep_point.global_position)
	var half_width: float = 0.0
	for child: Node in rock_body.get_children():
		var shape_node := child as CollisionShape3D
		if shape_node != null and shape_node.shape is BoxShape3D:
			half_width = maxf(half_width, (shape_node.shape as BoxShape3D).size.x * 0.5)
	return (world_pos - rock_body.global_position).dot(east) > half_width


## Kurtarılmış ama kaya hattını henüz geçmemiş siviller.
func _late_civilians() -> Array[Civilian]:
	var out: Array[Civilian] = []
	for node: Node in get_tree().get_nodes_in_group(&"civilians"):
		var civilian := node as Civilian
		if civilian != null and civilian.get_state() == Civilian.State.RESCUED and not _is_past_rocks(civilian.global_position):
			out.append(civilian)
	return out


## Sunucuda çalışır: kayalar düşerken geride kalan kurtarılmışlar toplanma noktasına alınır.
func _pull_late_civilians() -> void:
	if not multiplayer.is_server():
		return
	for civilian: Civilian in _late_civilians():
		civilian.global_position = civilian.rescue_stand_point


# --- Oyuncular (sunucu) ---

## Sunucuda çalışır: kaya hattının ve doğusunun (EastSide) içindeki oyuncuları batıya ışınlar.
func _teleport_east_players() -> void:
	if east_side == null:
		return
	var index: int = 0
	for player: Node3D in all_players(get_tree()):
		if is_inside_box(east_side, player.global_position):
			teleport_player(player, west_return_point, index)
			index += 1


## Sunucuda çalışır: oyuncu PlayerBlockZone'a değdi, en yakın asker konuşur (aralıklı).
func _on_player_blocked(player: Node3D) -> void:
	if not multiplayer.is_server() or _speech_cooldown > 0.0:
		return
	_speech_cooldown = SPEECH_COOLDOWN
	var text: String = HOLD_LINE if phase == Phase.HOLDING else BLOCK_LINE
	_show_speech(text, _soldier_speech_pos(player.global_position), true)


## "players" ve "heroes" gruplarındaki oyuncular (ölüler "players"tan çıkar, "heroes"ta kalır).
static func all_players(tree: SceneTree) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for group: StringName in [&"players", &"heroes"]:
		for node: Node in tree.get_nodes_in_group(group):
			var p := node as Node3D
			if p != null and not out.has(p):
				out.append(p)
	return out


## Nokta, CollisionShape3D'nin kutusunun (BoxShape3D) içinde mi. Kutu döndürülmüş ya da
## ölçeklenmiş olabilir.
static func is_inside_box(shape_node: CollisionShape3D, world_pos: Vector3) -> bool:
	if shape_node == null:
		return false
	var box := shape_node.shape as BoxShape3D
	if box == null:
		return false
	var local: Vector3 = shape_node.global_transform.affine_inverse() * world_pos
	var half: Vector3 = box.size * 0.5
	return absf(local.x) <= half.x and absf(local.y) <= half.y and absf(local.z) <= half.z


## Sunucuda çalışır: oyuncuyu hedef noktaya ışınlar ve yürüme emrini iptal eder.
## index > 0 ise hedefin çevresine dizilir (aynı anda birden çok oyuncu).
static func teleport_player(player: Node3D, target: Node3D, index: int = 0) -> void:
	if player == null or target == null:
		return
	var pos: Vector3 = target.global_position
	if index > 0:
		pos += Vector3(cos(index * 2.1), 0.0, sin(index * 2.1)) * TELEPORT_SPACING
	player.global_position = pos
	var body := player as CharacterBody3D
	if body != null:
		body.velocity = Vector3.ZERO
	if player.has_method("sync_navigation_after_dash"):
		player.sync_navigation_after_dash(pos)


# --- Askerler (her bilgisayarda, sadece görüntü) ---

func _soldiers() -> Array[Node3D]:
	var out: Array[Node3D] = []
	if soldiers_root != null:
		for child: Node in soldiers_root.get_children():
			if child is Node3D:
				out.append(child as Node3D)
	return out


## Askerler toplanma noktasına yürür. Dizilişleri korunur (grubun dönüşüyle birlikte).
func _retreat_soldiers(instant: bool) -> void:
	if soldiers_root == null or soldier_rally_point == null:
		return
	if _soldier_targets.is_empty():
		var soldiers: Array[Node3D] = _soldiers()
		if soldiers.is_empty():
			return
		var center := Vector3.ZERO
		for s: Node3D in soldiers:
			center += s.global_position
		center /= float(soldiers.size())
		center.y = soldiers_root.global_position.y
		for s: Node3D in soldiers:
			_soldier_targets[s] = soldier_rally_point.global_position + (s.global_position - center)
		if not instant:
			_soldier_tween = create_tween().set_parallel(true)
			for s: Node3D in soldiers:
				var target: Vector3 = _soldier_targets[s]
				var time: float = maxf(s.global_position.distance_to(target) / soldier_walk_speed, 0.1)
				_soldier_tween.tween_property(s, "global_position", target, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			return
	if instant:
		if _soldier_tween != null and _soldier_tween.is_valid():
			_soldier_tween.kill()
		for s: Node3D in _soldier_targets.keys():
			if is_instance_valid(s):
				s.global_position = _soldier_targets[s]


# --- Kayalar (her bilgisayarda) ---

func _rocks() -> Array[Node3D]:
	var out: Array[Node3D] = []
	if rocks_root != null:
		for child: Node in rocks_root.get_children():
			if child is Node3D:
				out.append(child as Node3D)
	return out


## Kayaları koparır (RockAvalanche). Son taş durana kadar geçen süreyi döndürür.
func _drop_rocks(instant: bool) -> float:
	_stop_rolling()
	if instant or rocks_come_from == null or slope_point == null or stuck_point == null or break_point == null:
		_place_rocks_at_rest()
		return 0.0
	if breaker_scene != null:
		_breaker = breaker_scene.instantiate() as Node3D
		rocks_root.add_child(_breaker)
	var avalanche := RockAvalanche.new(
		_rock_rest,
		rocks_root.to_local(rocks_come_from.global_position),
		rocks_root.to_local(slope_point.global_position),
		rocks_root.to_local(stuck_point.global_position),
		_breaker,
		rocks_root.to_local(break_point.global_position))
	_rolling = avalanche.rocks
	_roll_time = 0.0
	for rolling: RollingRock in _rolling:
		rolling.bumped.connect(_on_rock_bumped)
		rolling.node.visible = false
	return avalanche.get_end_time() + 0.1


func _process(delta: float) -> void:
	if _rolling.is_empty():
		return
	_roll_time += delta
	for rolling: RollingRock in _rolling:
		rolling.update(_roll_time)
		_update_trail(rolling)
	if _breaker != null and _breaker.visible and _roll_time >= _get_break_time():
		_shatter_breaker()


func _get_break_time() -> float:
	for rolling: RollingRock in _rolling:
		if rolling.node == _breaker:
			return rolling.end_time
	return 0.0


## Kaya yere çarptı: kendisi kaybolur, taşlar ve kırıntılar aynı yerden savrulur.
func _shatter_breaker() -> void:
	var at: Vector3 = _breaker.global_position
	_breaker.hide()
	RockfallDust.puff(self, at, 2.6)
	RockfallDust.chips(self, at + Vector3.UP * 0.6, 26, 9.0)
	AudioManager.play_sfx_at(self, "slam", at, 3.0, 0.75)


## Yuvarlanan kayanın arkasındaki toz izi.
func _update_trail(rolling: RollingRock) -> void:
	if rolling.weight < 0.2:
		return
	if rolling.is_rolling() and not _trails.has(rolling):
		_trails[rolling] = RockfallDust.trail(self, rolling.radius)
	if not _trails.has(rolling):
		return
	var dust: RockfallDust = _trails[rolling]
	if rolling.is_moving(_roll_time):
		var at: Vector3 = rolling.node.global_position
		dust.global_position = Vector3(at.x, rocks_root.global_position.y + 0.5, at.z)
		dust.emitting = true
	else:
		dust.stop_after(0.0)
		_trails.erase(rolling)


func _on_rock_bumped(rolling: RollingRock, at: Vector3, speed: float) -> void:
	var where: Vector3 = rocks_root.to_global(at) + Vector3.DOWN * rolling.radius * 0.6
	var force: float = clampf(speed / 16.0, 0.15, 1.0) * lerpf(0.3, 1.0, rolling.weight)
	RockfallDust.puff(self, where, lerpf(0.5, 3.0, force))
	AudioManager.play_sfx_at(self, "slam", where, linear_to_db(force) + 4.0, lerpf(1.1, 0.42, rolling.weight))
	if force > 0.55:
		RockfallDust.chips(self, where, 7, 6.0)
	if force > 0.5:
		TopDownCamera.shake_active(0.22 * force)


## Kayaları sahnedeki yerlerine koyar ve gösterir (animasyonsuz).
func _place_rocks_at_rest() -> void:
	_stop_rolling()
	for rock: Node3D in _rock_rest.keys():
		if is_instance_valid(rock):
			rock.transform = _rock_rest[rock]
			rock.visible = true


func _stop_rolling() -> void:
	_rolling.clear()
	if _breaker != null:
		_breaker.queue_free()
		_breaker = null
	for dust: RockfallDust in _trails.values():
		if is_instance_valid(dust):
			dust.stop_after(0.0)
	_trails.clear()


## Kayaların çarpışmasını açar/kapatır. Açıkken navmesh kaynağına (navigation_source) da girer.
func _set_rocks_solid(solid: bool) -> void:
	if rock_body == null:
		return
	rock_body.collision_layer = ROCK_LAYER if solid else 0
	rock_body.collision_mask = 0
	for child: Node in rock_body.get_children():
		if child is CollisionShape3D:
			(child as CollisionShape3D).disabled = not solid
	if solid and not rock_body.is_in_group(NAV_GROUP):
		rock_body.add_to_group(NAV_GROUP)
	elif not solid and rock_body.is_in_group(NAV_GROUP):
		rock_body.remove_from_group(NAV_GROUP)


## Kapanan yolun önünde, kayaların çevresinde toz kalır. Meydandaki dumanı GroundSmoke verir.
## prefilled: ilk karede dolu başlar (sahne atlandı).
func start_lingering_dust(prefilled: bool) -> void:
	if not _lingering.is_empty() or rocks_root == null or west_return_point == null:
		return
	var center: Vector3 = rocks_root.global_position
	var west: Vector3 = center.direction_to(west_return_point.global_position)
	west = Vector3(west.x, 0.0, west.z).normalized()
	_lingering.append(RockfallDust.lingering(self, center + west * 3.0 + Vector3.UP * 1.6, Vector3(6.0, 2.4, 23.0), 56, 0.7, prefilled))


## Duman geçitten yere yayılmaya başlar (GroundSmoke).
func start_ground_smoke() -> void:
	if ground_smoke == null:
		return
	ground_smoke.spread(false)
	if _creeping == null and rocks_root != null:
		_creeping = RockfallDust.creeping(self, ground_smoke.global_position + Vector3(-14.0, 0.8, 0.0), Vector3(30.0, 0.6, 30.0), 34)


## Kontrol oyuncuya döndü: yer dumanı bir süre yoğun kalıp dağılır, kayaların önündeki toz 3-4
## saniyede dağılır. Hiç başlamadılarsa dolu başlarlar.
func settle_dust() -> void:
	if ground_smoke != null:
		ground_smoke.clear_later()
	# Kamera yukarı çıktı: yerdeki tozun yerini yer dumanı alır.
	if is_instance_valid(_creeping):
		_creeping.fade_out(0.6)
	if _lingering.is_empty():
		start_lingering_dust(true)
	_dust_done = true
	for dust: RockfallDust in _lingering:
		dust.stop_after(0.2)
	_lingering.clear()


# --- Navmesh (her bilgisayarda) ---

## Kayalar navmesh kaynağına girdikten sonra navmesh'i arka planda yeniden hesaplar. Bitince
## done çağrılır. Sahnedeki navmesh kaynağına dokunmaz (kopyasını hesaplar), böylece harita
## yeniden açılınca geçit yine açık gelir.
func _rebake_navigation(done: Callable = Callable()) -> void:
	if _nav_rebake_started:
		return
	_nav_rebake_started = true
	_bake_done = done
	if navigation_region == null or navigation_region.navigation_mesh == null:
		push_warning("GateSequence: navigation_region atanmamış, navmesh yeniden hesaplanmadı.")
		_finish_rebake.call_deferred()
		return
	var nm := navigation_region.navigation_mesh.duplicate() as NavigationMesh
	var source := NavigationMeshSourceGeometryData3D.new()
	# Kaynak geometri sahneden okunur (ana iş parçacığında olmalı); hesap arka planda yapılır.
	NavigationServer3D.parse_source_geometry_data(nm, source, navigation_region)
	var keep := PackedVector3Array()
	for point: Node3D in [west_return_point, east_keep_point]:
		if point != null:
			keep.append(point.global_position)
	_bake_mesh = nm
	_bake_task = WorkerThreadPool.add_task(_bake_worker.bind(nm, source, keep), true, "GateSequence navmesh")


## Arka planda çalışır: navmesh'i hesaplar, oyuncuların ve askerlerin tarafına bağlı olmayan
## adacıkları siler (harita aracı bridge_scatter.gd de ilk navmesh'te aynısını yapar).
func _bake_worker(nm: NavigationMesh, source: NavigationMeshSourceGeometryData3D, keep: PackedVector3Array) -> void:
	NavigationServer3D.bake_from_source_geometry_data(nm, source)
	prune_navmesh_islands(nm, keep)


func _finish_rebake() -> void:
	if _bake_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_bake_task)
		_bake_task = -1
	if _bake_mesh != null and is_instance_valid(navigation_region):
		navigation_region.navigation_mesh = _bake_mesh
		navigation_rebaked.emit()
	_bake_mesh = null
	if _bake_done.is_valid():
		var done: Callable = _bake_done
		_bake_done = Callable()
		done.call()


## keep_points'e en yakın poligonlarla bağlantısı olmayan navmesh parçalarını siler.
## Ortak kenarı (aynı iki köşe konumu) olan poligonlar bağlı sayılır. Silinen poligon sayısını döndürür.
static func prune_navmesh_islands(nm: NavigationMesh, keep_points: PackedVector3Array) -> int:
	var verts: PackedVector3Array = nm.get_vertices()
	var count: int = nm.get_polygon_count()
	if count == 0 or keep_points.is_empty():
		return 0
	# Aynı konumdaki köşeler tek köşe sayılır.
	var canon := PackedInt32Array()
	canon.resize(verts.size())
	var by_pos: Dictionary = {}
	for i: int in verts.size():
		var key := Vector3i(roundi(verts[i].x * 20.0), roundi(verts[i].y * 20.0), roundi(verts[i].z * 20.0))
		if not by_pos.has(key):
			by_pos[key] = i
		canon[i] = by_pos[key]
	var polys: Array[PackedInt32Array] = []
	var adj: Array[PackedInt32Array] = []
	var centers := PackedVector3Array()
	var edge_owner: Dictionary = {}
	for p: int in count:
		var poly: PackedInt32Array = nm.get_polygon(p)
		polys.append(poly)
		adj.append(PackedInt32Array())
		var c := Vector3.ZERO
		for k: int in poly.size():
			c += verts[poly[k]]
			var a: int = canon[poly[k]]
			var b: int = canon[poly[(k + 1) % poly.size()]]
			var edge := Vector2i(mini(a, b), maxi(a, b))
			if edge_owner.has(edge):
				var other: int = edge_owner[edge]
				adj[p].append(other)
				adj[other].append(p)
			else:
				edge_owner[edge] = p
		centers.append(c / float(maxi(poly.size(), 1)))
	var keep := PackedByteArray()
	keep.resize(count)
	var stack := PackedInt32Array()
	for point: Vector3 in keep_points:
		var best: int = -1
		var best_d: float = INF
		for p: int in count:
			var d: float = centers[p].distance_squared_to(point)
			if d < best_d:
				best_d = d
				best = p
		if best >= 0 and keep[best] == 0:
			keep[best] = 1
			stack.append(best)
	while not stack.is_empty():
		var cur: int = stack[stack.size() - 1]
		stack.resize(stack.size() - 1)
		for nb: int in adj[cur]:
			if keep[nb] == 0:
				keep[nb] = 1
				stack.append(nb)
	var remap: Dictionary = {}
	var new_verts := PackedVector3Array()
	var new_polys: Array[PackedInt32Array] = []
	for p: int in count:
		if keep[p] == 0:
			continue
		var np := PackedInt32Array()
		for vi: int in polys[p]:
			if not remap.has(vi):
				remap[vi] = new_verts.size()
				new_verts.append(verts[vi])
			np.append(remap[vi])
		new_polys.append(np)
	nm.clear_polygons()
	nm.set_vertices(new_verts)
	for np: PackedInt32Array in new_polys:
		nm.add_polygon(np)
	return count - new_polys.size()


# --- Söz balonu ve yazı (her bilgisayarda, sadece görüntü) ---

## Söz balonu: broadcast true ise sunucu haritayı yüklemiş herkese de gönderir.
func _show_speech(text: String, at: Vector3, broadcast: bool) -> void:
	if broadcast and multiplayer.is_server():
		for peer_id: int in _ready_peers:
			_remote_speech.rpc_id(peer_id, text, at)
	var label := Label3D.new()
	label.text = text
	label.modulate = Color(1.0, 0.93, 0.74)
	label.outline_modulate = Color(0.04, 0.04, 0.07, 0.96)
	label.outline_size = 12
	label.font_size = 52
	# Göz kamerasında asker çok yakındır: yazı ekranda oyundaki kadar yer kaplasın.
	var camera: Camera3D = get_viewport().get_camera_3d()
	var distance: float = camera.global_position.distance_to(at) if camera != null else SPEECH_FULL_SIZE_DISTANCE
	label.pixel_size = 0.012 * clampf(distance / SPEECH_FULL_SIZE_DISTANCE, 0.15, 1.0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	add_child(label)
	label.global_position = at
	var tween: Tween = label.create_tween().set_parallel(true)
	tween.tween_property(label, "global_position:y", at.y + 0.6, SPEECH_TIME)
	tween.tween_property(label, "modulate:a", 0.0, SPEECH_TIME * 0.35).set_delay(SPEECH_TIME * 0.65)
	tween.chain().tween_callback(label.queue_free)


## Sözün çıkacağı yer: near'a en yakın askerin başının üstü. Asker yoksa duvarın üstü.
func _soldier_speech_pos(near: Vector3 = Vector3.INF) -> Vector3:
	var best: Node3D = null
	var best_d: float = INF
	if soldiers_root != null:
		for child: Node in soldiers_root.get_children():
			var s := child as Node3D
			if s == null:
				continue
			var d: float = 0.0 if near == Vector3.INF else s.global_position.distance_squared_to(near)
			if best == null or d < best_d:
				best = s
				best_d = d
	if best != null:
		return best.global_position + Vector3.UP * SOLDIER_SPEECH_HEIGHT
	return (block_zone.global_position if block_zone != null else global_position) + Vector3.UP * 2.5


func _build_banner() -> void:
	var layer := CanvasLayer.new()
	layer.name = "GateBanner"
	layer.layer = 5
	add_child(layer)
	_banner = Label.new()
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_top = 58.0
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_theme_font_size_override("font_size", 30)
	_banner.add_theme_color_override("font_color", Color(1.0, 0.78, 0.42))
	_banner.add_theme_color_override("font_outline_color", Color(0.04, 0.04, 0.07))
	_banner.add_theme_constant_override("outline_size", 8)
	_banner.visible = false
	layer.add_child(_banner)


func _show_banner(text: String) -> void:
	if _banner == null:
		return
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner.text = text
	_banner.modulate.a = 1.0
	_banner.visible = true
	_banner_tween = _banner.create_tween()
	_banner_tween.tween_interval(BANNER_TIME)
	_banner_tween.tween_property(_banner, "modulate:a", 0.0, 0.8)
	_banner_tween.tween_callback(_banner.hide)


# --- Ağ ---

## İstemcide çalışır: sunucunun aşaması geldi. Sadece sunucudan (peer 1) kabul edilir.
@rpc("authority", "call_remote", "reliable")
func _sync_phase(new_phase: int, hold_left: float, instant: bool) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	_apply_phase(new_phase as Phase, hold_left, instant)


## İstemcide çalışır: sunucudan gelen söz balonu.
@rpc("authority", "call_remote", "reliable")
func _remote_speech(text: String, at: Vector3) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	_show_speech(text, at, false)


## Sunucuda çalışır: istemci haritayı yükledi. Geçidin o anki hâlini animasyonsuz gönderir.
@rpc("any_peer", "call_remote", "reliable")
func _client_ready() -> void:
	if not multiplayer.is_server():
		return
	var peer_id: int = multiplayer.get_remote_sender_id()
	if peer_id in _ready_peers:
		return
	_ready_peers.append(peer_id)
	if phase != Phase.OPEN:
		_sync_phase.rpc_id(peer_id, phase, _hold_left, true)


func _on_peer_disconnected(peer_id: int) -> void:
	_ready_peers.erase(peer_id)


# --- Debug test tuşu (sadece debug sürümde) ---

## Yerelde çalışır: J kayaları hemen düşürür, Shift+J olayı baştan başlatır.
func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build():
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.keycode != DEBUG_KEY:
		return
	get_viewport().set_input_as_handled()
	if multiplayer.is_server():
		_debug_trigger(key.shift_pressed)
	else:
		_debug_request.rpc_id(1, key.shift_pressed)


## Sunucuda çalışır: istemcinin debug isteği. Sunucu da debug sürüm değilse yok sayılır.
@rpc("any_peer", "call_remote", "reliable")
func _debug_request(full_sequence: bool) -> void:
	if not multiplayer.is_server() or not OS.is_debug_build():
		return
	_debug_trigger(full_sequence)


## Sunucuda çalışır.
func _debug_trigger(full_sequence: bool) -> void:
	if full_sequence:
		print("[GateSequence] debug: olay baştan başlıyor (Shift+J)")
		start_sequence()
	else:
		print("[GateSequence] debug: kayalar hemen düşüyor (J)")
		drop_rocks_now()
