class_name WaveManager
extends Node
## Arena Horde dalga yöneticisi: dalga kurulumu, kapılardan düşman doğurma,
## dalga temizleme ödülleri ve sonsuz ölçeklenen dalga akışı.
##
## Ağ notu: dalga zamanlayıcıları ve düşman doğurma yalnızca sunucuda çalışır
## (multiplayer.is_server()).

signal wave_started(wave_number: int, title: String, total_enemies: int, has_boss: bool)
signal enemy_count_changed(remaining: int, total: int)
signal wave_cleared(wave_number: int, next_delay: float, bonus_gold: int)
signal intermission_updated(seconds_left: float, next_wave: int)
signal kills_changed(total_kills: int)

const ENEMY_SCENE: PackedScene = preload("res://scenes/enemies/enemy.tscn")

@export var intermission_duration: float = 6.0
@export var spawn_interval: float = 0.55

var current_wave: int = 0
var total_kills: int = 0
var is_running: bool = false
var in_intermission: bool = false

var _spawn_points: Array[Vector3] = []
var _enemies_container: Node3D
var _player: Player
var _spawn_queue: Array[String] = []
var _spawn_timer: float = 0.0
var _spawn_gate_index: int = 0
var _intermission_timer: float = 0.0
var _wave_total_enemies: int = 0
var _wave_remaining_enemies: int = 0
var _last_intermission_sec: int = -1


func setup(p_spawn_points: Array[Vector3], p_enemies_container: Node3D, p_player: Player) -> void:
	_spawn_points = p_spawn_points
	_enemies_container = p_enemies_container
	_player = p_player


## Sunucuda çalışır: Horde modunu Dalga 1 ile başlatır.
func start_horde() -> void:
	if not multiplayer.is_server():
		return
	if is_running:
		return
	is_running = true
	current_wave = 0
	total_kills = 0
	kills_changed.emit(0)
	_start_next_wave()


## Sunucuda çalışır: dalga arası bekleme süresini atlayıp yeni dalgayı hemen başlatır.
func skip_intermission() -> void:
	if not multiplayer.is_server() or not is_running or not in_intermission:
		return
	_intermission_timer = 0.0
	in_intermission = false
	_start_next_wave()


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or not is_running:
		return
	# Co-op: herkes ölüyse dalga bekler (ölenler "players" grubundan çıkar).
	if _alive_players().is_empty():
		return

	if in_intermission:
		_intermission_timer -= delta
		var sec_left: int = maxi(ceili(_intermission_timer), 0)
		if sec_left != _last_intermission_sec:
			_last_intermission_sec = sec_left
			intermission_updated.emit(maxf(_intermission_timer, 0.0), current_wave + 1)
		if _intermission_timer <= 0.0:
			in_intermission = false
			_start_next_wave()
		return

	if not _spawn_queue.is_empty():
		_spawn_timer -= delta
		if _spawn_timer <= 0.0:
			_spawn_timer = spawn_interval
			var next_type: String = _spawn_queue.pop_front()
			_spawn_enemy(next_type)


func _start_next_wave() -> void:
	current_wave += 1
	var spec: Dictionary = _build_wave_spec(current_wave)
	var title: String = spec["title"]
	var types: Array[String] = spec["enemies"]
	var has_boss: bool = spec["has_boss"]

	_spawn_queue = types.duplicate()
	_wave_total_enemies = _spawn_queue.size()
	_wave_remaining_enemies = _wave_total_enemies
	_spawn_timer = 0.25

	wave_started.emit(current_wave, title, _wave_total_enemies, has_boss)
	enemy_count_changed.emit(_wave_remaining_enemies, _wave_total_enemies)


