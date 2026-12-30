class_name EnemyVisualBuilder
extends RefCounted
## Karanlık gotik & karanlık orman düşman arketipleri için gerçek iskeletli/animasyonlu CC0 3D modeller:
## - melee          -> KayKit Skeleton_Minion.glb (İskelet Sürüngen)
## - runner         -> Quaternius Wolf.glb (Köz Tazısı / Orman Hayalet Kurdu)
## - spider         -> Quaternius Spider.glb (Zehirli Orman Örümceği)
## - stalker        -> KayKit Skeleton_Rogue.glb (Sis Gölgesi)
## - ranged         -> KayKit Skeleton_Mage.glb (Gölge Büyücüsü / Orman Kâhini)
## - golem          -> KayKit Skeleton_Warrior.glb (Zırhlı Ağır İskelet Şövalye)
## - miniboss       -> KayKit Skeleton_Warrior.glb (Ara Boss: Kara Şövalye Vaelor)
## - miniboss_witch -> KayKit Skeleton_Mage.glb (Ara Boss: Sis Cadısı Vespera)
## - forest_boss    -> Quaternius Stag.glb (Bölüm II Bossu: Orman Efendisi Sylvarok)
## - boss           -> Quaternius Dragon.glb (Bölüm I Bossu: Kül Lordu Malakor)
## - goblin         -> KayKit Skeleton_Minion.glb, küçük ve yeşil (yer tutucu, issue #78)
## - goblin_archer  -> KayKit Skeleton_Rogue.glb, küçük ve yeşil (yer tutucu, issue #78)
## - goblin_raider  -> goblin ile aynı (issue #168)
## - goblin_warrior -> KayKit Skeleton_Rogue.glb, daha iri ve kukuletalı (yer tutucu, issue #168)
## - goblin_veteran -> KayKit Skeleton_Warrior.glb, iri ve miğferli (yer tutucu, issue #168)
## - goblin_poisoner -> goblin_warrior'ın kukuletalı modeli, daha küçük; asa ve yeşil parıltı (issue #160)
## - goblin_shieldbearer -> goblin_veteran'ın modeli, daha küçük; önünde kule kalkan (GoblinShieldModel, issue #160)
## - goblin_healer  -> KayKit Skeleton_Mage.glb, küçük; asa ve altın parıltı (issue #160)
## - goblin_charger -> KayKit Skeleton_Minion.glb, iri; turuncu parıltı (issue #160)
## - goblin_area_mage -> goblin_healer'ın modeli, mor; asa ve mor parıltı (issue #160)
## - goblin_chief_1/2/3 -> KayKit Skeleton_Warrior.glb, Gazi'den iri, her kademe ayrı renk (yer tutucu, issue #147)

const SPELL_ZONE_SHADER: Shader = preload("res://scenes/shaders/spell_zone.gdshader")
const SKELETON_MINION: PackedScene = preload("res://assets/models/enemies/Skeleton_Minion.glb")
const SKELETON_WARRIOR: PackedScene = preload("res://assets/models/enemies/Skeleton_Warrior.glb")
const SKELETON_ROGUE: PackedScene = preload("res://assets/models/enemies/Skeleton_Rogue.glb")
const SKELETON_MAGE: PackedScene = preload("res://assets/models/enemies/Skeleton_Mage.glb")
const WOLF_SCENE: PackedScene = preload("res://assets/models/enemies/Wolf.glb")
const SPIDER_SCENE: PackedScene = preload("res://assets/models/enemies/Spider.glb")
const STAG_SCENE: PackedScene = preload("res://assets/models/enemies/Stag.glb")
const DRAGON_SCENE: PackedScene = preload("res://assets/models/enemies/Dragon.glb")


