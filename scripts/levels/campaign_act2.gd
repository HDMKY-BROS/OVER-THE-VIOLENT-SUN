class_name CampaignAct2
extends Node3D
## Bölüm II ("Gizemli Sisköy & Üç Kollu Karanlık Orman") — Düz çizgi olmayan 360° Radyal Hub Harita!
##   - MERKEZ (0, 0):    Gizemli Sisköy (Han, Demirci Torin, Muhtar Oren, Kâhin Morwen, Şifa Çeşmesi)
##   - ← BATI (-24..-78): Örümcek Değirmeni, Oren'in Kurban Defteri & Batı Ay Totemi
##   - → DOĞU (+24..+78): Fısıldayan Söğüt Bataklığı & Sis Cadısı Vespera (Gerçek Ahlaki Seçim!)
##   - ↑ KUZEY (-24..-80): Kadim Boynuzlu Sunak -> Son Boss: Orman Efendisi Sylvarok!

const FOREST_GROUND_SHADER: Shader = preload("res://scenes/shaders/dark_forest_ground.gdshader")
const PORTAL_SHADER: Shader = preload("res://scenes/shaders/portal_vortex.gdshader")
const ENEMY_SCENE: PackedScene = preload("res://scenes/enemies/enemy.tscn")
const PAUSE_MENU_SCENE: PackedScene = preload("res://scenes/ui/pause_menu.tscn")

const COBBLE_DIFF: Texture2D = preload("res://assets/textures/pbr/cobble_diff.jpg")
const COBBLE_NOR: Texture2D = preload("res://assets/textures/pbr/cobble_nor.jpg")
const COBBLE_ROUGH: Texture2D = preload("res://assets/textures/pbr/cobble_rough.jpg")
const MOSS_DIFF: Texture2D = preload("res://assets/textures/pbr/moss_albedo.png")
const MOSS_NOR: Texture2D = preload("res://assets/textures/pbr/moss_normal.png")
const MOSS_ROUGH: Texture2D = preload("res://assets/textures/pbr/moss_rough.png")
const WALL_DIFF: Texture2D = preload("res://assets/textures/pbr/wall_diff.jpg")
const WALL_NOR: Texture2D = preload("res://assets/textures/pbr/wall_nor.jpg")
const WALL_ROUGH: Texture2D = preload("res://assets/textures/pbr/wall_rough.jpg")

const PINE_1: PackedScene = preload("res://assets/models/forest/PineTree_1.glb")
const PINE_2: PackedScene = preload("res://assets/models/forest/PineTree_2.glb")
const PINE_3: PackedScene = preload("res://assets/models/forest/PineTree_3.glb")
const WILLOW_1: PackedScene = preload("res://assets/models/forest/Willow_1.glb")
const WILLOW_DEAD_1: PackedScene = preload("res://assets/models/forest/Willow_Dead_1.glb")
const WILLOW_DEAD_2: PackedScene = preload("res://assets/models/forest/Willow_Dead_2.glb")
const OAK_DEAD_1: PackedScene = preload("res://assets/models/forest/CommonTree_Dead_1.glb")
const BUSH_1: PackedScene = preload("res://assets/models/forest/Bush_1.glb")
const BUSH_2: PackedScene = preload("res://assets/models/forest/Bush_2.glb")
const ROCK_MOSS_1: PackedScene = preload("res://assets/models/forest/Rock_Moss_1.glb")
const ROCK_MOSS_2: PackedScene = preload("res://assets/models/forest/Rock_Moss_2.glb")
const STUMP_MOSS: PackedScene = preload("res://assets/models/forest/TreeStump_Moss.glb")
const LOG_MOSS: PackedScene = preload("res://assets/models/forest/WoodLog_Moss.glb")

const HOUSE_2: PackedScene = preload("res://assets/models/village/House_2.glb")
const HOUSE_3: PackedScene = preload("res://assets/models/village/House_3.glb")
const HOUSE_4: PackedScene = preload("res://assets/models/village/House_4.glb")
const INN_SCENE: PackedScene = preload("res://assets/models/village/Inn.glb")
const BLACKSMITH_SCENE: PackedScene = preload("res://assets/models/village/Blacksmith.glb")
const MILL_SCENE: PackedScene = preload("res://assets/models/village/Mill.glb")
const GAZEBO_SCENE: PackedScene = preload("res://assets/models/village/Gazebo.glb")
const MARKET_STAND: PackedScene = preload("res://assets/models/village/MarketStand_1.glb")
const CAULDRON_SCENE: PackedScene = preload("res://assets/models/village/Cauldron.glb")
const WOOD_FENCE: PackedScene = preload("res://assets/models/village/Fence.glb")
const BENCH_1: PackedScene = preload("res://assets/models/village/Bench_1.glb")
const CRATE_SCENE: PackedScene = preload("res://assets/models/village/Crate.glb")

const ARCH_SCENE: PackedScene = preload("res://assets/models/dungeon/Arch.glb")
const COLUMN_SCENE: PackedScene = preload("res://assets/models/dungeon/Column.glb")
const COLUMN_BROKEN: PackedScene = preload("res://assets/models/dungeon/Column_Broken.glb")
const COLUMN_BROKEN2: PackedScene = preload("res://assets/models/dungeon/Column_Broken2.glb")
const BELL_TOWER: PackedScene = preload("res://assets/models/dungeon/Bell_Tower.glb")
const BONFIRE_SCENE: PackedScene = preload("res://assets/models/props/Bonfire_Lit.glb")
const CART_SCENE: PackedScene = preload("res://assets/models/props/Cart.glb")
const BARREL_SCENE: PackedScene = preload("res://assets/models/props/Barrel.glb")
const CANDELABRUM_SCENE: PackedScene = preload("res://assets/models/props/Candelabrum_tall.glb")
const SKULL_SCENE: PackedScene = preload("res://assets/models/props/Skull.glb")
const BONES_SCENE: PackedScene = preload("res://assets/models/props/Bones.glb")

@onready var player: Player = $Player
@onready var camera_rig: TopDownCamera = $TopDownCamera

var nav_region: NavigationRegion3D
var enemies_container: Node3D
var props_container: Node3D
var quest_manager: QuestManagerAct2
var diablo_hud: DiabloHud

var _lyra_npc: InteractableProp
var _oren_npc: InteractableProp
var _morwen_npc: InteractableProp
var _torin_npc: InteractableProp
var _totem_west: InteractableProp
var _totem_east: InteractableProp
var _altar_gate: LockedGate
var _act3_portal: InteractableProp
var _vespera_enemy: Enemy
var _oren_boss_enemy: Enemy
var _boss_enemy: Enemy

var _vespera_choice_shown: bool = false
var _boss_intro_shown: bool = false
var _zone_banner_flags: Dictionary = {}
var _flicker_lights: Array[OmniLight3D] = []
var _time: float = 0.0


