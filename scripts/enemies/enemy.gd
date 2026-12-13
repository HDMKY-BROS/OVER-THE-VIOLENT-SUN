class_name Enemy
extends CharacterBody3D
## Greybox düşman (kırmızı kapsül, oyuncudan biraz kısa).
##
## En yakın oyuncuyu bulur ve NavigationAgent3D ile ona doğru yürür,
## engellerin etrafından dolaşır. Oyuncu yer değiştirdikçe yolu belli
## aralıklarla yeniden hesaplar. Düşmanlar NavigationAgent3D'nin kaçınma
## (avoidance) özelliğiyle ve çarpışma kapsülleriyle birbirine girmez.
## Oyuncu menzile girince durur ve otomatik saldırır (hasar, hız, menzil:
## MeleeAttack düğümü, can: Health düğümü). Canı bitince yok olur.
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
@onready var _attack: MeleeAttack = $MeleeAttack
@onready var health: Health = $Health

var _target: Player
var _repath_timer: float = 0.0


func _ready() -> void:
	add_to_group("enemies")
	# Başta hedef düşmanın kendi yeri olsun, yoksa (0,0,0)'a yürümeye kalkar.
	_nav_agent.target_position = global_position
	_nav_agent.velocity_computed.connect(_on_velocity_computed)
	health.died.connect(_on_died)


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

	# Oyuncu öldüyse ya da silindiyse hedefi bırak.
	if _target != null and (not is_instance_valid(_target) or _target.health.is_dead()):
		_target = null

	var desired_velocity: Vector3 = Vector3.ZERO
	if _target != null and _attack.is_in_range(self, _target):
		# Menzilde: dur, oyuncuya dön ve saldır.
		_face(_target.global_position - global_position, delta)
		_attack.try_attack(_target.health)
	elif _target != null and not _nav_agent.is_navigation_finished():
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
	_face(safe_velocity, get_physics_process_delta_time())


## Düşmanı verilen yöne yumuşakça çevirir. Kapsülün önü -Z yönüdür.
func _face(direction: Vector3, delta: float) -> void:
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		return
	var target_yaw: float = atan2(-direction.x, -direction.z)
	var turn_weight: float = 1.0 - exp(-turn_speed * delta)
	rotation.y = lerp_angle(rotation.y, target_yaw, turn_weight)


## Sunucuda çalışır: canı biten düşman sahneden silinir.
## Co-op gelince silinmenin istemcilere iletilmesi ayrı iş olarak eklenecek.
func _on_died() -> void:
	remove_from_group("enemies")
	queue_free()


## Sunucuda çalışır: "players" grubundaki en yakın oyuncuyu döndürür, yoksa null.
func _find_nearest_player() -> Player:
	var nearest: Player = null
	var nearest_distance: float = INF
	for node: Node in get_tree().get_nodes_in_group("players"):
		var player := node as Player
		if player == null:
			continue
		var distance: float = global_position.distance_squared_to(player.global_position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = player
	return nearest
