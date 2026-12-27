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
## Klibin oynayan kısmı ve süresi: Vector3(başlangıç oranı, bitiş oranı, süre sn). Yetenekler SKILL_CASTS'te.
const BAROK_TIMING: Dictionary = {
	"attack": Vector3(0.05, 0.7, 0.55),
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
## Silahı sırttan alma hareketleri ve sırttaki yerleri (HeroGear).
const BACK_BONE: StringName = &"mixamorig_Spine2"
const BAROK_DRAW: Dictionary = {"clip": "attack", "start": 0.1, "impact": 0.29, "end": 0.46, "windup": 0.45, "recovery": 0.5}
const BAROK_BACK_ROTATION: Vector3 = Vector3(0.0, 0.0, -150.0)
const BAROK_BACK_OFFSET: Vector3 = Vector3(-0.24, 0.42, -0.26)
const SOLARION_DRAW: Dictionary = {"clip": "skill_r", "start": 0.06, "impact": 0.14, "end": 0.18, "windup": 0.4, "recovery": 0.4}
const SOLARION_BACK_ROTATION: Vector3 = Vector3(0.0, 0.0, 24.0)
const SOLARION_BACK_OFFSET: Vector3 = Vector3(0.0, -0.1, -0.28)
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
	"evade": Vector3(0.0, 0.8, 0.45),
}
const VEYRA_TIMING: Dictionary = {
	"attack": Vector3(0.0, 1.0, 0.5),
	"evade": Vector3(0.0, 0.7, 0.45),
}
const KORGATH_TIMING: Dictionary = {
	"attack": Vector3(0.15, 0.7, 0.45),
	"evade": Vector3(0.05, 0.75, 0.45),
}
const AELIRA_TIMING: Dictionary = {
	"attack": Vector3(0.12, 0.6, 0.55),
	"evade": Vector3(0.1, 0.85, 0.45),
}
## Yetenek animasyonları, alanlar: StylizedRig.set_skill_casts. Büyü windup sonunda (impact karesinde) çıkar;
## E'lerde windup yolculuğun süresidir, impact yere inme karesidir. Oranlar kliplerin karelerine bakılarak seçildi.
const SKILL_CASTS: Dictionary[String, Dictionary] = {
	# --- Barok ---
	# Kalkan omuz arkasından öne çarpar.
	"barok_q": {
		"clip": "skill_q", "start": 0.52, "impact": 0.745, "end": 0.86, "windup": 0.15, "recovery": 0.32,
		"lunge": 0.3, "yaw": -26.0, "pitch": 8.0, "shake": 0.16,
	},
	# Block Idle klibi durağandır; kalkanı kapatma ve yere basma hissini koddan verilen poz yapar.
	"barok_w": {
		"clip": "skill_w", "start": 0.0, "impact": 0.1, "end": 0.35, "windup": 0.14, "recovery": 0.3,
		"lunge": 0.16, "yaw": -18.0, "pitch": 11.0, "lift": 0.12, "shake": 0.14,
	},
	"barok_e": {
		"clip": "skill_e", "start": 0.17, "impact": 0.55, "end": 0.8, "windup": 0.24, "recovery": 0.4, "ease": 1.0,
		"lift": -0.35, "pitch": 6.0, "shake": 0.24,
	},
	"barok_r": {
		"clip": "skill_r", "start": 0.5, "impact": 0.72, "end": 0.86, "windup": 0.22, "recovery": 0.45, "ease": 1.2,
		"lift": 0.2, "lunge": 0.14, "shake": 0.34,
	},
	# --- Veyra: önce yay germe klibi, sonra bırakma klibi ---
	"veyra_q": {
		"clip": "skill_q", "start": 0.0, "impact": 0.2, "end": 0.7, "windup": 0.14, "recovery": 0.34,
		"draw_clip": "skill_w", "draw_start": 0.76, "draw_end": 1.0, "lunge": -0.14, "shake": 0.08,
	},
	# Oku göğe atar.
	"veyra_w": {
		"clip": "skill_r", "start": 0.0, "impact": 0.2, "end": 0.7, "windup": 0.18, "recovery": 0.34,
		"draw_clip": "skill_w", "draw_start": 0.66, "draw_end": 1.0, "lunge": -0.08, "pitch": -20.0,
	},
	"veyra_e": {
		"clip": "skill_e", "start": 0.12, "impact": 0.6, "end": 0.88, "windup": 0.24, "recovery": 0.3, "ease": 1.0,
		"lift": 0.4,
	},
	"veyra_r": {
		"clip": "skill_r", "start": 0.0, "impact": 0.2, "end": 0.85, "windup": 0.2, "recovery": 0.45,
		"draw_clip": "skill_w", "draw_start": 0.66, "draw_end": 1.0, "lunge": -0.26, "pitch": -9.0, "shake": 0.22,
	},
	# --- Solarion ---
	"solarion_q": {
		"clip": "skill_q", "start": 0.26, "impact": 0.46, "end": 0.66, "windup": 0.15, "recovery": 0.36,
		"wrist": 20.0, "lunge": -0.08, "shake": 0.08,
	},
	"solarion_w": {
		"clip": "skill_w", "start": 0.17, "impact": 0.31, "end": 0.4, "windup": 0.16, "recovery": 0.34,
		"wrist": 40.0,
	},
	"solarion_e": {
		"clip": "skill_e", "start": 0.08, "impact": 0.31, "end": 0.55, "windup": 0.22, "recovery": 0.3, "ease": 1.0,
		"wrist": 105.0, "lift": 0.18, "pitch": 14.0, "shake": 0.14,
	},
	"solarion_r": {
		"clip": "skill_r", "start": 0.13, "impact": 0.31, "end": 0.55, "windup": 0.22, "recovery": 0.45,
		"wrist": 85.0, "lift": 0.22, "lift_at": 0.6, "shake": 0.34,
	},
	# --- Korgath ---
	# Uzanıp kapar, kaldırır ve yere çarpar.
	"korgath_q": {
		"clip": "skill_q", "start": 0.68, "impact": 0.83, "end": 0.92, "windup": 0.16, "recovery": 0.38,
		"lunge": 0.24, "shake": 0.2,
	},
	"korgath_w": {
		"clip": "skill_w", "start": 0.3, "impact": 0.47, "end": 0.62, "windup": 0.14, "recovery": 0.4,
		"pitch": -7.0, "shake": 0.18,
	},
	"korgath_e": {
		"clip": "skill_e", "start": 0.135, "impact": 0.435, "end": 0.62, "windup": 0.26, "recovery": 0.4, "ease": 1.0,
		"lift": -1.05, "lift_at": 0.45, "shake": 0.3,
	},
	# İki yumrukla sıçrayıp yeri yarar.
	"korgath_r": {
		"clip": "skill_r", "start": 0.19, "impact": 0.36, "end": 0.5, "windup": 0.22, "recovery": 0.45, "ease": 1.3,
		"lift": 0.35, "lift_at": 0.6, "lunge": 0.32, "pitch": 12.0, "shake": 0.45,
	},
	# --- Aelira ---
	"aelira_q": {
		"clip": "skill_q", "start": 0.29, "impact": 0.46, "end": 0.66, "windup": 0.14, "recovery": 0.36,
		"wrist": 80.0,
	},
	"aelira_w": {
		"clip": "skill_w", "start": 0.29, "impact": 0.46, "end": 0.66, "windup": 0.15, "recovery": 0.34,
		"wrist": 35.0,
	},
	"aelira_e": {
		"clip": "skill_e", "start": 0.2, "impact": 0.385, "end": 0.55, "windup": 0.14, "recovery": 0.36,
		"wrist": 45.0,
	},
	"aelira_r": {
		"clip": "skill_r", "start": 0.46, "impact": 0.66, "end": 0.92, "windup": 0.22, "recovery": 0.5,
		"wrist": 140.0, "lift": 0.18, "lift_at": 1.0, "shake": 0.2,
	},
}
## Asasının taşı zümrüt yeşili, Solarion'un ateş küresinden ayrılsın diye.
const AELIRA_ORB_COLOR: Color = Color(0.05, 0.7, 0.3)
## Kol aşağıdayken asanın tepesi öne ve yukarı baksın (yere paralel durmasın).
const AELIRA_STAFF_ROTATION: Vector3 = Vector3(0.0, 0.0, -110.0)
## Veyra'nın yayı sol elde; dönüş ve kayma eski sistemle aynı (veyra.tscn > HeroModel).
const VEYRA_BOW_ROTATION: Vector3 = Vector3(75.4, -97.4, 56.8)
const VEYRA_BOW_OFFSET: Vector3 = Vector3(0.0, 0.08, 0.0)
## Kirişi çeken parmakların sağ el kemiğine göre yeri (veyra.tscn > draw_hand_offset ile aynı).
const VEYRA_DRAW_POINT: Vector3 = Vector3(0.0, 0.08, 0.0)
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
				var sword: Node3D = rig.attach_to_bone(&"mixamorig_RightHand", SwordModel.new(), BAROK_SWORD_ROTATION, HAND_GRIP_OFFSET)
				rig.set_wrist_item(sword)
				_add_gear(rig, sword, BAROK_DRAW, BAROK_BACK_ROTATION, BAROK_BACK_OFFSET)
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
				var bow := BowModel.new()
				rig.attach_to_bone(&"mixamorig_LeftHand", bow, VEYRA_BOW_ROTATION, VEYRA_BOW_OFFSET)
				var draw_point: Node3D = rig.attach_to_bone(&"mixamorig_RightHand", Node3D.new(), Vector3.ZERO, VEYRA_DRAW_POINT)
				rig.set_bow(bow, draw_point, ArrowModel.new())
				rig.set_glow_item(bow)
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
				var solarion_staff: Node3D = rig.attach_to_bone(&"mixamorig_RightHand", StaffModel.new(), Vector3(0.0, 0.0, -90.0), HAND_GRIP_OFFSET)
				rig.set_wrist_item(solarion_staff)
				rig.set_glow_item(solarion_staff)
				_add_gear(rig, solarion_staff, SOLARION_DRAW, SOLARION_BACK_ROTATION, SOLARION_BACK_OFFSET)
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
				rig.set_wrist_item(aelira_staff)
				rig.set_glow_item(aelira_staff)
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

	rig.set_skill_casts(_get_hero_casts(hero.id))
	_add_shield_dome(rig)
	return rig


## SKILL_CASTS'in bu kahramana ait kısmı, Q W E R sırasında.
static func _get_hero_casts(hero_id: String) -> Dictionary[String, Dictionary]:
	var casts: Dictionary[String, Dictionary] = {}
	for skill_id: String in SKILL_CASTS:
		if skill_id.begins_with(hero_id + "_"):
			casts[skill_id] = SKILL_CASTS[skill_id]
	return casts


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


static func _add_gear(rig: StylizedRig, weapon: Node3D, draw_step: Dictionary, rotation_deg: Vector3, offset: Vector3) -> void:
	rig.gear = HeroGear.new()
	rig.gear.name = "Gear"
	rig.add_child(rig.gear)
	rig.gear.setup(rig, weapon, draw_step, BACK_BONE, rotation_deg, offset)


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
