class_name FrostProjectile
extends Node3D
## Düz bir çizgide uçan buz oku / mızrağı (Delici Kırağı ve Güneş Söndüren).
##
## Kurulum: VeyraSkills oluşturur, değerleri atar ve haritaya ekler.
## Delici (pierce) ise yolundaki herkese bir kez vurur, değilse ilk vuruşta söner.
##
## Ağ notu: hareket görüntüdür, vuruş ve hasar sadece sunucuda hesaplanır
## (multiplayer.is_server()). İstemcilerde VeyraSkills._show_cast ile sadece görüntü olarak oluşturulur.

var skills: VeyraSkills
var direction: Vector3 = Vector3.FORWARD
var speed: float = 24.0
var max_distance: float = 14.0
var hit_radius: float = 0.8
var damage: int = 50
var chill_stacks: int = 1
var pierce: bool = false
## Donmuş hedefe ek hasar oranı (0.5 = %50 fazla).
var frozen_bonus: float = 0.0
var color: Color = Color(0.65, 0.9, 1.0)
var length: float = 1.2

var _travelled: float = 0.0
var _already_hit: Array[Enemy] = []


func _ready() -> void:
	var visual := MeshInstance3D.new()
	var mesh := PrismMesh.new()
	mesh.size = Vector3(0.35, length, 0.12)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	mesh.material = material
	visual.mesh = mesh
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Prizmanın ucu +Y. Yatırıp -Z'ye (ileri) çeviriyoruz.
	visual.rotation_degrees = Vector3(-90, 0, 0)
	add_child(visual)
	look_at(global_position + direction, Vector3.UP)


func _physics_process(delta: float) -> void:
	var step: float = speed * delta
	global_position += direction * step
	_travelled += step

	if multiplayer.is_server() and skills != null and is_instance_valid(skills):
		for enemy: Enemy in CombatQuery.enemies_in_radius(get_tree(), global_position, hit_radius):
			if enemy in _already_hit:
				continue
			_already_hit.append(enemy)
			skills.frost_hit(enemy, damage, chill_stacks, frozen_bonus)
			if not pierce:
				queue_free()
				return

	if _travelled >= max_distance:
		queue_free()
