class_name HordeDirector
extends Node
## Horde testinin yöneticisi (issue #86): hazır dalgaları gönderir, düşman seviyesini, oyuncu sayısını ve
## çarpanları uygular, davranış profillerini takar. CombatTestMap haritaya ekler, F2 > Horde sekmesi yönetir.
## Başka haritada yoktur; bu yüzden oralarda düşmanlar eskisi gibi davranır.
##
## Ayar değişince yaşayan düşmanlar da hemen güncellenir (bir sonraki fizik karesinde, toplu).
## F2 > Genel'den doğurulan düşmanlar da aynı ayarları kullanır (create_archetype).
##
## Ağ notu: bütün kararlar sadece sunucuda verilir (multiplayer.is_server()). Doğan düşmanlar istemciye
## CoopMap'in EnemySpawner'ı ile gider. Düğüm istemcide de vardır ama bir şey yapmaz.

## Yeni dalga yola çıktı.
signal wave_started(number: int, wave_name: String, enemy_count: int)
## Dalganın bütün düşmanları öldü. seconds: gönderilmesinden son ölüme kadar.
signal wave_cleared(number: int, seconds: float)
## Hayatta kalma modu bitti, sayaçlar sıfırlanmak üzere.
signal survival_stopped

enum LevelMode { EQUAL, FIXED, OFFSET }

const GROUP: StringName = &"horde_director"
const MAX_LEVEL: int = 40
const MAX_VIRTUAL_PLAYERS: int = 5
## Dalga partiden bu kadar uzakta doğar. Yer uygun değilse sıradaki mesafe denenir.
const SPAWN_DISTANCES: PackedFloat32Array = [19.0, 16.0, 13.0]
## Doğma noktası bir oyuncuya bundan yakın olamaz.
const MIN_PLAYER_DISTANCE: float = 9.0
const SPAWN_JITTER: float = 1.8
## Elit düşmanın can ve hasar çarpanı (kampanyayla aynı).
const ELITE_HEALTH: float = 1.65
const ELITE_DAMAGE: float = 1.3
const ELITE_AFFIXES: PackedStringArray = ["molten", "frost", "vampiric", "hasted"]
## Hayatta kalma modunda her dalga, ilkinin bu oranı kadar daha kalabalık ve 1 seviye yüksek gelir.
const SURVIVAL_COUNT_STEP: float = 0.15
const LEVEL_BONUS_META: StringName = &"horde_level_bonus"

# --- Ayarlar (F2 > Horde). Değiştirdikten sonra apply_settings() çağır. ---
var speed_multiplier: float = 1.0
var health_multiplier: float = 1.0
var damage_multiplier: float = 1.0
var wave_interval: float = 35.0
var wave_size: int = 12
var max_alive: int = 40
## 1, 2 ya da 4 yön.
var direction_count: int = 2
var level_mode: LevelMode = LevelMode.EQUAL
var fixed_level: int = 1
var level_offset: int = 0
var virtual_players: int = 1
## Kapalıyken bütün düşmanlar aynı taraftadır. Açıkken goblinler ve güneş yaratıkları birbirine saldırır.
var faction_war: bool = false
## Tip -> profil. Yoksa BehaviorCatalog.DEFAULTS geçerlidir.
var behavior_overrides: Dictionary[String, StringName] = {}
var selected_wave: HordeWave

# --- Durum (sadece sunucuda dolar) ---
## Dalgalar wave_interval'da bir kendiliğinden geliyor mu?
var is_running: bool = false
var is_survival: bool = false
var wave_number: int = 0
## Hayatta kalma modunda geçen süre.
var survival_time: float = 0.0
## Son biten hayatta kalma denemesi. Boşsa henüz yok.
var last_result: String = ""

var _map: CoopMap
var _enemies: Node3D
var _spawner: HordeSpawner
var _is_dirty: bool = false
var _wave_timer: float = 0.0
var _spawn_timer: float = 0.0
var _is_queue_paused: bool = false
## Doğmayı bekleyenler: {"entry": HordeWaveEntry, "gate": Dictionary, "wave": int, "bonus": int, "delay": float}.
## delay: bundan sonrakinin kaç saniye bekleyeceği.
var _queue: Array[Dictionary] = []
## Bitmemiş dalgalar: numara -> {"remaining": int, "time": float, "is_valid": bool}.
var _waves: Dictionary[int, Dictionary] = {}


