class_name PlayerBlockZone
extends Area3D
## Geçit ağzında sadece oyuncuları durduran alan (issue #73). bridge_01'de GecitDuzeni/PlayerBlockZone.
##
## - Wall (StaticBody3D) görünmez duvardır, oyuncuyu fiziksel olarak durdurur. Siviller duvarla
##   aralarına collision exception konduğu için içinden geçer. Askerler sadece görüntü, çarpışmaları yok.
## - Bu alanın kutusu (CollisionShape3D, BoxShape3D) duvarın biraz batısından askerlerin tarafının
##   sonuna kadar uzanır. Kutudaki oyuncu duvarın batısındaysa hafifçe geri itilir; duvarın doğusundaysa
##   (ör. atılma yeteneğiyle duvarı aştıysa) return_point'e ışınlanır.
## - Oyuncu alana değince player_blocked yayılır, GateSequence askerin sözünü gösterir.
## - Batı, bu düğümün -X yönüdür. Grup ya da alan döndürülür/taşınırsa itme yönü ve kutu da onunla gider:
##   kodda hiçbir koordinat yok, her şey sahnedeki düğümlerden okunur.
##
## Ağ notu: itme, ışınlama ve açık/kapalı kararı sadece sunucuda verilir (multiplayer.is_server()).
## Sivillerin hareketi de sadece sunucuda olduğu için collision exception da sunucuda eklenir.
## Duvarın açık/kapalı hâli her bilgisayarda GateSequence'in gönderdiği aşamaya göre ayarlanır.

## Sunucuda yayılır: oyuncu alana değdi (geri itildi ya da ışınlandı).
signal player_blocked(player: Node3D)

## Duvarın fizik katmanı (1): oyuncu ve düşman bu katmanı görür.
const WALL_LAYER: int = 1
## Sivillere duvar istisnası bu sıklıkla eklenir (yeni doğan/takip eden siviller için).
const CIVILIAN_SCAN_INTERVAL: float = 0.5

## Duvarı aşan oyuncunun ışınlanacağı nokta (bridge_01'de GecitDuzeni/WestReturnPoint).
@export var return_point: Node3D
## Oyuncunun geri itildiği mesafe ve bunun süresi.
@export_range(0.5, 8.0, 0.1, "suffix:m") var push_distance: float = 2.5
@export_range(0.05, 1.0, 0.05, "suffix:s") var push_time: float = 0.25

## Alan açık mı (kayalar düşene kadar açık). Değiştirmek için set_active kullan.
var active: bool = true

## Geri itilen oyuncular: oyuncu -> kalan itme süresi (saniye).
var _pushes: Dictionary = {}
var _civilian_scan: float = 0.0

@onready var _box: CollisionShape3D = $CollisionShape3D
@onready var _wall: StaticBody3D = $Wall


func _ready() -> void:
	# Alan sadece bir kutu: değme kontrolünü kod yapar (fizik sinyali beklemeden, ışınlanınca da doğru).
	monitoring = false
	monitorable = false
	_apply_active()


## Her bilgisayarda çağrılır: alanı ve duvarı açar/kapatır.
func set_active(value: bool) -> void:
	active = value
	_pushes.clear()
	if is_node_ready():
		_apply_active()


func _apply_active() -> void:
	_wall.collision_layer = WALL_LAYER if active else 0
	_wall.collision_mask = 0
	for shape: Node in _wall.get_children():
		if shape is CollisionShape3D:
			(shape as CollisionShape3D).disabled = not active


## Sunucuda çalışır: alandaki oyuncuları iter ya da ışınlar, sivillere duvar istisnası ekler.
func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or not active:
		return
	_civilian_scan -= delta
	if _civilian_scan <= 0.0:
		_civilian_scan = CIVILIAN_SCAN_INTERVAL
		_let_civilians_through()
	for player: Node3D in GateSequence.all_players(get_tree()):
		if _pushes.has(player) or not is_point_inside(player.global_position):
			continue
		if _is_past_wall(player.global_position):
			GateSequence.teleport_player(player, return_point)
		else:
			_pushes[player] = push_time
			_stop_player(player)
		player_blocked.emit(player)
	_update_pushes(delta)


## Nokta alanın kutusunun içinde mi (kutu döndürülmüş/ölçeklenmiş olabilir).
func is_point_inside(world_pos: Vector3) -> bool:
	return GateSequence.is_inside_box(_box, world_pos)


## Nokta duvarın doğusunda mı (bu düğümün yerel X ekseninde duvarın ötesi).
func _is_past_wall(world_pos: Vector3) -> bool:
	var local: Vector3 = global_transform.affine_inverse() * world_pos
	return local.x > _wall.position.x


## Sunucuda çalışır: itilen oyuncuyu push_time boyunca batıya kaydırır, sonra durdurur.
func _update_pushes(delta: float) -> void:
	var dir: Vector3 = -global_basis.x
	dir.y = 0.0
	dir = dir.normalized()
	var speed: float = push_distance / push_time
	for player: Node3D in _pushes.keys():
		if not is_instance_valid(player):
			_pushes.erase(player)
			continue
		var body := player as PhysicsBody3D
		if body != null:
			body.move_and_collide(dir * speed * delta)
		_pushes[player] = float(_pushes[player]) - delta
		if float(_pushes[player]) <= 0.0:
			_pushes.erase(player)
			_stop_player(player)


## Sunucuda çalışır: oyuncunun yürüme emrini iptal eder (duvara doğru yürümeye devam etmesin).
func _stop_player(player: Node3D) -> void:
	if player.has_method("sync_navigation_after_dash"):
		player.sync_navigation_after_dash(player.global_position)


## Sunucuda çalışır: siviller duvarı görmesin (kurtarılınca geçidin içine yürüyebilsinler).
func _let_civilians_through() -> void:
	for node: Node in get_tree().get_nodes_in_group("civilians"):
		var body := node as PhysicsBody3D
		if body != null and not body.get_collision_exceptions().has(_wall):
			body.add_collision_exception_with(_wall)
