class_name Player
extends CharacterBody3D
## Dota 2 tarzı tıkla-yürü ve yetenek kullanan oyuncu kahramanı.
##
## - Sağ tık zemine: yürür ve sarı tıklama halkası gösterir.
## - Sağ tık düşmana: saldırı menziline yürür ve otomatik saldırır (yakın veya menzilli).
## - S tuşu: hareketi ve saldırıyı hemen durdurur.
## - A + sol tık (attack-move): hedefe yürürken menzile giren en yakın düşmana saldırır.
## - Q / W / E / R: kahramanın yeteneklerini hedefleyip (veya anında) kullanır;
##   sağ tık / Esc hedeflemeyi iptal eder.
## - 1 / 2 / 3: test için kahramanlar arasında (Barok, Veyra, Solarion) anında geçiş.
##
## Ağ notu: istemci sadece emri (tıklanan nokta / hedef / dur / yetenek) sunucuya RPC
## ile gönderir; hareket, hedef seçimi, hasar ve yetenekler yalnızca sunucuda hesaplanır.

## Karakterin yürüme hızı.
@export_range(0.5, 20.0, 0.1, "suffix:m/s") var move_speed: float = 5.0

## Karakterin yeni yöne ne kadar çabuk döndüğü. Büyüdükçe daha keskin döner.
@export_range(1.0, 30.0, 0.5) var turn_speed: float = 12.0

## Tıklama işaretinin ekranda kalma süresi.
@export_range(0.1, 3.0, 0.05, "suffix:s") var click_marker_duration: float = 0.5

## Saldırı-yürüyüş (A + sol tık) sırasında düşmanın otomatik hedefleneceği mesafe.
@export_range(0.5, 30.0, 0.5, "suffix:m") var attack_move_acquire_range: float = 6.5

## Normal yürüme tıklama halkasının rengi.
@export var move_marker_color: Color = Color(1.0, 0.85, 0.2, 1.0)

## Saldırı-yürüyüş (A + sol tık) tıklama halkasının rengi.
@export var attack_move_marker_color: Color = Color(0.95, 0.25, 0.2, 1.0)

## Can sıfıra inince bir kez yayılır (sunucuda). DeathScreen bunu dinler.
signal died
signal hero_changed(hero: HeroData)
signal targeting_skill_changed(skill_index: int)
signal progression_changed(level: int, xp: int, xp_to_next: int, gold: int)

const RAY_LENGTH: float = 1000.0
const CHASE_REPATH_DISTANCE: float = 0.25
const SPELL_ZONE_SHADER: Shader = preload("res://scenes/shaders/spell_zone.gdshader")

@onready var _nav_agent: NavigationAgent3D = $NavigationAgent3D
@onready var _click_marker: Node3D = $ClickMarker
@onready var _mesh: MeshInstance3D = $MeshInstance3D
@onready var _attack: MeleeAttack = $MeleeAttack
@onready var health: Health = $Health

var abilities: HeroAbilityController
var hero_data: HeroData
var level: int = 1
var xp: int = 0
var xp_to_next: int = 100
var gold: int = 0
var controls_locked: bool = false

var _marker_tween: Tween
var _click_marker_material: StandardMaterial3D
var _awaiting_attack_move_click: bool = false
var _aiming_skill_index: int = -1
var _attack_target: Enemy
var _has_attack_target: bool = false
var _attack_move_active: bool = false
var _attack_move_destination: Vector3 = Vector3.ZERO
var _ranged_cooldown: float = 0.0

var _hero_rig: StylizedRig
var _shield_dome: MeshInstance3D
var _aim_range_ring: MeshInstance3D
var _aim_target_ring: MeshInstance3D
var _aim_line_mesh: MeshInstance3D
var _aim_range_mat: ShaderMaterial
var _aim_target_mat: ShaderMaterial
var _aim_line_mat: StandardMaterial3D