func setup(map: CoopMap, enemies: Node3D) -> void:
	_map = map
	_enemies = enemies


func _ready() -> void:
	add_to_group(GROUP)
	_spawner = HordeSpawner.new()
	_spawner.name = "WaveSpawner"
	_spawner.auto_fill = false
	_spawner.enemies_container = _enemies
	add_child(_spawner)
	if multiplayer.is_server():
		_enemies.child_entered_tree.connect(_on_enemy_entered)


## Sunucuda çalışır: kuyruktaki düşmanları doğurur, süresi gelince yeni dalga gönderir.
func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	if _is_dirty:
		_is_dirty = false
		_retune_enemies()
	for number: int in _waves:
		_waves[number]["time"] += delta
	# Parti ölüyken dalga beklesin (Arena'daki gibi).
	if _get_targets().is_empty():
		return
	if is_survival and is_running:
		survival_time += delta
	_process_queue(delta)
	if not is_running:
		return
	_wave_timer -= delta
	# Önceki dalga daha doğamadıysa (en fazla düşman sınırı) yenisi üstüne binmesin.
	if _wave_timer <= 0.0 and _queue.is_empty():
		send_wave()


# --- Dalga kontrolü (sunucu) ---

## Seçili dalgayı hemen gönderir. Otomatik akış açıksa süre baştan başlar.
func send_wave() -> void:
	if not multiplayer.is_server() or selected_wave == null:
		return
	wave_number += 1
	_is_queue_paused = false
	_wave_timer = wave_interval
	var step: int = wave_number - 1 if is_survival else 0
	var count: int = roundi(float(wave_size) * (1.0 + SURVIVAL_COUNT_STEP * float(step)))
	var list: Array[HordeWaveEntry] = selected_wave.build_list(count)
	if list.is_empty():
		return
	var gates: Array[Dictionary] = []
	var first_angle: float = randf() * TAU
	for i: int in direction_count:
		gates.append({"angle": first_angle + TAU * float(i) / float(direction_count), "point": Vector3.INF})
	var delay: float = selected_wave.spawn_seconds / float(list.size())
	for i: int in list.size():
		_queue.append({"entry": list[i], "gate": gates[i % gates.size()], "wave": wave_number, "bonus": step, "delay": delay})
	_waves[wave_number] = {"remaining": list.size(), "time": 0.0, "is_valid": true}
	wave_started.emit(wave_number, selected_wave.display_name, list.size())


## Otomatik akışı başlatır ya da durdurur. Durunca yarım kalan dalganın doğması da bekler.
func set_running(value: bool) -> void:
	if not multiplayer.is_server() or value == is_running:
		return
	is_running = value
	_is_queue_paused = not value
	if value and _queue.is_empty() and _wave_timer <= 0.0:
		send_wave()


## Hayatta kalma modu: ilk dalgadan başlar, her dalga daha kalabalık ve 1 seviye yüksek gelir.
func start_survival() -> void:
	if not multiplayer.is_server():
		return
	_reset_run()
	is_survival = true
	set_running(true)


func stop_survival() -> void:
	if not multiplayer.is_server() or not is_survival:
		return
	last_result = "%d. dalga, %s dayandın" % [wave_number, format_time(survival_time)]
	survival_stopped.emit()
	_reset_run()


## Deneme bitti: parti öldü ya da görev bitirildi (MissionState.mission_ended). Düşmanları MissionState siler.
func end_run() -> void:
	if not multiplayer.is_server():
		return
	stop_survival()
	_reset_run()


## Bekleyen düşmanlar doğmaz (F2 > "Hepsini sil").
func clear_queue() -> void:
	for item: Dictionary in _queue:
		_waves.erase(item["wave"])
	_queue.clear()


func get_queue_size() -> int:
	return _queue.size()


func get_alive_count() -> int:
	return _get_enemies().size()


func get_seconds_to_next_wave() -> float:
	return maxf(_wave_timer, 0.0) if is_running else 0.0


static func format_time(seconds: float) -> String:
	return "%d dk %02d sn" % [floori(seconds / 60.0), int(seconds) % 60]


func _reset_run() -> void:
	is_running = false
	is_survival = false
	survival_time = 0.0
	wave_number = 0
	_wave_timer = 0.0
	_is_queue_paused = false
	_queue.clear()
	_waves.clear()


