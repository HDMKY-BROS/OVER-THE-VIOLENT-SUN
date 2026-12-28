class_name CampaignAct1
extends Node3D
## Diablo II / IV tarzı 240 metrelik, 6 bölgeli, derin hikâyeli Bölüm I ("Güneşin Külleri"):
##   Bölge 1 (Z:  +94..+66): Küllenmiş Kamp — Yaşlı Gözcü Kaelen, Kitabe I, başlangıç sandığı
##   Bölge 2 (Z:  +66..+24): Lanetli Mezarlık — 12 yaratık, Elit Mezar Bekçisi, Kitabe II -> Kül Köprüsü Geçidi
##   Bölge 3 (Z:  +24..-16): Yıkık Köy — 7 yağmacı, Şifa Çeşmesi I, Yaralı İzci Lyra, Kitabe III -> Katedral Geçidi
##   Bölge 4 (Z:  -16..-62): Yıkık Katedral Avlusu — Avlu muhafızları & Ara Boss Kara Şövalye Vaelor -> Galeri Kapısı
##   Bölge 5 (Z:  -62..-104): Kan Mühürleri Galerisi — Şifa Çeşmesi II, Kitabe IV, 3 Kan Mührü, Elit Kan Rahibi -> Kül Sunağı Kapısı
##   Bölge 6 (Z: -104..-146): Kül Sunağı — Ejderha Boss Kül Lordu Malakor!

const GROUND_SHADER: Shader = preload("res://scenes/shaders/diablo_ground.gdshader")
const ENEMY_SCENE: PackedScene = preload("res://scenes/enemies/enemy.tscn")
const PAUSE_MENU_SCENE: PackedScene = preload("res://scenes/ui/pause_menu.tscn")

# Poly Haven + Cairnfall CC0 PBR Dokuları
const COBBLE_DIFF: Texture2D = preload("res://assets/textures/pbr/cobble_diff.jpg")
const COBBLE_NOR: Texture2D = preload("res://assets/textures/pbr/cobble_nor.jpg")
const COBBLE_ROUGH: Texture2D = preload("res://assets/textures/pbr/cobble_rough.jpg")
const MOSS_DIFF: Texture2D = preload("res://assets/textures/pbr/moss_albedo.png")
const MOSS_NOR: Texture2D = preload("res://assets/textures/pbr/moss_normal.png")
const MOSS_ROUGH: Texture2D = preload("res://assets/textures/pbr/moss_rough.png")
const WALL_DIFF: Texture2D = preload("res://assets/textures/pbr/wall_diff.jpg")
const WALL_NOR: Texture2D = preload("res://assets/textures/pbr/wall_nor.jpg")
const WALL_ROUGH: Texture2D = preload("res://assets/textures/pbr/wall_rough.jpg")

# Gerçek CC0 Gotik Mimari ve Çevre 3D Modelleri
const ARCH_SCENE: PackedScene = preload("res://assets/models/dungeon/Arch.glb")
const COLUMN_SCENE: PackedScene = preload("res://assets/models/dungeon/Column.glb")
const COLUMN_BROKEN: PackedScene = preload("res://assets/models/dungeon/Column_Broken.glb")
const COLUMN_BROKEN2: PackedScene = preload("res://assets/models/dungeon/Column_Broken2.glb")
const FENCE_SCENE: PackedScene = preload("res://assets/models/dungeon/Fence_Straight_Modular.glb")
const BANNER_WALL: PackedScene = preload("res://assets/models/dungeon/Banner_wall.glb")
const STATUE_HORSE: PackedScene = preload("res://assets/models/dungeon/Statue_Horse.glb")
const BELL_TOWER: PackedScene = preload("res://assets/models/dungeon/Bell_Tower.glb")
const HOUSE_SCENE: PackedScene = preload("res://assets/models/dungeon/House_1.glb")

const BONFIRE_SCENE: PackedScene = preload("res://assets/models/props/Bonfire_Lit.glb")
const CART_SCENE: PackedScene = preload("res://assets/models/props/Cart.glb")
const BARREL_SCENE: PackedScene = preload("res://assets/models/props/Barrel.glb")
const CANDELABRUM_SCENE: PackedScene = preload("res://assets/models/props/Candelabrum_tall.glb")
const TREE_1: PackedScene = preload("res://assets/models/props/BirchTree_Dead_1.glb")
const TREE_2: PackedScene = preload("res://assets/models/props/BirchTree_Dead_2.glb")
const TREE_3: PackedScene = preload("res://assets/models/props/BirchTree_Dead_3.glb")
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
var quest_manager: QuestManager
var diablo_hud: DiabloHud

var _kaelen_npc: InteractableProp
var _lyra_npc: InteractableProp
var _bridge_gate: LockedGate
var _cathedral_gate: LockedGate
var _nave_gate: LockedGate
var _sanctum_gate: LockedGate
var _act2_portal: InteractableProp
var _vaelor_enemy: Enemy
var _boss_enemy: Enemy
var _vaelor_intro_shown: bool = false
var _boss_intro_shown: bool = false
var _graveyard_entered: bool = false
var _zone_banner_flags: Dictionary = {}
var _flicker_lights: Array[OmniLight3D] = []
var _time: float = 0.0


func _ready() -> void:
	var pause_menu: Node = PAUSE_MENU_SCENE.instantiate()
	add_child(pause_menu)
	# İlk çocuk: Esc'i açık ekranlar ve yetenek hedefleme önce görsün.
	move_child(pause_menu, 0)
	_build_gothic_environment()
	_build_campaign_world()
	_build_ash_particles()
	_build_navigation()

	enemies_container = Node3D.new()
	enemies_container.name = "Enemies"
	add_child(enemies_container)

	quest_manager = QuestManager.new()
	quest_manager.name = "QuestManager"
	add_child(quest_manager)
	quest_manager.gate_unlock_requested.connect(_on_gate_unlock_requested)
	quest_manager.campaign_completed.connect(_on_act1_completed)

	player.global_position = Vector3(0.0, 0.0, 84.0)
	# Yürüme hedefi eski yerde kalmasın, yoksa kahraman kendiliğinden yürür (issue #104).
	player.sync_navigation_after_dash(player.global_position)
	player.controls_locked = true
	player.legendary_picked_up.connect(quest_manager.on_legendary_found)

	if camera_rig != null:
		camera_rig.enable_diablo_follow_mode(Vector2(-22.0, -144.0), Vector2(22.0, 92.0))
		camera_rig.global_position = player.global_position

	_populate_monsters()

	diablo_hud = DiabloHud.new()
	diablo_hud.name = "DiabloHud"
	add_child(diablo_hud)
	diablo_hud.bind(player, quest_manager)
	diablo_hud.configure_act(1, false)
	diablo_hud.hero_confirmed.connect(_on_hero_confirmed)
	diablo_hud.chapter_hero_confirmed.connect(_on_chapter_hero_confirmed)
	diablo_hud.story_intro_finished.connect(_on_story_intro_finished)
	diablo_hud.dialogue_choice_selected.connect(_on_story_choice)
	diablo_hud.next_act_requested.connect(_transition_to_act2)


