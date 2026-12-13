class_name Enemy
extends CharacterBody3D
## Greybox düşman (kırmızı kapsül, oyuncudan biraz kısa).
##
## En yakın oyuncuyu bulur ve NavigationAgent3D ile ona doğru yürür,
## engellerin etrafından dolaşır. Oyuncu yer değiştirdikçe yolu belli
## aralıklarla yeniden hesaplar. Düşmanlar NavigationAgent3D'nin kaçınma
## (avoidance) özelliğiyle ve çarpışma kapsülleriyle birbirine girmez.
##
## Ağ notu: hareketin doğrusu sadece sunucuda hesaplanır (multiplayer.is_server()).
## Tek oyunculu modda bu bilgisayar istemcisi olmayan bir host olduğu için
## is_server() true döner ve her şey yerelde çalışır. İstemcilere konum
## eşitlemesi çok oyunculu iş gelince ayrı olarak eklenecek.

## Düşmanın yürüme hızı.
@export_range(0.5, 20.0, 0.1, "suffix:m/s") var move_speed: float = 3.5

## Düşmanın yeni yöne ne kadar çabuk döndüğü. Büyüdükçe daha keskin döner.
@export_range(1.0, 30.0, 0.5) var turn_speed: float = 10.0

## Hedef oyuncunun yeri ve en yakın oyuncu bu aralıkla yeniden belirlenir.
## Küçüldükçe düşman daha çabuk tepki verir ama daha çok işlem yapar.
@export_range(0.05, 2.0, 0.05, "suffix:s") var repath_interval: float = 0.2

@onready var _nav_agent: NavigationAgent3D = $NavigationAgent3D

var _target: Node3D
var _repath_timer: float = 0.0


func _ready() -> void:
	# Başta hedef düşmanın kendi yeri olsun, yoksa (0,0,0)'a yürümeye kalkar.
	_nav_agent.target_position = global_position
	_nav_agent.velocity_computed.connect(_on_velocity_computed)


## Sunucuda çalışır: hedefi günceller ve istenen hızı kaçınma sistemine verir.
func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return

	_repath_timer -= delta
	if _repath_timer <= 0.0:
		_repath_timer = repath_interval
		_target = _find_nearest_player()
		if _target != null:
			_nav_agent.target_position = _target.global_position

	var desired_velocity: Vector3 = Vector3.ZERO
	if _target != null and not _nav_agent.is_navigation_finished():
		var direction: Vector3 = _nav_agent.get_next_path_position() - global_position
		direction.y = 0.0
		if direction.length_squared() > 0.0001:
			desired_velocity = direction.normalized() * move_speed

	# Kaçınma açıksa güvenli hız velocity_computed sinyaliyle gelir.
	if _nav_agent.avoidance_enabled:
		_nav_agent.velocity = desired_velocity
	else:
		_on_velocity_computed(desired_velocity)


## Sunucuda çalışır: kaçınmadan gelen güvenli hızla düşmanı yürütür.
func _on_velocity_computed(safe_velocity: Vector3) -> void:
	if not multiplayer.is_server():
		return

	safe_velocity.y = 0.0
	velocity = safe_velocity
	move_and_slide()

	if safe_velocity.length_squared() < 0.01:
		return
	# Düşmanı gittiği yöne yumuşakça çevir. Kapsülün önü -Z yönüdür.
	var target_yaw: float = atan2(-safe_velocity.x, -safe_velocity.z)
	var turn_weight: float = 1.0 - exp(-turn_speed * get_physics_process_delta_time())
	rotation.y = lerp_angle(rotation.y, target_yaw, turn_weight)


## Sunucuda çalışır: sahnedeki en yakın oyuncuyu döndürür, yoksa null.
## Not: oyuncular şimdilik sahne ağacında Player sınıfına bakılarak bulunur.
## Düşman sayısı artınca oyuncuları bir gruba ("players") koyup oradan almak daha hızlı olur.
func _find_nearest_player() -> Node3D:
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return null

	var nearest: Node3D = null
	var nearest_distance: float = INF
	for node: Node in scene_root.find_children("*", "CharacterBody3D", true, false):
		if not node is Player:
			continue
		var player := node as Player
		var distance: float = global_position.distance_squared_to(player.global_position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = player
	return nearest
