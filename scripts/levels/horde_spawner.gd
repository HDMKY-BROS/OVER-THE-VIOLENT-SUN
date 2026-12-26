class_name HordeSpawner
extends Node3D
## Sabit nüfuslu düşman doğurucu.
##
## Haritadaki spawn noktalarını (spawn_points_root altındaki Node3D/Marker3D
## düğümleri) kullanarak aynı anda en fazla max_alive düşman tutar. Bir düşman
## ölünce respawn_delay saniye sonra eksik, rastgele uygun bir noktadan
## tamamlanır. Herhangi bir oyuncuya min_player_distance'tan yakın noktalar atlanır.
##
## İsteğe bağlı (issue #78): archetype_ids doluysa her düşman bu tiplerden rastgele biri olur
## (ör. goblinler); group_size 1'den büyükse düşmanlar aynı noktadan grup halinde doğar ve
## ölenlerin yerine grup, eksik sayısı group_size'a ulaşınca birlikte gelir.
##
## Dışarıdan çağırma (issue #86): auto_fill kapalıysa nüfusu kendisi tamamlamaz, sadece spawn_at ile
## istenen düşmanı doğurur. Dalgaları HordeDirector kurar.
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

## Doğacak düşman tipleri (EnemyArchetype.create id'leri, ör. "goblin"). Her düşman için
## rastgele biri seçilir. Boşsa düşman sahnesinin kendi varsayılanı kullanılır (eskisi gibi).
@export var archetype_ids: PackedStringArray = []

## Aynı noktadan birlikte doğan düşman sayısı. 1 ise eskisi gibi tek tek doğar.
@export_range(1, 20, 1) var group_size: int = 1

## Açıksa nüfusu kendisi tamamlar (eskisi gibi). Kapalıysa düşman sadece spawn_at ile doğar.
@export var auto_fill: bool = true

## Sinematikte açılır: yeni düşman doğmaz, bekleyen süreler durur (issue #169). Normalde kapalı.
var is_held: bool = false

## Navmesh yüzeyi yerden bu kadar yukarıdadır (enemy.tscn > NavigationAgent3D.path_height_offset).
const NAVMESH_HEIGHT: float = 0.5

## Uygun nokta bulunamazsa yeniden deneme aralığı.
const RETRY_INTERVAL: float = 0.5

var _alive_count: int = 0
## Ölen her düşman için bekleyen yeniden doğma süreleri.
var _respawn_timers: Array[float] = []


func _ready() -> void:
	if not multiplayer.is_server():
		return
	if not auto_fill:
		return
	# Ertelenir: sahnenin geri kalanı (oyuncu, düşman kabı) hazır olsun.
	_fill_initial.call_deferred()


## Sunucuda çalışır: bekleyen yeniden doğmaları sayar ve süresi dolanı doğurur.
## Grup: süresi dolan eksikler group_size kadar birikince birlikte doğar.
func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or is_held or _respawn_timers.is_empty():
		return
	var ready: int = 0
	for i: int in range(_respawn_timers.size()):
		_respawn_timers[i] -= delta
		if _respawn_timers[i] <= 0.0:
			ready += 1
	if ready < mini(group_size, max_alive):
		return
	var spawned: int = _try_spawn_group(mini(ready, group_size))
	for i: int in range(_respawn_timers.size() - 1, -1, -1):
		if _respawn_timers[i] > 0.0:
			continue
		if spawned > 0:
			_respawn_timers.remove_at(i)
			spawned -= 1
		else:
			_respawn_timers[i] = RETRY_INTERVAL


## Şu an sahnede yaşayan (spawner'ın doğurduğu) düşman sayısı.
func get_alive_count() -> int:
	return _alive_count


## Sunucuda çalışır: verilen yerde tek bir düşman doğurur (auto_fill kapalıyken kullanılır).
## affix doluysa elittir (ör. "molten"). Düşmanı döndürür.
func spawn_at(archetype: EnemyArchetype, spawn_position: Vector3, affix: String = "") -> Enemy:
	if not multiplayer.is_server():
		return null
	var container: Node3D = enemies_container if enemies_container != null else self
	var enemy := enemy_scene.instantiate() as Enemy
	enemy.configure_archetype(archetype)
	enemy.is_elite = not affix.is_empty()
	enemy.elite_affix = affix
	enemy.net_archetype = "%s|1" % archetype.id if affix.is_empty() else "%s|1|%s" % [archetype.id, affix]
	enemy.position = container.to_local(spawn_position)
	container.add_child(enemy, true)
	return enemy


## İstenen noktaya en yakın yürünebilir yer. Navmesh yüzeyi değil, zemin yüksekliği döner:
## yukarıda doğan düşman yolun ilk noktasına "varamaz" ve yürümez.
static func get_ground_point(nav_map: RID, wanted: Vector3) -> Vector3:
	if NavigationServer3D.map_get_regions(nav_map).is_empty():
		return wanted
	return NavigationServer3D.map_get_closest_point(nav_map, wanted) + Vector3.DOWN * NAVMESH_HEIGHT


## Sunucuda çalışır: başlangıçta düşman sayısını max_alive'a tamamlar.
## Uygun nokta bulunamayan eksikler yeniden doğma sırasına girer.
func _fill_initial() -> void:
	while _alive_count + _respawn_timers.size() < max_alive:
		var free_slots: int = max_alive - _alive_count - _respawn_timers.size()
		if _try_spawn_group(mini(group_size, free_slots)) == 0:
			_respawn_timers.append(RETRY_INTERVAL)


## Sunucuda çalışır: uygun bir noktadan en fazla count düşman doğurur (aynı nokta,
## biraz kaydırarak). Doğan sayıyı döndürür.
func _try_spawn_group(count: int) -> int:
	if enemy_scene == null or _alive_count >= max_alive or count <= 0:
		return 0
	var points: Array[Node3D] = _get_valid_spawn_points()
	if points.is_empty():
		return 0

	var point: Node3D = points.pick_random()
	var container: Node3D = enemies_container if enemies_container != null else self
	var spawned: int = 0
	while spawned < count and _alive_count < max_alive:
		var jitter := Vector3(randf_range(-spawn_jitter, spawn_jitter), 0.0, randf_range(-spawn_jitter, spawn_jitter))
		var spawn_pos: Vector3 = point.global_position + jitter
		var enemy := enemy_scene.instantiate() as Enemy
		if enemy == null:
			push_error("HordeSpawner: enemy_scene bir Enemy sahnesi değil.")
			break
		if not archetype_ids.is_empty():
			var archetype_id: String = archetype_ids[randi() % archetype_ids.size()]
			enemy.configure_archetype(EnemyArchetype.create(archetype_id, 1))
			enemy.net_archetype = "%s|1" % archetype_id
		# Konum add_child'dan önce verilir; düşman _ready'de kendi yerini hedef alır.
		enemy.position = container.to_local(spawn_pos)
		enemy.killed.connect(_on_enemy_killed)
		container.add_child(enemy)
		_alive_count += 1
		spawned += 1
	return spawned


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