func _ready() -> void:
	var pause_menu: Node = PAUSE_MENU_SCENE.instantiate()
	add_child(pause_menu)
	# İlk çocuk: Esc'i açık ekranlar ve yetenek hedefleme önce görsün.
	move_child(pause_menu, 0)
	_build_dark_forest_environment()
	_build_radial_hub_world()
	_build_firefly_particles()
	_build_navigation()

	enemies_container = Node3D.new()
	enemies_container.name = "Enemies"
	add_child(enemies_container)

	quest_manager = QuestManagerAct2.new()
	quest_manager.name = "QuestManagerAct2"
	add_child(quest_manager)
	quest_manager.gate_unlock_requested.connect(_on_gate_unlock_requested)
	quest_manager.campaign_completed.connect(_on_act2_completed)

	player.global_position = Vector3(0.0, 0.0, 34.0)
	# Yürüme hedefi eski yerde kalmasın, yoksa kahraman kendiliğinden yürür (issue #104).
	player.sync_navigation_after_dash(player.global_position)
	player.controls_locked = true
	player.legendary_picked_up.connect(quest_manager.on_legendary_found)

	if camera_rig != null:
		camera_rig.enable_diablo_follow_mode(Vector2(-80.0, -80.0), Vector2(80.0, 44.0))
		camera_rig.global_position = player.global_position

	_populate_radial_monsters()

	diablo_hud = DiabloHud.new()
	diablo_hud.name = "DiabloHud"
	add_child(diablo_hud)
	diablo_hud.bind(player, quest_manager)
	diablo_hud.hero_confirmed.connect(_on_hero_confirmed)
	diablo_hud.chapter_hero_confirmed.connect(_on_chapter_hero_confirmed)
	diablo_hud.story_intro_finished.connect(_on_story_intro_finished)
	diablo_hud.dialogue_choice_selected.connect(_on_story_choice)
	diablo_hud.next_act_requested.connect(_transition_to_act3)

	if CampaignState.has_saved_hero:
		diablo_hud.configure_act(2, true)
		CampaignState.apply_to_player(player)
		player.controls_locked = true
		AudioManager.play_music("dread")
		quest_manager.start_campaign()
		diablo_hud.show_story_intro(2)
	else:
		diablo_hud.configure_act(2, false)


func _process(delta: float) -> void:
	_time += delta
	for i: int in _flicker_lights.size():
		var l: OmniLight3D = _flicker_lights[i]
		if is_instance_valid(l):
			l.light_energy = 2.6 + sin(_time * 6.5 + float(i) * 1.7) * 0.42 + sin(_time * 13.0 + float(i)) * 0.18

	if player == null or not is_instance_valid(player) or player.controls_locked:
		return

	var px: float = player.global_position.x
	var pz: float = player.global_position.z

	# Sisköy Meydanı girişi
	if not _zone_banner_flags.has("village") and pz < 20.0 and absf(px) < 22.0:
		_zone_banner_flags["village"] = true
		quest_manager.announcement_requested.emit("GİZEMLİ KÖY — SİSKÖY", "Merkez Meydan: ← Batı Değirmeni | → Doğu Bataklığı | ↑ Kuzey Sunağı", Color(0.55, 0.96, 0.80))
		quest_manager.dialogue_requested.emit(
			"Yaşlı Muhtar Oren",
			"Sisköy Meydanı",
			"\"Sonunda biri geldi! Meydandaki ateşin başına gel yabancı — köyümüzü kuşatan karanlığı anlatmalıyım! (Kâhin Morwen ve Demirci Torin de meydanda!)\"",
			Color(1.0, 0.84, 0.42)
		)
		VfxHelper.spawn_beam(self, player.global_position + Vector3.UP * 0.9, Vector3(4.2, 1.5, 2.5), 0.28, Color(0.52, 0.96, 0.78), 1.4)

	# Batı Ormanı — Örümcek Değirmeni keşfi
	if not _zone_banner_flags.has("west_woods") and px < -26.0:
		_zone_banner_flags["west_woods"] = true
		quest_manager.announcement_requested.emit("BATI KOLU — ÖRÜMCEK DEĞİRMENİ", "Batı Ay Totemini Yak ve Kayıp Köylülerin İzini Bul!", Color(0.45, 0.92, 0.70))

	# Doğu Ormanı — Fısıldayan Söğüt Bataklığı keşfi
	if not _zone_banner_flags.has("east_swamp") and px > 26.0:
		_zone_banner_flags["east_swamp"] = true
		quest_manager.announcement_requested.emit("DOĞU KOLU — CADI BATAKLIĞI", "Sis Cadısı Vespera İlerideki Söğüt Çemberinde Bekliyor", Color(0.78, 0.46, 1.0))

	# Doğu Bataklığı Vespera Seçim Karşılaşması!
	if not _vespera_choice_shown and px > 50.0 and is_instance_valid(_vespera_enemy) and not _vespera_enemy.health.is_dead():
		_vespera_choice_shown = true
		player.sync_navigation_after_dash(player.global_position)
		quest_manager.on_vespera_encountered()

	# Kuzey Boynuzlu Sunak — Orman Efendisi Sylvarok!
	if not _boss_intro_shown and pz < -42.0 and is_instance_valid(_boss_enemy) and not _boss_enemy.health.is_dead():
		_boss_intro_shown = true
		_boss_enemy.wake_up()
		AudioManager.play_music("boss")
		diablo_hud.bind_boss(_boss_enemy, "ORMAN EFENDİSİ SYLVAROK", "Lanetli Büyük Geyik")
		quest_manager.announcement_requested.emit("ORMAN EFENDİSİ SYLVAROK", "Lanetli Büyük Geyik", Color(0.28, 0.98, 0.72))


func _on_hero_confirmed(hero_id: String) -> void:
	CampaignState.prepare_act2_starter(hero_id)
	CampaignState.apply_to_player(player)
	player.controls_locked = true
	AudioManager.play_music("dread")
	quest_manager.start_campaign()
	diablo_hud.show_story_intro(2)


func _on_story_intro_finished(accepted_quest: bool) -> void:
	player.controls_locked = false
	VfxHelper.spawn_pillar(self, player.global_position, 2.2, Color(0.28, 0.96, 0.72), 0.7)
	if accepted_quest:
		if _lyra_npc != null:
			_lyra_npc.set_quest_marker_visible(false)
		quest_manager.accept_opening_quest(player)
		VfxHelper.spawn_beam(self, player.global_position + Vector3.UP * 0.9, Vector3(0.0, 1.4, 2.5), 0.32, Color(0.42, 0.96, 0.74), 1.4)


