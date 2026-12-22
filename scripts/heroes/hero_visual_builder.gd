class_name HeroVisualBuilder
extends RefCounted
## 5 kahraman (Barok, Veyra, Solarion, Korgath, Aelira) için iskeletli ve animasyonlu 3D modelleri yükler
## ve Diablo karanlık gotik atmosferine uyarlar. Hepsi kendi modelleriyle
## (Meshy + Mixamo, koddan çizilen silahlar) görünür. Model yüklenemezse CC0 Quaternius
## modeline düşülür.

const SPELL_ZONE_SHADER: Shader = preload("res://scenes/shaders/spell_zone.gdshader")
const WARRIOR_SCENE: PackedScene = preload("res://assets/models/characters/Warrior.gltf")
const RANGER_SCENE: PackedScene = preload("res://assets/models/characters/Ranger.gltf")
const WIZARD_SCENE: PackedScene = preload("res://assets/models/characters/Wizard.gltf")

## Kendi modeli olan kahramanlar (Meshy + Mixamo). Klasörde <ad>.fbx ve anims/<rol>.fbx durur.
## Sadece seçilince yüklenir. Kaynak ve lisans: klasördeki CREDITS.md.
const BAROK_MODEL_DIR: String = "res://assets/heroes/barok/model/"
const SOLARION_MODEL_DIR: String = "res://assets/heroes/solarion/model/"
const VEYRA_MODEL_DIR: String = "res://assets/heroes/veyra/model/"
const KORGATH_MODEL_DIR: String = "res://assets/heroes/korgath/model/"
const AELIRA_MODEL_DIR: String = "res://assets/heroes/aelira/model/"
## Veyra'nın animasyon dosyalarının adları rol adı değil (eski Hero sistemi de kullanıyor,
## scenes/heroes/veyra/veyra.tscn). Rol -> anims/ altındaki dosya adı.
## Q/W/R için ayrı klip yok: atış klibi; E (Ayaz Sıçraması) ve kaçış için dalış klibi.
const VEYRA_CLIP_FILES: Dictionary = {
	"idle": "standing_idle_01",
	"run": "standing_run_forward",
	"attack": "standing_aim_recoil",
	"evade": "standing_dive_forward",
	"death": "standing_death_backward_01",
	"skill_q": "standing_aim_recoil",
	"skill_w": "standing_draw_arrow",
	"skill_e": "standing_dive_forward",
	"skill_r": "standing_aim_recoil",
}
const MIXAMO_ROLES: PackedStringArray = [
	"idle", "run", "attack", "evade", "death", "skill_q", "skill_w", "skill_e", "skill_r",
]
## Klibin oynayan kısmı ve süresi: Vector3(başlangıç oranı, bitiş oranı, süre sn).
const BAROK_TIMING: Dictionary = {
	"attack": Vector3(0.05, 0.7, 0.55),
	"skill_q": Vector3(0.0, 0.7, 0.6),
	"skill_w": Vector3(0.0, 1.0, 0.9),
	"skill_e": Vector3(0.1, 0.75, 0.8),
	"skill_r": Vector3(0.3, 0.85, 1.0),
	"evade": Vector3(0.0, 0.75, 0.4),
}
## Normal vuruş komboları, alanlar: StylizedRig.set_attack_combo.
## Oranlar kliplerde silah ucunun en hızlı ve hedefe en yakın olduğu kareden ölçüldü.
const BAROK_COMBO: Array[Dictionary] = [
	# Sağ üstten sola inen kesik.
	{"clip": "attack", "start": 0.29, "impact": 0.49, "end": 0.74, "yaw": 6.0, "lunge": 0.16, "wrist": 45.0},
	# Soldan sağa yatay savuruş.
	{"clip": "skill_q", "start": 0.38, "impact": 0.48, "end": 0.64, "yaw": -8.0, "lunge": 0.2},
	# Yukarıdan aşağı ağır indirme.
	{"clip": "skill_r", "start": 0.63, "impact": 0.712, "end": 0.84, "yaw": 4.0, "lunge": 0.26},
]
const KORGATH_COMBO: Array[Dictionary] = [
	# Sağ kroşe.
	{"clip": "attack", "start": 0.15, "impact": 0.25, "end": 0.6, "yaw": 8.0, "lunge": 0.2},
	# Soldan sağa iki kollu savuruş.
	{"clip": "skill_q", "start": 0.53, "impact": 0.605, "end": 0.66, "yaw": -8.0, "lunge": 0.22},
	# İki yumrukla yukarıdan ezme.
	{"clip": "skill_r", "start": 0.245, "impact": 0.318, "end": 0.48, "lunge": 0.3},
]
## Kılıç ele tam dik durmaz, namlu parmaklara doğru yatar; dik olunca isabette ucu geriye bakıyordu.
const BAROK_SWORD_ROTATION: Vector3 = Vector3(0.0, 0.0, -55.0)
const SOLARION_TIMING: Dictionary = {
	"attack": Vector3(0.15, 0.6, 0.6),
	"skill_q": Vector3(0.15, 0.6, 0.65),
	"skill_w": Vector3(0.1, 0.6, 0.8),
	"skill_e": Vector3(0.1, 0.5, 0.5),
	"skill_r": Vector3(0.05, 0.6, 1.0),
	"evade": Vector3(0.0, 0.8, 0.45),
}
const VEYRA_TIMING: Dictionary = {
	"attack": Vector3(0.0, 1.0, 0.5),
	"skill_q": Vector3(0.0, 1.0, 0.5),
	"skill_w": Vector3(0.0, 1.0, 0.8),
	"skill_e": Vector3(0.0, 0.7, 0.6),
	"skill_r": Vector3(0.0, 1.0, 0.7),
	"evade": Vector3(0.0, 0.7, 0.45),
}
const KORGATH_TIMING: Dictionary = {
	"attack": Vector3(0.15, 0.7, 0.45),
	"skill_q": Vector3(0.58, 0.87, 0.6),
	"skill_w": Vector3(0.14, 0.5, 0.9),
	# Oyun kahramanı hedefe anında götürür; klip sıçramanın tepesinden başlar, üstüne çakılır.
	"skill_e": Vector3(0.27, 0.64, 0.6),
	"skill_r": Vector3(0.16, 0.5, 0.9),
	"evade": Vector3(0.05, 0.75, 0.45),
}
const AELIRA_TIMING: Dictionary = {
	"attack": Vector3(0.12, 0.6, 0.55),
	"skill_q": Vector3(0.2, 0.65, 0.65),
	"skill_w": Vector3(0.2, 0.68, 0.8),
	"skill_e": Vector3(0.17, 0.55, 0.7),
	"skill_r": Vector3(0.1, 0.88, 1.1),
	"evade": Vector3(0.1, 0.85, 0.45),
}
## Asasının taşı zümrüt yeşili, Solarion'un ateş küresinden ayrılsın diye.
const AELIRA_ORB_COLOR: Color = Color(0.05, 0.7, 0.3)
## Kol aşağıdayken asanın tepesi öne ve yukarı baksın (yere paralel durmasın).
const AELIRA_STAFF_ROTATION: Vector3 = Vector3(0.0, 0.0, -110.0)
## Veyra'nın yayı sol elde; dönüş ve kayma eski sistemle aynı (veyra.tscn > HeroModel).
const VEYRA_BOW_ROTATION: Vector3 = Vector3(75.4, -97.4, 56.8)
const VEYRA_BOW_OFFSET: Vector3 = Vector3(0.0, 0.08, 0.0)
## Silahın el kemiğine göre yeri: avucun ortası (metre).
const HAND_GRIP_OFFSET: Vector3 = Vector3(0.0, 0.085, 0.025)


