class_name RangedAttack
extends MeleeAttack
## Uzaktan saldırı (Dota tarzı): MeleeAttack ile aynı hasar, hız ve menzil
## kuralları, ama vuruş iki aşamalıdır:
## 1. Gerilme (attack point): saldıran yayı gerer. Bu sırada yürürse ya da
##    başka hedef seçerse saldırı iptal olur, ok çıkmaz.
## 2. Bırakma: ok çıkar, hedefe doğru (hedef kaçsa da) uçar.
##    Hasar ok değince verilir.
## Saldırı hızı yine toplam süreyi belirler: gerilme + bekleme = 1 / attack_speed.
##
## Sinyaller animasyon (HeroModel, HeroAnimator), pasif yetenek ve XP için kullanılır.
##
## Ağ notu: gerilme, bırakma ve hasar sadece sunucuda hesaplanır
## (multiplayer.is_server()). Sunucu germe / iptal / bırakma olaylarını RPC ile
## istemcilere de gönderir: istemcide aynı sinyaller yayılır (animasyon için) ve
## uçan ok çizilir, ama hasar verilmez. Hedef, bu düğüme göre göreli yol ile
## gönderilir; sahneler iki bilgisayarda aynı yapıda olmalıdır.

## Ok hedefe değdiğinde yayılır (sadece sunucuda). Hedef bu vuruşla ölmüş olabilir.
signal attacked(target: Node3D)

## Hedef ok ile öldüğünde yayılır (sadece sunucuda).
signal killed(target: Node3D)

## Yay germe başladığında yayılır (sunucuda ve istemcilerde). duration: gerilme süresi.
signal windup_started(target: Node3D, duration: float)

## Gerilme bitmeden saldırı bırakılınca yayılır (sunucuda ve istemcilerde).
signal windup_canceled

## Ok yaydan çıktığında yayılır (sunucuda ve istemcilerde).
signal released(target: Node3D)

## Ok görüntüsünün rengi.
@export var projectile_color: Color = Color(0.6, 0.9, 1.0)

## Uçan okun sahnesi (ör. kahramanın elindeki okla aynı ArrowModel). Ucu
## başlangıç noktasında, -Z yönüne bakmalı. Boşsa koddan basit bir ok çizilir.
@export var projectile_scene: PackedScene

## Ok görüntüsünün hızı.
@export_range(1.0, 100.0, 1.0, "suffix:m/s") var projectile_speed: float = 35.0

## Okun çıktığı yükseklik (yerden). Sahibi get_projectile_origin() verirse o kullanılır.
@export_range(0.0, 5.0, 0.1, "suffix:m") var launch_height: float = 1.3

## Yayın gerilme süresi (Dota: attack point). 0 ise ok hemen çıkar.
@export_range(0.0, 2.0, 0.05, "suffix:s") var attack_point: float = 0.4

var _windup_target: Health = null
var _windup_left: float = 0.0
## Sahibi bu karede de saldırmaya devam etti mi? Etmediyse gerilme iptal olur.
var _windup_touched: bool = false


## Sunucuda çalışır: bekleme bitmişse yayı germeye başlar, gerilme bitince
## oku bırakır. Sahibi saldırdığı sürece her karede çağırmalıdır.
## Ok bırakıldıysa true döner (hasar ok değince verilir).
func try_attack(target_health: Health) -> bool:
	if not multiplayer.is_server():
		return false
	if target_health == null or target_health.is_dead():
		return false
	if _windup_target != null and _windup_target != target_health:
		_cancel_windup()
	if _windup_target == null:
		if _cooldown > 0.0:
			return false
		if attack_point <= 0.0:
			return _release(target_health)
		_windup_target = target_health
		_windup_left = attack_point
		var windup_target := target_health.get_parent() as Node3D
		windup_started.emit(windup_target, attack_point)
		_show_windup_started.rpc(get_path_to(windup_target), attack_point)
	_windup_touched = true
	if _windup_left > 0.0:
		return false
	return _release(target_health)