func _process(delta: float) -> void:
	_time += delta
	for i: int in _flicker_lights.size():
		var l: OmniLight3D = _flicker_lights[i]
		if is_instance_valid(l):
			l.light_energy = 2.8 + sin(_time * 7.2 + float(i) * 1.9) * 0.45 + sin(_time * 14.5 + float(i)) * 0.20

	if player == null or not is_instance_valid(player) or player.controls_locked:
		return

	var pz: float = player.global_position.z

	# Bölge 2: Lanetli Mezarlık girişi
	if not _graveyard_entered and pz < 64.0:
		_graveyard_entered = true
		quest_manager.on_entered_graveyard()

	# Bölge 3: Yıkık Köy girişi
	if not _zone_banner_flags.has("village") and pz < 22.0:
		_zone_banner_flags["village"] = true
		quest_manager.announcement_requested.emit("YIKIK KÖY & KÜL KÖPRÜSÜ", "Yağmacıları Temizle ve İzci Lyra'yı Kurtar", Color(0.52, 0.94, 0.72))

	# Bölge 4: Yıkık Katedral Avlusu girişi
	if not _zone_banner_flags.has("courtyard") and pz < -18.0:
		_zone_banner_flags["courtyard"] = true
		quest_manager.announcement_requested.emit("YIKIK KATEDRAL AVLUSU", "Hain Şövalye Vaelor'un Huzuruna Giriyorsun", Color(0.95, 0.38, 0.44))

	# Ara Boss: Kara Şövalye Vaelor karşılaşması
	if not _vaelor_intro_shown and pz < -30.0 and is_instance_valid(_vaelor_enemy) and not _vaelor_enemy.health.is_dead():
		_vaelor_intro_shown = true
		_vaelor_enemy.wake_up()
		diablo_hud.bind_boss(_vaelor_enemy, "KARA ŞÖVALYE VAELOR", "Gümüş Muhafızların Haini")
		quest_manager.announcement_requested.emit("ARA BOSS: KARA ŞÖVALYE VAELOR", "Gümüş Muhafızların Haini", Color(0.95, 0.24, 0.38))
		quest_manager.dialogue_requested.emit(
			"Kara Şövalye Vaelor",
			"Gümüş Muhafızların Haini",
			"\"Demek Kaelen'in köpekleri hâlâ havlıyor! Eski güneş öldü; ben yeni alevin kılıcıyım. Diz çök ya da küle dön!\"",
			Color(0.95, 0.28, 0.40)
		)

	# Bölge 5: Kan Mühürleri Galerisi girişi
	if not _zone_banner_flags.has("gallery") and pz < -64.0:
		_zone_banner_flags["gallery"] = true
		quest_manager.announcement_requested.emit("KAN MÜHÜRLERİ GALERİSİ", "Üç Kan Mührü Sunağını Söndür", Color(1.0, 0.48, 0.24))

	# Bölge 6: Son Boss Kül Lordu Malakor karşılaşması
	if not _boss_intro_shown and pz < -108.0 and is_instance_valid(_boss_enemy) and not _boss_enemy.health.is_dead():
		_boss_intro_shown = true
		_boss_enemy.wake_up()
		AudioManager.play_music("boss")
		diablo_hud.bind_boss(_boss_enemy, "KÜL LORDU MALAKOR", "Şiddetli Güneşin Ejderi")
		quest_manager.announcement_requested.emit("KÜL LORDU MALAKOR", "Şiddetli Güneşin Ejderi", Color(1.0, 0.24, 0.14))


func _on_hero_confirmed(hero_id: String) -> void:
	player.apply_hero(HeroCatalog.get_by_id(hero_id), true)
	player.controls_locked = true
	AudioManager.play_music("dread")
	quest_manager.start_campaign()
	diablo_hud.show_story_intro(1)


func _on_story_intro_finished(accepted_quest: bool) -> void:
	player.controls_locked = false
	VfxHelper.spawn_pillar(self, player.global_position, 1.8, player.arpg_hero_data.accent_color, 0.55)
	if accepted_quest:
		if _kaelen_npc != null:
			_kaelen_npc.set_quest_marker_visible(false)
		quest_manager.accept_opening_quest(player)
		VfxHelper.spawn_beam(self, player.global_position + Vector3.UP * 0.9, Vector3(0.0, 1.2, 66.0), 0.32, Color(1.0, 0.80, 0.30), 1.4)


func _on_story_choice(choice_id: String) -> void:
	if choice_id == "vaelor_spare":
		CampaignState.story_flags["vaelor_spared"] = true
		var relic: LootItem = LootItem.roll_item(3, LootItem.Rarity.RARE)
		relic.slot = LootItem.SlotType.RELIC
		relic.item_name = "Gümüş Yemin Tılsımı"
		relic.bonus_health = maxi(relic.bonus_health, 150)
		relic.bonus_armor = maxf(relic.bonus_armor, 4.5)
		if not player.pickup_equipment(relic):
			player.add_to_backpack(relic)
		player.health.apply_shield(220, 25.0)
		VfxHelper.spawn_pillar(self, player.global_position, 2.4, Color(0.55, 0.92, 1.0), 0.7)
		quest_manager.announcement_requested.emit("VAELOR'UN RUHU ARINDI", "Gümüş Yemin Tılsımı & +220 Kalkan Kazanıldı!", Color(0.55, 0.94, 1.0))
	elif choice_id == "vaelor_absorb":
		CampaignState.story_flags["vaelor_absorbed"] = true
		player.weapon_upgrade_level += 2
		player._recalculate_stats(false)
		player.upgrades_changed.emit(player.weapon_upgrade_level, player.armor_upgrade_level)
		VfxHelper.spawn_pillar(self, player.global_position, 2.4, Color(1.0, 0.24, 0.30), 0.7)
		quest_manager.announcement_requested.emit("KARANLIK ALEV EMİLDİ!", "Kılıcın Kalıcı +12 Hasar Kazandı!", Color(1.0, 0.32, 0.36))


