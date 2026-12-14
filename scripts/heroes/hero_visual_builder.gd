class_name HeroVisualBuilder
extends RefCounted
## 3 kahraman (Barok, Veyra, Solarion) için gerçek iskeletli ve animasyonlu
## CC0 Quaternius RPG 3D modellerini yükler ve Diablo karanlık gotik atmosferine uyarlar.

const SPELL_ZONE_SHADER: Shader = preload("res://scenes/shaders/spell_zone.gdshader")
const WARRIOR_SCENE: PackedScene = preload("res://assets/models/characters/Warrior.gltf")
const RANGER_SCENE: PackedScene = preload("res://assets/models/characters/Ranger.gltf")
const WIZARD_SCENE: PackedScene = preload("res://assets/models/characters/Wizard.gltf")


static func apply_hero_visuals(player: Node3D, body_mesh: MeshInstance3D, hero: ArpgHeroData) -> StylizedRig:
	var old_visuals := player.get_node_or_null("HeroVisuals")
	if old_visuals != null:
		old_visuals.queue_free()

	if body_mesh != null:
		body_mesh.visible = false

	var rig := StylizedRig.new()
	rig.name = "HeroVisuals"
	player.add_child(rig)

	_add_hero_ground_ring(rig, hero.accent_color)

	match hero.id:
		"barok":
			rig.bind_glb_model(
				WARRIOR_SCENE,
				2.15,
				Color(0.86, 0.84, 0.82),
				["Idle_Weapon", "Idle"],
				["Run_Weapon", "Run", "Walk"],
				["Sword_Attack", "Sword_Attack2", "Punch"],
				["Sword_Attack2", "Sword_Attack"]
			)
		"veyra":
			rig.bind_glb_model(
				RANGER_SCENE,
				1.96,
				Color(0.76, 0.86, 1.0),
				["Idle_Weapon", "Idle"],
				["Run_Holding", "Run", "Walk"],
				["Bow_Shoot", "Bow_Draw"],
				["Bow_Draw", "Bow_Shoot"]
			)
		"solarion":
			rig.bind_glb_model(
				WIZARD_SCENE,
				2.08,
				Color(1.0, 0.78, 0.68),
				["Idle_Weapon", "Idle"],
				["Run_Weapon", "Run", "Walk"],
				["Staff_Attack", "Spell1"],
				["Spell2", "Spell1"]
			)
			_add_solar_halo(rig)
		_:
			rig.bind_glb_model(
				RANGER_SCENE,
				1.96,
				Color(0.82, 0.88, 1.0),
				["Idle_Weapon", "Idle"],
				["Run_Holding", "Run"],
				["Bow_Shoot"],
				["Bow_Draw"]
			)

	_add_shield_dome(rig)
	return rig


static func _add_solar_halo(rig: StylizedRig) -> void:
	var orbit := Node3D.new()
	orbit.position = Vector3(0.0, 2.15, 0.12)
	rig.add_child(orbit)
	rig.orbit_pivot = orbit

	var halo := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.36
	torus.outer_radius = 0.43
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(1.0, 0.62, 0.16, 0.85)
	torus.material = mat
	halo.mesh = torus
	halo.rotation_degrees = Vector3(72.0, 0.0, 0.0)
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	orbit.add_child(halo)


static func _add_hero_ground_ring(rig: StylizedRig, accent: Color) -> void:
	var plane := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(1.9, 1.9)
	var mat := ShaderMaterial.new()
	mat.shader = SPELL_ZONE_SHADER
	mat.set_shader_parameter("zone_color", accent)
	mat.set_shader_parameter("fill_progress", 0.0)
	mat.set_shader_parameter("opacity", 0.58)
	mat.set_shader_parameter("spin_speed", 0.9)
	plane.mesh = q
	plane.material_override = mat
	plane.position = Vector3(0.0, 0.04, 0.0)
	plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(plane)


static func _add_shield_dome(rig: StylizedRig) -> void:
	var dome := MeshInstance3D.new()
	dome.name = "ShieldDome"
	var sphere := SphereMesh.new()
	sphere.radius = 1.25
	sphere.height = 2.5
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(0.42, 0.88, 1.0, 0.24)
	sphere.material = mat
	dome.mesh = sphere
	dome.position = Vector3(0.0, 1.1, 0.0)
	dome.visible = false
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(dome)
	rig.shield_dome = dome