func _on_story_choice(choice_id: String) -> void:
	if choice_id == "side_vespera":
		# Vespera dost olur, doğu totemi yanar, Muhtar Oren Sisköy Meydanı'nda BOSS'a dönüşür!
		if is_instance_valid(_vespera_enemy):
			VfxHelper.spawn_pillar(self, _vespera_enemy.global_position, 2.8, Color(0.78, 0.44, 1.0), 0.85)
			_vespera_enemy.queue_free()
			_vespera_enemy = null
		if _totem_east != null and not _totem_east.is_used:
			_totem_east.interact(player)
		if _oren_npc != null and is_instance_valid(_oren_npc):
			_oren_npc.queue_free()
			_oren_npc = null
		_oren_boss_enemy = _spawn_monster("oren_boss", Vector3(4.2, 0.0, 2.5), "miniboss", 3, false, "Hain Muhtar Oren")
		_oren_boss_enemy.aggro_range = 20.0
		diablo_hud.bind_boss(_oren_boss_enemy, "HAİN MUHTAR OREN", "Sisköy'ün Ölümsüz İhanetçisi")
		quest_manager.on_vespera_choice_sided(player)
	elif choice_id == "fight_vespera":
		if is_instance_valid(_vespera_enemy) and not _vespera_enemy.health.is_dead():
			_vespera_enemy.aggro_range = 24.0
			_vespera_enemy.wake_up()
			diablo_hud.bind_boss(_vespera_enemy, "SİS CADISI VESPERA", "Doğu Bataklığı Cadısı")
		quest_manager.on_vespera_choice_fight()


func _on_chapter_hero_confirmed(act_number: int, hero_id: String) -> void:
	if act_number == 2:
		return
	if act_number == 3:
		CampaignState.prepare_act3_starter(hero_id)
	var menu := get_tree().current_scene as MainMenu
	if menu != null:
		menu.call_deferred("transition_to_act", act_number)


func _on_act2_completed(_total_kills: int, _legendaries: int, _elapsed: float, _lore: int) -> void:
	if _act3_portal != null:
		return
	_act3_portal = _add_interactable(
		InteractableProp.PropType.ACT_PORTAL,
		"act3_portal",
		"Kül Dağı Geçidi (Bölüm III)",
		Vector3(0.0, 0.0, -76.0),
		3
	)
	VfxHelper.spawn_pillar(self, Vector3(0.0, 0.0, -76.0), 3.8, Color(1.0, 0.56, 0.14), 1.0)
	quest_manager.dialogue_requested.emit(
		"Kâhin Morwen",
		"Bölüm III'e Geçiş",
		"\"Sylvarok huzura kavuştu ve Sisköy'ün sisi dağıldı! Sunak ardında Kül Dağı'na açılan ateş geçidi belirdi — Güneş Tanrısı Solarius ile yüzleşmek için geçide gir!\"",
		Color(1.0, 0.68, 0.24)
	)


func _transition_to_act3() -> void:
	CampaignState.save_from_player(player, quest_manager.total_kills, quest_manager.lore_found)
	var menu := get_tree().current_scene as MainMenu
	if menu != null:
		menu.call_deferred("transition_to_act", 3)


func _on_gate_unlock_requested(gate_id: String) -> void:
	if gate_id == "altar_gate" and _altar_gate != null:
		_altar_gate.open_gate()


func _on_prop_interacted(prop: InteractableProp, interacting_player: Player) -> void:
	match prop.prop_id:
		"border_lyra":
			prop.set_quest_marker_visible(false)
			quest_manager.on_talked_to_border_lyra(interacting_player)
		"oren":
			prop.set_quest_marker_visible(false)
			quest_manager.on_talked_to_oren(interacting_player)
		"morwen":
			prop.set_quest_marker_visible(false)
			quest_manager.on_talked_to_morwen(interacting_player)
		"torin":
			prop.set_quest_marker_visible(false)
			quest_manager.on_talked_to_torin(interacting_player)
			diablo_hud.open_shop("Demirci Torin'in Ocağı — Silah/Zırh güçlendir veya eşya sat!")
		"totem_west":
			if _altar_gate != null:
				VfxHelper.spawn_beam(self, prop.global_position + Vector3.UP * 1.9, _altar_gate.global_position + Vector3.UP * 2.5, 0.55, Color(0.32, 0.98, 0.80), 0.95)
			quest_manager.on_west_totem_lit(interacting_player)
		"totem_east":
			if _altar_gate != null:
				VfxHelper.spawn_beam(self, prop.global_position + Vector3.UP * 1.9, _altar_gate.global_position + Vector3.UP * 2.5, 0.55, Color(0.76, 0.45, 1.0), 0.95)
		_:
			if prop.prop_type == InteractableProp.PropType.LORE_STONE:
				quest_manager.on_lore_read(prop.prop_id, interacting_player)
			elif prop.prop_type == InteractableProp.PropType.ACT_PORTAL:
				_transition_to_act3()


# ==============================================================================
# KARANLIK ORMAN ATMOSFERİ
# ==============================================================================

func _build_dark_forest_environment() -> void:
	var moon := DirectionalLight3D.new()
	moon.name = "ForestMoonlight"
	moon.light_color = Color(0.48, 0.72, 0.86)
	moon.light_energy = 0.78
	moon.shadow_enabled = true
	moon.shadow_blur = 1.8
	moon.rotation_degrees = Vector3(-50.0, -34.0, 0.0)
	add_child(moon)

	var mist_rim := DirectionalLight3D.new()
	mist_rim.name = "EmeraldMistRim"
	mist_rim.light_color = Color(0.28, 0.64, 0.56)
	mist_rim.light_energy = 0.42
	mist_rim.shadow_enabled = false
	mist_rim.rotation_degrees = Vector3(-25.0, 145.0, 0.0)
	add_child(mist_rim)

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.015, 0.032, 0.048)
	sky_mat.sky_horizon_color = Color(0.06, 0.16, 0.16)
	sky_mat.ground_bottom_color = Color(0.015, 0.025, 0.022)
	sky_mat.ground_horizon_color = Color(0.04, 0.095, 0.09)

	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.15
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.14, 0.24, 0.24)
	env.ambient_light_energy = 0.52
	env.fog_enabled = true
	env.fog_light_color = Color(0.032, 0.072, 0.074)
	env.fog_density = 0.013
	env.glow_enabled = true
	env.glow_intensity = 0.72
	env.glow_bloom = 0.18
	env.glow_hdr_threshold = 0.98

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)


# ==============================================================================
# 360° AÇIK RADYAL HUB HARİTASI: MERKEZ SİSKÖY + BATI / DOĞU / KUZEY KOLLARI
# ==============================================================================

