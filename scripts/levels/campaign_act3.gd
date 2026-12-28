class_name CampaignAct3
extends Node3D
## Bölüm III ("Kül Dağı'nın Zirvesi — S-Kıvrımlı Volkanik Uçurum & Lav Köprüleri!"):
##   1. Güney-Batı Kampı (-46, 50) -> → DOĞUYA Lav Köprüsü 1 (0, 49)
##   2. Doğu Obsidyen Kalesi (+47, 26) -> Ara Boss Alev Başkomutanı Ignis (+48, 4)
##   3. ← BATIYA Üst Lav Köprüsü 2 (0, -2) -> Batı Tutulma Zirvesi (-47, -23) & Kâhin Morwen / Tutulma Aynası Seçimi!
##   4. → DOĞUYA Krater Köprüsü 3 (-19, -48) -> Volkanik Krater Tahtı (+18, -56) & Final Boss Solarius!

const PEAK_GROUND_SHADER: Shader = preload("res://scenes/shaders/ashen_peak_ground.gdshader")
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

const ARCH_SCENE: PackedScene = preload("res://assets/models/dungeon/Arch.glb")
const COLUMN_SCENE: PackedScene = preload("res://assets/models/dungeon/Column.glb")
const COLUMN_BROKEN: PackedScene = preload("res://assets/models/dungeon/Column_Broken.glb")
const COLUMN_BROKEN2: PackedScene = preload("res://assets/models/dungeon/Column_Broken2.glb")
const BANNER_WALL: PackedScene = preload("res://assets/models/dungeon/Banner_wall.glb")
const STATUE_HORSE: PackedScene = preload("res://assets/models/dungeon/Statue_Horse.glb")
const BELL_TOWER: PackedScene = preload("res://assets/models/dungeon/Bell_Tower.glb")
const BLACKSMITH_SCENE: PackedScene = preload("res://assets/models/village/Blacksmith.glb")
const BONFIRE_SCENE: PackedScene = preload("res://assets/models/props/Bonfire_Lit.glb")
const CART_SCENE: PackedScene = preload("res://assets/models/props/Cart.glb")
const BARREL_SCENE: PackedScene = preload("res://assets/models/props/Barrel.glb")
const CANDELABRUM_SCENE: PackedScene = preload("res://assets/models/props/Candelabrum_tall.glb")
const ROCK_1: PackedScene = preload("res://assets/models/props/Rock1.glb")
const ROCK_2: PackedScene = preload("res://assets/models/props/Rock2.glb")
const ROCK_3: PackedScene = preload("res://assets/models/props/Rock3.glb")
const SKULL_SCENE: PackedScene = preload("res://assets/models/props/Skull.glb")
const BONES_SCENE: PackedScene = preload("res://assets/models/props/Bones.glb")

@onready var player: Player = $Player
@onready var camera_rig: TopDownCamera = $TopDownCamera

var nav_region: NavigationRegion3D
var enemies_container: Node3D
var props_container: Node3D
var quest_manager: QuestManagerAct3
var diablo_hud: DiabloHud

var _lyra_npc: InteractableProp
var _korvus_npc: InteractableProp
var _morwen_npc: InteractableProp
var _eclipse_mirror: InteractableProp
var _switchback_gate: LockedGate
var _throne_gate: LockedGate
var _ignis_enemy: Enemy
var _boss_enemy: Enemy

var _ignis_intro_shown: bool = false
var _boss_intro_shown: bool = false
var _zone_banner_flags: Dictionary = {}
var _flicker_lights: Array[OmniLight3D] = []
var _time: float = 0.0


func _ready() -> void:
	var pause_menu: Node = PAUSE_MENU_SCENE.instantiate()
	add_child(pause_menu)
	# İlk çocuk: Esc'i açık ekranlar ve yetenek hedefleme önce görsün.
	move_child(pause_menu, 0)
	_build_volcanic_environment()
	_build_scurve_volcanic_world()
	_build_ember_particles()
	_build_navigation()

	enemies_container = Node3D.new()
	enemies_container.name = "Enemies"
	add_child(enemies_container)

	quest_manager = QuestManagerAct3.new()
	quest_manager.name = "QuestManagerAct3"
	add_child(quest_manager)
	quest_manager.gate_unlock_requested.connect(_on_gate_unlock_requested)

	player.global_position = Vector3(-48.0, 0.0, 56.0)
	# Yürüme hedefi eski yerde kalmasın, yoksa kahraman kendiliğinden yürür (issue #104).
	player.sync_navigation_after_dash(player.global_position)
	player.controls_locked = true
	player.legendary_picked_up.connect(quest_manager.on_legendary_found)

	if camera_rig != null:
		camera_rig.enable_diablo_follow_mode(Vector2(-70.0, -80.0), Vector2(68.0, 70.0))
		camera_rig.global_position = player.global_position

	_populate_volcanic_monsters()

	diablo_hud = DiabloHud.new()
	diablo_hud.name = "DiabloHud"
	add_child(diablo_hud)
	diablo_hud.bind(player, quest_manager)
	diablo_hud.hero_confirmed.connect(_on_hero_confirmed)
	diablo_hud.chapter_hero_confirmed.connect(_on_chapter_hero_confirmed)
	diablo_hud.story_intro_finished.connect(_on_story_intro_finished)
	diablo_hud.dialogue_choice_selected.connect(_on_story_choice)
	diablo_hud.next_act_requested.connect(_on_restart_campaign_requested)

	if CampaignState.has_saved_hero:
		diablo_hud.configure_act(3, true)
		CampaignState.apply_to_player(player)
		player.controls_locked = true
		AudioManager.play_music("dread")
		quest_manager.start_campaign()
		diablo_hud.show_story_intro(3)
	else:
		diablo_hud.configure_act(3, false)