func _on_chapter_hero_confirmed(act_number: int, hero_id: String) -> void:
	if act_number == 1:
		return
	if act_number == 3:
		CampaignState.prepare_act3_starter(hero_id)
	else:
		CampaignState.prepare_act2_starter(hero_id)
	var menu := get_tree().current_scene as MainMenu
	if menu != null:
		menu.call_deferred("transition_to_act", act_number)


func _on_act1_completed(_total_kills: int, _legendaries: int, _elapsed: float, _lore: int) -> void:
	if _act2_portal != null:
		return
	_act2_portal = _add_interactable(
		InteractableProp.PropType.ACT_PORTAL,
		"act2_portal",
		"Karanlık Orman Geçidi (Bölüm II)",
		Vector3(0.0, 0.0, -138.0),
		3
	)
	VfxHelper.spawn_pillar(self, Vector3(0.0, 0.0, -138.0), 3.6, Color(0.28, 0.96, 0.72), 1.0)
	quest_manager.dialogue_requested.emit(
		"İzci Lyra",
		"Bölüm II'ye Geçiş",
		"\"Malakor devrildi! Ama bak — sunak ardında Karanlık Orman'a açılan zümrüt bir geçit yarıldı. Zümrüt geçide tıkla ya da zafer ekranından Bölüm II: Gizemli Sisköy'e devam et!\"",
		Color(0.45, 0.96, 0.74)
	)


func _transition_to_act2() -> void:
	CampaignState.save_from_player(player, quest_manager.total_kills, quest_manager.lore_found)
	var menu := get_tree().current_scene as MainMenu
	if menu != null:
		menu.call_deferred("transition_to_act", 2)


func _on_gate_unlock_requested(gate_id: String) -> void:
	match gate_id:
		"bridge_gate":
			if _bridge_gate != null:
				_bridge_gate.open_gate()
		"cathedral_gate":
			if _cathedral_gate != null:
				_cathedral_gate.open_gate()
		"nave_gate":
			if _nave_gate != null:
				_nave_gate.open_gate()
		"sanctum_gate":
			if _sanctum_gate != null:
				_sanctum_gate.open_gate()


func _on_prop_interacted(prop: InteractableProp, interacting_player: Player) -> void:
	match prop.prop_type:
		InteractableProp.PropType.QUEST_NPC:
			prop.set_quest_marker_visible(false)
			quest_manager.on_talked_to_kaelen(interacting_player)
		InteractableProp.PropType.NPC_SCOUT:
			quest_manager.on_talked_to_lyra(interacting_player)
			if quest_manager.lyra_rescued:
				prop.set_quest_marker_visible(false)
		InteractableProp.PropType.LORE_STONE:
			quest_manager.on_lore_read(prop.prop_id, interacting_player)
		InteractableProp.PropType.RUNE_SHRINE:
			if _sanctum_gate != null:
				VfxHelper.spawn_beam(self, prop.global_position + Vector3.UP * 1.8, _sanctum_gate.global_position + Vector3.UP * 2.5, 0.5, Color(1.0, 0.25, 0.15), 0.75)
			quest_manager.on_blood_seal_broken(interacting_player)
		InteractableProp.PropType.ACT_PORTAL:
			_transition_to_act2()


# ==============================================================================
# KARANLIK GOTİK ATMOSFER VE IŞIKLANDIRMA
# ==============================================================================

func _build_gothic_environment() -> void:
	var moon := DirectionalLight3D.new()
	moon.name = "GothicMoonlight"
	moon.light_color = Color(0.58, 0.66, 0.90)
	moon.light_energy = 0.72
	moon.shadow_enabled = true
	moon.shadow_blur = 1.6
	moon.rotation_degrees = Vector3(-54.0, -30.0, 0.0)
	add_child(moon)

	var ember_sun := DirectionalLight3D.new()
	ember_sun.name = "DyingSunRim"
	ember_sun.light_color = Color(0.95, 0.44, 0.22)
	ember_sun.light_energy = 0.45
	ember_sun.shadow_enabled = false
	ember_sun.rotation_degrees = Vector3(-28.0, 148.0, 0.0)
	add_child(ember_sun)

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.025, 0.028, 0.05)
	sky_mat.sky_horizon_color = Color(0.22, 0.08, 0.065)
	sky_mat.ground_bottom_color = Color(0.02, 0.02, 0.03)
	sky_mat.ground_horizon_color = Color(0.11, 0.055, 0.05)

	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.12
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.18, 0.19, 0.27)
	env.ambient_light_energy = 0.48
	env.fog_enabled = true
	env.fog_light_color = Color(0.055, 0.05, 0.08)
	env.fog_density = 0.011
	env.glow_enabled = true
	env.glow_intensity = 0.65
	env.glow_bloom = 0.15
	env.glow_hdr_threshold = 1.02

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)


# ==============================================================================
# 6 BÖLGELİ (240m) SANATSAL GOTİK HARİTA
# ==============================================================================

