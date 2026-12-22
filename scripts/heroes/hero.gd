class_name Hero
extends Player
## Oynanabilir kahraman. Player'ın yürüme ve saldırısının üstüne
## HeroData'dan gelen statları, manayı, seviye/XP'yi ve yetenek
## bekleme sürelerini ekler. Görüntüsü HeroData'daki sprite resmidir,
## resim yoksa Player'ın kapsülü görünür.
##
## HUD kahramana doğrudan dokunmaz: aşağıdaki sinyalleri ve okuma
## fonksiyonlarını kullanır. Can için Health.health_changed kullanılır.
##
## Ağ notu: mana, XP, seviye ve bekleme süreleri sadece sunucuda değişir
## (multiplayer.is_server()). Tek oyunculu modda her şey yerelde çalışır.
## Yetenek kullanımı (skill_cooldown_started) istemcilere RPC ile iletilir, animasyon
## ve HUD için. Mana, XP ve seviyenin eşitlenmesi ayrı co-op işi.

## Mana değişince yayılır (sunucuda).
signal mana_changed(current_mana: int, max_mana: int)
## XP değişince yayılır (sunucuda). needed: sonraki seviye için gereken XP.
signal xp_changed(current_xp: int, needed_xp: int)
## Seviye atlayınca yayılır (sunucuda).
signal level_changed(new_level: int)
## Saldırı, zırh, hız gibi statlar değişince yayılır (sunucuda).
signal stats_changed
## Bir yetenek kullanılıp bekleme süresi başlayınca yayılır (sunucuda).
signal skill_cooldown_started(skill_index: int, duration: float)
## Yetenek hedeflemesi başlayınca/bitince yayılır (yerelde). -1: hedefleme yok.
signal targeting_changed(skill_index: int)
## Hazır olmayan bir yeteneğe basılınca yayılır (yerelde). HUD kutuyu yakar.
signal skill_failed(skill_index: int)

## Kahramanın verisi (statlar, görseller, yetenekler).
@export var hero_data: HeroData

## Yeteneklerin ne yaptığını bilen düğüm (ör. VeyraSkills).
## cast(skill_index: int, target_point: Vector3) -> bool fonksiyonu olmalı.
@export var skill_executor: Node

## Sprite resminin oyundaki boyu.
@export_range(0.5, 6.0, 0.1, "suffix:m") var sprite_height: float = 2.6

## Saniyede dolan mana.
@export_range(0.0, 50.0, 0.5, "suffix:/s") var mana_regen: float = 2.0

## Bir düşman öldürünce kazanılan XP.
@export_range(0, 1000, 5) var xp_per_kill: int = 40

## Boşta dururken menzile giren düşmana kendiliğinden saldırsın mı? (Dota: Auto Attack)
@export var auto_attack_when_idle: bool = true

## A emrinde düşmanı saldırı menzilinden bu kadar uzakta da fark eder.
@export_range(0.0, 20.0, 0.5, "suffix:m") var attack_move_acquire_bonus: float = 2.0

@export_group("Seviye atlayınca")
@export_range(0, 500, 5) var health_per_level: int = 40
@export_range(0, 500, 5) var mana_per_level: int = 20
@export_range(0, 100, 1) var damage_per_level: int = 3

## Oyuncunun gördüğü hareket hızı birimi (Dota'daki gibi), m/s * 50.
const DISPLAY_SPEED_FACTOR: float = 50.0

var max_mana: int = 0
## Mana küsuratlı dolar, ekranda tam sayı görünür.
var _mana: float = 0.0
var _cooldowns: Array[float] = []
## A ile saldırarak yürüme emri sürüyor mu (_attack_move_active üst sınıf Player'dan miras alınır), nereye?
var _attack_move_point: Vector3 = Vector3.ZERO
## A'ya basıldı, sol tık bekleniyor (yerel).
var _attack_move_armed: bool = false

@onready var _sprite: Sprite3D = $Sprite
@onready var _body_mesh: MeshInstance3D = $MeshInstance3D