func _build_radial_hub_world() -> void:
	var geom := Node3D.new()
	geom.name = "ForestGeometry"
	add_child(geom)

	props_container = Node3D.new()
	props_container.name = "Interactables"
	add_child(props_container)

	# 1. Geniş kare orman zemini (184x184m)
	var floor_body := StaticBody3D.new()
	floor_body.name = "DarkForestGround"
	floor_body.add_to_group("navigation_source")
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	geom.add_child(floor_body)

	var f_col := CollisionShape3D.new()
	var f_shape := BoxShape3D.new()
	f_shape.size = Vector3(184.0, 1.0, 184.0)
	f_col.shape = f_shape
	floor_body.add_child(f_col)

	var ground_mat := ShaderMaterial.new()
	ground_mat.shader = FOREST_GROUND_SHADER
	ground_mat.set_shader_parameter("cobble_albedo", COBBLE_DIFF)
	ground_mat.set_shader_parameter("cobble_normal", COBBLE_NOR)
	ground_mat.set_shader_parameter("cobble_rough", COBBLE_ROUGH)
	ground_mat.set_shader_parameter("moss_albedo", MOSS_DIFF)
	ground_mat.set_shader_parameter("moss_normal", MOSS_NOR)
	ground_mat.set_shader_parameter("moss_rough", MOSS_ROUGH)

	var f_mesh := MeshInstance3D.new()
	var f_box := BoxMesh.new()
	f_box.size = Vector3(184.0, 1.0, 184.0)
	f_mesh.mesh = f_box
	f_mesh.material_override = ground_mat
	floor_body.add_child(f_mesh)

	var moss_wall_mat := StandardMaterial3D.new()
	moss_wall_mat.albedo_texture = WALL_DIFF
	moss_wall_mat.albedo_color = Color(0.32, 0.39, 0.36)
	moss_wall_mat.normal_enabled = true
	moss_wall_mat.normal_texture = WALL_NOR
	moss_wall_mat.normal_scale = 1.4
	moss_wall_mat.roughness_texture = WALL_ROUGH
	moss_wall_mat.uv1_triplanar = true
	moss_wall_mat.uv1_scale = Vector3(0.18, 0.18, 0.18)

	var dark_iron_trim := StylizedRig.make_unit_material(Color(0.24, 0.36, 0.32), Color(0.55, 0.88, 0.78), 0.55, 0.42)

	var blockers := Node3D.new()
	blockers.name = "ForestBoundaries"
	blockers.add_to_group("navigation_source")
	geom.add_child(blockers)

	# --- 4 KÖŞE ORMAN BLOĞU + 4 DIŞ KENAR (Haç/Yıldız şeklinde açık orman + merkez köy!) ---
	_add_invisible_boundary(blockers, Vector3(-55.0, 0.0, -54.0), Vector3(66.0, 6.0, 68.0)) # Kuzey-Batı ormanı
	_add_invisible_boundary(blockers, Vector3(55.0, 0.0, -54.0), Vector3(66.0, 6.0, 68.0))  # Kuzey-Doğu ormanı
	_add_invisible_boundary(blockers, Vector3(-55.0, 0.0, 54.0), Vector3(66.0, 6.0, 68.0))  # Güney-Batı ormanı
	_add_invisible_boundary(blockers, Vector3(55.0, 0.0, 54.0), Vector3(66.0, 6.0, 68.0))   # Güney-Doğu ormanı

	_add_invisible_boundary(blockers, Vector3(0.0, 0.0, -82.0), Vector3(48.0, 6.0, 4.0))    # Kuzey ucu
	_add_invisible_boundary(blockers, Vector3(0.0, 0.0, 45.0), Vector3(48.0, 6.0, 4.0))     # Güney ucu
	_add_invisible_boundary(blockers, Vector3(-80.0, 0.0, 0.0), Vector3(4.0, 6.0, 44.0))    # Batı ucu
	_add_invisible_boundary(blockers, Vector3(80.0, 0.0, 0.0), Vector3(4.0, 6.0, 44.0))     # Doğu ucu

	# Kuzey Boynuzlu Sunak Kapısı (Z = -22, Batı + Doğu tamamlanınca açılır!)
	_add_stone_wall(blockers, Vector3(-13.5, 0.0, -22.0), Vector3(17.0, 4.8, 2.2), moss_wall_mat, dark_iron_trim)
	_add_stone_wall(blockers, Vector3(13.5, 0.0, -22.0), Vector3(17.0, 4.8, 2.2), moss_wall_mat, dark_iron_trim)
	_altar_gate = LockedGate.new()
	_altar_gate.name = "AltarGate"
	_altar_gate.configure(10.0, "Kuzey Boynuzlu Sunak (← Batı & → Doğu Kollarını Tamamla)")
	geom.add_child(_altar_gate)
	_altar_gate.position = Vector3(0.0, 0.0, -22.0)

	# ==========================================================================
	# GÜNEY GİRİŞİ & MERKEZ HUB: GİZEMLİ KÖY SİSKÖY (X: -22..+22, Z: -20..+42)
	# ==========================================================================
	_add_arrival_portal_decor(geom, Vector3(0.0, 0.0, 41.0))
	_lyra_npc = _add_interactable(InteractableProp.PropType.NPC_SCOUT, "border_lyra", "İzci Lyra", Vector3(3.8, 0.0, 31.0), 2)
	_add_interactable(InteractableProp.PropType.LORE_STONE, "lore2_border", "Haritadan Silinen Köy", Vector3(-6.8, 0.0, 29.0), 2)

	# 4 Köşede Sisköy Ortaçağ Binaları (Batı/Doğu/Kuzey/Güney yolları tamamen açık!)
	_add_building_obstacle(blockers, INN_SCENE, Vector3(-15.5, 0.0, -13.5), Vector3.ONE * 2.1, 40.0, Vector3(8.2, 6.8, 8.2))
	_add_building_obstacle(blockers, BLACKSMITH_SCENE, Vector3(15.5, 0.0, -13.5), Vector3.ONE * 2.05, -42.0, Vector3(7.8, 6.2, 7.0))
	_add_building_obstacle(blockers, HOUSE_2, Vector3(-15.5, 0.0, 14.0), Vector3.ONE * 2.3, 125.0, Vector3(6.0, 6.2, 7.2))
	_add_building_obstacle(blockers, HOUSE_3, Vector3(15.5, 0.0, 14.0), Vector3.ONE * 2.5, -130.0, Vector3(5.4, 5.4, 5.6))

	# Ufuktaki çan kuleleri & Batı/Doğu çıkış kemerleri
	_place_glb(geom, BELL_TOWER, Vector3(-26.0, 0.0, -26.0), Vector3.ONE * 4.5, 20.0)
	_place_glb(geom, BELL_TOWER, Vector3(26.0, 0.0, -26.0), Vector3.ONE * 4.5, -20.0)
	_place_glb(geom, ARCH_SCENE, Vector3(-23.0, 0.0, 0.0), Vector3(2.2, 1.45, 1.6), 90.0)
	_place_glb(geom, ARCH_SCENE, Vector3(23.0, 0.0, 0.0), Vector3(2.2, 1.45, 1.6), 90.0)
	_add_direction_sign(geom, Vector3(-19.5, 0.0, -4.5), "← BATI: Örümcek Değirmeni", Color(0.48, 0.96, 0.72))
	_add_direction_sign(geom, Vector3(19.5, 0.0, -4.5), "DOĞU: Cadı Bataklığı →", Color(0.80, 0.48, 1.0))

	# Sisköy Merkez Meydanı (Ateş, Çardak, Kazan, Banklar, Fenerler, 3 Köy NPC'si)
	_place_glb(geom, BONFIRE_SCENE, Vector3(0.0, 0.0, 2.5), Vector3.ONE * 4.0, 0.0)
	_add_flicker_light(geom, Vector3(0.0, 1.9, 2.5), Color(1.0, 0.64, 0.24), 19.0)
	_place_glb(geom, GAZEBO_SCENE, Vector3(-7.4, 0.0, 4.5), Vector3.ONE * 3.0, 18.0)
	_place_glb(geom, CAULDRON_SCENE, Vector3(-5.2, 0.0, 4.2), Vector3.ONE * 3.6, 0.0)
	_place_glb(geom, BENCH_1, Vector3(-2.6, 0.0, 6.2), Vector3.ONE * 2.8, 26.0)
	_place_glb(geom, BENCH_1, Vector3(2.8, 0.0, 6.2), Vector3.ONE * 2.8, -26.0)
	_place_glb(geom, MARKET_STAND, Vector3(8.5, 0.0, 14.5), Vector3.ONE * 2.4, -30.0)
	_place_glb(geom, CART_SCENE, Vector3(-8.5, 0.0, 15.5), Vector3.ONE * 2.4, 34.0)
	_place_glb(geom, CANDELABRUM_SCENE, Vector3(-10.5, 0.0, -8.0), Vector3.ONE * 1.55, 0.0)
	_add_flicker_light(geom, Vector3(-10.5, 2.6, -8.0), Color(1.0, 0.68, 0.28), 14.0)
	_place_glb(geom, CANDELABRUM_SCENE, Vector3(10.5, 0.0, -8.0), Vector3.ONE * 1.55, 0.0)
	_add_flicker_light(geom, Vector3(10.5, 2.6, -8.0), Color(1.0, 0.50, 0.18), 14.0)

	_oren_npc = _add_interactable(InteractableProp.PropType.QUEST_NPC, "oren", "Yaşlı Muhtar Oren", Vector3(4.2, 0.0, 2.5), 2)
	_morwen_npc = _add_interactable(InteractableProp.PropType.NPC_SEER, "morwen", "Kâhin Morwen", Vector3(-4.6, 0.0, 2.0), 2)
	_torin_npc = _add_interactable(InteractableProp.PropType.NPC_BLACKSMITH, "torin", "Demirci Torin (Tüccar)", Vector3(10.5, 0.0, -6.5), 2)
	_add_interactable(InteractableProp.PropType.HEALING_WELL, "siskoy_well", "Sisköy Şifa Çeşmesi", Vector3(0.0, 0.0, 14.5), 2)
	_add_interactable(InteractableProp.PropType.LORE_STONE, "lore2_village", "Sisköy Yemini", Vector3(-7.8, 0.0, -10.5), 2)
	_add_interactable(InteractableProp.PropType.CHEST, "siskoy_chest", "Sisköy Sandığı", Vector3(8.5, 0.0, 10.5), 3)

	# ==========================================================================
	# ← BATI KOLU (X: -24..-78, Z: -20..+20): ÖRÜMCEK DEĞİRMENİ & OREN'İN DEFTERİ
	# ==========================================================================
	_scatter_ew_trees(geom, -76.0, -24.0, 13.5, 22.0, 22)
	_add_building_obstacle(blockers, MILL_SCENE, Vector3(-70.0, 0.0, -9.5), Vector3.ONE * 2.25, 45.0, Vector3(7.2, 9.5, 6.4))
	_add_building_obstacle(blockers, HOUSE_4, Vector3(-68.0, 0.0, 10.5), Vector3.ONE * 2.5, 135.0, Vector3(5.6, 4.5, 5.6))
	_place_glb(geom, LOG_MOSS, Vector3(-36.0, 0.0, 7.5), Vector3.ONE * 1.6, 30.0)
	_place_glb(geom, STUMP_MOSS, Vector3(-48.0, 0.0, -8.5), Vector3.ONE * 1.6, -20.0)
	_place_glb(geom, ROCK_MOSS_1, Vector3(-56.0, 0.0, -11.0), Vector3.ONE * 2.8, 40.0)
	_place_glb(geom, BONES_SCENE, Vector3(-52.0, 0.0, 6.5), Vector3.ONE * 1.3, 18.0)
	_place_glb(geom, CANDELABRUM_SCENE, Vector3(-42.0, 0.0, 6.5), Vector3.ONE * 1.5, 0.0)
	_add_flicker_light(geom, Vector3(-42.0, 2.7, 6.5), Color(0.45, 0.96, 0.72), 16.0)
	_add_moonlight_shaft(geom, Vector3(-64.0, 0.0, 0.0), Color(0.42, 0.90, 0.80, 0.065))

	_totem_west = _add_interactable(InteractableProp.PropType.MOON_TOTEM, "totem_west", "Batı Ay Işığı Totemi", Vector3(-69.0, 0.0, 0.0), 3)
	_add_interactable(InteractableProp.PropType.LORE_STONE, "lore2_woods", "Oren'in Kurban Defteri", Vector3(-59.0, 0.0, 8.5), 3)
	_add_interactable(InteractableProp.PropType.SHRINE_FRENZY, "shrine_frenzy", "Öfke Sunağı", Vector3(-44.0, 0.0, -8.5), 2)
	_add_interactable(InteractableProp.PropType.CHEST, "west_mill_chest", "Değirmen Sandığı", Vector3(-62.0, 0.0, -11.5), 3)
	_add_breakable_cluster(Vector3(-34.0, 0.0, -5.5), 2)
	_add_breakable_cluster(Vector3(-58.0, 0.0, 4.5), 2)

	# ==========================================================================
	# → DOĞU KOLU (X: +24..+78, Z: -20..+20): FISILDAYAN SÖĞÜT BATAKLIĞI & VESPERA
	# ==========================================================================
	_scatter_ew_trees(geom, 24.0, 76.0, 13.5, 22.0, 22)
	for sw: Array in [
		[WILLOW_1, Vector3(36.0, 0.0, -9.5), 3.3, 25.0],
		[WILLOW_DEAD_1, Vector3(48.0, 0.0, 10.5), 3.2, -35.0],
		[WILLOW_DEAD_2, Vector3(60.0, 0.0, -11.0), 3.4, 80.0],
		[WILLOW_1, Vector3(72.0, 0.0, 9.5), 3.5, 140.0],
		[CAULDRON_SCENE, Vector3(61.0, 0.0, -4.5), 3.8, 0.0],
		[CAULDRON_SCENE, Vector3(61.0, 0.0, 4.5), 3.8, 45.0],
		[SKULL_SCENE, Vector3(42.0, 0.0, -6.5), 1.4, -20.0],
	]:
		_place_glb(geom, sw[0] as PackedScene, sw[1] as Vector3, Vector3.ONE * float(sw[2]), float(sw[3]))

	_add_flicker_light(geom, Vector3(65.0, 3.2, 0.0), Color(0.76, 0.36, 1.0), 19.0)
	_add_moonlight_shaft(geom, Vector3(65.0, 0.0, 0.0), Color(0.62, 0.42, 0.98, 0.065))

	_totem_east = _add_interactable(InteractableProp.PropType.MOON_TOTEM, "totem_east", "Doğu Ay Işığı Totemi", Vector3(73.0, 0.0, 0.0), 3)
	_add_interactable(InteractableProp.PropType.LORE_STONE, "lore2_sylvarok", "Sylvarok'un Öfkesi", Vector3(54.0, 0.0, -9.5), 3)
	_add_interactable(InteractableProp.PropType.SHRINE_GREED, "shrine_greed", "Servet Sunağı", Vector3(43.0, 0.0, 9.0), 3)
	_add_interactable(InteractableProp.PropType.CHEST, "swamp_chest", "Bataklık Hazinesi", Vector3(68.0, 0.0, 11.5), 3)
	_add_breakable_cluster(Vector3(35.0, 0.0, 6.0), 3)

	# ==========================================================================
	# ↑ KUZEY KOLU (X: -22..+22, Z: -24..-80): KADİM BOYNUZLU SUNAK (SYLVAROK!)
	# ==========================================================================
	_scatter_ns_trees(geom, -78.0, -24.0, 16.5, 24.5, 24)
	_scatter_ns_trees(geom, 24.0, 42.0, 13.5, 21.5, 8)
	var altar_cols: Array[Vector3] = [
		Vector3(-12.0, 0.0, -50.0), Vector3(12.0, 0.0, -50.0),
		Vector3(-14.5, 0.0, -62.0), Vector3(14.5, 0.0, -62.0),
		Vector3(-11.0, 0.0, -73.0), Vector3(11.0, 0.0, -73.0),
	]
	for i: int in altar_cols.size():
		var ac: Vector3 = altar_cols[i]
		_add_sculpted_column_obstacle(blockers, ac)
		_place_glb(geom, CANDELABRUM_SCENE, ac + Vector3(0.0, 0.0, 1.8), Vector3.ONE * 1.65, 0.0)
		if i in [0, 1, 4, 5]:
			_add_flicker_light(geom, ac + Vector3(0.0, 3.0, 1.8), Color(0.28, 0.96, 0.72), 18.0)

	_place_glb(geom, ARCH_SCENE, Vector3(0.0, 0.0, -78.5), Vector3(3.4, 2.3, 2.2), 0.0)
	_add_moonlight_shaft(geom, Vector3(0.0, 0.0, -62.0), Color(0.32, 0.98, 0.76, 0.07))

	_add_interactable(InteractableProp.PropType.HEALING_WELL, "druid_well", "Orman Şifa Çeşmesi", Vector3(10.0, 0.0, -33.0), 3)
	_add_interactable(InteractableProp.PropType.SHRINE_PROTECTION, "shrine_protection", "Koruma Sunağı", Vector3(-10.0, 0.0, -33.0), 3)
	_add_breakable_cluster(Vector3(-8.5, 0.0, -40.0), 3)


