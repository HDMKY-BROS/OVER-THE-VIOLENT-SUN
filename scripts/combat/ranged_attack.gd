class_name RangedAttack
extends MeleeAttack
## Uzaktan saldırı: MeleeAttack ile aynı hasar, hız ve menzil kuralları,
## üstüne vuruşta saldırandan hedefe uçan bir ok görüntüsü.
##
## Hasar MeleeAttack'taki gibi vuruş anında verilir. Ok sadece görüntüdür.
## Vuruş ve öldürme sinyalleri kahramanın pasif yeteneği ve XP kazancı için kullanılır.
##
## Ağ notu: hasar sadece sunucuda verilir (MeleeAttack.try_attack).
## Ok görüntüsü co-op gelince istemcilerde de çizilmeli, ayrı iş.

## Bir vuruş yapıldığında yayılır (sunucuda). Hedef bu vuruşla ölmüş olabilir.
signal attacked(target: Node3D)

## Hedef bu vuruşla öldüğünde yayılır (sunucuda).
signal killed(target: Node3D)

## Ok görüntüsünün rengi.
@export var projectile_color: Color = Color(0.6, 0.9, 1.0)

## Ok görüntüsünün hızı.
@export_range(1.0, 100.0, 1.0, "suffix:m/s") var projectile_speed: float = 35.0

## Okun çıktığı yükseklik (yerden).
@export_range(0.0, 5.0, 0.1, "suffix:m") var launch_height: float = 1.3


## Sunucuda çalışır: MeleeAttack ile aynı, vuruş olunca ok görüntüsü ve sinyal ekler.
func try_attack(target_health: Health) -> bool:
	if not super(target_health):
		return false

	var target := target_health.get_parent() as Node3D
	if target != null:
		_spawn_arrow(target.global_position + Vector3.UP * 1.0)
		attacked.emit(target)
		if target_health.is_dead():
			killed.emit(target)
	return true


## Görüntü: saldırandan hedefe hafif bir kavisle uçan buz oku çizer.
## Sahibinde get_projectile_origin() varsa (ör. Hero) ok yaydan çıkar.
func _spawn_arrow(to: Vector3) -> void:
	var shooter := get_parent() as Node3D
	if shooter == null or not shooter.is_inside_tree():
		return
	var from: Vector3 = shooter.global_position + Vector3.UP * launch_height
	if shooter.has_method("get_projectile_origin"):
		from = shooter.call("get_projectile_origin")
	if from.distance_to(to) < 0.1:
		return

	var arrow := _make_arrow_mesh()
	# Sahibi silinse bile ok uçuşunu tamamlasın diye haritaya eklenir.
	shooter.get_parent().add_child(arrow)
	arrow.global_position = from

	var distance: float = from.distance_to(to)
	var arc_height: float = minf(distance * 0.06, 0.8)
	var duration: float = distance / projectile_speed
	var fly := func(t: float) -> void:
		if not is_instance_valid(arrow):
			return
		var point: Vector3 = from.lerp(to, t) + Vector3.UP * arc_height * 4.0 * t * (1.0 - t)
		var ahead: Vector3 = from.lerp(to, minf(t + 0.02, 1.0)) + Vector3.UP * arc_height * 4.0 * minf(t + 0.02, 1.0) * (1.0 - minf(t + 0.02, 1.0))
		arrow.global_position = point
		if point.distance_squared_to(ahead) > 0.000001:
			arrow.look_at(ahead, Vector3.UP)
	fly.call(0.0)
	var tween := arrow.create_tween()
	tween.tween_method(fly, 0.0, 1.0, duration)
	tween.tween_callback(_spawn_hit_spark.bind(arrow.get_parent(), to))
	tween.tween_callback(arrow.queue_free)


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