func _ready() -> void:
	super()
	add_to_group("heroes")
	_apply_hero_data()
	if _attack is RangedAttack:
		(_attack as RangedAttack).killed.connect(_on_attack_killed)
	GameInput.ensure_actions()
	# Yetenek hedeflemesi başlarsa ya da kahraman ölürse A emri beklemesi biter.
	targeting_changed.connect(func(_index: int) -> void: _set_attack_move_armed(false))
	health.died.connect(_set_attack_move_armed.bind(false))
	tree_exiting.connect(_set_attack_move_armed.bind(false))


## Statları, görüntüyü ve yetenek listesini HeroData'dan alır.
func _apply_hero_data() -> void:
	if hero_data == null:
		_sprite.visible = false
		return

	move_speed = hero_data.move_speed
	health.max_health = hero_data.max_health
	health.current_health = hero_data.max_health
	_attack.damage = hero_data.attack_damage
	_attack.attack_speed = hero_data.attacks_per_second
	_attack.attack_range = hero_data.attack_range
	max_mana = hero_data.max_mana
	_mana = max_mana
	_cooldowns.resize(hero_data.skills.size())
	_cooldowns.fill(0.0)

	# 3D model varsa (HeroModel) resim ve kapsül gizlenir, model görünür.
	var model := get_node_or_null("HeroModel") as HeroModel
	if model != null and model.is_active():
		_sprite.visible = false
		_body_mesh.visible = false
		return

	var texture: Texture2D = hero_data.get_sprite()
	if texture == null:
		# Resim yoksa kapsül görünsün, oyun yine oynanır.
		_sprite.visible = false
		_body_mesh.visible = true
		return
	_sprite.texture = texture
	_sprite.pixel_size = sprite_height / float(texture.get_height())
	_sprite.position.y = sprite_height * 0.5
	_sprite.visible = true
	_body_mesh.visible = false


## Sunucuda çalışır: Player'ın hareketi + bekleme süreleri ve mana dolumu.
func _physics_process(delta: float) -> void:
	if multiplayer.is_server():
		_update_auto_attack()
	super(delta)
	if not multiplayer.is_server():
		return

	for i: int in _cooldowns.size():
		if _cooldowns[i] > 0.0:
			_cooldowns[i] = maxf(_cooldowns[i] - delta, 0.0)

	if _mana < max_mana:
		var before: int = get_mana()
		_mana = minf(_mana + mana_regen * delta, max_mana)
		if get_mana() != before:
			mana_changed.emit(get_mana(), max_mana)


## Görüntü: resim gittiği yöne baksın. Resimdeki Veyra sağa bakıyor.
## Her bilgisayarda yerelde çalışır.
func _process(delta: float) -> void:
	_update_enemy_hover(delta)
	if not _sprite.visible:
		return
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var forward: Vector3 = -global_basis.z
	var side: float = forward.dot(camera.global_basis.x)
	if absf(side) > 0.2:
		_sprite.flip_h = side < 0.0


# --- Okuma fonksiyonları (HUD ve yetenekler kullanır) ---

## Okun çıktığı yer: 3D model varsa yaydan, yoksa resimdeki yaydan, o da yoksa göğüs hizasından.
func get_projectile_origin() -> Vector3:
	var model := get_node_or_null("HeroModel") as HeroModel
	if model != null and model.is_active():
		return model.get_projectile_origin()
	var animator := get_node_or_null("HeroAnimator") as HeroAnimator
	if animator != null:
		return animator.get_bow_world_position()
	return global_position + Vector3.UP * 1.3


func get_mana() -> int:
	return int(_mana)


## Sonraki seviye için gereken toplam XP.
func get_xp_needed() -> int:
	return 100 + (level - 1) * 50


## Yeteneğin kalan bekleme süresi (saniye). 0 ise hazır.
func get_cooldown_left(skill_index: int) -> float:
	if skill_index < 0 or skill_index >= _cooldowns.size():
		return 0.0
	return _cooldowns[skill_index]


## Yeteneğin seviyesi. Yetenek puanı sistemi gelene kadar hepsi 1.
func get_skill_level(_skill_index: int) -> int:
	return 1


## Oyuncuya gösterilen hareket hızı (ör. 240).
func get_display_move_speed() -> int:
	return roundi(move_speed * DISPLAY_SPEED_FACTOR)