func _build_campaign_world() -> void:
	var geom := Node3D.new()
	geom.name = "CampaignGeometry"
	add_child(geom)

	props_container = Node3D.new()
	props_container.name = "Interactables"
	add_child(props_container)

	# 1. Poly Haven 1K PBR Parke Taşı + Yosunlu Zemin (Z: -153 .. +103)
	var floor_body := StaticBody3D.new()
	floor_body.name = "GothicGround"
	floor_body.add_to_group("navigation_source")
	floor_body.position = Vector3(0.0, -0.5, -25.0)
	geom.add_child(floor_body)

	var f_col := CollisionShape3D.new()
	var f_shape := BoxShape3D.new()
	f_shape.size = Vector3(56.0, 1.0, 256.0)
	f_col.shape = f_shape
	floor_body.add_child(f_col)

	var ground_mat := ShaderMaterial.new()
	ground_mat.shader = GROUND_SHADER
	ground_mat.set_shader_parameter("cobble_albedo", COBBLE_DIFF)
	ground_mat.set_shader_parameter("cobble_normal", COBBLE_NOR)
	ground_mat.set_shader_parameter("cobble_rough", COBBLE_ROUGH)
	ground_mat.set_shader_parameter("moss_albedo", MOSS_DIFF)
	ground_mat.set_shader_parameter("moss_normal", MOSS_NOR)
	ground_mat.set_shader_parameter("moss_rough", MOSS_ROUGH)

	var f_mesh := MeshInstance3D.new()
	var f_box := BoxMesh.new()
	f_box.size = Vector3(56.0, 1.0, 256.0)
	f_mesh.mesh = f_box
	f_mesh.material_override = ground_mat
	floor_body.add_child(f_mesh)

	# Gerçek Poly Haven 1K PBR Taş Tuğla Duvar Materyali (triplanar!)
	var pbr_wall_mat := StandardMaterial3D.new()
	pbr_wall_mat.albedo_texture = WALL_DIFF
	pbr_wall_mat.albedo_color = Color(0.46, 0.44, 0.48)
	pbr_wall_mat.normal_enabled = true
	pbr_wall_mat.normal_texture = WALL_NOR
	pbr_wall_mat.normal_scale = 1.4
	pbr_wall_mat.roughness_texture = WALL_ROUGH
	pbr_wall_mat.uv1_triplanar = true
	pbr_wall_mat.uv1_scale = Vector3(0.18, 0.18, 0.18)

	var bronze_trim := StylizedRig.make_unit_material(Color(0.52, 0.36, 0.18), Color(1.0, 0.82, 0.48), 0.68, 0.34)

	var walls := Node3D.new()
	walls.name = "GothicWalls"
	walls.add_to_group("navigation_source")
	geom.add_child(walls)

	# --- DIŞ SUR DUVARLARI & BÖLGE AYIRAÇLARI ---
	# Güney arka duvar (Bölge 1 başlangıcı)
	_add_pbr_wall(walls, Vector3(0.0, 0.0, 94.0), Vector3(29.0, 4.6, 2.0), pbr_wall_mat, bronze_trim)
	# Bölge 1 + Bölge 2 yan duvarları (Z: +94 .. +24)
	_add_pbr_wall(walls, Vector3(-13.5, 0.0, 59.0), Vector3(2.0, 4.2, 72.0), pbr_wall_mat, bronze_trim)
	_add_pbr_wall(walls, Vector3(13.5, 0.0, 59.0), Vector3(2.0, 4.2, 72.0), pbr_wall_mat, bronze_trim)

	# Bölge 1 -> Bölge 2 açık gotik kemer geçidi (Z = +66)
	_add_pbr_wall(walls, Vector3(-9.0, 0.0, 66.0), Vector3(9.0, 4.2, 1.8), pbr_wall_mat, bronze_trim)
	_add_pbr_wall(walls, Vector3(9.0, 0.0, 66.0), Vector3(9.0, 4.2, 1.8), pbr_wall_mat, bronze_trim)
	_place_glb(geom, ARCH_SCENE, Vector3(0.0, 0.0, 66.0), Vector3(2.25, 1.45, 1.6), 0.0)

	# Bölge 2 -> Bölge 3 kapı duvarı (Z = +24, genişleyen köy geçişi)
	_add_pbr_wall(walls, Vector3(-10.5, 0.0, 24.0), Vector3(12.0, 4.6, 2.0), pbr_wall_mat, bronze_trim)
	_add_pbr_wall(walls, Vector3(10.5, 0.0, 24.0), Vector3(12.0, 4.6, 2.0), pbr_wall_mat, bronze_trim)

	# Bölge 3 (Yıkık Köy) yan duvarları (Z: +24 .. -16)
	_add_pbr_wall(walls, Vector3(-15.5, 0.0, 4.0), Vector3(2.0, 4.6, 42.0), pbr_wall_mat, bronze_trim)
	_add_pbr_wall(walls, Vector3(15.5, 0.0, 4.0), Vector3(2.0, 4.6, 42.0), pbr_wall_mat, bronze_trim)

	# Bölge 3 -> Bölge 4 Katedral giriş duvarı (Z = -16)
	_add_pbr_wall(walls, Vector3(-12.0, 0.0, -16.0), Vector3(15.0, 5.2, 2.0), pbr_wall_mat, bronze_trim)
	_add_pbr_wall(walls, Vector3(12.0, 0.0, -16.0), Vector3(15.0, 5.2, 2.0), pbr_wall_mat, bronze_trim)

	# Bölge 4 + 5 + 6 Katedral dış surları (Z: -16 .. -146)
	_add_pbr_wall(walls, Vector3(-18.5, 0.0, -81.0), Vector3(2.2, 5.6, 132.0), pbr_wall_mat, bronze_trim)
	_add_pbr_wall(walls, Vector3(18.5, 0.0, -81.0), Vector3(2.2, 5.6, 132.0), pbr_wall_mat, bronze_trim)

	# Bölge 4 -> Bölge 5 Galeri kapısı duvarı (Z = -62)
	_add_pbr_wall(walls, Vector3(-12.0, 0.0, -62.0), Vector3(15.0, 5.4, 2.2), pbr_wall_mat, bronze_trim)
	_add_pbr_wall(walls, Vector3(12.0, 0.0, -62.0), Vector3(15.0, 5.4, 2.2), pbr_wall_mat, bronze_trim)

	# Bölge 5 -> Bölge 6 Kül Sunağı kapısı duvarı (Z = -104)
	_add_pbr_wall(walls, Vector3(-12.0, 0.0, -104.0), Vector3(15.0, 5.8, 2.2), pbr_wall_mat, bronze_trim)
	_add_pbr_wall(walls, Vector3(12.0, 0.0, -104.0), Vector3(15.0, 5.8, 2.2), pbr_wall_mat, bronze_trim)

	# Kuzey arka duvar (Boss Tapınağı sonu, Z = -146)
	_add_pbr_wall(walls, Vector3(0.0, 0.0, -146.0), Vector3(39.0, 6.6, 2.4), pbr_wall_mat, bronze_trim)

	# Dış ufukta yükselen gotik katedral çan kuleleri (silüet & ölçek)
	_place_glb(geom, BELL_TOWER, Vector3(-22.5, 0.0, -60.0), Vector3.ONE * 3.8, 10.0)
	_place_glb(geom, BELL_TOWER, Vector3(22.5, 0.0, -60.0), Vector3.ONE * 3.8, -10.0)
	_place_glb(geom, BELL_TOWER, Vector3(-22.5, 0.0, -106.0), Vector3.ONE * 4.4, 14.0)
	_place_glb(geom, BELL_TOWER, Vector3(22.5, 0.0, -106.0), Vector3.ONE * 4.4, -14.0)
	_place_glb(geom, BELL_TOWER, Vector3(0.0, 0.0, -151.0), Vector3.ONE * 5.4, 0.0)

	# --- 4 KİLİTLİ HİKÂYE KAPISI (NavMesh'e dahil değil; açılınca engel kalkar) ---
	_bridge_gate = LockedGate.new()
	_bridge_gate.name = "BridgeGate"
	_bridge_gate.configure(9.0, "Kül Köprüsü Geçidi (Mezarlığı Temizle)")
	geom.add_child(_bridge_gate)
	_bridge_gate.position = Vector3(0.0, 0.0, 24.0)

	_cathedral_gate = LockedGate.new()
	_cathedral_gate.name = "CathedralGate"
	_cathedral_gate.configure(9.0, "Katedral Geçidi (İzci Lyra'yı Kurtar)")
	geom.add_child(_cathedral_gate)
	_cathedral_gate.position = Vector3(0.0, 0.0, -16.0)

	_nave_gate = LockedGate.new()
	_nave_gate.name = "NaveGate"
	_nave_gate.configure(9.0, "Galeri Kapısı (Kara Şövalye Vaelor'u Yen)")
	geom.add_child(_nave_gate)
	_nave_gate.position = Vector3(0.0, 0.0, -62.0)

	_sanctum_gate = LockedGate.new()
	_sanctum_gate.name = "SanctumGate"
	_sanctum_gate.configure(9.0, "Kül Sunağı Kapısı (3 Kan Mührünü Kır)")
	geom.add_child(_sanctum_gate)
	_sanctum_gate.position = Vector3(0.0, 0.0, -104.0)

	# ==========================================================================
	# BÖLGE 1 (Z: +94..+66): KÜLLENMİŞ KAMP
	# ==========================================================================
	_place_glb(geom, BONFIRE_SCENE, Vector3(-3.8, 0.0, 82.0), Vector3.ONE * 3.8, 15.0)
	_add_flicker_light(geom, Vector3(-3.8, 1.6, 82.0), Color(1.0, 0.56, 0.18), 16.0)
	_place_glb(geom, HOUSE_SCENE, Vector3(-11.0, 0.0, 87.0), Vector3.ONE * 2.5, 42.0)
	_place_glb(geom, CART_SCENE, Vector3(8.5, 0.0, 74.5), Vector3.ONE * 2.6, -32.0)
	_place_glb(geom, BARREL_SCENE, Vector3(-6.8, 0.0, 79.5), Vector3.ONE * 1.0, 0.0)
	_place_glb(geom, BARREL_SCENE, Vector3(-7.6, 0.0, 80.6), Vector3.ONE * 0.9, 25.0)
	_add_waypoint(geom, Vector3(7.5, 0.0, 84.0))

	_kaelen_npc = _add_interactable(InteractableProp.PropType.QUEST_NPC, "kaelen", "Yaşlı Gözcü Kaelen", Vector3(3.4, 0.0, 80.5), 1)
	_add_interactable(InteractableProp.PropType.LORE_STONE, "lore_camp", "Yanan Gökyüzü", Vector3(-5.8, 0.0, 72.5), 1)
	_add_interactable(InteractableProp.PropType.CHEST, "camp_chest", "Terk Edilmiş Sandık", Vector3(-9.2, 0.0, 76.5), 1)

	# ==========================================================================
	# BÖLGE 2 (Z: +66..+24): LANETLİ MEZARLIK
	# ==========================================================================
	for z_f: float in [60.0, 54.0, 48.0, 42.0, 36.0, 30.0]:
		_place_glb(geom, FENCE_SCENE, Vector3(-7.2, 1.0, z_f), Vector3.ONE * 1.45, 90.0)
		_place_glb(geom, FENCE_SCENE, Vector3(7.2, 1.0, z_f), Vector3.ONE * 1.45, 90.0)

	var dead_trees: Array[Array] = [
		[TREE_1, Vector3(-10.2, 0.0, 61.0), 3.1, 15.0],
		[TREE_2, Vector3(10.0, 0.0, 56.0), 2.9, 75.0],
		[TREE_3, Vector3(-10.4, 0.0, 49.5), 3.2, 140.0],
		[TREE_1, Vector3(10.5, 0.0, 43.0), 2.8, 210.0],
		[TREE_2, Vector3(-9.8, 0.0, 36.5), 3.0, 45.0],
		[TREE_3, Vector3(9.8, 0.0, 30.5), 2.7, 300.0],
	]
	for t_info: Array in dead_trees:
		_place_glb(geom, t_info[0] as PackedScene, t_info[1] as Vector3, Vector3.ONE * float(t_info[2]), float(t_info[3]))

	_place_glb(geom, COLUMN_BROKEN, Vector3(-8.8, 0.0, 57.0), Vector3.ONE * 1.25, 35.0)
	_place_glb(geom, COLUMN_BROKEN2, Vector3(8.8, 0.0, 47.0), Vector3.ONE * 1.25, -40.0)
	_place_glb(geom, ROCK_1, Vector3(-9.5, 0.0, 52.0), Vector3.ONE * 2.2, 20.0)
	_place_glb(geom, ROCK_2, Vector3(9.4, 0.0, 37.0), Vector3.ONE * 2.4, 110.0)
	_place_glb(geom, ROCK_3, Vector3(-8.6, 0.0, 41.0), Vector3.ONE * 2.0, 65.0)
	_place_glb(geom, BONES_SCENE, Vector3(-4.2, 0.0, 54.0), Vector3.ONE * 1.1, 18.0)
	_place_glb(geom, SKULL_SCENE, Vector3(4.5, 0.0, 46.5), Vector3.ONE * 1.3, -30.0)
	_place_glb(geom, BONES_SCENE, Vector3(4.0, 0.0, 32.0), Vector3.ONE * 1.15, 72.0)

	var gy_candelabrums: Array[Vector3] = [
		Vector3(-5.0, 0.0, 67.5), Vector3(5.0, 0.0, 67.5),
		Vector3(-5.6, 0.0, 52.0), Vector3(5.6, 0.0, 40.0),
		Vector3(-5.6, 0.0, 28.5), Vector3(5.6, 0.0, 28.5),
	]
	for i: int in gy_candelabrums.size():
		var lp: Vector3 = gy_candelabrums[i]
		_place_glb(geom, CANDELABRUM_SCENE, lp, Vector3.ONE * 1.55, 0.0)
		if i in [0, 2, 3, 5]:
			_add_flicker_light(geom, lp + Vector3(0.0, 2.8, 0.0), Color(1.0, 0.58, 0.22), 15.0)

	_add_interactable(InteractableProp.PropType.LORE_STONE, "lore_bridge", "Gözcülerin Savunması", Vector3(4.8, 0.0, 43.0), 1)
	_add_interactable(InteractableProp.PropType.SHRINE_FRENZY, "shrine_frenzy", "Öfke Sunağı", Vector3(-4.5, 0.0, 48.0), 1)
	_add_breakable_cluster(Vector3(-4.8, 0.0, 58.0), 1)
	_add_breakable_cluster(Vector3(4.8, 0.0, 34.0), 1)

	# ==========================================================================
	# BÖLGE 3 (Z: +24..-16): YIKIK KÖY & KÜL KÖPRÜSÜ
	# ==========================================================================
	_place_glb(geom, HOUSE_SCENE, Vector3(-12.0, 0.0, 12.5), Vector3.ONE * 2.6, 76.0)
	_place_glb(geom, HOUSE_SCENE, Vector3(12.0, 0.0, 2.0), Vector3.ONE * 2.5, -104.0)
	_place_glb(geom, CART_SCENE, Vector3(-7.4, 0.0, 16.0), Vector3.ONE * 2.5, 22.0)
	_place_glb(geom, CART_SCENE, Vector3(8.2, 0.0, -9.5), Vector3.ONE * 2.4, -48.0)
	_place_glb(geom, BONFIRE_SCENE, Vector3(-3.2, 0.0, -4.5), Vector3.ONE * 3.4, 28.0)
	_add_flicker_light(geom, Vector3(-3.2, 1.6, -4.5), Color(1.0, 0.54, 0.20), 16.0)
	_place_glb(geom, BARREL_SCENE, Vector3(-5.8, 0.0, -2.8), Vector3.ONE * 1.0, 12.0)
	_place_glb(geom, BARREL_SCENE, Vector3(-6.4, 0.0, -4.0), Vector3.ONE * 0.9, 44.0)
	_place_glb(geom, TREE_1, Vector3(-11.8, 0.0, -7.5), Vector3.ONE * 3.0, 55.0)
	_place_glb(geom, TREE_2, Vector3(12.2, 0.0, 16.5), Vector3.ONE * 2.8, 175.0)
	_place_glb(geom, ROCK_2, Vector3(-12.2, 0.0, 2.0), Vector3.ONE * 2.1, 35.0)
	_place_glb(geom, BONES_SCENE, Vector3(4.5, 0.0, 10.5), Vector3.ONE * 1.2, 18.0)
	_place_glb(geom, SKULL_SCENE, Vector3(-4.2, 0.0, 6.5), Vector3.ONE * 1.35, -25.0)

	_lyra_npc = _add_interactable(InteractableProp.PropType.NPC_SCOUT, "lyra", "Yaralı İzci Lyra", Vector3(0.0, 0.0, -4.5), 1)
	_add_interactable(InteractableProp.PropType.HEALING_WELL, "village_well", "Köy Şifa Çeşmesi", Vector3(9.5, 0.0, 13.5), 1)
	_add_interactable(InteractableProp.PropType.LORE_STONE, "lore_vaelor", "Vaelor'un İhaneti", Vector3(-10.2, 0.0, 1.5), 2)
	_add_interactable(InteractableProp.PropType.CHEST, "village_chest", "Köy Sandığı", Vector3(11.6, 0.0, -10.5), 2)
	_add_interactable(InteractableProp.PropType.SHRINE_GREED, "shrine_greed", "Servet Sunağı", Vector3(9.4, 0.0, 4.5), 2)
	_add_breakable_cluster(Vector3(-6.2, 0.0, 12.5), 2)

	# ==========================================================================
	# BÖLGE 4 (Z: -16..-62): YIKIK KATEDRAL AVLUSU & ARA BOSS VAELOR
	# ==========================================================================
	for col_pos: Vector3 in [
		Vector3(-9.5, 0.0, -26.0), Vector3(9.5, 0.0, -26.0),
		Vector3(-9.5, 0.0, -42.0), Vector3(9.5, 0.0, -42.0),
		Vector3(-9.5, 0.0, -54.0), Vector3(9.5, 0.0, -54.0),
	]:
		_add_sculpted_column_obstacle(walls, col_pos)
		_place_glb(geom, BANNER_WALL, col_pos + Vector3(0.0, 4.4, 1.15), Vector3.ONE * 1.0, 0.0)

	_place_glb(geom, STATUE_HORSE, Vector3(-15.0, 0.0, -34.0), Vector3.ONE * 0.92, 90.0)
	_place_glb(geom, STATUE_HORSE, Vector3(15.0, 0.0, -34.0), Vector3.ONE * 0.92, -90.0)
	_place_glb(geom, COLUMN_BROKEN, Vector3(-14.5, 0.0, -48.0), Vector3.ONE * 1.35, 25.0)
	_place_glb(geom, COLUMN_BROKEN2, Vector3(14.5, 0.0, -48.0), Vector3.ONE * 1.35, -35.0)
	_place_glb(geom, CANDELABRUM_SCENE, Vector3(-5.8, 0.0, -45.0), Vector3.ONE * 1.6, 0.0)
	_place_glb(geom, CANDELABRUM_SCENE, Vector3(5.8, 0.0, -45.0), Vector3.ONE * 1.6, 0.0)
	_add_flicker_light(geom, Vector3(0.0, 3.6, -45.0), Color(0.95, 0.30, 0.38), 18.0)

	_add_moonlight_shaft(geom, Vector3(-3.5, 0.0, -29.0))
	_add_moonlight_shaft(geom, Vector3(4.2, 0.0, -45.0))

	_add_interactable(InteractableProp.PropType.CHEST, "courtyard_chest_w", "Katedral Sandığı", Vector3(-15.0, 0.0, -55.0), 2)
	_add_interactable(InteractableProp.PropType.CHEST, "courtyard_chest_e", "Katedral Sandığı", Vector3(15.0, 0.0, -23.0), 2)
	_add_interactable(InteractableProp.PropType.SHRINE_PROTECTION, "shrine_protection", "Koruma Sunağı", Vector3(-13.0, 0.0, -37.0), 2)
	_add_breakable_cluster(Vector3(12.2, 0.0, -47.0), 2)

	# ==========================================================================
	# BÖLGE 5 (Z: -62..-104): KAN MÜHÜRLERİ GALERİSİ
	# ==========================================================================
	for g_col: Vector3 in [
		Vector3(-7.8, 0.0, -73.0), Vector3(7.8, 0.0, -73.0),
		Vector3(-7.8, 0.0, -84.0), Vector3(7.8, 0.0, -84.0),
		Vector3(-8.5, 0.0, -95.0), Vector3(8.5, 0.0, -95.0),
	]:
		_add_sculpted_column_obstacle(walls, g_col)
		_place_glb(geom, BANNER_WALL, g_col + Vector3(0.0, 4.4, 1.15), Vector3.ONE * 1.0, 0.0)

	_place_glb(geom, COLUMN_BROKEN, Vector3(-14.8, 0.0, -91.0), Vector3.ONE * 1.35, 30.0)
	_place_glb(geom, COLUMN_BROKEN2, Vector3(14.8, 0.0, -74.0), Vector3.ONE * 1.35, -30.0)
	_add_moonlight_shaft(geom, Vector3(0.0, 0.0, -82.0))

	_add_interactable(InteractableProp.PropType.HEALING_WELL, "gallery_well", "Galeri Şifa Çeşmesi", Vector3(0.0, 0.0, -70.0), 2)
	_add_interactable(InteractableProp.PropType.LORE_STONE, "lore_malakor", "Malakor'un Uyanışı", Vector3(-12.5, 0.0, -71.5), 2)
	_add_interactable(InteractableProp.PropType.RUNE_SHRINE, "seal_west", "Batı Kan Mührü", Vector3(-13.5, 0.0, -84.0), 2)
	_add_interactable(InteractableProp.PropType.RUNE_SHRINE, "seal_east", "Doğu Kan Mührü", Vector3(13.5, 0.0, -84.0), 2)
	_add_interactable(InteractableProp.PropType.RUNE_SHRINE, "seal_north", "Kuzey Kan Mührü", Vector3(0.0, 0.0, -95.5), 2)
	_add_interactable(InteractableProp.PropType.CHEST, "gallery_chest", "Kan Galerisi Sandığı", Vector3(14.8, 0.0, -96.5), 3)

	# ==========================================================================
	# BÖLGE 6 (Z: -104..-146): KÜL SUNAĞI / EJDERHA BOSS TAPINAĞI
	# ==========================================================================
	var sanctum_cols: Array[Vector3] = [
		Vector3(-11.5, 0.0, -114.0), Vector3(11.5, 0.0, -114.0),
		Vector3(-13.5, 0.0, -125.0), Vector3(13.5, 0.0, -125.0),
		Vector3(-10.5, 0.0, -137.0), Vector3(10.5, 0.0, -137.0),
	]
	for i: int in sanctum_cols.size():
		var b_pos: Vector3 = sanctum_cols[i]
		_add_sculpted_column_obstacle(walls, b_pos)
		_place_glb(geom, CANDELABRUM_SCENE, b_pos + Vector3(0.0, 0.0, 1.8), Vector3.ONE * 1.65, 0.0)
		if i in [0, 1, 4, 5]:
			_add_flicker_light(geom, b_pos + Vector3(0.0, 3.0, 1.8), Color(1.0, 0.36, 0.14), 17.5)

	_place_glb(geom, ARCH_SCENE, Vector3(0.0, 0.0, -142.5), Vector3(3.4, 2.3, 2.2), 0.0)
	_place_glb(geom, BONES_SCENE, Vector3(-6.5, 0.0, -133.0), Vector3.ONE * 1.5, 25.0)
	_place_glb(geom, BONES_SCENE, Vector3(6.5, 0.0, -133.0), Vector3.ONE * 1.5, -40.0)
	_place_glb(geom, SKULL_SCENE, Vector3(-4.0, 0.0, -120.0), Vector3.ONE * 1.6, 15.0)