func _process(delta: float) -> void:
	_time += delta
	for i: int in _flicker_lights.size():
		var l: OmniLight3D = _flicker_lights[i]
		if is_instance_valid(l):
			l.light_energy = 3.0 + sin(_time * 7.8 + float(i) * 1.9) * 0.5 + sin(_time * 15.2 + float(i)) * 0.22

	if player == null or not is_instance_valid(player) or player.controls_locked:
		return

	var px: float = player.global_position.x
	var pz: float = player.global_position.z

	# Doğu Lav Köprüsü geçişi
	if not _zone_banner_flags.has("bridge1") and px > -22.0 and pz > 35.0:
		_zone_banner_flags["bridge1"] = true
		quest_manager.announcement_requested.emit("DOĞU LAV KÖPRÜSÜ →", "Magma Nehrini Aş ve Obsidyen Kale'ye Ulaş", Color(1.0, 0.48, 0.14))

	# Doğu Kalesi & Ara Boss Ignis karşılaşması!
	if not _ignis_intro_shown and px > 30.0 and pz < 22.0 and is_instance_valid(_ignis_enemy) and not _ignis_enemy.health.is_dead():
		_ignis_intro_shown = true
		_ignis_enemy.wake_up()
		diablo_hud.bind_boss(_ignis_enemy, "ALEV BAŞKOMUTANI IGNIS", "Doğu Obsidyen Kalesi")
		quest_manager.announcement_requested.emit("ARA BOSS: ALEV BAŞKOMUTANI IGNIS", "Doğu Kalesi'nin Alev Muhafızı", Color(1.0, 0.52, 0.12))
		quest_manager.dialogue_requested.emit(
			"Alev Başkomutanı Ignis",
			"Doğu Obsidyen Kalesi",
			"\"Lav Köprüsü'nden sağ geçtin demek! Ama ← Batı Tutulma Zirvesi'ne giden üst geçit benim kılıcımla mühürlü!\"",
			Color(1.0, 0.54, 0.14)
		)

	# Batı Tutulma Zirvesi girişi
	if not _zone_banner_flags.has("west_peak") and px < -28.0 and pz < 12.0:
		_zone_banner_flags["west_peak"] = true
		quest_manager.announcement_requested.emit("BATI TUTULMA ZİRVESİ", "Kâhin Morwen ve Tutulma Aynası'yla Yüzleş", Color(0.84, 0.62, 1.0))
		quest_manager.dialogue_requested.emit(
			"Kâhin Morwen",
			"Tutulma Zirvesi",
			"\"Ignis'i aşıp buraya ulaştın! Tutulma Aynası hemen önümde parlıyor — yanıma gel ve Güneş'in kaderini belirle!\"",
			Color(0.84, 0.62, 1.0)
		)

	# Kuzey-Doğu Krater Tahtı — Final Boss Solarius!
	if not _boss_intro_shown and px > -8.0 and pz < -34.0 and is_instance_valid(_boss_enemy) and not _boss_enemy.health.is_dead():
		_boss_intro_shown = true
		_boss_enemy.wake_up()
		AudioManager.play_music("boss")
		diablo_hud.bind_boss(_boss_enemy, "GÜNEŞ TANRISI SOLARIUS", "Şiddetli Güneş'in Efendisi")
		quest_manager.announcement_requested.emit("GÜNEŞ TANRISI SOLARIUS", "Şiddetli Güneş'in Efendisi", Color(1.0, 0.76, 0.16))


func _on_hero_confirmed(hero_id: String) -> void:
	CampaignState.prepare_act3_starter(hero_id)
	CampaignState.apply_to_player(player)
	player.controls_locked = true
	AudioManager.play_music("dread")
	quest_manager.start_campaign()
	diablo_hud.show_story_intro(3)


