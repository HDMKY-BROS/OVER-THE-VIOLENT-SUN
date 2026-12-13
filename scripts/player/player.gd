class_name Player
extends CharacterBody3D
## Tıkla-yürü oyuncu karakteri (greybox mavi kapsül).
##
## Yere sağ tıklanan noktaya NavigationAgent3D ile yol bulup yürür,
## engellerin etrafından dolaşır. Yürürken yeni bir yere tıklanırsa
## hemen yeni hedefe döner. Tıklanan yerde kısa bir işaret görünür.
## Düşmana sağ tıklanırsa ona yürür ve menzile girince otomatik saldırır
## (hasar, hız, menzil: MeleeAttack düğümü, can: Health düğümü).
## S tuşu hareketi ve saldırıyı hemen durdurur.
## A + sol tık (attack-move) hedefe yürürken menzile giren en yakın düşmana saldırır.
## Oyuncu "players" grubundadır, düşmanlar oyuncuyu bu grupla bulur.
##
## Ağ notu: istemci sadece emri (tıklanan nokta / hedef / dur) sunucuya RPC ile
## gönderir; hareket, hedef seçimi ve saldırı yalnızca sunucuda hesaplanır
## (multiplayer.is_server()). Tek oyunculu modda OfflineMultiplayerPeer kullanıldığı
## için peer 1 bu bilgisayardır ve aynı kod yerelde çalışır.

## Karakterin yürüme hızı.
@export_range(0.5, 20.0, 0.1, "suffix:m/s") var move_speed: float = 5.0

## Karakterin yeni yöne ne kadar çabuk döndüğü. Büyüdükçe daha keskin döner.
@export_range(1.0, 30.0, 0.5) var turn_speed: float = 12.0

## Tıklama işaretinin ekranda kalma süresi.
@export_range(0.1, 3.0, 0.05, "suffix:s") var click_marker_duration: float = 0.5

## Saldırı-yürüyüş (A + sol tık) sırasında düşmanın otomatik hedefleneceği mesafe.
## Saldırı menzili bundan büyükse saldırı menzili kullanılır.
@export_range(0.5, 30.0, 0.5, "suffix:m") var attack_move_acquire_range: float = 6.0

## Normal yürüme tıklama halkasının rengi.
@export var move_marker_color: Color = Color(1.0, 0.85, 0.2, 1.0)

## Saldırı-yürüyüş (A + sol tık) tıklama halkasının rengi.
@export var attack_move_marker_color: Color = Color(0.95, 0.25, 0.2, 1.0)

## Can sıfıra inince bir kez yayılır (sunucuda). DeathScreen bunu dinler.
signal died

## Fare ışınının en fazla ne kadar uzağa bakacağı.
const RAY_LENGTH: float = 1000.0

## Hedef düşman bundan fazla yer değiştirirse yol yeniden hesaplanır.
const CHASE_REPATH_DISTANCE: float = 0.25

@onready var _nav_agent: NavigationAgent3D = $NavigationAgent3D
@onready var _click_marker: Node3D = $ClickMarker
@onready var _attack: MeleeAttack = $MeleeAttack
@onready var health: Health = $Health

var _marker_tween: Tween
var _click_marker_material: StandardMaterial3D
## Yerel girdi durumu: A tuşuna basıldı, sol tık bekleniyor.
var _awaiting_attack_move_click: bool = false
## Saldırılan düşman. Yoksa null.
var _attack_target: Enemy
## Düşman queue_free() ile silinince Godot'da "_attack_target != null" false döner;
## bu bayrak hedefin yeni öldüğünü güvenle algılamak için tutulur.
var _has_attack_target: bool = false
## Sunucu durumu: A + sol tık ile saldırı-yürüyüş emri aktif mi.
var _attack_move_active: bool = false
var _attack_move_destination: Vector3 = Vector3.ZERO


func _ready() -> void:
	# Başta hedef karakterin kendi yeri olsun, yoksa (0,0,0)'a yürümeye kalkar.
	_nav_agent.target_position = global_position
	_click_marker.visible = false
	_setup_click_marker_material()
	health.died.connect(_on_died)


func _exit_tree() -> void:
	_cancel_attack_move_targeting()


