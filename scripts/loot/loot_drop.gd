class_name LootDrop
extends Node3D
## Yerde parlayan Diablo ganimet düşüşü (Altın, Can İksiri veya Işık Sütunlu Ekipman).
##
## Oyuncu yaklaşınca veya üzerine tıklayınca toplanır; ekipman daha güçlüyse
## otomatik kuşanılır ve istatistikleri anında artırır.

enum DropKind {
	GOLD,
	POTION,
	EQUIPMENT,
}

const COIN_SCENE: PackedScene = preload("res://assets/models/props/Coin_Pile.glb")
const POTION_SCENE: PackedScene = preload("res://assets/models/props/Potion.glb")
const SWORD_SCENE: PackedScene = preload("res://assets/models/props/Sword_Big.glb")
const ARMOR_SCENE: PackedScene = preload("res://assets/models/props/Armor_Black.glb")
const CROWN_SCENE: PackedScene = preload("res://assets/models/props/Crown.glb")

var kind: DropKind = DropKind.GOLD
var gold_amount: int = 20
var item: LootItem = null

var _collected: bool = false
var _bob_time: float = 0.0
var _visual_root: Node3D
var _pickup_delay: float = 0.35


static func spawn_gold(parent: Node, origin: Vector3, amount: int) -> LootDrop:
	var drop := LootDrop.new()
	drop.kind = DropKind.GOLD
	drop.gold_amount = amount
	parent.add_child(drop)
	drop.launch_from(origin)
	return drop


static func spawn_potion(parent: Node, origin: Vector3) -> LootDrop:
	var drop := LootDrop.new()
	drop.kind = DropKind.POTION
	parent.add_child(drop)
	drop.launch_from(origin)
	return drop


static func spawn_equipment(parent: Node, origin: Vector3, p_item: LootItem) -> LootDrop:
	var drop := LootDrop.new()
	drop.kind = DropKind.EQUIPMENT
	drop.item = p_item
	parent.add_child(drop)
	drop.launch_from(origin)
	return drop


func _ready() -> void:
	add_to_group("loot_drops")
	_build_visual()


## Diablo tarzı zıplayarak yere düşme yayı!
func launch_from(origin: Vector3) -> void:
	var ang: float = randf() * TAU
	var dist: float = randf_range(0.9, 2.4)
	var land_pos := Vector3(origin.x + cos(ang) * dist, 0.0, origin.z + sin(ang) * dist)
	var world_3d: World3D = get_world_3d()
	if world_3d != null and world_3d.navigation_map.is_valid():
		var safe: Vector3 = NavigationServer3D.map_get_closest_point(world_3d.navigation_map, land_pos)
		land_pos = Vector3(safe.x, 0.0, safe.z)

	global_position = Vector3(origin.x, 0.55, origin.z)
	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "global_position:x", land_pos.x, 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "global_position:z", land_pos.z, 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "global_position:y", 1.35, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.chain().tween_property(self, "global_position:y", 0.0, 0.20).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	if _collected:
		return
	_bob_time += delta
	if _pickup_delay > 0.0:
		_pickup_delay -= delta
		return

	if _visual_root != null:
		_visual_root.position.y = 0.24 + sin(_bob_time * 3.5) * 0.06
		_visual_root.rotate_y(delta * 1.4)

	if not multiplayer.is_server():
		return

	var pickup_radius: float = 2.1 if kind != DropKind.EQUIPMENT else 1.75
	for node: Node in get_tree().get_nodes_in_group("players"):
		var player := node as Player
		if player == null or player.health.is_dead():
			continue
		var d: Vector3 = player.global_position - global_position
		d.y = 0.0
		if d.length() <= pickup_radius:
			collect(player)
			return