func _on_story_intro_finished(accepted_quest: bool) -> void:
	player.controls_locked = false
	VfxHelper.spawn_pillar(self, player.global_position, 2.4, Color(1.0, 0.56, 0.14), 0.75)
	if accepted_quest:
		if _lyra_npc != null:
			_lyra_npc.set_quest_marker_visible(false)
		quest_manager.accept_opening_quest(player)
		VfxHelper.spawn_beam(self, player.global_position + Vector3.UP * 0.9, Vector3(-24.0, 1.4, 49.0), 0.34, Color(1.0, 0.62, 0.16), 1.4)


func _on_story_choice(choice_id: String) -> void:
	if choice_id == "solar_heir" or choice_id == "dawn_bringer":
		quest_manager.on_mirror_choice_resolved(choice_id, player)
		if _eclipse_mirror != null and not _eclipse_mirror.is_used:
			_eclipse_mirror.interact(player)
		if _morwen_npc != null:
			_morwen_npc.set_quest_marker_visible(false)
		VfxHelper.spawn_pillar(self, player.global_position, 3.0, Color(1.0, 0.66, 0.14) if choice_id == "solar_heir" else Color(0.55, 0.94, 1.0), 0.9)


func _on_chapter_hero_confirmed(act_number: int, hero_id: String) -> void:
	if act_number == 3:
		return
	if act_number == 2:
		CampaignState.prepare_act2_starter(hero_id)
	var menu := get_tree().current_scene as MainMenu
	if menu != null:
		menu.call_deferred("transition_to_act", act_number)


func _on_restart_campaign_requested() -> void:
	var menu := get_tree().current_scene as MainMenu
	if menu != null:
		menu.call_deferred("transition_to_act", 1)


func _on_gate_unlock_requested(gate_id: String) -> void:
	if gate_id == "switchback_gate" and _switchback_gate != null:
		_switchback_gate.open_gate()
	elif gate_id == "throne_gate" and _throne_gate != null:
		_throne_gate.open_gate()


func _on_prop_interacted(prop: InteractableProp, interacting_player: Player) -> void:
	match prop.prop_id:
		"peak_lyra":
			prop.set_quest_marker_visible(false)
			quest_manager.on_talked_to_peak_lyra(interacting_player)
		"korvus":
			prop.set_quest_marker_visible(false)
			quest_manager.on_talked_to_korvus(interacting_player)
			diablo_hud.open_shop("Demirci Korvus'un Kül Ocağı — Zirve öncesi son güçlendirme!")
		"outpost_morwen":
			if not quest_manager.mirror_choice_made:
				quest_manager.on_eclipse_mirror_reached()
			else:
				quest_manager.dialogue_requested.emit(
					"Kâhin Morwen",
					"Tutulma Zirvesi",
					"\"Seçimini yaptın! → Kuzey-Doğu Krater Köprüsü açık — Güneş Tanrısı Solarius tahtında seni bekliyor!\"",
					Color(0.84, 0.62, 1.0)
				)
		"eclipse_mirror":
			if not quest_manager.mirror_choice_made:
				quest_manager.on_eclipse_mirror_reached()
		_:
			if prop.prop_type == InteractableProp.PropType.LORE_STONE:
				quest_manager.on_lore_read(prop.prop_id, interacting_player)


# ==============================================================================
# VOLKANİK KÜL DAĞI ATMOSFERİ
# ==============================================================================

func _build_volcanic_environment() -> void:
	var eclipse_sun := DirectionalLight3D.new()
	eclipse_sun.name = "ViolentSunLight"
	eclipse_sun.light_color = Color(1.0, 0.56, 0.28)
	eclipse_sun.light_energy = 0.85
	eclipse_sun.shadow_enabled = true
	eclipse_sun.shadow_blur = 1.6
	eclipse_sun.rotation_degrees = Vector3(-52.0, -24.0, 0.0)
	add_child(eclipse_sun)

	var obsidian_rim := DirectionalLight3D.new()
	obsidian_rim.name = "VolcanicRim"
	obsidian_rim.light_color = Color(0.95, 0.28, 0.14)
	obsidian_rim.light_energy = 0.52
	obsidian_rim.shadow_enabled = false
	obsidian_rim.rotation_degrees = Vector3(-24.0, 152.0, 0.0)
	add_child(obsidian_rim)

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.06, 0.02, 0.03)
	sky_mat.sky_horizon_color = Color(0.42, 0.12, 0.05)
	sky_mat.ground_bottom_color = Color(0.04, 0.015, 0.015)
	sky_mat.ground_horizon_color = Color(0.24, 0.07, 0.03)

	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.14
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.28, 0.14, 0.12)
	env.ambient_light_energy = 0.50
	env.fog_enabled = true
	env.fog_light_color = Color(0.11, 0.04, 0.03)
	env.fog_density = 0.010
	env.glow_enabled = true
	env.glow_intensity = 0.78
	env.glow_bloom = 0.20
	env.glow_hdr_threshold = 0.96

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)


