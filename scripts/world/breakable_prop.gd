class_name BreakableProp
extends StaticBody3D
## Diablo II / IV tarzı kırılabilir varil ve sandık nesnesi!
## Tıklayarak, AoE yeteneklerle veya Shift Kaçınma Taklası ile içinden geçerek
## parçalanabilir; sürpriz altın, can iksiri veya ekipman düşürür.

enum Kind {
	BARREL,
	CRATE,
}

const BARREL_SCENE: PackedScene = preload("res://assets/models/props/Barrel.glb")
const CRATE_SCENE: PackedScene = preload("res://assets/models/village/Crate.glb")

var kind: Kind = Kind.BARREL
var loot_tier: int = 1
var is_broken: bool = false


func configure(p_kind: Kind, p_tier: int = 1) -> void:
	kind = p_kind
	loot_tier = p_tier


func _ready() -> void:
	add_to_group("breakables")
	_build_visual()


func shatter(_breaker: Player = null) -> void:
	if is_broken or not multiplayer.is_server():
		return
	is_broken = true
	remove_from_group("breakables")
	AudioManager.play_combat("melee_hit", global_position, -5.0)
	TopDownCamera.shake_active(0.15)

	var parent_node: Node = get_parent()
	if parent_node != null:
		var wood_col: Color = Color(0.86, 0.58, 0.28)
		VfxHelper.spawn_burst(parent_node, global_position + Vector3.UP * 0.45, 1.35, wood_col, 0.28)
		VfxHelper.spawn_sparks(parent_node, global_position + Vector3.UP * 0.5, wood_col, 9, 2.6)

		var roll: float = randf()
		if roll < 0.62:
			LootDrop.spawn_gold(parent_node, global_position, randi_range(16, 34) + loot_tier * 8)
		elif roll < 0.84:
			LootDrop.spawn_potion(parent_node, global_position)
		else:
			LootDrop.spawn_equipment(parent_node, global_position, LootItem.roll_item(loot_tier, LootItem.Rarity.MAGIC))

	queue_free()


func _build_visual() -> void:
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.65
	shape.height = 1.25
	col.shape = shape
	col.position = Vector3(0.0, 0.62, 0.0)
	add_child(col)

	var inst: Node3D
	if kind == Kind.CRATE:
		inst = CRATE_SCENE.instantiate() as Node3D
		inst.scale = Vector3.ONE * 5.2
	else:
		inst = BARREL_SCENE.instantiate() as Node3D
		inst.scale = Vector3.ONE * 1.1
	add_child(inst)