# ==============================================================================
# 6 BÖLGELİ DÜŞMAN, ARA BOSS & EJDERHA BOSS YERLEŞİMİ
# ==============================================================================

func _populate_monsters() -> void:
	# Bölge 2: Lanetli Mezarlık (12 düşman — görev 10 ister)
	_spawn_pack("graveyard", Vector3(-1.2, 0.0, 56.0), ["melee", "melee", "melee"], 1, false)
	_spawn_pack("graveyard", Vector3(1.4, 0.0, 46.5), ["melee", "runner", "runner"], 1, false)
	_spawn_pack("graveyard", Vector3(-1.5, 0.0, 37.5), ["melee", "runner", "ranged", "ranged"], 1, false)
	_spawn_monster("graveyard", Vector3(-2.6, 0.0, 29.5), "melee", 1, false, "")
	_spawn_monster("graveyard", Vector3(0.0, 0.0, 28.0), "golem", 1, true, "Mezar Bekçisi")

	# Bölge 3: Yıkık Köy (7 yağmacı — görev 6 ister)
	_spawn_pack("village", Vector3(0.0, 0.0, 15.0), ["runner", "runner", "melee"], 2, false)
	_spawn_pack("village", Vector3(-6.5, 0.0, 5.5), ["melee", "ranged"], 2, false)
	_spawn_pack("village", Vector3(5.8, 0.0, -2.0), ["runner", "ranged"], 2, false)

	# Bölge 4: Yıkık Katedral Avlusu & Ara Boss Kara Şövalye Vaelor
	_spawn_pack("courtyard", Vector3(0.0, 0.0, -24.5), ["melee", "melee", "ranged"], 2, false)
	_spawn_monster("courtyard", Vector3(-6.2, 0.0, -39.5), "melee", 2, false, "")
	_spawn_monster("courtyard", Vector3(6.2, 0.0, -39.5), "ranged", 2, false, "")
	_vaelor_enemy = _spawn_monster("vaelor", Vector3(0.0, 0.0, -45.0), "miniboss", 2, false, "Kara Şövalye Vaelor")

	# Bölge 5: Kan Mühürleri Galerisi
	_spawn_pack("gallery", Vector3(-11.0, 0.0, -82.0), ["melee", "melee", "runner", "ranged"], 2, false)
	_spawn_pack("gallery", Vector3(11.0, 0.0, -82.0), ["melee", "ranged", "golem"], 2, false)
	_spawn_pack("gallery", Vector3(0.0, 0.0, -91.5), ["melee", "runner", "runner"], 3, false)
	_spawn_monster("gallery", Vector3(0.0, 0.0, -96.5), "ranged", 3, true, "Kan Rahibi")

	# Bölge 6: Son Boss — Kül Lordu Malakor
	_boss_enemy = _spawn_monster("sanctum", Vector3(0.0, 0.0, -128.0), "boss", 3, false, "Kül Lordu Malakor")
	_boss_enemy.boss_summon_requested.connect(_on_boss_summon_requested)


