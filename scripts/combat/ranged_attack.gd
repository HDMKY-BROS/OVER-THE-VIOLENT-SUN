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


## Görüntü: saldırandan hedefe kısa süre uçan ince bir ok çizer.
func _spawn_arrow(to: Vector3) -> void:
	var shooter := get_parent() as Node3D
	if shooter == null or not shooter.is_inside_tree():
		return
	var from: Vector3 = shooter.global_position + Vector3.UP * launch_height
	if from.distance_to(to) < 0.1:
		return

	var arrow := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.06, 0.06, 0.9)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = projectile_color
	mesh.material = material
	arrow.mesh = mesh
	arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Sahibi silinse bile ok uçuşunu tamamlasın diye haritaya eklenir.
	shooter.get_parent().add_child(arrow)
	arrow.global_position = from
	arrow.look_at(to, Vector3.UP)

	var duration: float = from.distance_to(to) / projectile_speed
	var tween := arrow.create_tween()
	tween.tween_property(arrow, "global_position", to, duration)
	tween.tween_callback(arrow.queue_free)