static func apply_hero_visuals(player: Node3D, body_mesh: MeshInstance3D, hero: ArpgHeroData) -> StylizedRig:
	var old_visuals := player.get_node_or_null("HeroVisuals")
	if old_visuals != null:
		# Önce ağaçtan çıkar: queue_free kare sonuna kadar bekler. Çıkarılmazsa
		# yeni rig "HeroVisuals" adını alamaz ve sonraki değişimde eski model kalır (#44).
		player.remove_child(old_visuals)
		old_visuals.queue_free()

	if body_mesh != null:
		body_mesh.visible = false

	var rig := StylizedRig.new()
	rig.name = "HeroVisuals"
	player.add_child(rig)

	_add_hero_ground_ring(rig, hero.accent_color)

	match hero.id:
		"barok":
			if rig.bind_mixamo_model(
				load(BAROK_MODEL_DIR + "barok.fbx") as PackedScene,
				2.15,
				Color(0.95, 0.94, 0.92),
				_load_mixamo_clips(BAROK_MODEL_DIR),
				BAROK_TIMING
			) != null:
				rig.set_wrist_item(rig.attach_to_bone(&"mixamorig_RightHand", SwordModel.new(), BAROK_SWORD_ROTATION, HAND_GRIP_OFFSET))
				rig.set_attack_combo(BAROK_COMBO)
				rig.attach_to_bone(&"mixamorig_LeftForeArm", ShieldModel.new(), Vector3(0.0, 180.0, -90.0), Vector3(0.0, 0.14, 0.0))
			else:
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
			if rig.bind_mixamo_model(
				load(VEYRA_MODEL_DIR + "veyra.fbx") as PackedScene,
				1.96,
				Color(0.95, 0.96, 1.0),
				_load_named_clips(VEYRA_MODEL_DIR, VEYRA_CLIP_FILES),
				VEYRA_TIMING
			) != null:
				rig.attach_to_bone(&"mixamorig_LeftHand", BowModel.new(), VEYRA_BOW_ROTATION, VEYRA_BOW_OFFSET)
			else:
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
			if rig.bind_mixamo_model(
				load(SOLARION_MODEL_DIR + "solarion.fbx") as PackedScene,
				2.08,
				Color(1.0, 0.97, 0.95),
				_load_mixamo_clips(SOLARION_MODEL_DIR),
				SOLARION_TIMING
			) != null:
				rig.attach_to_bone(&"mixamorig_RightHand", StaffModel.new(), Vector3(0.0, 0.0, -90.0), HAND_GRIP_OFFSET)
			else:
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
		"korgath":
			var korgath_path: String = KORGATH_MODEL_DIR + "korgath.fbx"
			var korgath_scene: PackedScene = null
			if ResourceLoader.exists(korgath_path):
				korgath_scene = load(korgath_path) as PackedScene
			if rig.bind_mixamo_model(
				korgath_scene,
				2.35,
				Color(0.95, 0.95, 0.93),
				_load_mixamo_clips(KORGATH_MODEL_DIR),
				KORGATH_TIMING
			) != null:
				rig.set_attack_combo(KORGATH_COMBO)
			else:
				rig.bind_glb_model(
					WARRIOR_SCENE,
					2.35,
					Color(0.72, 0.8, 0.68),
					["Idle_Weapon", "Idle"],
					["Run_Weapon", "Run", "Walk"],
					["Punch", "Sword_Attack"],
					["Sword_Attack2", "Sword_Attack"]
				)
		"aelira":
			var aelira_path: String = AELIRA_MODEL_DIR + "aelira.fbx"
			var aelira_scene: PackedScene = null
			if ResourceLoader.exists(aelira_path):
				aelira_scene = load(aelira_path) as PackedScene
			if rig.bind_mixamo_model(
				aelira_scene,
				1.98,
				Color(0.96, 0.98, 0.96),
				_load_mixamo_clips(AELIRA_MODEL_DIR),
				AELIRA_TIMING
			) != null:
				var aelira_staff := StaffModel.new()
				aelira_staff.orb_color = AELIRA_ORB_COLOR
				aelira_staff.orb_glow = 1.2
				rig.attach_to_bone(&"mixamorig_RightHand", aelira_staff, AELIRA_STAFF_ROTATION, HAND_GRIP_OFFSET)
			else:
				rig.bind_glb_model(
					WIZARD_SCENE,
					1.98,
					Color(0.78, 1.0, 0.86),
					["Idle_Weapon", "Idle"],
					["Run_Weapon", "Run", "Walk"],
					["Staff_Attack", "Spell1"],
					["Spell2", "Spell1"]
				)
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


## Klasördeki anims/<rol>.fbx dosyalarını yükler (rol -> PackedScene). Olmayan dosya atlanır.
static func _load_mixamo_clips(model_dir: String) -> Dictionary:
	var clips: Dictionary = {}
	for role: String in MIXAMO_ROLES:
		var path: String = model_dir + "anims/" + role + ".fbx"
		if ResourceLoader.exists(path):
			clips[role] = load(path)
	return clips


## Dosya adları rol adından farklıysa: files rol -> dosya adı (uzantısız). Olmayan atlanır.
static func _load_named_clips(model_dir: String, files: Dictionary) -> Dictionary:
	var clips: Dictionary = {}
	for role: String in files:
		var path: String = model_dir + "anims/" + str(files[role]) + ".fbx"
		if ResourceLoader.exists(path):
			clips[role] = load(path)
	return clips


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
