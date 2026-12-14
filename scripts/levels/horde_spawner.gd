class_name HordeSpawner
extends Node3D
## Sabit nüfuslu düşman doğurucu.
##
## Haritadaki spawn noktalarını (spawn_points_root altındaki Node3D/Marker3D
## düğümleri) kullanarak aynı anda en fazla max_alive düşman tutar. Bir düşman
## ölünce respawn_delay saniye sonra eksik, rastgele uygun bir noktadan
## tamamlanır. Herhangi bir oyuncuya min_player_distance'tan yakın noktalar atlanır.
##
## Ağ notu: düşman doğurma ve sayaç yalnızca sunucuda çalışır
## (multiplayer.is_server()). Tek oyunculu modda is_server() true döner.

## Doğurulacak düşman sahnesi.
@export var enemy_scene: PackedScene = preload("res://scenes/enemies/enemy.tscn")

## Spawn noktalarını tutan düğüm. Doğrudan çocukları spawn noktası sayılır.
@export var spawn_points_root: Node3D

## Doğan düşmanların ekleneceği düğüm. Boşsa düşmanlar spawner'ın altına eklenir.
@export var enemies_container: Node3D

## Aynı anda sahnede olabilecek en fazla düşman.
@export_range(1, 100, 1) var max_alive: int = 8

## Bir düşman öldükten sonra yerine yenisinin gelmesi için geçen süre.
@export_range(0.0, 60.0, 0.1, "suffix:s") var respawn_delay: float = 2.0

## Bir spawn noktası herhangi bir oyuncuya bundan yakınsa o nokta atlanır.
@export_range(0.0, 100.0, 0.5, "suffix:m") var min_player_distance: float = 10.0

## Düşmanlar üst üste doğmasın diye noktanın çevresine eklenen rastgele kayma.
@export_range(0.0, 5.0, 0.1, "suffix:m") var spawn_jitter: float = 1.2

## Uygun nokta bulunamazsa yeniden deneme aralığı.
const RETRY_INTERVAL: float = 0.5

var _alive_count: int = 0
## Ölen her düşman için bekleyen yeniden doğma süreleri.
var _respawn_timers: Array[float] = []


func _ready() -> void:
	if not multiplayer.is_server():
		return
	# Ertelenir: sahnenin geri kalanı (oyuncu, düşman kabı) hazır olsun.
	_fill_initial.call_deferred()


## Sunucuda çalışır: bekleyen yeniden doğmaları sayar ve süresi dolanı doğurur.
func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or _respawn_timers.is_empty():
		return
	for i: int in range(_respawn_timers.size() - 1, -1, -1):
		_respawn_timers[i] -= delta
		if _respawn_timers[i] > 0.0:
			continue
		if _try_spawn_one():
			_respawn_timers.remove_at(i)
		else:
			_respawn_timers[i] = RETRY_INTERVAL


## Şu an sahnede yaşayan (spawner'ın doğurduğu) düşman sayısı.
func get_alive_count() -> int:
	return _alive_count


## Sunucuda çalışır: başlangıçta düşman sayısını max_alive'a tamamlar.
## Uygun nokta bulunamayan eksikler yeniden doğma sırasına girer.
func _fill_initial() -> void:
	while _alive_count + _respawn_timers.size() < max_alive:
		if not _try_spawn_one():
			_respawn_timers.append(RETRY_INTERVAL)


## Sunucuda çalışır: uygun bir noktadan tek düşman doğurur. Başarılıysa true.
func _try_spawn_one() -> bool:
	if enemy_scene == null or _alive_count >= max_alive:
		return false
	var points: Array[Node3D] = _get_valid_spawn_points()
	if points.is_empty():
		return false

	var point: Node3D = points.pick_random()
	var jitter := Vector3(randf_range(-spawn_jitter, spawn_jitter), 0.0, randf_range(-spawn_jitter, spawn_jitter))
	var spawn_pos: Vector3 = point.global_position + jitter

	var container: Node3D = enemies_container if enemies_container != null else self
	var enemy := enemy_scene.instantiate() as Enemy
	if enemy == null:
		push_error("HordeSpawner: enemy_scene bir Enemy sahnesi değil.")
		return false
	# Konum add_child'dan önce verilir; düşman _ready'de kendi yerini hedef alır.
	enemy.position = container.to_local(spawn_pos)
	enemy.killed.connect(_on_enemy_killed)
	container.add_child(enemy)
	_alive_count += 1
	return true


## Oyunculara yeterince uzak spawn noktalarını döndürür.
func _get_valid_spawn_points() -> Array[Node3D]:
	var result: Array[Node3D] = []
	if spawn_points_root == null:
		return result
	var players: Array[Node] = get_tree().get_nodes_in_group("players")
	var min_dist_sq: float = min_player_distance * min_player_distance
	for child: Node in spawn_points_root.get_children():
		var point := child as Node3D
		if point == null:
			continue
		var too_close: bool = false
		for node: Node in players:
			var player := node as Node3D
			if player != null and player.global_position.distance_squared_to(point.global_position) < min_dist_sq:
				too_close = true
				break
		if not too_close:
			result.append(point)
	return result


## Sunucuda çalışır: ölen düşman sayaçtan düşer ve yeniden doğma sırasına girer.
func _on_enemy_killed(_enemy: Enemy, _gold_reward: int, _xp_reward: int) -> void:
	if not multiplayer.is_server():
		return
	_alive_count = maxi(_alive_count - 1, 0)
	_respawn_timers.append(respawn_delay)