static func apply_enemy_visuals(enemy: Node3D, default_mesh: MeshInstance3D, archetype: EnemyArchetype) -> StylizedRig:
	var old_rig := enemy.get_node_or_null("EnemyRig")
	if old_rig != null:
		old_rig.queue_free()

	if default_mesh != null:
		default_mesh.visible = false

	# Enemy root scale yerine model hedef boyunu kullanmak için root scale'i temizle
	enemy.scale = Vector3.ONE

	var rig := StylizedRig.new()
	rig.name = "EnemyRig"
	enemy.add_child(rig)

	match archetype.id:
		"runner":
			rig.bind_glb_model(
				WOLF_SCENE,
				1.18,
				Color(0.55, 0.38, 0.34),
				["AnimalArmature|Idle", "AnimalArmature|Idle_2"],
				["AnimalArmature|Gallop", "AnimalArmature|Walk"],
				["AnimalArmature|Attack"],
				["AnimalArmature|Attack"]
			)
		"spider":
			rig.bind_glb_model(
				SPIDER_SCENE,
				1.05,
				Color(0.45, 0.78, 0.42),
				["SpiderArmature|Spider_Idle"],
				["SpiderArmature|Spider_Walk"],
				["SpiderArmature|Spider_Attack"],
				["SpiderArmature|Spider_Jump", "SpiderArmature|Spider_Attack"]
			)
		"stalker":
			rig.bind_glb_model(
				SKELETON_ROGUE,
				2.05,
				Color(0.54, 0.74, 0.84),
				["Idle_Combat", "Idle"],
				["Running_A", "Running_B"],
				["Dualwield_Melee_Attack_Slice", "Dualwield_Melee_Attack_Chop"],
				["Dualwield_Melee_Attack_Stab"]
			)
		"goblin", "goblin_raider":
			rig.bind_glb_model(
				SKELETON_MINION,
				1.45,
				Color(0.45, 0.85, 0.32),
				["Idle_Combat", "Idle"],
				["Running_A", "Walking_A"],
				["1H_Melee_Attack_Chop", "1H_Melee_Attack_Slice_Horizontal"],
				["1H_Melee_Attack_Chop"]
			)
		"goblin_warrior":
			rig.bind_glb_model(
				SKELETON_ROGUE,
				1.85,
				Color(0.50, 0.80, 0.28),
				["Idle_Combat", "Idle"],
				["Running_A", "Running_B"],
				["1H_Melee_Attack_Slice_Diagonal", "1H_Melee_Attack_Chop"],
				["1H_Melee_Attack_Chop"]
			)
		"goblin_veteran":
			rig.bind_glb_model(
				SKELETON_WARRIOR,
				2.30,
				Color(0.42, 0.72, 0.30),
				["Idle_Combat", "Idle"],
				["Running_A", "Walking_D_Skeletons"],
				["1H_Melee_Attack_Chop", "1H_Melee_Attack_Slice_Diagonal"],
				["Taunt", "1H_Melee_Attack_Chop"]
			)
		"goblin_chief_1":
			_bind_goblin_chief(rig, 2.5, Color(0.92, 0.74, 0.24))
		"goblin_chief_2":
			_bind_goblin_chief(rig, 2.65, Color(0.25, 0.78, 0.80))
		"goblin_chief_3":
			_bind_goblin_chief(rig, 2.8, Color(0.98, 0.36, 0.22))
		"goblin_poisoner":
			var holder: Node3D = rig.bind_glb_model(
				SKELETON_ROGUE,
				1.75,
				Color(0.7, 3.2, 0.35),
				["Idle_Combat", "Idle"],
				["Running_B", "Running_A"],
				["Throw", "1H_Ranged_Shoot"],
				["Spellcast_Raise", "Throw"]
			)
			_add_staff(holder, Color(0.16, 0.12, 0.05), Color(0.24, 0.42, 0.12), Color(0.45, 1.0, 0.2))
			_add_glow(rig, 3.4, archetype.effect_color)
		"goblin_shieldbearer":
			rig.bind_glb_model(
				SKELETON_WARRIOR,
				1.95,
				Color(0.46, 0.78, 0.34),
				["Idle_Combat", "Idle"],
				["Walking_D_Skeletons", "Running_A"],
				["1H_Melee_Attack_Chop", "1H_Melee_Attack_Slice_Diagonal"],
				["Taunt", "1H_Melee_Attack_Chop"]
			)
			var shield := GoblinShieldModel.new()
			shield.name = "GoblinShieldModel"
			rig.add_child(shield)
		"goblin_healer":
			var healer_holder: Node3D = rig.bind_glb_model(
				SKELETON_MAGE,
				1.8,
				Color(0.95, 2.9, 1.7),
				["Idle_Combat", "Idle"],
				["Running_B", "Walking_B"],
				["Spellcast_Shoot", "Spellcast_Raise"],
				["Spellcast_Raise", "Spellcast_Long"]
			)
			_add_staff(healer_holder, Color(0.85, 0.8, 0.68), Color(0.95, 0.74, 0.28), Color(1.0, 0.95, 0.7))
			_add_glow(rig, 3.4, Color(1.55, 1.55, 1.45))  # Altın rengi kumda görünmez, beyaz.
		"goblin_charger":
			rig.bind_glb_model(
				SKELETON_MINION,
				1.9,
				Color(0.75, 0.85, 0.2),
				["Idle_Combat", "Idle"],
				["Running_B", "Running_A"],
				["1H_Melee_Attack_Stab", "1H_Melee_Attack_Chop"],
				["Taunt", "1H_Melee_Attack_Chop"]
			)
			_add_glow(rig, 3.4, archetype.effect_color)
		"goblin_area_mage":
			var mage_holder: Node3D = rig.bind_glb_model(
				SKELETON_MAGE,
				1.8,
				Color(1.3, 1.5, 2.6),
				["Idle_Combat", "Idle"],
				["Running_B", "Walking_B"],
				["Spellcast_Shoot", "Spellcast_Raise"],
				["Spellcast_Long", "Spellcast_Raise"]
			)
			_add_staff(mage_holder, Color(0.14, 0.1, 0.2), Color(0.45, 0.35, 0.6), Color(0.75, 0.35, 1.0))
			_add_glow(rig, 3.4, archetype.effect_color)
		"goblin_archer":
			rig.bind_glb_model(
				SKELETON_ROGUE,
				1.42,
				Color(0.55, 0.82, 0.30),
				["Idle_Combat", "Idle"],
				["Running_B", "Running_A"],
				["Throw", "1H_Ranged_Shoot", "Dualwield_Melee_Attack_Stab"],
				["Throw", "Dualwield_Melee_Attack_Stab"]
			)
		"ranged":
			rig.bind_glb_model(
				SKELETON_MAGE,
				2.05,
				Color(0.86, 0.72, 1.0),
				["Idle_Combat", "Idle"],
				["Running_B", "Walking_B"],
				["Spellcast_Shoot", "Spellcast_Raise"],
				["Spellcast_Raise", "Spellcast_Shoot"]
			)
		"golem":
			rig.bind_glb_model(
				SKELETON_WARRIOR,
				2.95,
				Color(0.75, 0.56, 0.50),
				["Idle_Combat", "2H_Melee_Idle", "Idle"],
				["Walking_D_Skeletons", "Running_A"],
				["2H_Melee_Attack_Chop", "1H_Melee_Attack_Chop"],
				["2H_Melee_Attack_Spin", "Taunt"]
			)
		"miniboss":
			rig.bind_glb_model(
				SKELETON_WARRIOR,
				3.40,
				Color(0.62, 0.26, 0.36),
				["2H_Melee_Idle", "Idle_Combat", "Idle"],
				["Running_A", "Walking_D_Skeletons"],
				["2H_Melee_Attack_Chop", "2H_Melee_Attack_Spin"],
				["2H_Melee_Attack_Spin", "Taunt"]
			)
			_add_ground_aura(rig, 4.4, Color(0.92, 0.16, 0.34), 1.6)
		"miniboss_witch":
			rig.bind_glb_model(
				SKELETON_MAGE,
				3.25,
				Color(0.68, 0.44, 1.0),
				["Idle_Combat", "Idle"],
				["Running_B", "Walking_B"],
				["Spellcast_Shoot", "Spellcast_Raise"],
				["Spellcast_Summon", "Spellcast_Raise"]
			)
			_add_ground_aura(rig, 4.4, Color(0.76, 0.28, 1.0), -1.7)
		"miniboss_flame":
			rig.bind_glb_model(
				SKELETON_WARRIOR,
				3.65,
				Color(1.0, 0.46, 0.18),
				["2H_Melee_Idle", "Idle_Combat", "Idle"],
				["Running_A", "Walking_D_Skeletons"],
				["2H_Melee_Attack_Spin", "2H_Melee_Attack_Chop"],
				["2H_Melee_Attack_Spin", "Taunt"]
			)
			_add_ground_aura(rig, 4.8, Color(1.0, 0.48, 0.10), 1.8)
		"sun_god_boss":
			rig.bind_glb_model(
				DRAGON_SCENE,
				6.25,
				Color(1.0, 0.62, 0.20),
				["Idle"],
				["Idle"],
				["DragonArmature|DragonArmature|Dragon_Attack2", "2H_Melee_Attack_Chop"],
				["2H_Melee_Attack_Chop", "DragonArmature|DragonArmature|Dragon_Attack2"]
			)
			_add_ground_aura(rig, 7.6, Color(1.0, 0.72, 0.14), -1.8)
		"forest_boss":
			rig.bind_glb_model(
				STAG_SCENE,
				4.55,
				Color(0.36, 0.88, 0.70),
				["AnimalArmature|Idle", "AnimalArmature|Idle_2"],
				["AnimalArmature|Gallop", "AnimalArmature|Walk"],
				["AnimalArmature|Attack_Headbutt", "AnimalArmature|Attack_Kick"],
				["AnimalArmature|Attack_Kick", "AnimalArmature|Gallop_Jump"]
			)
			_add_ground_aura(rig, 6.4, Color(0.22, 0.96, 0.72), -1.5)
		"boss":
			rig.bind_glb_model(
				DRAGON_SCENE,
				5.4,
				Color(0.82, 0.36, 0.28),
				["Idle"],
				["Idle"],
				["DragonArmature|DragonArmature|Dragon_Attack2", "2H_Melee_Attack_Chop"],
				["2H_Melee_Attack_Chop", "DragonArmature|DragonArmature|Dragon_Attack2"]
			)
			_add_ground_aura(rig, 6.6, Color(1.0, 0.28, 0.10), -1.4)
		_:
			rig.bind_glb_model(
				SKELETON_MINION,
				1.88,
				Color(0.84, 0.78, 0.74),
				["Idle_Combat", "Idle"],
				["Running_A", "Walking_A"],
				["1H_Melee_Attack_Slice_Horizontal", "1H_Melee_Attack_Chop"],
				["1H_Melee_Attack_Chop"]
			)

	return rig