# ==============================================================================
# S-KIVRIMLI VOLKANİK ADALAR & LAV KÖPRÜLERİ HARİTASI (172m × 180m)
# ==============================================================================

func _build_scurve_volcanic_world() -> void:
	var geom := Node3D.new()
	geom.name = "VolcanicGeometry"
	add_child(geom)

	props_container = Node3D.new()
	props_container.name = "Interactables"
	add_child(props_container)

	# 1. Geniş magma + 4 obsidyen ada zemini
	var floor_body := StaticBody3D.new()
	floor_body.name = "AshenPeakGround"
	floor_body.add_to_group("navigation_source")
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	geom.add_child(floor_body)

	var f_col := CollisionShape3D.new()
	var f_shape := BoxShape3D.new()
	f_shape.size = Vector3(172.0, 1.0, 180.0)
	f_col.shape = f_shape
	floor_body.add_child(f_col)

	var ground_mat := ShaderMaterial.new()
	ground_mat.shader = PEAK_GROUND_SHADER
	ground_mat.set_shader_parameter("cobble_albedo", COBBLE_DIFF)
	ground_mat.set_shader_parameter("cobble_normal", COBBLE_NOR)
	ground_mat.set_shader_parameter("cobble_rough", COBBLE_ROUGH)
	ground_mat.set_shader_parameter("moss_albedo", MOSS_DIFF)
	ground_mat.set_shader_parameter("moss_normal", MOSS_NOR)
	ground_mat.set_shader_parameter("moss_rough", MOSS_ROUGH)

	var f_mesh := MeshInstance3D.new()
	var f_box := BoxMesh.new()
	f_box.size = Vector3(172.0, 1.0, 180.0)
	f_mesh.mesh = f_box
	f_mesh.material_override = ground_mat
	floor_body.add_child(f_mesh)

	var obsidian_wall_mat := StandardMaterial3D.new()
	obsidian_wall_mat.albedo_texture = WALL_DIFF
	obsidian_wall_mat.albedo_color = Color(0.24, 0.18, 0.20)
	obsidian_wall_mat.normal_enabled = true
	obsidian_wall_mat.normal_texture = WALL_NOR
	obsidian_wall_mat.normal_scale = 1.5
	obsidian_wall_mat.roughness_texture = WALL_ROUGH
	obsidian_wall_mat.uv1_triplanar = true
	obsidian_wall_mat.uv1_scale = Vector3(0.18, 0.18, 0.18)
	var molten_trim := StylizedRig.make_unit_material(Color(0.76, 0.46, 0.14), Color(1.0, 0.80, 0.30), 0.72, 0.28, Color(0.95, 0.38, 0.08), 0.45)

	var blockers := Node3D.new()
	blockers.name = "LavaChasmBoundaries"
	blockers.add_to_group("navigation_source")
	geom.add_child(blockers)

	# --- LAV NEHRİ ÇARPIŞTIRICILARI (Oyuncu lavların içine düşmez, S-kıvrım adalarda kalır!) ---
	_add_invisible_boundary(blockers, Vector3(0.0, 0.0, 24.0), Vector3(52.0, 6.0, 36.0))    # Orta-Alt Lav Nehri
	_add_invisible_boundary(blockers, Vector3(-51.0, 0.0, 22.0), Vector3(50.0, 6.0, 20.0))  # Batı-Orta Lav Yarığı
	_add_invisible_boundary(blockers, Vector3(0.0, 0.0, -18.0), Vector3(52.0, 6.0, 16.0))   # Üst-Orta Lav Nehri
	_add_invisible_boundary(blockers, Vector3(-19.0, 0.0, -33.0), Vector3(14.0, 6.0, 14.0)) # Krater-Altı Lav Yarığı
	_add_invisible_boundary(blockers, Vector3(62.0, 0.0, -48.0), Vector3(32.0, 6.0, 72.0))  # Doğu-Üst Lav Denizi
	_add_invisible_boundary(blockers, Vector3(36.0, 0.0, -19.0), Vector3(20.0, 6.0, 14.0))  # Doğu Kale Üstü Lavı
	_add_invisible_boundary(blockers, Vector3(0.0, 0.0, 69.0), Vector3(52.0, 6.0, 26.0))    # Güney-Orta Lavı
	_add_invisible_boundary(blockers, Vector3(-44.0, 0.0, -71.0), Vector3(64.0, 6.0, 26.0)) # Kuzey-Batı Lav Denizi
	# 4 Dış Kenar
	_add_invisible_boundary(blockers, Vector3(-72.0, 0.0, -1.0), Vector3(8.0, 6.0, 166.0))
	_add_invisible_boundary(blockers, Vector3(72.0, 0.0, -1.0), Vector3(8.0, 6.0, 166.0))
	_add_invisible_boundary(blockers, Vector3(0.0, 0.0, -84.0), Vector3(152.0, 6.0, 8.0))
	_add_invisible_boundary(blockers, Vector3(0.0, 0.0, 72.0), Vector3(152.0, 6.0, 8.0))

	# --- 2 DİKEY (90° DÖNDÜRÜLMÜŞ) HİKÂYE KÖPRÜ KAPISI! ---
	# Kapı 1: Doğu Kalesi -> Batı Köprüsü (X = 26, Z = -2, 90° doğu-batı!)
	_add_pbr_wall(blockers, Vector3(26.0, 0.0, -8.5), Vector3(2.2, 5.2, 3.4), obsidian_wall_mat, molten_trim)
	_add_pbr_wall(blockers, Vector3(26.0, 0.0, 4.5), Vector3(2.2, 5.2, 3.4), obsidian_wall_mat, molten_trim)
	_switchback_gate = LockedGate.new()
	_switchback_gate.name = "SwitchbackGate"
	_switchback_gate.configure(9.6, "← Batı Tutulma Köprüsü (Ignis'i Yen)")
	geom.add_child(_switchback_gate)
	_switchback_gate.position = Vector3(26.0, 0.0, -2.0)
	_switchback_gate.rotation_degrees.y = 90.0

	# Kapı 2: Batı Tutulma Zirvesi -> Kuzey-Doğu Krater Tahtı (X = -24, Z = -48, 90°!)
	_add_pbr_wall(blockers, Vector3(-24.0, 0.0, -54.5), Vector3(2.2, 5.6, 3.4), obsidian_wall_mat, molten_trim)
	_add_pbr_wall(blockers, Vector3(-24.0, 0.0, -41.5), Vector3(2.2, 5.6, 3.4), obsidian_wall_mat, molten_trim)
	_throne_gate = LockedGate.new()
	_throne_gate.name = "ThroneGate"
	_throne_gate.configure(9.6, "→ Krater Tahtı (Tutulma Aynası Kararını Ver)")
	geom.add_child(_throne_gate)
	_throne_gate.position = Vector3(-24.0, 0.0, -48.0)
	_throne_gate.rotation_degrees.y = 90.0

	# ==========================================================================
	# ADA 1 (X: -66..-26, Z: +32..+68): GÜNEY-BATI KÜL KAMPI
	# ==========================================================================
	_add_volcanic_portal_decor(geom, Vector3(-48.0, 0.0, 64.0))
	_place_glb(geom, BONFIRE_SCENE, Vector3(-48.0, 0.0, 50.0), Vector3.ONE * 3.9, 15.0)
	_add_flicker_light(geom, Vector3(-48.0, 1.8, 50.0), Color(1.0, 0.56, 0.16), 17.0)
	_place_glb(geom, BLACKSMITH_SCENE, Vector3(-60.0, 0.0, 44.0), Vector3.ONE * 2.0, 75.0)
	_place_glb(geom, CART_SCENE, Vector3(-36.0, 0.0, 61.0), Vector3.ONE * 2.5, -35.0)
	_place_glb(geom, ARCH_SCENE, Vector3(-26.0, 0.0, 49.0), Vector3(2.4, 1.55, 1.7), 90.0)
	_add_direction_sign(geom, Vector3(-28.0, 0.0, 43.0), "DOĞU LAV KÖPRÜSÜ →", Color(1.0, 0.62, 0.18))

	_lyra_npc = _add_interactable(InteractableProp.PropType.NPC_SCOUT, "peak_lyra", "İzci Lyra", Vector3(-43.5, 0.0, 52.0), 3)
	_korvus_npc = _add_interactable(InteractableProp.PropType.NPC_BLACKSMITH, "korvus", "Demirci Korvus (Tüccar)", Vector3(-53.5, 0.0, 46.5), 3)
	_add_interactable(InteractableProp.PropType.LORE_STONE, "lore3_base", "Çalınan Işık", Vector3(-38.0, 0.0, 39.0), 3)
	_add_interactable(InteractableProp.PropType.CHEST, "peak_base_chest", "Kül Kampı Sandığı", Vector3(-58.0, 0.0, 59.0), 3)
	_add_breakable_cluster(Vector3(-34.0, 0.0, 55.0), 3)

	# ==========================================================================
	# KÖPRÜ 1 (X: -26..+26, Z: +42..+56): DOĞUYA UZANAN LAV KÖPRÜSÜ
	# ==========================================================================
	for bx: float in [-14.0, 0.0, 14.0]:
		_place_glb(geom, CANDELABRUM_SCENE, Vector3(bx, 0.0, 43.0), Vector3.ONE * 1.6, 0.0)
		_place_glb(geom, CANDELABRUM_SCENE, Vector3(bx, 0.0, 55.0), Vector3.ONE * 1.6, 0.0)
	_add_flicker_light(geom, Vector3(0.0, 3.0, 49.0), Color(1.0, 0.44, 0.12), 18.0)
	_add_interactable(InteractableProp.PropType.SHRINE_FRENZY, "shrine_frenzy", "Öfke Sunağı", Vector3(0.0, 0.0, 49.0), 3)
	_add_interactable(InteractableProp.PropType.LORE_STONE, "lore3_chasm", "Lav Köprüleri", Vector3(14.0, 0.0, 53.0), 3)

	# ==========================================================================
	# ADA 2 (X: +26..+68, Z: -12..+64): DOĞU OBSİDYEN KALESİ & IGNIS
	# ==========================================================================
	for ec: Vector3 in [
		Vector3(38.0, 0.0, 16.0), Vector3(58.0, 0.0, 16.0),
		Vector3(38.0, 0.0, -6.0), Vector3(58.0, 0.0, -6.0),
	]:
		_add_sculpted_column_obstacle(blockers, ec)
		_place_glb(geom, BANNER_WALL, ec + Vector3(0.0, 4.4, 1.15), Vector3.ONE * 1.0, 0.0)

	_place_glb(geom, STATUE_HORSE, Vector3(62.0, 0.0, 4.0), Vector3.ONE * 1.0, -90.0)
	_place_glb(geom, BELL_TOWER, Vector3(72.0, 0.0, 4.0), Vector3.ONE * 4.8, -90.0)
	_add_flicker_light(geom, Vector3(48.0, 3.6, 4.0), Color(1.0, 0.48, 0.12), 20.0)
	_add_interactable(InteractableProp.PropType.CHEST, "fortress_chest", "Kale Cephaneliği", Vector3(61.0, 0.0, 56.0), 3)
	_add_breakable_cluster(Vector3(36.0, 0.0, 38.0), 3)

	# ==========================================================================
	# KÖPRÜ 2 (X: -26..+26, Z: -10..+6): BATIYA UZANAN ÜST LAV KÖPRÜSÜ
	# ==========================================================================
	for bx2: float in [-12.0, 12.0]:
		_place_glb(geom, CANDELABRUM_SCENE, Vector3(bx2, 0.0, -8.5), Vector3.ONE * 1.6, 0.0)
		_place_glb(geom, CANDELABRUM_SCENE, Vector3(bx2, 0.0, 4.5), Vector3.ONE * 1.6, 0.0)
	_add_interactable(InteractableProp.PropType.SHRINE_GREED, "shrine_greed", "Servet Sunağı", Vector3(0.0, 0.0, -2.0), 3)
	_add_interactable(InteractableProp.PropType.LORE_STONE, "lore3_ignis", "Tutulma Aynası", Vector3(-14.0, 0.0, 3.5), 3)

	# ==========================================================================
	# ADA 3 (X: -68..-26, Z: -58..+12): BATI TUTULMA ZİRVESİ (SEÇİM!)
	# ==========================================================================
	_place_glb(geom, BELL_TOWER, Vector3(-72.0, 0.0, -28.0), Vector3.ONE * 4.8, 90.0)
	_place_glb(geom, COLUMN_BROKEN, Vector3(-60.0, 0.0, -16.0), Vector3.ONE * 1.5, 25.0)
	_place_glb(geom, COLUMN_BROKEN2, Vector3(-60.0, 0.0, -40.0), Vector3.ONE * 1.5, -35.0)
	_add_flicker_light(geom, Vector3(-48.0, 3.2, -28.0), Color(0.76, 0.46, 1.0), 18.0)

	_morwen_npc = _add_interactable(InteractableProp.PropType.NPC_SEER, "outpost_morwen", "Kâhin Morwen", Vector3(-48.0, 0.0, -19.0), 3)
	_eclipse_mirror = _add_interactable(InteractableProp.PropType.SOLAR_BRAZIER, "eclipse_mirror", "Tutulma Aynası (Son Karar)", Vector3(-48.0, 0.0, -28.0), 3)
	_add_interactable(InteractableProp.PropType.HEALING_WELL, "outpost_well", "Zirve Şifa Çeşmesi", Vector3(-48.0, 0.0, 3.0), 3)
	_add_interactable(InteractableProp.PropType.SHRINE_PROTECTION, "shrine_protection", "Koruma Sunağı", Vector3(-36.0, 0.0, -48.0), 3)
	_add_interactable(InteractableProp.PropType.LORE_STONE, "lore3_solarius", "Son Kehanet", Vector3(-58.0, 0.0, -48.0), 3)
	_add_interactable(InteractableProp.PropType.CHEST, "peak_chest", "Tutulma Hazinesi", Vector3(-60.0, 0.0, 4.0), 3)
	_add_breakable_cluster(Vector3(-36.0, 0.0, -14.0), 3)

	# ==========================================================================
	# ADA 4 (X: -12..+46, Z: -80..-26): KUZEY-DOĞU KRATER TAHTI — SOLARIUS!
	# ==========================================================================
	var throne_cols: Array[Vector3] = [
		Vector3(4.0, 0.0, -42.0), Vector3(32.0, 0.0, -42.0),
		Vector3(2.0, 0.0, -56.0), Vector3(34.0, 0.0, -56.0),
		Vector3(6.0, 0.0, -70.0), Vector3(30.0, 0.0, -70.0),
	]
	for i: int in throne_cols.size():
		var tc: Vector3 = throne_cols[i]
		_add_sculpted_column_obstacle(blockers, tc)
		_place_glb(geom, CANDELABRUM_SCENE, tc + Vector3(0.0, 0.0, 1.8), Vector3.ONE * 1.75, 0.0)
		if i in [0, 1, 4, 5]:
			_add_flicker_light(geom, tc + Vector3(0.0, 3.2, 1.8), Color(1.0, 0.58, 0.14), 20.0)

	_place_glb(geom, ARCH_SCENE, Vector3(18.0, 0.0, -76.0), Vector3(3.6, 2.5, 2.3), 0.0)
	_place_glb(geom, BELL_TOWER, Vector3(18.0, 0.0, -84.0), Vector3.ONE * 6.0, 0.0)
	_place_glb(geom, BONES_SCENE, Vector3(10.0, 0.0, -64.0), Vector3.ONE * 1.6, 20.0)
	_place_glb(geom, BONES_SCENE, Vector3(26.0, 0.0, -64.0), Vector3.ONE * 1.6, -35.0)