# ==============================================================================
# 3 KOLLU DÜŞMAN YERLEŞİMİ
# ==============================================================================

func _populate_radial_monsters() -> void:
	# ← BATI KOLU: Örümcek Değirmeni
	_spawn_pack("west_woods", Vector3(-36.0, 0.0, 0.0), ["spider", "spider", "spider"], 2, false)
	_spawn_pack("west_woods", Vector3(-50.0, 0.0, -2.0), ["stalker", "runner", "runner", "spider"], 2, false)
	_spawn_pack("west_woods", Vector3(-62.0, 0.0, 1.5), ["spider", "ranged"], 3, false)
	_spawn_monster("west_woods", Vector3(-65.0, 0.0, 0.0), "golem", 2, true, "Değirmen Kök Bekçisi")

	# → DOĞU KOLU: Cadı Bataklığı + Sis Cadısı Vespera (seçime kadar saldırmaz!)
	_spawn_pack("east_swamp", Vector3(36.0, 0.0, 0.0), ["stalker", "stalker", "ranged"], 2, false)
	_spawn_pack("east_swamp", Vector3(48.0, 0.0, -1.5), ["spider", "ranged", "runner"], 3, false)
	_vespera_enemy = _spawn_monster("vespera", Vector3(66.0, 0.0, 0.0), "miniboss_witch", 3, false, "Sis Cadısı Vespera")
	_vespera_enemy.aggro_range = 0.01 # Seçim diyaloğuna kadar bekle!

	# ↑ KUZEY KOLU: Kadim Boynuzlu Sunak Muhafızları & Son Boss Sylvarok
	_spawn_pack("north_altar", Vector3(0.0, 0.0, -36.0), ["stalker", "spider", "ranged"], 3, false)
	_spawn_monster("north_altar", Vector3(0.0, 0.0, -42.0), "golem", 3, true, "Kadim Kök Şövalyesi")
	_boss_enemy = _spawn_monster("altar", Vector3(0.0, 0.0, -64.0), "forest_boss", 3, false, "Orman Efendisi Sylvarok")
	_boss_enemy.boss_summon_requested.connect(_on_forest_boss_summon)


