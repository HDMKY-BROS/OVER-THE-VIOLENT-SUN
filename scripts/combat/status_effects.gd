class_name StatusEffects
extends Node
## Düşmana eklenen buz etkileri bileşeni (Veyra'nın Kara Kırağı pasifi).
##
## - Ayaz (Chill): her yük %15 yavaşlatır, yükler 3 sn sonra silinir.
## - Donma (Freeze): 3 yük birikince hedef 1.5 sn hiç hareket etmez ve saldırmaz.
## - Parçalanma (Shatter): donmuş hedef yetenek hasarı alırsa ya da ölürse
##   buz patlar ve çevresindeki düşmanlara hasar verir.
##
## Düşman sahnesine elle eklenmez: ilk buz etkisinde get_or_create() ile
## düşmana alt düğüm olarak eklenir. Düşmanın kendi betiğine dokunmaz,
## sadece move_speed değerini ve fiziğini açıp kapatır.
##
## Ağ notu: yükler, donma ve parçalanma hasarı sadece sunucuda değişir
## (multiplayer.is_server()). Görüntü (mavi renk) co-op gelince istemcilere
## ayrıca iletilmeli.

const NODE_NAME: StringName = &"StatusEffects"
const SLOW_PER_STACK: float = 0.15
const MAX_STACKS: int = 3
const STACK_DURATION: float = 3.0
const FREEZE_DURATION: float = 1.5
const SHATTER_RADIUS: float = 3.0
const SHATTER_DAMAGE: int = 60

## Hedef donunca yayılır (sunucuda).
signal frozen
## Buz patlayınca yayılır (sunucuda).
signal shattered(at_position: Vector3)

var _enemy: Enemy
var _base_speed: float = 0.0
var _stacks: int = 0
var _stack_timer: float = 0.0
var _freeze_timer: float = 0.0
## Etkiyi en son uygulayan kahraman. Parçalanma hasarının sahibi o sayılır.
var _source: Hero
var _overlay := StandardMaterial3D.new()


## Düşmandaki bileşeni bulur, yoksa null.
static func find(enemy: Node) -> StatusEffects:
	if enemy == null or not is_instance_valid(enemy):
		return null
	return enemy.get_node_or_null(NodePath(NODE_NAME)) as StatusEffects


## Düşmandaki bileşeni bulur, yoksa ekler.
static func get_or_create(enemy: Enemy) -> StatusEffects:
	var effects: StatusEffects = find(enemy)
	if effects == null:
		effects = StatusEffects.new()
		effects.name = NODE_NAME
		enemy.add_child(effects)
	return effects


func _ready() -> void:
	_enemy = get_parent() as Enemy
	_base_speed = _enemy.move_speed
	_enemy.health.died.connect(_on_enemy_died)
	_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA


func get_chill_stacks() -> int:
	return _stacks


func is_frozen() -> bool:
	return _freeze_timer > 0.0


## Sunucuda çalışır: Ayaz yükü ekler, 3 yükte dondurur.
func add_chill(count: int, source: Hero) -> void:
	if not multiplayer.is_server() or count <= 0 or _enemy.health.is_dead():
		return
	_source = source
	if is_frozen():
		return
	_stacks += count
	_stack_timer = STACK_DURATION
	if _stacks >= MAX_STACKS:
		_freeze()
	else:
		_apply()


## Sunucuda çalışır: yetenek hasarı geldiğinde çağrılır. Donmuşsa parçalanır.
func notify_skill_damage() -> void:
	if multiplayer.is_server() and is_frozen():
		_shatter()


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	if is_frozen():
		_freeze_timer -= delta
		if _freeze_timer <= 0.0:
			_unfreeze()
	elif _stacks > 0:
		_stack_timer -= delta
		if _stack_timer <= 0.0:
			_stacks = 0
			_apply()


func _freeze() -> void:
	_stacks = 0
	_freeze_timer = FREEZE_DURATION
	# Düşmanın fiziği kapanınca ne yürür ne saldırır.
	_enemy.velocity = Vector3.ZERO
	_enemy.set_physics_process(false)
	_apply()
	frozen.emit()


func _unfreeze() -> void:
	_freeze_timer = 0.0
	_enemy.set_physics_process(true)
	_apply()


## Sunucuda çalışır: buzu patlatır, çevredeki diğer düşmanlara hasar verir.
func _shatter() -> void:
	var center: Vector3 = _enemy.global_position
	_unfreeze()
	for other: Enemy in CombatQuery.enemies_in_radius(get_tree(), center, SHATTER_RADIUS):
		if other == _enemy:
			continue
		if _source != null and is_instance_valid(_source):
			_source.deal_damage(other, SHATTER_DAMAGE)
		else:
			other.health.take_damage(SHATTER_DAMAGE)
	_spawn_shatter_burst(center)
	shattered.emit(center)


func _on_enemy_died() -> void:
	if is_frozen():
		_shatter()


## Yavaşlatmayı ve mavi rengi günceller.
func _apply() -> void:
	if is_frozen():
		_enemy.move_speed = 0.0
		_overlay.albedo_color = Color(0.70, 0.90, 1.0, 0.80)
	else:
		_enemy.move_speed = _base_speed * (1.0 - SLOW_PER_STACK * _stacks)
		_overlay.albedo_color = Color(0.45, 0.75, 1.0, 0.18 * _stacks)
	var mesh := _enemy.get_node_or_null("MeshInstance3D") as MeshInstance3D
	if mesh != null:
		mesh.material_overlay = _overlay if (is_frozen() or _stacks > 0) else null


## Görüntü: patlama yerinde kısa süre büyüyüp sönen buz halkası.
func _spawn_shatter_burst(center: Vector3) -> void:
	var parent: Node = _enemy.get_parent()
	if parent == null:
		return
	var ring := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = SHATTER_RADIUS
	mesh.bottom_radius = SHATTER_RADIUS
	mesh.height = 0.05
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0.75, 0.92, 1.0, 0.7)
	mesh.material = material
	ring.mesh = mesh
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ring)
	ring.global_position = center + Vector3.UP * 0.05
	ring.scale = Vector3(0.2, 1.0, 0.2)
	var tween := ring.create_tween().set_parallel()
	tween.tween_property(ring, "scale", Vector3.ONE, 0.25)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.4)
	tween.chain().tween_callback(ring.queue_free)