# ==============================================================================
# S-KIVRIMLI VOLKANİK DÜŞMANLAR, IGNIS & SOLARIUS
# ==============================================================================

func _populate_volcanic_monsters() -> void:
	# Köprü 1 (Doğu Lav Köprüsü)
	_spawn_pack("east_bridge", Vector3(-12.0, 0.0, 49.0), ["stalker", "runner", "runner"], 3, false)
	_spawn_pack("east_bridge", Vector3(12.0, 0.0, 49.0), ["melee", "stalker", "ranged"], 3, false)

	# Ada 2 (Doğu Kalesi & Ara Boss Ignis)
	_spawn_pack("east_fort", Vector3(48.0, 0.0, 44.0), ["stalker", "ranged", "runner"], 3, false)
	_spawn_monster("east_fort", Vector3(48.0, 0.0, 32.0), "golem", 3, true, "Obsidyen Muhafız")
	_spawn_pack("east_fort", Vector3(48.0, 0.0, 18.0), ["stalker", "ranged"], 3, false)
	_ignis_enemy = _spawn_monster("ignis", Vector3(48.0, 0.0, 4.0), "miniboss_flame", 3, false, "Alev Başkomutanı Ignis")

	# Köprü 2 (Batı Üst Geçidi)
	_spawn_pack("west_bridge", Vector3(10.0, 0.0, -2.0), ["stalker", "runner", "ranged"], 3, false)
	_spawn_pack("west_bridge", Vector3(-10.0, 0.0, -2.0), ["golem", "ranged"], 3, false)

	# Ada 3 (Batı Tutulma Zirvesi muhafızları)
	_spawn_monster("west_peak", Vector3(-48.0, 0.0, -8.0), "ranged", 4, true, "Güneş Başrahibi")
	_spawn_pack("west_peak", Vector3(-48.0, 0.0, -40.0), ["stalker", "runner", "ranged"], 4, false)

	# Ada 4 (Kuzey-Doğu Krater Tahtı — Final Boss Solarius!)
	_boss_enemy = _spawn_monster("throne", Vector3(20.0, 0.0, -56.0), "sun_god_boss", 4, false, "Güneş Tanrısı Solarius")
	_boss_enemy.boss_summon_requested.connect(_on_solarius_summon)


