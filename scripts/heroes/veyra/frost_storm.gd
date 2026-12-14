class_name FrostStorm
extends Node3D
## Karanlık Tipi: bir alana belli süre buz oku yağdırır. Alandaki düşmanlar
## her vuruşta hasar alır, her saniye bir Ayaz yükü kazanır.
##
## Ağ notu: hasar ve Ayaz sadece sunucuda (multiplayer.is_server()).
## Düşen oklar sadece görüntüdür.

var skills: VeyraSkills
var radius: float = 3.5
var duration: float = 3.0
var tick_interval: float = 0.5
var damage_per_tick: int = 15
## Kaç vuruşta bir Ayaz yükü verilir (0.5 sn x 2 = saniyede bir).
var chill_every_ticks: int = 2

var _time: float = 0.0
var _tick_timer: float = 0.0
var _tick_count: int = 0
var _arrow_timer: float = 0.0
var _disk_material := StandardMaterial3D.new()


func _ready() -> void:
	var disk := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.03
	_disk_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_disk_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_disk_material.albedo_color = Color(0.25, 0.45, 0.75, 0.35)
	mesh.material = _disk_material
	disk.mesh = mesh
	disk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	disk.position.y = 0.04
	add_child(disk)


func _physics_process(delta: float) -> void:
	_time += delta
	_arrow_timer -= delta
	if _arrow_timer <= 0.0:
		_arrow_timer = 0.06
		_spawn_falling_arrow()

	if multiplayer.is_server():
		_tick_timer -= delta
		if _tick_timer <= 0.0:
			_tick_timer = tick_interval
			_tick_count += 1
			var give_chill: bool = _tick_count % chill_every_ticks == 0
			for enemy: Enemy in CombatQuery.enemies_in_radius(get_tree(), global_position, radius):
				if skills != null and is_instance_valid(skills):
					skills.frost_hit(enemy, damage_per_tick, 1 if give_chill else 0, 0.0)

	if _time >= duration:
		set_physics_process(false)
		var tween := create_tween()
		tween.tween_property(_disk_material, "albedo_color:a", 0.0, 0.3)
		tween.tween_callback(queue_free)


## Görüntü: alanın içinde rastgele bir yere yukarıdan düşen ince buz oku.
func _spawn_falling_arrow() -> void:
	var arrow := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.05, 0.9, 0.05)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.7, 0.92, 1.0)
	mesh.material = material
	arrow.mesh = mesh
	arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(arrow)
	var angle: float = randf() * TAU
	var distance: float = sqrt(randf()) * radius
	var spot := Vector3(cos(angle) * distance, 0.0, sin(angle) * distance)
	arrow.position = spot + Vector3(0.6, 7.0, 0.0)
	arrow.rotation_degrees.z = 5.0
	var tween := arrow.create_tween()
	tween.tween_property(arrow, "position", spot + Vector3(0, 0.3, 0), 0.25)
	tween.tween_callback(arrow.queue_free)