# --- Seviye, çarpanlar ve davranış (sunucu) ---

## Ayar değişti: yaşayan düşmanlar bir sonraki fizik karesinde güncellenir.
func apply_settings() -> void:
	_is_dirty = true


## Düşman seviyesi. Co-op'ta oyuncu seviyesi partinin ortalamasıdır.
func get_enemy_level() -> int:
	if level_mode == LevelMode.FIXED:
		return clampi(fixed_level, 1, MAX_LEVEL)
	var total: int = 0
	var players: Array[Player] = _map.get_all_players()
	for player: Player in players:
		total += player.level
	var level: int = roundi(float(total) / float(maxi(players.size(), 1)))
	if level_mode == LevelMode.OFFSET:
		level += level_offset
	return clampi(level, 1, MAX_LEVEL)


## Sanal oyuncu sayısı ile partinin (gerçek oyuncular + botlar) büyük olanı. İkisi toplanmaz.
func get_player_count() -> int:
	return maxi(virtual_players, _map.get_all_players().size())


## Ölçüm kutusu için: hangi sayı kullanılıyor (issue #87).
func describe_player_count() -> String:
	var bots: int = _map.get_all_players().size() - _map.get_real_players().size()
	return "%d kişilik (sanal %d, oyuncu %d + bot %d)" % [
		get_player_count(), virtual_players, _map.get_real_players().size(), bots]


## Verilen tipin şu anki ayarlarla (seviye, oyuncu sayısı, çarpanlar, taraf) değerleri.
func create_archetype(archetype_id: String, affix: String = "", level_bonus: int = 0) -> EnemyArchetype:
	var a: EnemyArchetype = EnemyArchetype.create(archetype_id, 1)
	a.apply_level(mini(get_enemy_level() + level_bonus, MAX_LEVEL), get_player_count())
	a.move_speed *= speed_multiplier
	var health: float = float(a.max_health) * health_multiplier
	var damage: float = float(a.damage) * damage_multiplier
	if not affix.is_empty():
		health *= ELITE_HEALTH
		damage *= ELITE_DAMAGE
		if affix == "hasted":
			a.move_speed *= Enemy.HASTED_MULTIPLIER
			a.attack_speed *= Enemy.HASTED_MULTIPLIER
	a.max_health = maxi(roundi(health), 1)
	a.damage = maxi(roundi(damage), 1)
	if not faction_war:
		a.faction = Faction.Id.SUN_CREATURES
	return a


func get_behavior_id(archetype_id: String) -> StringName:
	return behavior_overrides.get(archetype_id, BehaviorCatalog.DEFAULTS.get(archetype_id, &""))


## profile_id boşsa tipin varsayılan profili geri gelir. Yaşayan düşmanlar da hemen değişir.
func set_behavior_override(archetype_id: String, profile_id: StringName) -> void:
	if not multiplayer.is_server():
		return
	if profile_id.is_empty():
		behavior_overrides.erase(archetype_id)
	else:
		behavior_overrides[archetype_id] = profile_id
	for enemy: Enemy in _get_enemies():
		if enemy.archetype_id == archetype_id:
			enemy.set_behavior(BehaviorCatalog.create(get_behavior_id(archetype_id)))


func _retune_enemies() -> void:
	for enemy: Enemy in _get_enemies():
		enemy.retune(create_archetype(enemy.archetype_id, enemy.elite_affix, enemy.get_meta(LEVEL_BONUS_META, 0)))


## Haritaya giren her düşman (dalga ya da F2 > Genel) hazır olunca profilini alır.
func _on_enemy_entered(node: Node) -> void:
	var enemy := node as Enemy
	if enemy == null:
		return
	enemy.ready.connect(func() -> void:
		enemy.set_behavior(BehaviorCatalog.create(get_behavior_id(enemy.archetype_id))), CONNECT_ONE_SHOT)


func _get_enemies() -> Array[Enemy]:
	var result: Array[Enemy] = []
	for node: Node in _enemies.get_children():
		var enemy := node as Enemy
		if enemy != null and not enemy.is_queued_for_deletion() and not enemy.health.is_dead():
			result.append(enemy)
	return result


# --- Doğurma (sunucu) ---