func get_skill(skill_index: int) -> SkillData:
	if hero_data == null or skill_index < 0 or skill_index >= hero_data.skills.size():
		return null
	return hero_data.skills[skill_index]


## Yetenek şu an kullanılabilir mi? (pasif değil, bekleme bitmiş, mana yetiyor, kahraman canlı)
func can_use_skill(skill_index: int) -> bool:
	var skill: SkillData = get_skill(skill_index)
	if skill == null or skill.is_passive() or health.is_dead():
		return false
	return get_cooldown_left(skill_index) <= 0.0 and get_mana() >= skill.mana_cost


# --- Sunucu fonksiyonları ---

## Sunucuda çalışır: yeteneği kullanır (mana, bekleme ve davranış).
## Kullanılamazsa skill_failed yayar ve false döner.
## İstemci tarafı (RPC ile sunucuya gönderme) co-op işi gelince eklenecek.
func request_skill(skill_index: int, target_point: Vector3) -> bool:
	if not multiplayer.is_server():
		return false
	if skill_executor == null or not can_use_skill(skill_index):
		skill_failed.emit(skill_index)
		return false
	if not skill_executor.call("cast", skill_index, target_point):
		return false
	return commit_skill_use(skill_index)


## Sunucuda çalışır: yürümeyi ve saldırıyı bırakır, olduğu yerde durur.
func stop_orders() -> void:
	if not multiplayer.is_server():
		return
	_attack_target = null
	_attack_move_active = false
	_nav_agent.target_position = global_position
	velocity = Vector3.ZERO


## Sunucuda çalışır: S tuşu. Her emri bırakır.
## İstemci tarafı (RPC ile sunucuya gönderme) co-op işi gelince eklenecek.
func request_stop() -> void:
	stop_orders()


## Sunucuda çalışır: A + sol tık. Noktaya yürür, yolda gördüğü düşmana
## saldırır, öldürünce noktaya yürümeye devam eder.
## İstemci tarafı (RPC ile sunucuya gönderme) co-op işi gelince eklenecek.
func request_attack_move(world_position: Vector3) -> void:
	if not multiplayer.is_server():
		return
	_attack_target = null
	_attack_move_active = true
	_attack_move_point = world_position
	_nav_agent.target_position = world_position


# Sağ tık ile yürüme ve düşmana saldırma A emrini iptal eder.
func _request_move(world_position: Vector3) -> void:
	_attack_move_active = false
	super(world_position)


func _request_attack(enemy: Enemy) -> void:
	_attack_move_active = false
	super(enemy)


## Sunucuda çalışır: A emrinde ve boşta dururken menzildeki düşmanı seçer.
func _update_auto_attack() -> void:
	if _attack_target != null and is_instance_valid(_attack_target) and not _attack_target.health.is_dead():
		return
	_attack_target = null
	if _attack_move_active:
		var enemy: Enemy = _find_nearest_enemy(_attack.attack_range + attack_move_acquire_bonus)
		if enemy != null:
			_attack_target = enemy
		elif _flat_distance(global_position, _attack_move_point) < 0.5:
			_attack_move_active = false
		else:
			# Düşman öldü ya da yok: A noktasına yürümeye devam et.
			_nav_agent.target_position = _attack_move_point
	elif auto_attack_when_idle and _nav_agent.is_navigation_finished():
		# Boşta duruyor: menzile giren düşmana kendiliğinden saldır (Dota gibi).
		_attack_target = _find_nearest_enemy(_attack.attack_range)


func _find_nearest_enemy(radius: float) -> Enemy:
	var nearest: Enemy = null
	var best: float = INF
	for enemy: Enemy in CombatQuery.enemies_in_radius(get_tree(), global_position, radius):
		var distance: float = _flat_distance(global_position, enemy.global_position)
		if distance < best:
			best = distance
			nearest = enemy
	return nearest


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# --- Yerel girdi: S (dur), A (saldırarak yürü) ---