func _ready() -> void:
	_nav_agent.target_position = global_position
	_click_marker.visible = false
	_setup_click_marker_material()
	_setup_aim_indicators()

	abilities = HeroAbilityController.new()
	abilities.name = "HeroAbilityController"
	add_child(abilities)

	health.died.connect(_on_died)
	health.shield_changed.connect(_on_shield_changed)
	health.damaged.connect(_on_damaged)

	# Varsayılan olarak Veyra yükle (test_map tek başına açılırsa da oynanabilir olsun).
	if hero_data == null:
		apply_hero(HeroCatalog.create_veyra(), true)


func _exit_tree() -> void:
	_cancel_all_targeting()


## Kahramanı uygular (statlar, 3D model, yetenekler). Testte anında geçiş için de kullanılır.
func apply_hero(new_hero: HeroData, reset_vitals: bool = true) -> void:
	if new_hero == null:
		return
	hero_data = new_hero
	_cancel_all_targeting()

	var hp_scale: float = 1.0 + float(maxi(level - 1, 0)) * 0.1
	var dmg_scale: float = 1.0 + float(maxi(level - 1, 0)) * 0.12

	move_speed = new_hero.move_speed
	_attack.damage = roundi(float(new_hero.attack_damage) * dmg_scale)
	_attack.attack_speed = new_hero.attack_speed
	_attack.attack_range = new_hero.attack_range

	if multiplayer.is_server():
		health.configure(roundi(float(new_hero.max_health) * hp_scale), new_hero.armor, not reset_vitals)

	abilities.setup(self, new_hero, level, reset_vitals)
	_hero_rig = HeroVisualBuilder.apply_hero_visuals(self, _mesh, new_hero)
	_shield_dome = _hero_rig.shield_dome
	_on_shield_changed(health.current_shield)

	hero_changed.emit(new_hero)
	progression_changed.emit(level, xp, xp_to_next, gold)


## Sunucuda çalışır: öldürme veya dalga temizleme ödülü ekler ve gerekirse seviye atlatır.
func add_rewards(gold_gain: int, xp_gain: int) -> void:
	if not multiplayer.is_server() or health.is_dead():
		return
	gold += maxi(gold_gain, 0)
	xp += maxi(xp_gain, 0)

	while xp >= xp_to_next:
		xp -= xp_to_next
		level += 1
		xp_to_next = roundi(float(xp_to_next) * 1.45)
		_on_level_up()

	progression_changed.emit(level, xp, xp_to_next, gold)


## Dalga arası yenilenme (can ve mana doldurur).
func apply_wave_clear_recovery() -> void:
	if not multiplayer.is_server() or health.is_dead():
		return
	var heal_amt: int = roundi(float(health.max_health) * 0.35)
	health.heal(heal_amt)
	abilities.restore_mana(abilities.max_mana * 0.5)
	VfxHelper.spawn_ring(get_parent(), global_position, 2.4, Color(0.35, 0.95, 0.5), 0.5)


## Yetenek (HUD tıklaması veya kısayol) ile hedefleme/kullanım başlatır.
func trigger_skill_slot(slot_index: int) -> void:
	if controls_locked or health.is_dead() or not is_multiplayer_authority():
		return
	var skill: SkillData = abilities.get_skill(slot_index)
	if skill == null or skill.target_type == SkillData.TargetType.PASSIVE:
		return
	if not abilities.can_cast(slot_index):
		if abilities.current_mana < skill.mana_cost:
			VfxHelper.spawn_floating_text(get_parent(), global_position, "YETERSİZ MANA", Color(0.45, 0.78, 1.0))
		return

	# Kendine anında uygulanan yetenek (Barok W, R) doğrudan çalışır.
	if skill.target_type == SkillData.TargetType.SELF_INSTANT:
		_cancel_all_targeting()
		_send_cast_skill_order(slot_index, global_position)
		return

	# Aynı yetenek tuşuna ikinci kez basılırsa imleç konumuna hızlı kullanım (quick-cast)!
	if _aiming_skill_index == slot_index:
		var quick_point: Vector3 = _get_mouse_ground_point()
		_cancel_all_targeting()
		_send_cast_skill_order(slot_index, quick_point)
		return

	_cancel_attack_move_targeting()
	_aiming_skill_index = slot_index
	Input.set_default_cursor_shape(Input.CURSOR_CROSS)
	targeting_skill_changed.emit(slot_index)
	_update_aim_indicators()


