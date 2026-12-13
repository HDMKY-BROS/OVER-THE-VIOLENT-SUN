class_name Player
extends CharacterBody3D
## Tıkla-yürü oyuncu karakteri (greybox mavi kapsül).
##
## Yere sağ tıklanan noktaya NavigationAgent3D ile yol bulup yürür,
## engellerin etrafından dolaşır. Yürürken yeni bir yere tıklanırsa
## hemen yeni hedefe döner. Tıklanan yerde kısa bir işaret görünür.
## Düşmana sağ tıklanırsa ona yürür ve menzile girince otomatik saldırır
## (hasar, hız, menzil: MeleeAttack düğümü, can: Health düğümü).
## Oyuncu "players" grubundadır, düşmanlar oyuncuyu bu grupla bulur.
##
## Ağ notu: hareketin doğrusu sunucuda hesaplanır (multiplayer.is_server()).
## Tek oyunculu modda bu bilgisayar istemcisi olmayan bir host olduğu için
## is_server() true döner ve her şey yerelde çalışır. İstemcinin hedefi
## sunucuya göndermesi (RPC) ve konum eşitlemesi ayrı bir iş olarak eklenecek.

## Karakterin yürüme hızı.
@export_range(0.5, 20.0, 0.1, "suffix:m/s") var move_speed: float = 5.0

## Karakterin yeni yöne ne kadar çabuk döndüğü. Büyüdükçe daha keskin döner.
@export_range(1.0, 30.0, 0.5) var turn_speed: float = 12.0

## Tıklama işaretinin ekranda kalma süresi.
@export_range(0.1, 3.0, 0.05, "suffix:s") var click_marker_duration: float = 0.5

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
## Saldırılan düşman. Yoksa null.
var _attack_target: Enemy


func _ready() -> void:
	# Başta hedef karakterin kendi yeri olsun, yoksa (0,0,0)'a yürümeye kalkar.
	_nav_agent.target_position = global_position
	_click_marker.visible = false
	health.died.connect(_on_died)


## Girdi her bilgisayarda yerelde okunur. Sonuç sunucuya gider.
func _unhandled_input(event: InputEvent) -> void:
	var mouse_event := event as InputEventMouseButton
	if mouse_event == null or not mouse_event.pressed:
		return
	if mouse_event.button_index != MOUSE_BUTTON_RIGHT:
		return

	var hit: Dictionary = _get_click_hit(mouse_event.position)
	if hit.is_empty():
		return

	get_viewport().set_input_as_handled()
	var enemy := hit["collider"] as Enemy
	if enemy != null:
		_request_attack(enemy)
		return
	_show_click_marker(hit["position"])
	_request_move(hit["position"])


## Sunucuda çalışır: hareket hedefini belirler ve saldırıyı bırakır.
## İstemci tarafı (RPC ile sunucuya gönderme) çok oyunculu iş gelince eklenecek.
func _request_move(world_position: Vector3) -> void:
	if not multiplayer.is_server():
		return
	_attack_target = null
	_nav_agent.target_position = world_position


## Sunucuda çalışır: saldırılacak düşmanı belirler.
## İstemci tarafı (RPC ile sunucuya gönderme) çok oyunculu iş gelince eklenecek.
func _request_attack(enemy: Enemy) -> void:
	if not multiplayer.is_server():
		return
	_attack_target = enemy
	_nav_agent.target_position = enemy.global_position


## Sunucuda çalışır: karakteri yol boyunca yürütür, hedef düşman varsa ona saldırır.
func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return

	# Hedef öldüyse ya da silindiyse saldırıyı bırak, olduğu yerde dur.
	if _attack_target != null and (not is_instance_valid(_attack_target) or _attack_target.health.is_dead()):
		_attack_target = null
		_nav_agent.target_position = global_position

	if _attack_target != null:
		if _attack.is_in_range(self, _attack_target):
			velocity = Vector3.ZERO
			_turn_towards(_attack_target.global_position - global_position, delta)
			_attack.try_attack(_attack_target.health)
			return
		# Menzilde değil: düşmana doğru yürü. Düşman yer değiştirdikçe yolu güncelle.
		if _nav_agent.target_position.distance_to(_attack_target.global_position) > CHASE_REPATH_DISTANCE:
			_nav_agent.target_position = _attack_target.global_position

	if _nav_agent.is_navigation_finished():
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


## Sunucuda çalışır: can bitince karakter durur, girdi ve hareket kapanır.
func _on_died() -> void:
	_attack_target = null
	velocity = Vector3.ZERO
	# Düşmanlar artık bu oyuncuyu hedef almasın.
	remove_from_group("players")
	set_physics_process(false)
	set_process_unhandled_input(false)
	died.emit()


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
func _show_click_marker(world_position: Vector3) -> void:
	if _marker_tween != null and _marker_tween.is_valid():
		_marker_tween.kill()

	# Zeminle aynı yükseklikte titremesin diye biraz yukarıda çizilir.
	_click_marker.global_position = world_position + Vector3.UP * 0.02
	_click_marker.scale = Vector3.ONE
	_click_marker.visible = true

	_marker_tween = create_tween()
	_marker_tween.tween_property(_click_marker, "scale", Vector3.ONE * 0.3, click_marker_duration)
	_marker_tween.tween_callback(_click_marker.hide)