func _spawn_pack(zone_tag: String, center: Vector3, types: Array[String], tier: int, elite_first: bool) -> void:
	for i: int in types.size():
		var ang: float = TAU * float(i) / float(maxi(types.size(), 1))
		var r: float = 0.0 if i == 0 and types.size() == 1 else 2.3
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
	enemy.aggro_range = 19.0 if arch.is_boss else (16.5 if arch.is_miniboss else 15.0)
	enemy.killed.connect(_on_monster_killed)
	enemies_container.add_child(enemy)
	enemy.global_position = pos
	return enemy


func _on_solarius_summon(origin: Vector3) -> void:
	if not multiplayer.is_server():
		return
	AudioManager.play_combat("slam", origin)
	var types: Array[String] = ["golem", "ranged", "stalker"]
	for i: int in 3:
		var ang: float = TAU * float(i) / 3.0
		var pos := Vector3(origin.x + cos(ang) * 5.2, 0.0, origin.z + sin(ang) * 5.2)
		var m: Enemy = _spawn_monster("throne", pos, types[i], 3, false, "")
		m.wake_up()
		VfxHelper.spawn_ring(enemies_container, pos, 1.8, Color(1.0, 0.64, 0.14), 0.5)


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

	if enemy.is_boss:
		AudioManager.play_music("dread")
		for i: int in 3:
			LootDrop.spawn_equipment(self, pos, LootItem.roll_item(4, LootItem.Rarity.LEGENDARY))
		for i: int in 5:
			LootDrop.spawn_gold(self, pos, 100)
	elif enemy.is_miniboss:
		LootDrop.spawn_equipment(self, pos, LootItem.roll_item(4, LootItem.Rarity.LEGENDARY))
		LootDrop.spawn_equipment(self, pos, LootItem.roll_item(3, LootItem.Rarity.RARE))
		LootDrop.spawn_gold(self, pos, gold_reward)
		LootDrop.spawn_potion(self, pos)
	elif enemy.is_elite:
		LootDrop.spawn_equipment(self, pos, LootItem.roll_item(3, LootItem.Rarity.RARE))
		LootDrop.spawn_gold(self, pos, gold_reward)
		LootDrop.spawn_potion(self, pos)
	else:
		if randf() < 0.78:
			LootDrop.spawn_gold(self, pos, gold_reward)
		if randf() < 0.28:
			LootDrop.spawn_potion(self, pos)
		if randf() < 0.34:
			LootDrop.spawn_equipment(self, pos, LootItem.roll_item(3))

	quest_manager.on_enemy_killed(enemy.zone_tag, enemy.is_boss, player, enemy.is_miniboss)