func collect(player: Player) -> void:
	if _collected or player == null or player.health.is_dead():
		return
	_collected = true

	match kind:
		DropKind.GOLD:
			AudioManager.play_sfx("ui_click", -8.0)
			player.add_rewards(gold_amount, 0)
			VfxHelper.spawn_floating_text(get_parent(), global_position, "+%d Altın" % gold_amount, Color(1.0, 0.84, 0.26))
		DropKind.POTION:
			AudioManager.play_sfx("ui_click", -6.0)
			if player.add_potion(1):
				VfxHelper.spawn_floating_text(get_parent(), global_position, "+1 Can İksiri", Color(1.0, 0.32, 0.35), true)
			else:
				var healed: int = player.health.heal(roundi(float(player.health.max_health) * 0.25))
				VfxHelper.spawn_floating_text(get_parent(), global_position, "+%d Can" % healed, Color(0.4, 0.95, 0.45))
		DropKind.EQUIPMENT:
			if item != null:
				AudioManager.play_sfx("victory_sting" if item.rarity == LootItem.Rarity.LEGENDARY else "ui_click", -5.0)
				var equipped: bool = player.pickup_equipment(item)
				var col: Color = item.get_rarity_color()
				var tag: String = " [KUŞANILDI]"
				if not equipped:
					if player.add_to_backpack(item):
						tag = " [ÇANTA]"
					else:
						var sv: int = item.get_sell_value()
						player.add_rewards(sv, 0)
						tag = " (+%d Altın)" % sv
				VfxHelper.spawn_floating_text(get_parent(), global_position + Vector3.UP * 0.3, "%s%s" % [item.item_name, tag], col, item.rarity >= LootItem.Rarity.RARE)
				VfxHelper.spawn_ring(get_parent(), global_position, 1.4, col, 0.35)

	queue_free()


func _sell_value(p_item: LootItem) -> int:
	return 15 + int(p_item.rarity) * 25


func _build_visual() -> void:
	_visual_root = Node3D.new()
	_visual_root.position = Vector3(0.0, 0.24, 0.0)
	add_child(_visual_root)

	var col: Color = Color(1.0, 0.84, 0.22)
	var label_text: String = "%d Altın" % gold_amount
	var beam_height: float = 0.0

	match kind:
		DropKind.GOLD:
			col = Color(1.0, 0.82, 0.22)
			var coin_inst := COIN_SCENE.instantiate() as Node3D
			coin_inst.scale = Vector3.ONE * 3.8
			_visual_root.add_child(coin_inst)
		DropKind.POTION:
			col = Color(0.95, 0.16, 0.20)
			label_text = "Can İksiri"
			beam_height = 2.0
			var pot_inst := POTION_SCENE.instantiate() as Node3D
			pot_inst.scale = Vector3.ONE * 0.55
			_visual_root.add_child(pot_inst)
		DropKind.EQUIPMENT:
			col = item.get_rarity_color() if item != null else Color.WHITE
			label_text = "[%s] %s" % [item.get_rarity_label().to_upper(), item.item_name] if item != null else "Eşya"
			beam_height = 2.8 + float(int(item.rarity)) * 2.2 if item != null else 2.5
			var gear_scene: PackedScene = CROWN_SCENE
			var gear_scale: float = 0.65
			if item != null:
				if item.slot == LootItem.SlotType.WEAPON:
					gear_scene = SWORD_SCENE
					gear_scale = 0.20
				elif item.slot == LootItem.SlotType.ARMOR:
					gear_scene = ARMOR_SCENE
					gear_scale = 0.48
			var gear_inst := gear_scene.instantiate() as Node3D
			gear_inst.scale = Vector3.ONE * gear_scale
			if item != null and item.slot == LootItem.SlotType.WEAPON:
				gear_inst.rotation_degrees = Vector3(55.0, 0.0, 25.0)
			_visual_root.add_child(gear_inst)

	# Diablo tarzı dikey nadirlik ışık sütunu!
	if beam_height > 0.0:
		var beam := MeshInstance3D.new()
		var b_cyl := CylinderMesh.new()
		b_cyl.top_radius = 0.06
		b_cyl.bottom_radius = 0.24
		b_cyl.height = beam_height
		var b_mat := StandardMaterial3D.new()
		b_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		b_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		b_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		b_mat.albedo_color = Color(col.r, col.g, col.b, 0.48)
		b_cyl.material = b_mat
		beam.mesh = b_cyl
		beam.position = Vector3(0.0, beam_height * 0.5, 0.0)
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(beam)

		if kind == DropKind.EQUIPMENT and item != null and item.rarity >= LootItem.Rarity.RARE:
			var light := OmniLight3D.new()
			light.light_color = col
			light.light_energy = 2.4 if item.rarity == LootItem.Rarity.LEGENDARY else 1.4
			light.omni_range = 6.0
			light.position = Vector3(0.0, 0.9, 0.0)
			add_child(light)

	# Yerde okunaklı Diablo ganimet etiketi
	var lbl := Label3D.new()
	lbl.text = label_text
	lbl.modulate = col
	lbl.outline_modulate = Color(0.02, 0.02, 0.04, 0.95)
	lbl.outline_size = 9
	lbl.font_size = 26 if kind != DropKind.EQUIPMENT else 30
	lbl.pixel_size = 0.0085
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.position = Vector3(0.0, 0.95, 0.0)
	add_child(lbl)