func _spawn_enemy(archetype_id: String) -> void:
	if _enemies_container == null or _spawn_points.is_empty():
		return

	var gate_pos: Vector3 = _spawn_points[_spawn_gate_index % _spawn_points.size()]
	_spawn_gate_index += 1
	var jitter := Vector3(randf_range(-1.4, 1.4), 0.0, randf_range(-1.4, 1.4))
	var spawn_pos: Vector3 = gate_pos + jitter

	var enemy: Enemy = ENEMY_SCENE.instantiate() as Enemy
	var archetype: EnemyArchetype = EnemyArchetype.create(archetype_id, current_wave)
	enemy.configure_archetype(archetype)
	enemy.killed.connect(_on_enemy_killed)
	# Co-op: tür istemcilere doğuşla gider; okunur ad (Enemy2...) iki tarafta aynı yolu verir.
	enemy.net_archetype = "%s|%d" % [archetype_id, current_wave]
	enemy.position = _enemies_container.to_local(spawn_pos)
	_enemies_container.add_child(enemy, true)

	VfxHelper.spawn_ring(_enemies_container, spawn_pos, 1.8 if archetype.is_boss else 1.1, archetype.accent_color, 0.45)


func _on_enemy_killed(_enemy: Enemy, gold_reward: int, xp_reward: int) -> void:
	if not multiplayer.is_server():
		return

	total_kills += 1
	kills_changed.emit(total_kills)
	for p: Player in _alive_players():
		p.add_rewards(gold_reward, xp_reward)

	_wave_remaining_enemies = maxi(_wave_remaining_enemies - 1, 0)
	enemy_count_changed.emit(_wave_remaining_enemies, _wave_total_enemies)

	if _wave_remaining_enemies == 0 and _spawn_queue.is_empty() and is_running:
		var bonus_gold: int = 50 + current_wave * 25
		for p: Player in _alive_players():
			p.add_rewards(bonus_gold, 40 + current_wave * 15)
			p.apply_wave_clear_recovery()
		in_intermission = true
		_intermission_timer = intermission_duration
		_last_intermission_sec = -1
		wave_cleared.emit(current_wave, intermission_duration, bonus_gold)


## Sunucuda: yaşayan kahramanlar (co-op'ta hepsi; ölenler "players" grubundan çıkar).
func _alive_players() -> Array[Player]:
	var alive: Array[Player] = []
	for node: Node in get_tree().get_nodes_in_group("players"):
		var p := node as Player
		if p != null and is_instance_valid(p) and not p.health.is_dead():
			alive.append(p)
	return alive


func _build_wave_spec(wave_num: int) -> Dictionary:
	var list: Array[String] = []
	var title: String = "Dalga %d" % wave_num
	var has_boss: bool = false

	match wave_num:
		1:
			title = "İlk Akın"
			_append_many(list, "melee", 6)
		2:
			title = "Avcı Sürüsü"
			_append_many(list, "melee", 5)
			_append_many(list, "runner", 4)
			_append_many(list, "ranged", 2)
		3:
			title = "Kızıl Kuşatma — BOSS"
			has_boss = true
			_append_many(list, "melee", 5)
			_append_many(list, "ranged", 3)
			_append_many(list, "golem", 2)
			list.append("boss")
		4:
			title = "Kaos Dalgası"
			_append_many(list, "melee", 7)
			_append_many(list, "runner", 6)
			_append_many(list, "ranged", 4)
			_append_many(list, "golem", 2)
		5:
			title = "Güneşin Gazabı — BOSS"
			has_boss = true
			_append_many(list, "melee", 8)
			_append_many(list, "runner", 5)
			_append_many(list, "ranged", 5)
			_append_many(list, "golem", 3)
			list.append("boss")
		_:
			has_boss = (wave_num % 3 == 0)
			title = "Sonsuz Horde — BOSS" if has_boss else "Sonsuz Horde"
			var extra: int = wave_num - 5
			_append_many(list, "melee", 7 + extra * 2)
			_append_many(list, "runner", 5 + extra)
			_append_many(list, "ranged", 4 + extra)
			_append_many(list, "golem", 2 + int(extra / 2))
			if has_boss:
				list.append("boss")

	# Kapılardan karışık çıkması için hafif karıştır (boss en son çıksın).
	if has_boss and list.size() > 1:
		var boss_id: String = list.pop_back()
		list.shuffle()
		list.append(boss_id)
	else:
		list.shuffle()

	return {
		"title": title,
		"enemies": list,
		"has_boss": has_boss,
	}


func _append_many(arr: Array[String], value: String, count: int) -> void:
	for i: int in count:
		arr.append(value)