# ==============================================================================
# YARDIMCILAR
# ==============================================================================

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


func _add_volcanic_portal_decor(parent: Node3D, pos: Vector3) -> void:
	_place_glb(parent, ARCH_SCENE, pos, Vector3(1.55, 1.35, 1.35), 0.0)
	var vortex := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(4.2, 4.2)
	plane.orientation = PlaneMesh.FACE_Z
	var pmat := ShaderMaterial.new()
	pmat.shader = PORTAL_SHADER
	pmat.set_shader_parameter("core_color", Color(1.0, 0.56, 0.14, 1.0))
	pmat.set_shader_parameter("rim_color", Color(0.85, 0.12, 0.10, 1.0))
	vortex.mesh = plane
	vortex.material_override = pmat
	vortex.position = pos + Vector3(0.0, 2.4, 0.15)
	vortex.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(vortex)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.52, 0.16)
	light.light_energy = 3.4
	light.omni_range = 13.5
	light.position = pos + Vector3(0.0, 2.5, -1.2)
	parent.add_child(light)


func _place_glb(parent: Node3D, sc: PackedScene, pos: Vector3, sc_vec: Vector3, yaw_deg: float) -> Node3D:
	var inst := sc.instantiate() as Node3D
	inst.position = pos
	inst.scale = sc_vec
	inst.rotation_degrees.y = yaw_deg
	parent.add_child(inst)
	return inst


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