func _spawn_pack(zone_tag: String, center: Vector3, types: Array[String], tier: int, elite_first: bool) -> void:
	for i: int in types.size():
		var ang: float = TAU * float(i) / float(maxi(types.size(), 1))
		var r: float = 0.0 if i == 0 and types.size() == 1 else 2.4
		var pos := Vector3(center.x + cos(ang) * r, 0.0, center.z + sin(ang) * r)
		_spawn_monster(zone_tag, pos, types[i], tier, elite_first and i == 0, "")


func _spawn_monster(zone_tag: String, pos: Vector3, archetype_id: String, tier: int, is_elite: bool, custom_name: String) -> Enemy:
	var enemy: Enemy = ENEMY_SCENE.instantiate() as Enemy
	var arch: EnemyArchetype = EnemyArchetype.create(archetype_id, tier)
	if not custom_name.is_empty():
		arch.display_name = custom_name
	if is_elite:
		arch.max_health = roundi(float(arch.max_health) * 1.65)
		arch.damage = roundi(float(arch.damage) * 1.3)
		arch.gold_reward *= 3
		arch.xp_reward *= 2

	enemy.configure_archetype(arch)
	enemy.zone_tag = zone_tag
	enemy.is_elite = is_elite
	enemy.aggro_range = 18.5 if arch.is_boss else (16.5 if arch.is_miniboss else 14.5)
	enemy.killed.connect(_on_monster_killed)
	enemies_container.add_child(enemy)
	enemy.global_position = pos
	return enemy