## Atılma/ışınlanma sonrası navigasyon hedefini karakterin yeni konumuna eşitler.
func sync_navigation_after_dash(new_pos: Vector3) -> void:
	_nav_agent.target_position = new_pos
	velocity = Vector3.ZERO


## Girdi her bilgisayarda yerelde okunur. Sadece yetkili oyuncu sunucuya emir gönderir.
func _unhandled_input(event: InputEvent) -> void:
	if controls_locked or not is_multiplayer_authority():
		return

	# Test için 1 / 2 / 3 ile kahraman geçişi
	if event.is_action_pressed("hero_slot_1"):
		get_viewport().set_input_as_handled()
		_send_switch_hero_order("barok")
		return
	if event.is_action_pressed("hero_slot_2"):
		get_viewport().set_input_as_handled()
		_send_switch_hero_order("veyra")
		return
	if event.is_action_pressed("hero_slot_3"):
		get_viewport().set_input_as_handled()
		_send_switch_hero_order("solarion")
		return

	# Yetenek kısayolları Q / W / E / R
	if event.is_action_pressed("skill_q"):
		get_viewport().set_input_as_handled()
		trigger_skill_slot(1)
		return
	if event.is_action_pressed("skill_w"):
		get_viewport().set_input_as_handled()
		trigger_skill_slot(2)
		return
	if event.is_action_pressed("skill_e"):
		get_viewport().set_input_as_handled()
		trigger_skill_slot(3)
		return
	if event.is_action_pressed("skill_r"):
		get_viewport().set_input_as_handled()
		trigger_skill_slot(4)
		return

	if event.is_action_pressed("player_stop"):
		get_viewport().set_input_as_handled()
		_cancel_all_targeting()
		_send_stop_order()
		return

	if event.is_action_pressed("player_attack_move"):
		get_viewport().set_input_as_handled()
		_cancel_skill_targeting()
		_enter_attack_move_targeting()
		return

	if (_awaiting_attack_move_click or _aiming_skill_index != -1) and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_cancel_all_targeting()
		return

	var mouse_event := event as InputEventMouseButton
	if mouse_event == null or not mouse_event.pressed:
		return

	# Yetenek hedefleme modunda sol tık = kullan, sağ tık = iptal!
	if _aiming_skill_index != -1:
		if mouse_event.button_index == MOUSE_BUTTON_LEFT:
			var cast_slot: int = _aiming_skill_index
			var cast_point: Vector3 = _get_mouse_ground_point(mouse_event.position)
			_cancel_skill_targeting()
			get_viewport().set_input_as_handled()
			_send_cast_skill_order(cast_slot, cast_point)
			return
		if mouse_event.button_index == MOUSE_BUTTON_RIGHT:
			_cancel_skill_targeting()
			get_viewport().set_input_as_handled()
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

	_cancel_all_targeting()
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


# --- İstemci / Yerel Emir Göndericiler ---

func _send_move_order(world_position: Vector3) -> void:
	_request_move.rpc_id(1, world_position)


func _send_attack_order(enemy: Enemy) -> void:
	_request_attack.rpc_id(1, enemy.get_path())


func _send_stop_order() -> void:
	_request_stop.rpc_id(1)


func _send_attack_move_order(world_position: Vector3) -> void:
	_request_attack_move.rpc_id(1, world_position)


func _send_cast_skill_order(slot_index: int, target_point: Vector3) -> void:
	_request_cast_skill.rpc_id(1, slot_index, target_point)


func _send_switch_hero_order(hero_id: String) -> void:
	_request_switch_hero.rpc_id(1, hero_id)


# --- Sunucu Yetkili RPC İşleyicileri ---

func _is_valid_order_sender() -> bool:
	if not multiplayer.is_server() or health.is_dead():
		return false
	var sender_id: int = multiplayer.get_remote_sender_id()
	return sender_id == 0 or sender_id == get_multiplayer_authority()