## Girdi her bilgisayarda yerelde okunur. Sonuç sunucuya gider.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"hero_stop", false, true):
		get_viewport().set_input_as_handled()
		_set_attack_move_armed(false)
		request_stop()
		return
	if event.is_action_pressed(&"hero_attack_move", false, true):
		get_viewport().set_input_as_handled()
		_set_attack_move_armed(true)
		return

	if _attack_move_armed:
		var mouse := event as InputEventMouseButton
		if mouse != null and mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
			get_viewport().set_input_as_handled()
			_set_attack_move_armed(false)
			var hit: Dictionary = _get_click_hit(mouse.position)
			if hit.is_empty():
				return
			var enemy := hit["collider"] as Enemy
			if enemy != null:
				_click_indicator.show_target(enemy)
				_request_attack(enemy)
			else:
				_click_indicator.show_attack_move(hit["position"], hit["normal"])
				request_attack_move(hit["position"])
			return
		if (mouse != null and mouse.pressed and mouse.button_index == MOUSE_BUTTON_RIGHT) or event.is_action_pressed(&"ui_cancel"):
			# İptal. Sağ tık yine de normal yürüme emri olarak devam etsin.
			_set_attack_move_armed(false)
			if mouse == null:
				get_viewport().set_input_as_handled()
				return

	super(event)


## Görüntü: A basılıyken fare nişangâh olur.
func _set_attack_move_armed(value: bool) -> void:
	# Başka oyuncunun kahramanı ölünce de çağrılır: kendi imlecimiz değişmesin.
	if _attack_move_armed == value:
		return
	_attack_move_armed = value
	CursorManager.set_attack_move_mode(value)


## Kahramanı verilen yöne hemen çevirir (yetenek kullanırken).
func face_towards(direction: Vector3) -> void:
	direction.y = 0.0
	if direction.length_squared() > 0.0001:
		rotation.y = atan2(-direction.x, -direction.z)

## Sunucuda çalışır: yeteneğin manasını düşer ve bekleme süresini başlatır.
## Kullanılamıyorsa hiçbir şey yapmaz ve false döner.
func commit_skill_use(skill_index: int) -> bool:
	if not multiplayer.is_server() or not can_use_skill(skill_index):
		return false
	var skill: SkillData = get_skill(skill_index)
	_mana -= skill.mana_cost
	_cooldowns[skill_index] = skill.cooldown
	mana_changed.emit(get_mana(), max_mana)
	skill_cooldown_started.emit(skill_index, skill.cooldown)
	_show_skill_used.rpc(skill_index, skill.cooldown)
	return true


## İstemcide çalışır: sunucuda yetenek kullanıldı. Aynı sinyal yayılır, böylece
## HeroModel / HeroAnimator yetenek animasyonunu, HUD bekleme süresini gösterir.
## Sadece sunucudan (peer 1) gelen çağrı kabul edilir.
@rpc("any_peer", "call_remote", "reliable")
func _show_skill_used(skill_index: int, duration: float) -> void:
	if multiplayer.is_server() or multiplayer.get_remote_sender_id() != 1:
		return
	skill_cooldown_started.emit(skill_index, duration)


## Sunucuda çalışır: düşmana hasar verir, öldürürse XP kazanır.
func deal_damage(target: Enemy, amount: int) -> void:
	if not multiplayer.is_server():
		return
	if target == null or not is_instance_valid(target) or target.health.is_dead():
		return
	target.health.take_damage(amount)
	if target.health.is_dead():
		gain_xp(xp_per_kill)


## Sunucuda çalışır: XP ekler, yeterse seviye atlatır.
func gain_xp(amount: int) -> void:
	if not multiplayer.is_server() or amount <= 0:
		return
	xp += amount
	while xp >= get_xp_needed():
		xp -= get_xp_needed()
		_level_up()
	xp_changed.emit(xp, get_xp_needed())


func _level_up() -> void:
	level += 1
	health.max_health += health_per_level
	health.current_health = mini(health.current_health + health_per_level, health.max_health)
	max_mana += mana_per_level
	_mana = minf(_mana + mana_per_level, max_mana)
	_attack.damage += damage_per_level
	health.health_changed.emit(health.current_health, health.max_health)
	mana_changed.emit(get_mana(), max_mana)
	level_changed.emit(level)
	stats_changed.emit()


func _on_attack_killed(_target: Node3D) -> void:
	gain_xp(xp_per_kill)