func _process_queue(delta: float) -> void:
	_spawn_timer -= delta
	if _queue.is_empty() or _is_queue_paused or _spawn_timer > 0.0 or get_alive_count() >= max_alive:
		return
	var item: Dictionary = _queue.pop_front()
	_spawn_timer = item["delay"]
	var entry: HordeWaveEntry = item["entry"]
	var affix: String = ELITE_AFFIXES[randi() % ELITE_AFFIXES.size()] if entry.is_elite else ""
	var archetype: EnemyArchetype = create_archetype(entry.archetype_id, affix, item["bonus"])
	var jitter := Vector3(randf_range(-SPAWN_JITTER, SPAWN_JITTER), 0.0, randf_range(-SPAWN_JITTER, SPAWN_JITTER))
	var point: Vector3 = HordeSpawner.get_ground_point(_get_nav_map(), _get_gate_point(item["gate"]) + jitter)
	var enemy: Enemy = _spawner.spawn_at(archetype, point, affix)
	enemy.set_meta(LEVEL_BONUS_META, item["bonus"])
	enemy.tree_exiting.connect(_on_wave_enemy_gone.bind(enemy, item["wave"]))


## Dalganın bir düşmanı gitti. Ölmeden silindiyse dalganın temizleme süresi sayılmaz.
func _on_wave_enemy_gone(enemy: Enemy, number: int) -> void:
	if not _waves.has(number):
		return
	var wave: Dictionary = _waves[number]
	wave["remaining"] -= 1
	if not enemy.health.is_dead():
		wave["is_valid"] = false
	if wave["remaining"] > 0:
		return
	_waves.erase(number)
	if wave["is_valid"]:
		wave_cleared.emit(number, wave["time"])


## Kapının doğma noktası. Oyuncular yaklaştıysa ya da çok uzaklaştıysa yeniden bulunur.
func _get_gate_point(gate: Dictionary) -> Vector3:
	var point: Vector3 = gate["point"]
	if point == Vector3.INF or not _is_good_distance(point):
		point = _find_gate_point(gate["angle"])
		gate["point"] = point
		VfxHelper.spawn_ring(_enemies, point, 2.2, Color(1.0, 0.4, 0.15), 0.6)
	return point


func _is_good_distance(point: Vector3) -> bool:
	var nearest: float = INF
	for player: Player in _get_targets():
		nearest = minf(nearest, player.global_position.distance_to(point))
	return nearest >= MIN_PLAYER_DISTANCE and nearest <= SPAWN_DISTANCES[0] * 1.6


## Partinin çevresinde, istenen yöne en yakın, partiyle aynı yükseklikte ve partiye yürünebilen nokta.
func _find_gate_point(angle: float) -> Vector3:
	var nav_map: RID = _get_nav_map()
	var players: Array[Player] = _get_targets()
	var center := Vector3.ZERO
	for player: Player in players:
		center += player.global_position / float(players.size())
	# Parti dağınıksa orta nokta duvarın içine düşebilir: en yakın oyuncuya yürünebilsin yeter.
	var goal: Vector3 = players[0].global_position
	for turn: float in [0.0, 0.35, -0.35, 0.7, -0.7, 1.1, -1.1, 1.6, -1.6, 2.2, -2.2, PI]:
		var direction := Vector3(sin(angle + turn), 0.0, cos(angle + turn))
		for distance: float in SPAWN_DISTANCES:
			var wanted: Vector3 = center + direction * distance
			var point: Vector3 = HordeSpawner.get_ground_point(nav_map, wanted)
			if absf(point.y - goal.y) > 0.6 or Vector2(point.x - wanted.x, point.z - wanted.z).length() > 2.0:
				continue
			if not _is_good_distance(point):
				continue
			var path: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, point, goal, true)
			if not path.is_empty() and path[path.size() - 1].distance_to(goal) <= 2.0:
				return point
	return HordeSpawner.get_ground_point(nav_map, center + Vector3(sin(angle), 0.0, cos(angle)) * SPAWN_DISTANCES[0])


## Yaşayan oyuncular ("players" grubundan ölünce çıkarlar).
func _get_targets() -> Array[Player]:
	var result: Array[Player] = []
	for node: Node in get_tree().get_nodes_in_group(&"players"):
		var player := node as Player
		if player != null and not player.health.is_dead():
			result.append(player)
	return result


func _get_nav_map() -> RID:
	return _enemies.get_world_3d().navigation_map