## Sunucuda çalışır: bekleme ve gerilme sürelerini ilerletir.
func _physics_process(delta: float) -> void:
	super(delta)
	if not multiplayer.is_server() or _windup_target == null:
		return
	if not _windup_touched or not is_instance_valid(_windup_target) or _windup_target.is_dead():
		_cancel_windup()
		return
	_windup_left -= delta
	_windup_touched = false


## Yay geriliyor mu?
func is_winding_up() -> bool:
	return _windup_target != null


## Gerilme ne kadar ilerledi (0..1). Gerilmiyorsa 0.
func get_windup_progress() -> float:
	if _windup_target == null or attack_point <= 0.0:
		return 0.0
	return clampf(1.0 - _windup_left / attack_point, 0.0, 1.0)


func _cancel_windup() -> void:
	_windup_target = null
	_windup_left = 0.0
	_windup_touched = false
	windup_canceled.emit()
	_show_windup_canceled.rpc()


## Sunucuda çalışır: oku bırakır, bekleme süresini başlatır.
func _release(target_health: Health) -> bool:
	_windup_target = null
	_windup_touched = false
	_cooldown = maxf(1.0 / attack_speed - attack_point, 0.05)
	var target := target_health.get_parent() as Node3D
	released.emit(target)
	_show_released.rpc(get_path_to(target))
	_spawn_arrow(target, target_health)
	return true


# --- İstemci görüntüsü (sunucu RPC ile çağırır) ---

## İstemcide çalışır: sunucuda yay gerilmeye başladı, animasyon için sinyali yay.
@rpc("any_peer", "call_remote", "reliable")
func _show_windup_started(target_path: NodePath, duration: float) -> void:
	if not _is_from_server():
		return
	windup_started.emit(get_node_or_null(target_path) as Node3D, duration)


## İstemcide çalışır: sunucuda gerilme iptal oldu.
@rpc("any_peer", "call_remote", "reliable")
func _show_windup_canceled() -> void:
	if not _is_from_server():
		return
	windup_canceled.emit()


## İstemcide çalışır: sunucuda ok çıktı. Animasyon sinyalini yay ve oku çiz (hasarsız).
@rpc("any_peer", "call_remote", "reliable")
func _show_released(target_path: NodePath) -> void:
	if not _is_from_server():
		return
	var target := get_node_or_null(target_path) as Node3D
	released.emit(target)
	_spawn_arrow(target, null)


## Görüntü RPC'leri sadece sunucudan (peer 1) kabul edilir; başka bir istemci gönderemez.
func _is_from_server() -> bool:
	return not multiplayer.is_server() and multiplayer.get_remote_sender_id() == 1


## Sunucuda çalışır: ok değdi, hasarı ver. İstemcide (target_health boş) bir şey yapmaz.
func _on_arrow_hit(target: Node3D, target_health: Health) -> void:
	if not multiplayer.is_server():
		return
	if not is_instance_valid(target_health) or target_health.is_dead():
		return
	target_health.take_damage(damage)
	attacked.emit(target)
	if target_health.is_dead():
		killed.emit(target)