func _spawn_pack(zone_tag: String, center: Vector3, types: Array[String], tier: int, elite_first: bool) -> void:
	for i: int in types.size():
		var ang: float = TAU * float(i) / float(maxi(types.size(), 1))
		var r: float = 0.0 if i == 0 and types.size() == 1 else 2.2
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
	enemy.aggro_range = 18.0 if arch.is_boss else (16.0 if arch.is_miniboss else 14.5)
	enemy.killed.connect(_on_monster_killed)
	enemies_container.add_child(enemy)
	enemy.global_position = pos
	return enemy


func _on_boss_summon_requested(origin: Vector3) -> void:
	if not multiplayer.is_server():
		return
	AudioManager.play_combat("slam", origin)
	for i: int in 3:
		var ang: float = TAU * float(i) / 3.0
		var pos := Vector3(origin.x + cos(ang) * 4.8, 0.0, origin.z + sin(ang) * 4.8)
		var m: Enemy = _spawn_monster("sanctum", pos, "runner" if i != 1 else "ranged", 2, false, "")
		m.wake_up()
		VfxHelper.spawn_ring(enemies_container, pos, 1.5, Color(1.0, 0.3, 0.12), 0.45)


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
	var tier: int = 3 if (enemy.is_boss or enemy.zone_tag == "gallery") else (2 if enemy.zone_tag in ["village", "courtyard", "vaelor"] else 1)

	if enemy.is_boss:
		AudioManager.play_music("dread")
		LootDrop.spawn_equipment(self, pos, LootItem.roll_item(3, LootItem.Rarity.LEGENDARY))
		LootDrop.spawn_equipment(self, pos, LootItem.roll_item(3, LootItem.Rarity.RARE))
		LootDrop.spawn_equipment(self, pos, LootItem.roll_item(3, LootItem.Rarity.RARE))
		for i: int in 3:
			LootDrop.spawn_gold(self, pos, 65)
	elif enemy.is_miniboss:
		LootDrop.spawn_equipment(self, pos, LootItem.roll_item(3, LootItem.Rarity.RARE))
		LootDrop.spawn_equipment(self, pos, LootItem.roll_item(2, LootItem.Rarity.RARE))
		LootDrop.spawn_gold(self, pos, gold_reward)
		LootDrop.spawn_potion(self, pos)
	elif enemy.is_elite:
		LootDrop.spawn_equipment(self, pos, LootItem.roll_item(tier, LootItem.Rarity.RARE))
		LootDrop.spawn_gold(self, pos, gold_reward)
		LootDrop.spawn_potion(self, pos)
	else:
		if randf() < 0.72:
			LootDrop.spawn_gold(self, pos, gold_reward)
		if randf() < 0.24:
			LootDrop.spawn_potion(self, pos)
		if randf() < 0.28:
			LootDrop.spawn_equipment(self, pos, LootItem.roll_item(tier))

	quest_manager.on_enemy_killed(enemy.zone_tag, enemy.is_boss, player, enemy.is_miniboss)