static func _bind_goblin_chief(rig: StylizedRig, height: float, tint: Color) -> void:
	rig.bind_glb_model(
		SKELETON_WARRIOR,
		height,
		tint,
		["Idle_Combat", "2H_Melee_Idle", "Idle"],
		["Running_A", "Walking_D_Skeletons"],
		["2H_Melee_Attack_Chop", "1H_Melee_Attack_Chop"],
		["Taunt", "2H_Melee_Attack_Chop"]
	)


## Sol elde, ucunda küre parlayan asa. Modelin küçülmesi asayı etkilemez, ölçüler metredir.
static func _add_staff(holder: Node3D, shaft: Color, metal: Color, orb: Color) -> void:
	var skeletons: Array[Node] = holder.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	var slot := BoneAttachment3D.new()
	slot.bone_name = &"handslot.l"
	skeletons[0].add_child(slot)
	var staff := StaffModel.new()
	staff.top_length = 1.15
	staff.shaft_color = shaft
	staff.gold_color = metal
	staff.orb_color = orb
	staff.ring_radius = 0.26
	staff.scale = Vector3.ONE / (holder.get_child(0) as Node3D).scale.x
	slot.add_child(staff)


## Yerde kenara doğru sönen ışık. _add_ground_aura renk ekler, kumun üstünde sarıya dönerdi.
static func _add_glow(rig: StylizedRig, diameter: float, color: Color) -> void:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(color.darkened(0.35), 0.9))
	gradient.set_color(1, Color(color.darkened(0.35), 0.0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 64
	texture.height = 64
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_texture = texture
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * diameter
	var glow := MeshInstance3D.new()
	glow.mesh = plane
	glow.material_override = material
	glow.position = Vector3(0.0, 0.05, 0.0)
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(glow)


static func _add_ground_aura(rig: StylizedRig, aura_size: float, aura_color: Color, spin_spd: float) -> void:
	var plane := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(aura_size, aura_size)
	var mat := ShaderMaterial.new()
	mat.shader = SPELL_ZONE_SHADER
	mat.set_shader_parameter("zone_color", aura_color)
	mat.set_shader_parameter("fill_progress", 0.0)
	mat.set_shader_parameter("opacity", 0.85)
	mat.set_shader_parameter("spin_speed", spin_spd)
	plane.mesh = q
	plane.material_override = mat
	plane.position = Vector3(0.0, 0.06, 0.0)
	plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(plane)