func _on_forest_boss_summon(origin: Vector3) -> void:
	if not multiplayer.is_server():
		return
	AudioManager.play_combat("slam", origin)
	var summon_types: Array[String] = ["spider", "runner", "stalker"]
	for i: int in 3:
		var ang: float = TAU * float(i) / 3.0
		var pos := Vector3(origin.x + cos(ang) * 5.0, 0.0, origin.z + sin(ang) * 5.0)
		var m: Enemy = _spawn_monster("altar", pos, summon_types[i], 3, false, "")
		m.wake_up()
		VfxHelper.spawn_ring(enemies_container, pos, 1.6, Color(0.28, 0.98, 0.72), 0.5)


func _on_monster_killed(enemy: Enemy, gold_reward: int, xp_reward: int) -> void:
	if not multiplayer.is_server():
		return

	var major_kill: bool = enemy.is_boss or enemy.is_miniboss
	if major_kill:
		AudioManager.play_sfx("victory_sting", -2.0)
	else:
		AudioManager.play_combat("minion_die", enemy.global_position)
	if player != null and is_instance_valid(player) and not player.health.is_dead():
		player.add_rewards(0, xp_reward)
		player.register_kill(enemy.global_position)

	var pos: Vector3 = enemy.global_position
	var tier: int = 3 if (enemy.is_boss or enemy.is_miniboss or enemy.zone_tag in ["east_swamp", "north_altar", "altar"]) else 2

	if enemy.is_boss:
		AudioManager.play_music("dread")
		LootDrop.spawn_equipment(self, pos, LootItem.roll_item(3, LootItem.Rarity.LEGENDARY))
		LootDrop.spawn_equipment(self, pos, LootItem.roll_item(3, LootItem.Rarity.LEGENDARY))
		LootDrop.spawn_equipment(self, pos, LootItem.roll_item(3, LootItem.Rarity.RARE))
		for i: int in 4:
			LootDrop.spawn_gold(self, pos, 75)
	elif enemy.is_miniboss:
		if enemy.zone_tag == "vespera" and _totem_east != null and not _totem_east.is_used:
			_totem_east.interact(player)
		LootDrop.spawn_equipment(self, pos, LootItem.roll_item(3, LootItem.Rarity.LEGENDARY))
		LootDrop.spawn_equipment(self, pos, LootItem.roll_item(3, LootItem.Rarity.RARE))
		LootDrop.spawn_gold(self, pos, gold_reward)
		LootDrop.spawn_potion(self, pos)
	elif enemy.is_elite:
		LootDrop.spawn_equipment(self, pos, LootItem.roll_item(tier, LootItem.Rarity.RARE))
		LootDrop.spawn_gold(self, pos, gold_reward)
		LootDrop.spawn_potion(self, pos)
	else:
		if randf() < 0.74:
			LootDrop.spawn_gold(self, pos, gold_reward)
		if randf() < 0.25:
			LootDrop.spawn_potion(self, pos)
		if randf() < 0.30:
			LootDrop.spawn_equipment(self, pos, LootItem.roll_item(tier))

	quest_manager.on_enemy_killed(enemy.zone_tag, enemy.is_boss, player, enemy.is_miniboss)


# ==============================================================================
# YARDIMCILAR
# ==============================================================================

func _scatter_ns_trees(parent: Node3D, z_min: float, z_max: float, x_inner: float, x_outer: float, count_per_side: int) -> void:
	var tree_pool: Array[PackedScene] = [PINE_1, PINE_2, PINE_3, WILLOW_1, WILLOW_DEAD_1, PINE_2, OAK_DEAD_1]
	var step_z: float = (z_max - z_min) / float(maxi(count_per_side, 1))
	for i: int in count_per_side:
		var z_base: float = z_min + float(i) * step_z
		for side: float in [-1.0, 1.0]:
			var h1: float = fposmod(sin(float(i) * 12.9898 + side * 78.233 + z_min) * 43758.5453, 1.0)
			var h2: float = fposmod(sin(float(i) * 39.346 + side * 11.135 + z_max) * 24634.6345, 1.0)
			var tx: float = side * lerpf(x_inner, x_outer, h1)
			var tz: float = z_base + (h2 - 0.5) * step_z * 0.65
			var sc_idx: int = int(floor(h1 * float(tree_pool.size()))) % tree_pool.size()
			_place_glb(parent, tree_pool[sc_idx], Vector3(tx, 0.0, tz), Vector3.ONE * lerpf(2.6, 3.6, h2), h1 * 360.0)


func _scatter_ew_trees(parent: Node3D, x_min: float, x_max: float, z_inner: float, z_outer: float, count_per_side: int) -> void:
	var tree_pool: Array[PackedScene] = [PINE_1, PINE_2, WILLOW_1, WILLOW_DEAD_1, PINE_3, OAK_DEAD_1]
	var step_x: float = (x_max - x_min) / float(maxi(count_per_side, 1))
	for i: int in count_per_side:
		var x_base: float = x_min + float(i) * step_x
		for side: float in [-1.0, 1.0]:
			var h1: float = fposmod(sin(float(i) * 17.31 + side * 53.7 + x_min) * 43758.5453, 1.0)
			var h2: float = fposmod(sin(float(i) * 29.17 + side * 19.3 + x_max) * 24634.6345, 1.0)
			var tx: float = x_base + (h2 - 0.5) * step_x * 0.65
			var tz: float = side * lerpf(z_inner, z_outer, h1)
			var sc_idx: int = int(floor(h1 * float(tree_pool.size()))) % tree_pool.size()
			_place_glb(parent, tree_pool[sc_idx], Vector3(tx, 0.0, tz), Vector3.ONE * lerpf(2.6, 3.6, h2), h1 * 360.0)