# ==============================================================================
# YARDIMCI YERLEŞTİRİCİLER
# ==============================================================================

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
	light.light_energy = 2.8
	light.omni_range = light_range
	light.position = pos
	parent.add_child(light)
	_flicker_lights.append(light)


func _add_moonlight_shaft(parent: Node3D, pos: Vector3) -> void:
	var shaft := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.4
	cyl.bottom_radius = 3.2
	cyl.height = 14.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_color = Color(0.45, 0.58, 0.92, 0.055)
	cyl.material = mat
	shaft.mesh = cyl
	shaft.position = Vector3(pos.x, 6.5, pos.z)
	shaft.rotation_degrees = Vector3(18.0, 0.0, -14.0)
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(shaft)


func _add_waypoint(parent: Node3D, pos: Vector3) -> void:
	var wp := Node3D.new()
	wp.position = pos
	parent.add_child(wp)

	var rune := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.25
	torus.outer_radius = 1.45
	var r_mat := StylizedRig.make_unit_material(Color(0.32, 0.78, 1.0), Color.WHITE, 0.1, 0.2, Color(0.25, 0.72, 1.0), 2.8)
	rune.mesh = torus
	rune.material_override = r_mat
	rune.position = Vector3(0.0, 0.12, 0.0)
	wp.add_child(rune)

	var light := OmniLight3D.new()
	light.light_color = Color(0.35, 0.78, 1.0)
	light.light_energy = 2.0
	light.omni_range = 9.0
	light.position = Vector3(0.0, 1.2, 0.0)
	wp.add_child(light)


func _build_ash_particles() -> void:
	var ash := GPUParticles3D.new()
	ash.name = "FallingAsh"
	ash.amount = 220
	ash.lifetime = 6.5
	ash.preprocess = 3.0
	ash.visibility_aabb = AABB(Vector3(-28, -2, -126), Vector3(56, 16, 252))

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(20.0, 4.0, 120.0)
	pm.direction = Vector3(0.18, -0.85, 0.12)
	pm.spread = 28.0
	pm.initial_velocity_min = 0.5
	pm.initial_velocity_max = 1.4
	pm.gravity = Vector3(0.0, -0.15, 0.0)
	pm.scale_min = 0.06
	pm.scale_max = 0.15
	ash.process_material = pm

	var flake := SphereMesh.new()
	flake.radius = 0.45
	flake.height = 0.9
	flake.radial_segments = 5
	flake.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(1.0, 0.52, 0.22, 0.72)
	flake.material = mat
	ash.draw_pass_1 = flake
	ash.position = Vector3(0.0, 6.0, -25.0)
	add_child(ash)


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