@rpc("any_peer", "call_local", "reliable")
func _request_move(world_position: Vector3) -> void:
	if not _is_valid_order_sender():
		return
	_attack_target = null
	_has_attack_target = false
	_attack_move_active = false
	_nav_agent.target_position = world_position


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


@rpc("any_peer", "call_local", "reliable")
func _request_stop() -> void:
	if not _is_valid_order_sender():
		return
	_attack_target = null
	_has_attack_target = false
	_attack_move_active = false
	_nav_agent.target_position = global_position
	velocity = Vector3.ZERO


@rpc("any_peer", "call_local", "reliable")
func _request_attack_move(world_position: Vector3) -> void:
	if not _is_valid_order_sender():
		return
	_attack_target = null
	_has_attack_target = false
	_attack_move_active = true
	_attack_move_destination = world_position
	_nav_agent.target_position = world_position


@rpc("any_peer", "call_local", "reliable")
func _request_cast_skill(slot_index: int, target_point: Vector3) -> void:
	if not _is_valid_order_sender():
		return
	var dmg_scale: float = 1.0 + float(maxi(level - 1, 0)) * 0.12
	if abilities.execute_skill(slot_index, target_point, dmg_scale) and _hero_rig != null:
		_hero_rig.trigger_cast_anim()


@rpc("any_peer", "call_local", "reliable")
func _request_switch_hero(hero_id: String) -> void:
	if not _is_valid_order_sender():
		return
	apply_hero(HeroCatalog.get_by_id(hero_id), true)
	VfxHelper.spawn_ring(get_parent(), global_position, 2.2, hero_data.accent_color, 0.45)
	VfxHelper.spawn_floating_text(get_parent(), global_position + Vector3.UP * 0.5, hero_data.display_name.to_upper(), hero_data.accent_color, true)


func _process(_delta: float) -> void:
	if _aiming_skill_index != -1:
		_update_aim_indicators()


## Sunucuda çalışır: karakteri yol boyunca yürütür, hedef düşman varsa saldırır.
func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return

	if _ranged_cooldown > 0.0:
		_ranged_cooldown -= delta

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
			_perform_auto_attack(_attack_target)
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


## Sunucuda çalışır: kahraman menzilliyse ok/ateş topu fırlatır, yakınsa MeleeAttack kullanır.
func _perform_auto_attack(target_enemy: Enemy) -> void:
	if hero_data != null and hero_data.is_ranged:
		if _ranged_cooldown > 0.0 or target_enemy.health.is_dead():
			return
		_ranged_cooldown = 1.0 / maxf(_attack.attack_speed, 0.1)
		if _hero_rig != null:
			_hero_rig.trigger_attack_anim()
		var proj := SpellProjectile.new()
		proj.speed = 26.0
		proj.max_range = _attack.attack_range + 4.0
		proj.hit_radius = 0.75
		proj.damage = _attack.damage
		proj.target_group = "enemies"
		proj.homing_target = target_enemy
		proj.color = hero_data.projectile_color
		proj.projectile_scale = 0.75
		if hero_data.id == "veyra":
			proj.chill_stacks = 1
		var dir: Vector3 = target_enemy.global_position - global_position
		dir.y = 0.0
		proj.direction = dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
		get_parent().add_child(proj)
		proj.global_position = global_position + Vector3.UP * 1.05
	else:
		if _attack.try_attack(target_enemy.health):
			if _hero_rig != null:
				_hero_rig.trigger_attack_anim()
			abilities.on_auto_attack_hit(target_enemy)


func _on_level_up() -> void:
	if hero_data != null:
		apply_hero(hero_data, false)
	health.heal(100)
	abilities.restore_mana(60.0)
	VfxHelper.spawn_pillar(get_parent(), global_position, 1.8, Color(1.0, 0.85, 0.25), 0.65)
	VfxHelper.spawn_floating_text(get_parent(), global_position + Vector3.UP * 0.7, "SEVİYE %d!" % level, Color(1.0, 0.88, 0.28), true)


func _on_shield_changed(current_shield: int) -> void:
	if _shield_dome != null:
		_shield_dome.visible = current_shield > 0