func _add_direction_sign(parent: Node3D, pos: Vector3, text: String, col: Color) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.modulate = col
	lbl.outline_modulate = Color(0.03, 0.02, 0.04, 0.95)
	lbl.outline_size = 9
	lbl.font_size = 30
	lbl.pixel_size = 0.009
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.position = pos + Vector3(0.0, 3.2, 0.0)
	parent.add_child(lbl)


func _add_arrival_portal_decor(parent: Node3D, pos: Vector3) -> void:
	_place_glb(parent, ARCH_SCENE, pos, Vector3(1.55, 1.35, 1.35), 0.0)
	var vortex := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(4.2, 4.2)
	plane.orientation = PlaneMesh.FACE_Z
	var pmat := ShaderMaterial.new()
	pmat.shader = PORTAL_SHADER
	pmat.set_shader_parameter("core_color", Color(0.24, 0.98, 0.72, 1.0))
	pmat.set_shader_parameter("rim_color", Color(0.45, 0.16, 0.88, 1.0))
	vortex.mesh = plane
	vortex.material_override = pmat
	vortex.position = pos + Vector3(0.0, 2.4, 0.15)
	vortex.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(vortex)

	var light := OmniLight3D.new()
	light.light_color = Color(0.28, 0.96, 0.74)
	light.light_energy = 3.2
	light.omni_range = 13.0
	light.position = pos + Vector3(0.0, 2.5, -1.2)
	parent.add_child(light)


func _place_glb(parent: Node3D, sc: PackedScene, pos: Vector3, sc_vec: Vector3, yaw_deg: float) -> Node3D:
	var inst := sc.instantiate() as Node3D
	inst.position = pos
	inst.scale = sc_vec
	inst.rotation_degrees.y = yaw_deg
	parent.add_child(inst)
	return inst


func _add_building_obstacle(parent: Node3D, sc: PackedScene, pos: Vector3, sc_vec: Vector3, yaw_deg: float, col_size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation_degrees.y = yaw_deg
	parent.add_child(body)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = col_size
	col.shape = shape
	col.position = Vector3(0.0, col_size.y * 0.5, 0.0)
	body.add_child(col)

	var inst := sc.instantiate() as Node3D
	inst.scale = sc_vec
	body.add_child(inst)


func _add_interactable(p_type: InteractableProp.PropType, p_id: String, p_title: String, pos: Vector3, tier: int) -> InteractableProp:
	var prop := InteractableProp.new()
	prop.name = p_id
	prop.configure(p_type, p_id, p_title, tier)
	prop.interacted.connect(_on_prop_interacted)
	props_container.add_child(prop)
	prop.global_position = pos
	return prop


func _add_breakable_cluster(center: Vector3, tier: int) -> void:
	var offsets: Array[Vector3] = [Vector3.ZERO, Vector3(0.95, 0.0, 0.45), Vector3(-0.65, 0.0, 0.85)]
	for i: int in offsets.size():
		var bp := BreakableProp.new()
		bp.configure(BreakableProp.Kind.CRATE if i == 1 else BreakableProp.Kind.BARREL, tier)
		props_container.add_child(bp)
		bp.global_position = center + offsets[i]


func _add_invisible_boundary(parent: Node3D, pos: Vector3, sz: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = Vector3(pos.x, sz.y * 0.5, pos.z)
	parent.add_child(body)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = sz
	col.shape = shape
	body.add_child(col)


func _add_stone_wall(parent: Node3D, pos: Vector3, sz: Vector3, wall_mat: Material, trim_mat: Material) -> void:
	var body := StaticBody3D.new()
	body.position = Vector3(pos.x, sz.y * 0.5, pos.z)
	parent.add_child(body)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = sz
	col.shape = shape
	body.add_child(col)

	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = sz
	mi.mesh = box
	mi.material_override = wall_mat
	body.add_child(mi)

	var cap := MeshInstance3D.new()
	var c_box := BoxMesh.new()
	c_box.size = Vector3(sz.x + 0.28, 0.28, sz.z + 0.28)
	cap.mesh = c_box
	cap.material_override = trim_mat
	cap.position = Vector3(0.0, sz.y * 0.5 + 0.14, 0.0)
	body.add_child(cap)


func _add_sculpted_column_obstacle(parent: Node3D, pos: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	parent.add_child(body)

	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 1.25
	shape.height = 5.8
	col.shape = shape
	col.position = Vector3(0.0, 2.9, 0.0)
	body.add_child(col)

	var col_inst: Node3D = COLUMN_SCENE.instantiate() as Node3D
	col_inst.scale = Vector3(1.18, 1.22, 1.18)
	body.add_child(col_inst)


func _add_flicker_light(parent: Node3D, pos: Vector3, col: Color, light_range: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = col
	light.light_energy = 2.6
	light.omni_range = light_range
	light.position = pos
	parent.add_child(light)
	_flicker_lights.append(light)


func _add_moonlight_shaft(parent: Node3D, pos: Vector3, shaft_color: Color) -> void:
	var shaft := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.4
	cyl.bottom_radius = 3.4
	cyl.height = 14.5
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_color = shaft_color
	cyl.material = mat
	shaft.mesh = cyl
	shaft.position = Vector3(pos.x, 6.8, pos.z)
	shaft.rotation_degrees = Vector3(18.0, 0.0, -14.0)
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(shaft)


func _build_firefly_particles() -> void:
	var flies := GPUParticles3D.new()
	flies.name = "ForestFireflies"
	flies.amount = 240
	flies.lifetime = 7.5
	flies.preprocess = 3.5
	flies.visibility_aabb = AABB(Vector3(-85, -2, -85), Vector3(170, 14, 170))

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(76.0, 3.0, 76.0)
	pm.direction = Vector3(0.0, 0.35, 0.0)
	pm.spread = 120.0
	pm.initial_velocity_min = 0.25
	pm.initial_velocity_max = 0.75
	pm.gravity = Vector3(0.0, 0.04, 0.0)
	pm.scale_min = 0.07
	pm.scale_max = 0.16
	flies.process_material = pm

	var orb := SphereMesh.new()
	orb.radius = 0.45
	orb.height = 0.9
	orb.radial_segments = 5
	orb.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(0.55, 1.0, 0.72, 0.85)
	orb.material = mat
	flies.draw_pass_1 = orb
	flies.position = Vector3(0.0, 2.8, 0.0)
	add_child(flies)


func _build_navigation() -> void:
	nav_region = NavigationRegion3D.new()
	nav_region.name = "NavigationRegion3D"
	var nav_mesh := NavigationMesh.new()
	nav_mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav_mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	nav_mesh.geometry_source_group_name = &"navigation_source"
	nav_mesh.agent_height = 2.0
	nav_mesh.agent_radius = 0.5
	nav_mesh.agent_max_climb = 0.25
	nav_region.navigation_mesh = nav_mesh
	add_child(nav_region)
	nav_region.bake_navigation_mesh(false)