## Girdi her bilgisayarda yerelde okunur. Sadece yetkili oyuncu sunucuya emir gönderir.
func _unhandled_input(event: InputEvent) -> void:
	if not is_multiplayer_authority():
		return

	if event.is_action_pressed("player_stop"):
		get_viewport().set_input_as_handled()
		_cancel_attack_move_targeting()
		_send_stop_order()
		return

	if event.is_action_pressed("player_attack_move"):
		get_viewport().set_input_as_handled()
		_enter_attack_move_targeting()
		return

	if _awaiting_attack_move_click and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_cancel_attack_move_targeting()
		return

	var mouse_event := event as InputEventMouseButton
	if mouse_event == null or not mouse_event.pressed:
		return

	if _awaiting_attack_move_click and mouse_event.button_index == MOUSE_BUTTON_LEFT:
		_cancel_attack_move_targeting()
		var attack_hit: Dictionary = _get_click_hit(mouse_event.position)
		if attack_hit.is_empty():
			return
		get_viewport().set_input_as_handled()
		var clicked_enemy := attack_hit["collider"] as Enemy
		if clicked_enemy != null:
			_send_attack_order(clicked_enemy)
			return
		_show_click_marker(attack_hit["position"], attack_move_marker_color)
		_send_attack_move_order(attack_hit["position"])
		return

	if mouse_event.button_index != MOUSE_BUTTON_RIGHT:
		return

	_cancel_attack_move_targeting()
	var hit: Dictionary = _get_click_hit(mouse_event.position)
	if hit.is_empty():
		return

	get_viewport().set_input_as_handled()
	var enemy := hit["collider"] as Enemy
	if enemy != null:
		_send_attack_order(enemy)
		return
	_show_click_marker(hit["position"], move_marker_color)
	_send_move_order(hit["position"])


## İstemci / yerel: yürüme emrini sunucuya gönderir.
func _send_move_order(world_position: Vector3) -> void:
	_request_move.rpc_id(1, world_position)


## İstemci / yerel: saldırı emrini sunucuya gönderir.
func _send_attack_order(enemy: Enemy) -> void:
	_request_attack.rpc_id(1, enemy.get_path())


## İstemci / yerel: durma emrini sunucuya gönderir.
func _send_stop_order() -> void:
	_request_stop.rpc_id(1)


## İstemci / yerel: saldırı-yürüyüş emrini sunucuya gönderir.
func _send_attack_move_order(world_position: Vector3) -> void:
	_request_attack_move.rpc_id(1, world_position)


## Sunucuda çalışır: emrin sunucuda ve bu karakterin yetkili oyuncusundan geldiğini doğrular.
func _is_valid_order_sender() -> bool:
	if not multiplayer.is_server() or health.is_dead():
		return false
	var sender_id: int = multiplayer.get_remote_sender_id()
	return sender_id == 0 or sender_id == get_multiplayer_authority()


## Sunucuda çalışır: hareket hedefini belirler, saldırı ve attack-move emirlerini bırakır.
@rpc("any_peer", "call_local", "reliable")
func _request_move(world_position: Vector3) -> void:
	if not _is_valid_order_sender():
		return
	_attack_target = null
	_has_attack_target = false
	_attack_move_active = false
	_nav_agent.target_position = world_position


## Sunucuda çalışır: saldırılacak düşmanı belirler.
@rpc("any_peer", "call_local", "reliable")
func _request_attack(enemy_path: NodePath) -> void:
	if not _is_valid_order_sender():
		return
	var enemy := get_node_or_null(enemy_path) as Enemy
	if enemy == null or enemy.health.is_dead():
		return
	_attack_move_active = false
	_attack_target = enemy
	_has_attack_target = true
	_nav_agent.target_position = enemy.global_position


## Sunucuda çalışır: hareketi, saldırıyı ve attack-move emrini hemen durdurur (S tuşu).
@rpc("any_peer", "call_local", "reliable")
func _request_stop() -> void:
	if not _is_valid_order_sender():
		return
	_attack_target = null
	_has_attack_target = false
	_attack_move_active = false
	_nav_agent.target_position = global_position
	velocity = Vector3.ZERO


## Sunucuda çalışır: hedefe yürürken menzile giren en yakın düşmana saldırma emrini başlatır (A + sol tık).
@rpc("any_peer", "call_local", "reliable")
func _request_attack_move(world_position: Vector3) -> void:
	if not _is_valid_order_sender():
		return
	_attack_target = null
	_has_attack_target = false
	_attack_move_active = true
	_attack_move_destination = world_position
	_nav_agent.target_position = world_position


## Sunucuda çalışır: karakteri yol boyunca yürütür, hedef düşman varsa ona saldırır.
func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return

	# Hedef öldüyse ya da silindiyse saldırıyı bırak.
	if _has_attack_target and (not is_instance_valid(_attack_target) or _attack_target.health.is_dead()):
		_attack_target = null
		_has_attack_target = false
		if _attack_move_active:
			_nav_agent.target_position = _attack_move_destination
		else:
			_nav_agent.target_position = global_position

	# Attack-move aktifse menzile giren en yakın düşmanı hedef al.
	if _attack_move_active:
		var effective_range: float = maxf(_attack.attack_range, attack_move_acquire_range)
		var already_in_attack_range: bool = _has_attack_target and is_instance_valid(_attack_target) and _attack.is_in_range(self, _attack_target)
		if not already_in_attack_range:
			var nearest_enemy: Enemy = _find_nearest_enemy(effective_range)
			if nearest_enemy != null:
				if _attack_target != nearest_enemy:
					_attack_target = nearest_enemy
					_has_attack_target = true
					_nav_agent.target_position = nearest_enemy.global_position
			elif _has_attack_target:
				_attack_target = null
				_has_attack_target = false
				_nav_agent.target_position = _attack_move_destination

	if _has_attack_target and is_instance_valid(_attack_target):
		if _attack.is_in_range(self, _attack_target):
			velocity = Vector3.ZERO
			_turn_towards(_attack_target.global_position - global_position, delta)
			_attack.try_attack(_attack_target.health)
			return
		# Menzilde değil: düşmana doğru yürü. Düşman yer değiştirdikçe yolu güncelle.
		if _nav_agent.target_position.distance_to(_attack_target.global_position) > CHASE_REPATH_DISTANCE:
			_nav_agent.target_position = _attack_target.global_position

	if _nav_agent.is_navigation_finished():
		if _attack_move_active and not _has_attack_target:
			_attack_move_active = false
		velocity = Vector3.ZERO
		return

	var next_point: Vector3 = _nav_agent.get_next_path_position()
	var direction: Vector3 = next_point - global_position
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		velocity = Vector3.ZERO
		return
	direction = direction.normalized()

	velocity = direction * move_speed
	move_and_slide()
	_turn_towards(direction, delta)