func _on_damaged(amount: int, _is_critical: bool) -> void:
	if _hero_rig != null:
		_hero_rig.trigger_hit_flash()
	VfxHelper.spawn_floating_text(get_parent(), global_position, "-%d" % amount, Color(1.0, 0.35, 0.32), false)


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
	_cancel_all_targeting()
	_attack_target = null
	_has_attack_target = false
	_attack_move_active = false
	velocity = Vector3.ZERO
	remove_from_group("players")
	set_physics_process(false)
	set_process_unhandled_input(false)
	died.emit()


# --- Hedefleme & Görsel Göstergeler ---

func _enter_attack_move_targeting() -> void:
	_awaiting_attack_move_click = true
	Input.set_default_cursor_shape(Input.CURSOR_CROSS)


func _cancel_attack_move_targeting() -> void:
	if not _awaiting_attack_move_click:
		return
	_awaiting_attack_move_click = false
	if _aiming_skill_index == -1:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _cancel_skill_targeting() -> void:
	if _aiming_skill_index == -1:
		return
	_aiming_skill_index = -1
	if _aim_range_ring != null:
		_aim_range_ring.visible = false
	if _aim_target_ring != null:
		_aim_target_ring.visible = false
	if _aim_line_mesh != null:
		_aim_line_mesh.visible = false
	if not _awaiting_attack_move_click:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	targeting_skill_changed.emit(-1)


func _cancel_all_targeting() -> void:
	_cancel_skill_targeting()
	_cancel_attack_move_targeting()


func _setup_aim_indicators() -> void:
	_aim_range_ring = MeshInstance3D.new()
	_aim_range_ring.top_level = true
	_aim_range_ring.visible = false
	_aim_range_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var range_plane := PlaneMesh.new()
	range_plane.size = Vector2(2.0, 2.0)
	_aim_range_mat = ShaderMaterial.new()
	_aim_range_mat.shader = SPELL_ZONE_SHADER
	_aim_range_mat.set_shader_parameter("fill_progress", 0.0)
	_aim_range_mat.set_shader_parameter("opacity", 0.52)
	_aim_range_mat.set_shader_parameter("spin_speed", 0.7)
	_aim_range_ring.mesh = range_plane
	_aim_range_ring.material_override = _aim_range_mat
	add_child(_aim_range_ring)

	_aim_target_ring = MeshInstance3D.new()
	_aim_target_ring.top_level = true
	_aim_target_ring.visible = false
	_aim_target_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var target_plane := PlaneMesh.new()
	target_plane.size = Vector2(2.0, 2.0)
	_aim_target_mat = ShaderMaterial.new()
	_aim_target_mat.shader = SPELL_ZONE_SHADER
	_aim_target_mat.set_shader_parameter("fill_progress", 0.85)
	_aim_target_mat.set_shader_parameter("opacity", 0.88)
	_aim_target_mat.set_shader_parameter("spin_speed", -1.8)
	_aim_target_ring.mesh = target_plane
	_aim_target_ring.material_override = _aim_target_mat
	add_child(_aim_target_ring)

	_aim_line_mesh = MeshInstance3D.new()
	_aim_line_mesh.top_level = true
	_aim_line_mesh.visible = false
	_aim_line_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var line_box := BoxMesh.new()
	line_box.size = Vector3(1.0, 0.03, 1.0)
	_aim_line_mat = StandardMaterial3D.new()
	_aim_line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_aim_line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_aim_line_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_aim_line_mat.albedo_color = Color(0.5, 0.9, 1.0, 0.55)
	line_box.material = _aim_line_mat
	_aim_line_mesh.mesh = line_box
	add_child(_aim_line_mesh)