func _add_pbr_wall(parent: Node3D, pos: Vector3, sz: Vector3, wall_mat: Material, trim_mat: Material) -> void:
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
	c_box.size = Vector3(sz.x + 0.28, 0.30, sz.z + 0.28)
	cap.mesh = c_box
	cap.material_override = trim_mat
	cap.position = Vector3(0.0, sz.y * 0.5 + 0.15, 0.0)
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
	light.light_energy = 3.0
	light.omni_range = light_range
	light.position = pos
	parent.add_child(light)
	_flicker_lights.append(light)


func _build_ember_particles() -> void:
	var embers := GPUParticles3D.new()
	embers.name = "VolcanicEmbers"
	embers.amount = 280
	embers.lifetime = 6.0
	embers.preprocess = 3.0
	embers.visibility_aabb = AABB(Vector3(-82, -2, -85), Vector3(164, 18, 170))

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(72.0, 1.5, 76.0)
	pm.direction = Vector3(0.12, 1.0, 0.08)
	pm.spread = 35.0
	pm.initial_velocity_min = 0.8
	pm.initial_velocity_max = 2.0
	pm.gravity = Vector3(0.0, 0.12, 0.0)
	pm.scale_min = 0.06
	pm.scale_max = 0.16
	embers.process_material = pm

	var spark := SphereMesh.new()
	spark.radius = 0.45
	spark.height = 0.9
	spark.radial_segments = 5
	spark.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(1.0, 0.56, 0.16, 0.88)
	spark.material = mat
	embers.draw_pass_1 = spark
	embers.position = Vector3(0.0, 0.8, 0.0)
	add_child(embers)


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