## Karakteri verilen yöne yumuşakça çevirir. Kapsülün önü -Z yönüdür.
func _turn_towards(direction: Vector3, delta: float) -> void:
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		return
	var target_yaw: float = atan2(-direction.x, -direction.z)
	var turn_weight: float = 1.0 - exp(-turn_speed * delta)
	rotation.y = lerp_angle(rotation.y, target_yaw, turn_weight)


## Sunucuda çalışır: "enemies" grubundaki, verilen yatay menzil içindeki en yakın canlı düşmanı döndürür.
func _find_nearest_enemy(max_range: float) -> Enemy:
	var nearest: Enemy = null
	var nearest_dist_sq: float = max_range * max_range
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy == null or not is_instance_valid(enemy) or enemy.health.is_dead():
			continue
		var offset: Vector3 = enemy.global_position - global_position
		offset.y = 0.0
		var dist_sq: float = offset.length_squared()
		if dist_sq <= nearest_dist_sq:
			nearest_dist_sq = dist_sq
			nearest = enemy
	return nearest


## Sunucuda çalışır: can bitince karakter durur, girdi ve hareket kapanır.
func _on_died() -> void:
	_cancel_attack_move_targeting()
	_attack_target = null
	_has_attack_target = false
	_attack_move_active = false
	velocity = Vector3.ZERO
	# Düşmanlar artık bu oyuncuyu hedef almasın.
	remove_from_group("players")
	set_physics_process(false)
	set_process_unhandled_input(false)
	died.emit()


## Görüntü / yerel girdi: A tuşuyla saldırı-yürüyüş hedefleme modunu açar.
func _enter_attack_move_targeting() -> void:
	_awaiting_attack_move_click = true
	Input.set_default_cursor_shape(Input.CURSOR_CROSS)


## Görüntü / yerel girdi: saldırı-yürüyüş hedefleme modunu kapatır ve imleci normale döndürür.
func _cancel_attack_move_targeting() -> void:
	if not _awaiting_attack_move_click:
		return
	_awaiting_attack_move_click = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)


## Görüntü: tıklama halkasının rengini sahneyi bozmadan değiştirebilmek için materyali kopyalar.
func _setup_click_marker_material() -> void:
	var marker_mesh := _click_marker as MeshInstance3D
	if marker_mesh == null or marker_mesh.mesh == null:
		return
	var base_material := marker_mesh.mesh.surface_get_material(0) as StandardMaterial3D
	if base_material == null:
		return
	_click_marker_material = base_material.duplicate() as StandardMaterial3D
	marker_mesh.material_override = _click_marker_material


## Fare konumundan dünyaya ışın atar, çarptığı şeyi döndürür
## ("position" ve "collider" anahtarları). Bir şeye çarpmazsa boş döner.
func _get_click_hit(screen_position: Vector2) -> Dictionary:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return {}

	var from: Vector3 = camera.project_ray_origin(screen_position)
	var to: Vector3 = from + camera.project_ray_normal(screen_position) * RAY_LENGTH
	var query := PhysicsRayQueryParameters3D.create(from, to)
	# Karakter kendi kapsülüne tıklanmış sayılmasın.
	query.exclude = [get_rid()]

	return get_world_3d().direct_space_state.intersect_ray(query)


## Görüntü: tıklanan yerde işareti kısa süre gösterir. Her bilgisayarda yerelde çalışır.
func _show_click_marker(world_position: Vector3, marker_color: Color) -> void:
	if _marker_tween != null and _marker_tween.is_valid():
		_marker_tween.kill()

	if _click_marker_material != null:
		_click_marker_material.albedo_color = marker_color

	# Zeminle aynı yükseklikte titremesin diye biraz yukarıda çizilir.
	_click_marker.global_position = world_position + Vector3.UP * 0.02
	_click_marker.scale = Vector3.ONE
	_click_marker.visible = true

	_marker_tween = create_tween()
	_marker_tween.tween_property(_click_marker, "scale", Vector3.ONE * 0.3, click_marker_duration)
	_marker_tween.tween_callback(_click_marker.hide)