## Görüntü: yaydan hedefe hafif bir kavisle uçan buz oku. Hedef kaçarsa peşinden gider.
## Ok değince _on_arrow_hit çağrılır (hasar sadece sunucuda; istemcide target_health null).
## Her bilgisayarda çalışır.
func _spawn_arrow(target: Node3D, target_health: Health) -> void:
	var shooter := get_parent() as Node3D
	if shooter == null or not shooter.is_inside_tree() or target == null:
		return
	var from: Vector3 = shooter.global_position + Vector3.UP * launch_height
	if shooter.has_method("get_projectile_origin"):
		from = shooter.call("get_projectile_origin")
	var aim: Vector3 = target.global_position + Vector3.UP * 1.0

	var arrow := _make_arrow()
	# Sahibi silinse bile ok uçuşunu tamamlasın diye haritaya eklenir.
	var world: Node = shooter.get_parent()
	world.add_child(arrow)
	arrow.global_position = from

	var distance: float = maxf(from.distance_to(aim), 0.1)
	var arc_height: float = minf(distance * 0.06, 0.8)
	var duration: float = distance / projectile_speed
	var fly := func(t: float) -> void:
		if not is_instance_valid(arrow):
			return
		if is_instance_valid(target):
			aim = target.global_position + Vector3.UP * 1.0
		var t2: float = minf(t + 0.02, 1.0)
		var point: Vector3 = from.lerp(aim, t) + Vector3.UP * arc_height * 4.0 * t * (1.0 - t)
		var ahead: Vector3 = from.lerp(aim, t2) + Vector3.UP * arc_height * 4.0 * t2 * (1.0 - t2)
		arrow.global_position = point
		if point.distance_squared_to(ahead) > 0.000001:
			arrow.look_at(ahead, Vector3.UP)
	var hit := func() -> void:
		_spawn_hit_spark(world, aim)
		_on_arrow_hit(target, target_health)
	fly.call(0.0)
	var tween := arrow.create_tween()
	tween.tween_method(fly, 0.0, 1.0, duration)
	tween.tween_callback(hit)
	tween.tween_callback(arrow.queue_free)


## Uçan ok: projectile_scene varsa o, yoksa koddan basit ok.
func _make_arrow() -> Node3D:
	if projectile_scene != null:
		var custom: Node = projectile_scene.instantiate()
		if custom is Node3D:
			if custom is ArrowModel:
				(custom as ArrowModel).show_trail = true
			return custom as Node3D
		custom.free()
	return _make_arrow_mesh()


## Ok: ince gövde, parlayan buz ucu ve arkasında soluk bir iz. Ucu -Z yönüne bakar.
func _make_arrow_mesh() -> Node3D:
	var arrow := Node3D.new()
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = projectile_color

	var shaft := MeshInstance3D.new()
	var shaft_mesh := CylinderMesh.new()
	shaft_mesh.top_radius = 0.018
	shaft_mesh.bottom_radius = 0.018
	shaft_mesh.height = 0.85
	var wood := StandardMaterial3D.new()
	wood.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wood.albedo_color = Color(0.82, 0.90, 0.95)
	shaft_mesh.material = wood
	shaft.mesh = shaft_mesh
	shaft.rotation_degrees.x = 90.0
	arrow.add_child(shaft)

	var tip := MeshInstance3D.new()
	var tip_mesh := CylinderMesh.new()
	tip_mesh.top_radius = 0.0
	tip_mesh.bottom_radius = 0.06
	tip_mesh.height = 0.2
	tip_mesh.material = glow
	tip.mesh = tip_mesh
	# Silindirin üstü +Y. -90 derece ile üstü -Z'ye (ileri) döner.
	tip.rotation_degrees.x = -90.0
	tip.position.z = -0.5
	arrow.add_child(tip)

	var trail := MeshInstance3D.new()
	var trail_mesh := CylinderMesh.new()
	trail_mesh.top_radius = 0.05
	trail_mesh.bottom_radius = 0.0
	trail_mesh.height = 1.2
	var trail_material := StandardMaterial3D.new()
	trail_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trail_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	trail_material.albedo_color = Color(projectile_color, 0.45)
	trail_mesh.material = trail_material
	trail.mesh = trail_mesh
	trail.rotation_degrees.x = -90.0
	trail.position.z = 0.75
	arrow.add_child(trail)

	for child: Node in arrow.get_children():
		(child as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return arrow


## Görüntü: okun değdiği yerde kısa bir buz kıvılcımı.
func _spawn_hit_spark(parent: Node, at: Vector3) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var spark := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.25
	mesh.height = 0.5
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.albedo_color = Color(projectile_color, 0.8)
	mesh.material = material
	spark.mesh = mesh
	spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(spark)
	spark.global_position = at
	spark.scale = Vector3.ONE * 0.3
	var tween := spark.create_tween().set_parallel()
	tween.tween_property(spark, "scale", Vector3.ONE * 1.4, 0.18)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.18)
	tween.chain().tween_callback(spark.queue_free)