func _update_aim_indicators() -> void:
	var skill: SkillData = abilities.get_skill(_aiming_skill_index)
	if skill == null:
		return
	var c: Color = skill.accent_color
	_aim_range_mat.set_shader_parameter("zone_color", c)
	_aim_target_mat.set_shader_parameter("zone_color", c)
	_aim_line_mat.albedo_color = Color(c.r, c.g, c.b, 0.45)

	var r: float = maxf(skill.cast_range, 2.0)
	_aim_range_ring.global_position = Vector3(global_position.x, 0.06, global_position.z)
	_aim_range_ring.scale = Vector3(r, 1.0, r)
	_aim_range_ring.visible = true

	var mouse_world: Vector3 = _get_mouse_ground_point()
	var offset: Vector3 = mouse_world - global_position
	offset.y = 0.0
	var dir: Vector3 = offset.normalized() if offset.length_squared() > 0.001 else -global_transform.basis.z
	if offset.length() > r:
		offset = dir * r
	var clamped_pos := Vector3(global_position.x + offset.x, 0.08, global_position.z + offset.z)

	if skill.target_type == SkillData.TargetType.DIRECTION or skill.target_type == SkillData.TargetType.DASH:
		var line_len: float = r if skill.target_type == SkillData.TargetType.DIRECTION else maxf(offset.length(), 1.2)
		var line_width: float = clampf(skill.radius * 0.55, 0.85, 2.6)
		var mid: Vector3 = global_position + dir * (line_len * 0.5)
		_aim_line_mesh.global_position = Vector3(mid.x, 0.07, mid.z)
		_aim_line_mesh.scale = Vector3(line_width, 1.0, line_len)
		_aim_line_mesh.rotation = Vector3(0.0, atan2(-dir.x, -dir.z), 0.0)
		_aim_line_mesh.visible = true
		var end_pos: Vector3 = global_position + dir * line_len
		_aim_target_ring.global_position = Vector3(end_pos.x, 0.09, end_pos.z)
		var end_r: float = maxf(skill.radius * 0.5, 1.0)
		_aim_target_ring.scale = Vector3(end_r, 1.0, end_r)
		_aim_target_ring.visible = true
	else:
		_aim_line_mesh.visible = false
		var target_r: float = maxf(skill.radius, 1.2)
		_aim_target_ring.global_position = clamped_pos
		_aim_target_ring.scale = Vector3(target_r, 1.0, target_r)
		_aim_target_ring.visible = true


func _setup_click_marker_material() -> void:
	var marker_mesh := _click_marker as MeshInstance3D
	if marker_mesh == null or marker_mesh.mesh == null:
		return
	var base_material := marker_mesh.mesh.surface_get_material(0) as StandardMaterial3D
	if base_material == null:
		return
	_click_marker_material = base_material.duplicate() as StandardMaterial3D
	marker_mesh.material_override = _click_marker_material


func _get_click_hit(screen_position: Vector2) -> Dictionary:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return {}

	var from: Vector3 = camera.project_ray_origin(screen_position)
	var to: Vector3 = from + camera.project_ray_normal(screen_position) * RAY_LENGTH
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [get_rid()]

	return get_world_3d().direct_space_state.intersect_ray(query)


func _get_mouse_ground_point(screen_pos: Vector2 = Vector2(-1.0, -1.0)) -> Vector3:
	var viewport: Viewport = get_viewport()
	if viewport == null:
		return global_position + Vector3.FORWARD * 4.0
	var camera: Camera3D = viewport.get_camera_3d()
	if camera == null:
		return global_position + Vector3.FORWARD * 4.0
	var pos: Vector2 = viewport.get_mouse_position() if screen_pos.x < 0.0 else screen_pos
	var from: Vector3 = camera.project_ray_origin(pos)
	var dir: Vector3 = camera.project_ray_normal(pos)
	var plane := Plane(Vector3.UP, global_position.y)
	var hit: Variant = plane.intersects_ray(from, dir)
	if hit != null:
		return hit as Vector3
	return global_position + Vector3.FORWARD * 4.0


func _show_click_marker(world_position: Vector3, marker_color: Color) -> void:
	if _marker_tween != null and _marker_tween.is_valid():
		_marker_tween.kill()

	if _click_marker_material != null:
		_click_marker_material.albedo_color = marker_color

	_click_marker.global_position = world_position + Vector3.UP * 0.02
	_click_marker.scale = Vector3.ONE
	_click_marker.visible = true

	_marker_tween = create_tween()
	_marker_tween.tween_property(_click_marker, "scale", Vector3.ONE * 0.3, click_marker_duration)
	_marker_tween.tween_callback(_click_marker.hide)
