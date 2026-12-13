class_name HeroVisualBuilder
extends RefCounted
## Barok (Tank), Veyra (Buz Okçusu) ve Solarion (Güneş Büyücüsü) için
## eklemli, animasyonlu, LoL stilize shader'lı 3D kahraman modelleri oluşturur.

const SPELL_ZONE_SHADER: Shader = preload("res://scenes/shaders/spell_zone.gdshader")


static func apply_hero_visuals(player: Node3D, body_mesh: MeshInstance3D, hero: HeroData) -> StylizedRig:
	var old_visuals := player.get_node_or_null("HeroVisuals")
	if old_visuals != null:
		old_visuals.queue_free()

	# Varsayılan gri kapsülü gizle — yerine eklemli stilize 3D kahraman gelir!
	if body_mesh != null:
		body_mesh.visible = false

	var rig := StylizedRig.new()
	rig.name = "HeroVisuals"
	player.add_child(rig)

	_add_hero_ground_ring(rig, hero.accent_color)

	match hero.id:
		"barok":
			_build_barok(rig, hero)
		"veyra":
			_build_veyra(rig, hero)
		"solarion":
			_build_solarion(rig, hero)
		_:
			_build_veyra(rig, hero)

	_add_shield_dome(rig)
	return rig


# ==============================================================================
# 1. BAROK — "DEMİR SİPER" (TANK ŞÖVALYE)
# ==============================================================================

static func _build_barok(rig: StylizedRig, hero: HeroData) -> void:
	rig.rig_style = StylizedRig.RigStyle.BIPED
	rig.scale = Vector3.ONE * 1.12

	var steel_mat: ShaderMaterial = StylizedRig.make_unit_material(Color(0.24, 0.34, 0.48), hero.accent_color, 0.55, 0.32)
	var dark_iron: ShaderMaterial = StylizedRig.make_unit_material(Color(0.14, 0.17, 0.23), hero.accent_color, 0.45, 0.42)
	var gold_mat: ShaderMaterial = StylizedRig.make_unit_material(Color(0.84, 0.62, 0.25), Color(1.0, 0.9, 0.6), 0.72, 0.24)
	var cloth_mat: ShaderMaterial = StylizedRig.make_unit_material(Color(0.56, 0.14, 0.12), Color(1.0, 0.72, 0.4), 0.05, 0.68)
	var glow_mat: ShaderMaterial = StylizedRig.make_unit_material(Color(1.0, 0.78, 0.22), Color(1.0, 0.95, 0.7), 0.1, 0.2, Color(1.0, 0.68, 0.16), 2.4, 0.9)

	rig.body_pivot = Node3D.new()
	rig.add_child(rig.body_pivot)

	# Bacaklar (zırhlı dizlikler & botlar)
	rig.left_leg_pivot = _make_pivot(rig.body_pivot, Vector3(-0.22, 0.72, 0.0))
	rig.right_leg_pivot = _make_pivot(rig.body_pivot, Vector3(0.22, 0.72, 0.0))
	for leg: Node3D in [rig.left_leg_pivot, rig.right_leg_pivot]:
		rig.add_part(leg, _cyl(0.13, 0.15, 0.38), dark_iron, Vector3(0.0, -0.18, 0.0))
		rig.add_part(leg, _cyl(0.14, 0.12, 0.36), steel_mat, Vector3(0.0, -0.52, 0.0))
		rig.add_part(leg, _box(0.20, 0.16, 0.32), gold_mat, Vector3(0.0, -0.66, -0.05))
		rig.add_part(leg, _box(0.18, 0.14, 0.16), gold_mat, Vector3(0.0, -0.34, -0.11))

	# Gövde & geniş zırhlı göğüs
	rig.torso_pivot = _make_pivot(rig.body_pivot, Vector3(0.0, 0.74, 0.0))
	rig.add_part(rig.torso_pivot, _box(0.56, 0.22, 0.36), dark_iron, Vector3(0.0, 0.12, 0.0))
	rig.add_part(rig.torso_pivot, _box(0.62, 0.12, 0.40), gold_mat, Vector3(0.0, 0.10, 0.0))
	rig.add_part(rig.torso_pivot, _box(0.80, 0.56, 0.48), steel_mat, Vector3(0.0, 0.48, 0.0))
	# Göğüs altın güneş plaka
	rig.add_part(rig.torso_pivot, _box(0.46, 0.36, 0.52), gold_mat, Vector3(0.0, 0.50, -0.02))
	rig.add_part(rig.torso_pivot, _sphere(0.11), glow_mat, Vector3(0.0, 0.50, -0.28))
	# Ön eteklik (tabard)
	rig.add_part(rig.torso_pivot, _box(0.32, 0.48, 0.06), cloth_mat, Vector3(0.0, -0.10, -0.20), Vector3(-6.0, 0.0, 0.0))

	# Dalgalanan pelerin
	rig.cape_pivot = _make_pivot(rig.torso_pivot, Vector3(0.0, 0.72, 0.24))
	rig.add_part(rig.cape_pivot, _box(0.66, 1.02, 0.06), cloth_mat, Vector3(0.0, -0.50, 0.04))
	rig.add_part(rig.cape_pivot, _box(0.72, 0.10, 0.08), gold_mat, Vector3(0.0, -0.98, 0.04))

	# Miğfer başı & parlayan göz yarığı & altın sorguç
	rig.head_pivot = _make_pivot(rig.torso_pivot, Vector3(0.0, 0.80, 0.0))
	rig.add_part(rig.head_pivot, _cyl(0.22, 0.24, 0.38), steel_mat, Vector3(0.0, 0.20, 0.0))
	rig.add_part(rig.head_pivot, _box(0.32, 0.08, 0.24), glow_mat, Vector3(0.0, 0.22, -0.15))
	rig.add_part(rig.head_pivot, _box(0.10, 0.26, 0.48), gold_mat, Vector3(0.0, 0.44, 0.04))
	rig.add_part(rig.head_pivot, _box(0.38, 0.10, 0.34), gold_mat, Vector3(0.0, 0.04, -0.02))

	# Sol kol + DEV KALKAN
	rig.left_arm_pivot = _make_pivot(rig.torso_pivot, Vector3(-0.54, 0.66, 0.0))
	rig.add_part(rig.left_arm_pivot, _box(0.38, 0.34, 0.44), gold_mat, Vector3(-0.06, 0.06, 0.0), Vector3(0.0, 0.0, 14.0))
	rig.add_part(rig.left_arm_pivot, _cyl(0.12, 0.11, 0.56), dark_iron, Vector3(-0.08, -0.26, -0.06))
	# Katmanlı kule kalkanı
	var shield_root := _make_pivot(rig.left_arm_pivot, Vector3(-0.22, -0.34, -0.30))
	shield_root.rotation_degrees = Vector3(0.0, 26.0, 0.0)
	rig.add_part(shield_root, _box(0.12, 1.18, 0.82), steel_mat, Vector3.ZERO)
	rig.add_part(shield_root, _box(0.15, 1.24, 0.12), gold_mat, Vector3(0.0, 0.0, 0.38))
	rig.add_part(shield_root, _box(0.15, 1.24, 0.12), gold_mat, Vector3(0.0, 0.0, -0.38))
	rig.add_part(shield_root, _box(0.15, 0.14, 0.86), gold_mat, Vector3(0.0, 0.56, 0.0))
	rig.add_part(shield_root, _box(0.15, 0.14, 0.86), gold_mat, Vector3(0.0, -0.56, 0.0))
	rig.add_part(shield_root, _sphere(0.18), glow_mat, Vector3(-0.06, 0.04, 0.0), Vector3.ZERO, Vector3(0.45, 1.2, 1.2))

	# Sağ kol + DEV RÜNLÜ SAVAŞ ÇEKİCİ
	rig.right_arm_pivot = _make_pivot(rig.torso_pivot, Vector3(0.54, 0.66, 0.0))
	rig.add_part(rig.right_arm_pivot, _box(0.38, 0.34, 0.44), gold_mat, Vector3(0.06, 0.06, 0.0), Vector3(0.0, 0.0, -14.0))
	rig.add_part(rig.right_arm_pivot, _cyl(0.12, 0.11, 0.56), dark_iron, Vector3(0.08, -0.26, -0.06))
	var hammer := _make_pivot(rig.right_arm_pivot, Vector3(0.10, -0.46, -0.20))
	hammer.rotation_degrees = Vector3(-52.0, 0.0, 0.0)
	rig.add_part(hammer, _cyl(0.045, 0.055, 1.48), dark_iron, Vector3(0.0, 0.34, 0.0))
	rig.add_part(hammer, _box(0.36, 0.40, 0.68), steel_mat, Vector3(0.0, 0.98, 0.0))
	rig.add_part(hammer, _box(0.40, 0.44, 0.14), gold_mat, Vector3(0.0, 0.98, 0.26))
	rig.add_part(hammer, _box(0.40, 0.44, 0.14), gold_mat, Vector3(0.0, 0.98, -0.26))
	rig.add_part(hammer, _box(0.42, 0.18, 0.72), glow_mat, Vector3(0.0, 0.98, 0.0))

	rig.set_arm_rest_rotations(Vector3(-0.22, 0.0, 0.08), Vector3(-0.35, 0.0, -0.08))


# ==============================================================================
# 2. VEYRA — "KARA AYAZ" (KARANLIK ELF BUZ OKÇUSU)
# ==============================================================================

static func _build_veyra(rig: StylizedRig, hero: HeroData) -> void:
	rig.rig_style = StylizedRig.RigStyle.BIPED

	var obsidian_mat: ShaderMaterial = StylizedRig.make_unit_material(Color(0.12, 0.15, 0.28), hero.accent_color, 0.25, 0.44)
	var cloak_mat: ShaderMaterial = StylizedRig.make_unit_material(Color(0.08, 0.10, 0.20), Color(0.45, 0.85, 1.0), 0.08, 0.65)
	var silver_mat: ShaderMaterial = StylizedRig.make_unit_material(Color(0.68, 0.82, 0.94), Color(0.75, 0.96, 1.0), 0.7, 0.24)
	var skin_mat: ShaderMaterial = StylizedRig.make_unit_material(Color(0.66, 0.64, 0.78), Color(0.55, 0.92, 1.0), 0.0, 0.55)
	var ice_glow: ShaderMaterial = StylizedRig.make_unit_material(Color(0.42, 0.92, 1.0), Color(0.85, 0.98, 1.0), 0.2, 0.15, Color(0.32, 0.88, 1.0), 2.8, 1.0)

	rig.body_pivot = Node3D.new()
	rig.add_child(rig.body_pivot)

	# Çevik okçu bacakları & diz üstü deri çizmeler
	rig.left_leg_pivot = _make_pivot(rig.body_pivot, Vector3(-0.16, 0.78, 0.0))
	rig.right_leg_pivot = _make_pivot(rig.body_pivot, Vector3(0.16, 0.78, 0.0))
	for leg: Node3D in [rig.left_leg_pivot, rig.right_leg_pivot]:
		rig.add_part(leg, _cyl(0.095, 0.105, 0.40), obsidian_mat, Vector3(0.0, -0.20, 0.0))
		rig.add_part(leg, _cyl(0.09, 0.075, 0.38), cloak_mat, Vector3(0.0, -0.56, 0.0))
		rig.add_part(leg, _box(0.13, 0.12, 0.24), silver_mat, Vector3(0.0, -0.72, -0.04))

	# İnce atletik gövde & gümüş buz korsesi
	rig.torso_pivot = _make_pivot(rig.body_pivot, Vector3(0.0, 0.80, 0.0))
	rig.add_part(rig.torso_pivot, _cyl(0.18, 0.22, 0.22), cloak_mat, Vector3(0.0, 0.06, 0.0))
	rig.add_part(rig.torso_pivot, _cyl(0.24, 0.17, 0.50), obsidian_mat, Vector3(0.0, 0.38, 0.0))
	rig.add_part(rig.torso_pivot, _box(0.34, 0.10, 0.34), silver_mat, Vector3(0.0, 0.14, 0.0))
	rig.add_part(rig.torso_pivot, _sphere(0.075), ice_glow, Vector3(0.0, 0.44, -0.21))
	# Asimetrik ön pelerin/kuşak
	rig.add_part(rig.torso_pivot, _box(0.26, 0.42, 0.05), cloak_mat, Vector3(-0.08, -0.14, -0.17), Vector3(-10.0, 8.0, 6.0))

	# Uzun gölge pelerini + sırtta buz ok sadağı
	rig.cape_pivot = _make_pivot(rig.torso_pivot, Vector3(0.0, 0.60, 0.18))
	rig.add_part(rig.cape_pivot, _box(0.56, 1.05, 0.05), cloak_mat, Vector3(0.0, -0.50, 0.04))
	rig.add_part(rig.cape_pivot, _box(0.58, 0.08, 0.06), ice_glow, Vector3(0.0, -1.0, 0.04))

	var quiver := _make_pivot(rig.torso_pivot, Vector3(0.16, 0.44, 0.22))
	quiver.rotation_degrees = Vector3(12.0, 0.0, -20.0)
	rig.add_part(quiver, _cyl(0.08, 0.06, 0.56), silver_mat, Vector3.ZERO)
	for ax: float in [-0.03, 0.0, 0.03]:
		rig.add_part(quiver, _cyl(0.015, 0.015, 0.24), ice_glow, Vector3(ax, 0.36, 0.0))

	# Kapüşonlu karanlık elf başı & parlayan buz gözleri & sivri elf kulakları
	rig.head_pivot = _make_pivot(rig.torso_pivot, Vector3(0.0, 0.66, 0.0))
	rig.add_part(rig.head_pivot, _sphere(0.17), skin_mat, Vector3(0.0, 0.17, -0.02))
	# Kapüşon
	rig.add_part(rig.head_pivot, _cyl(0.05, 0.27, 0.38), cloak_mat, Vector3(0.0, 0.26, 0.04), Vector3(-14.0, 0.0, 0.0))
	rig.add_part(rig.head_pivot, _torus(0.17, 0.21), silver_mat, Vector3(0.0, 0.18, -0.10), Vector3(88.0, 0.0, 0.0))
	# Parlayan buz mavisi gözler
	rig.add_part(rig.head_pivot, _sphere(0.032), ice_glow, Vector3(-0.06, 0.19, -0.16))
	rig.add_part(rig.head_pivot, _sphere(0.032), ice_glow, Vector3(0.06, 0.19, -0.16))
	# Sivri elf kulakları
	rig.add_part(rig.head_pivot, _box(0.18, 0.05, 0.06), skin_mat, Vector3(-0.18, 0.18, 0.0), Vector3(0.0, -18.0, 22.0))
	rig.add_part(rig.head_pivot, _box(0.18, 0.05, 0.06), skin_mat, Vector3(0.18, 0.18, 0.0), Vector3(0.0, 18.0, -22.0))

	# Sol kol + PARLAYAN KRİSTAL BUZ YAYI + HAZIR BUZ OKU
	rig.left_arm_pivot = _make_pivot(rig.torso_pivot, Vector3(-0.34, 0.56, 0.0))
	rig.add_part(rig.left_arm_pivot, _box(0.24, 0.18, 0.28), silver_mat, Vector3(-0.05, 0.06, 0.0), Vector3(0.0, 0.0, 20.0))
	rig.add_part(rig.left_arm_pivot, _cyl(0.075, 0.065, 0.52), obsidian_mat, Vector3(-0.04, -0.24, -0.10), Vector3(-28.0, 0.0, 0.0))

	var bow := _make_pivot(rig.left_arm_pivot, Vector3(-0.06, -0.34, -0.44))
	# Yay gövdesi: üst ve alt kavisli buz kolları
	rig.add_part(bow, _box(0.06, 0.26, 0.08), silver_mat, Vector3.ZERO)
	rig.add_part(bow, _box(0.05, 0.58, 0.08), ice_glow, Vector3(0.0, 0.36, 0.10), Vector3(24.0, 0.0, 0.0))
	rig.add_part(bow, _box(0.05, 0.58, 0.08), ice_glow, Vector3(0.0, -0.36, 0.10), Vector3(-24.0, 0.0, 0.0))
	rig.add_part(bow, _cyl(0.012, 0.012, 1.18), silver_mat, Vector3(0.0, 0.0, 0.22))
	# Hazırda bekleyen parlayan buz oku
	rig.add_part(bow, _cyl(0.022, 0.022, 0.92), ice_glow, Vector3(0.0, 0.0, -0.14), Vector3(90.0, 0.0, 0.0))

	# Sağ kol (ok çekme kolu)
	rig.right_arm_pivot = _make_pivot(rig.torso_pivot, Vector3(0.34, 0.56, 0.0))
	rig.add_part(rig.right_arm_pivot, _box(0.24, 0.18, 0.28), silver_mat, Vector3(0.05, 0.06, 0.0), Vector3(0.0, 0.0, -20.0))
	rig.add_part(rig.right_arm_pivot, _cyl(0.075, 0.065, 0.52), obsidian_mat, Vector3(0.04, -0.24, -0.06))
	rig.add_part(rig.right_arm_pivot, _cyl(0.08, 0.07, 0.20), silver_mat, Vector3(0.04, -0.42, -0.10))

	rig.set_arm_rest_rotations(Vector3(-0.32, 0.12, 0.05), Vector3(-0.28, -0.15, -0.05))


# ==============================================================================
# 3. SOLARION — "KIZIL GÜNEŞ" (SÜZÜLEN GÜNEŞ BÜYÜCÜSÜ)
# ==============================================================================

static func _build_solarion(rig: StylizedRig, hero: HeroData) -> void:
	rig.rig_style = StylizedRig.RigStyle.FLOATING_MAGE
	rig.base_hover_height = 0.22

	var crimson_mat: ShaderMaterial = StylizedRig.make_unit_material(Color(0.56, 0.12, 0.14), Color(1.0, 0.72, 0.25), 0.12, 0.56)
	var obsidian_mat: ShaderMaterial = StylizedRig.make_unit_material(Color(0.14, 0.10, 0.16), Color(1.0, 0.55, 0.18), 0.28, 0.45)
	var gold_mat: ShaderMaterial = StylizedRig.make_unit_material(Color(0.92, 0.66, 0.20), Color(1.0, 0.92, 0.55), 0.78, 0.22)
	var sun_glow: ShaderMaterial = StylizedRig.make_unit_material(Color(1.0, 0.58, 0.12), Color(1.0, 0.95, 0.6), 0.1, 0.15, Color(1.0, 0.48, 0.08), 3.2, 1.0)

	rig.body_pivot = Node3D.new()
	rig.add_child(rig.body_pivot)

	# Süzülen katmanlı büyücü cübbesi
	rig.torso_pivot = _make_pivot(rig.body_pivot, Vector3(0.0, 0.78, 0.0))
	rig.add_part(rig.torso_pivot, _cyl(0.22, 0.44, 0.88), obsidian_mat, Vector3(0.0, -0.30, 0.0))
	rig.add_part(rig.torso_pivot, _cyl(0.20, 0.36, 0.74), crimson_mat, Vector3(0.0, -0.22, -0.02))
	rig.add_part(rig.torso_pivot, _torus(0.37, 0.44), gold_mat, Vector3(0.0, -0.68, 0.0))
	# Zırhlı göğüslük & yüksek güneş yakalığı
	rig.add_part(rig.torso_pivot, _cyl(0.28, 0.20, 0.54), crimson_mat, Vector3(0.0, 0.36, 0.0))
	rig.add_part(rig.torso_pivot, _box(0.44, 0.34, 0.36), gold_mat, Vector3(0.0, 0.44, 0.0))
	rig.add_part(rig.torso_pivot, _sphere(0.10), sun_glow, Vector3(0.0, 0.44, -0.20))
	# Yüksek arkaya kıvrık büyücü yakası
	rig.add_part(rig.torso_pivot, _box(0.58, 0.42, 0.08), gold_mat, Vector3(0.0, 0.76, 0.20), Vector3(-22.0, 0.0, 0.0))

	# Arkadan sarkan çift alev şerit pelerini
	rig.cape_pivot = _make_pivot(rig.torso_pivot, Vector3(0.0, 0.58, 0.22))
	rig.add_part(rig.cape_pivot, _box(0.46, 0.96, 0.05), crimson_mat, Vector3(0.0, -0.48, 0.04))
	rig.add_part(rig.cape_pivot, _box(0.50, 0.10, 0.06), gold_mat, Vector3(0.0, -0.92, 0.04))

	# Altın maskeli baş + arkasında dönen GÜNEŞ HALESİ
	rig.head_pivot = _make_pivot(rig.torso_pivot, Vector3(0.0, 0.68, 0.0))
	rig.add_part(rig.head_pivot, _sphere(0.18), obsidian_mat, Vector3(0.0, 0.18, 0.0))
	rig.add_part(rig.head_pivot, _box(0.22, 0.24, 0.12), gold_mat, Vector3(0.0, 0.18, -0.14))
	rig.add_part(rig.head_pivot, _sphere(0.036), sun_glow, Vector3(-0.06, 0.20, -0.20))
	rig.add_part(rig.head_pivot, _sphere(0.036), sun_glow, Vector3(0.06, 0.20, -0.20))
	# Güneş tacı ışınları
	for a: float in [-38.0, 0.0, 38.0]:
		rig.add_part(rig.head_pivot, _box(0.06, 0.30, 0.06), gold_mat, Vector3(sin(deg_to_rad(a)) * 0.18, 0.38, -0.02), Vector3(0.0, 0.0, -a))

	# Arkasında dönen dev altın güneş halesi + enerji halkaları
	rig.orbit_pivot = _make_pivot(rig.torso_pivot, Vector3(0.0, 0.82, 0.26))
	rig.add_part(rig.orbit_pivot, _torus(0.46, 0.54), gold_mat, Vector3.ZERO, Vector3(90.0, 0.0, 0.0))
	for i: int in 6:
		var ang: float = TAU * float(i) / 6.0
		var spike_pos := Vector3(cos(ang) * 0.62, sin(ang) * 0.62, 0.0)
		rig.add_part(rig.orbit_pivot, _box(0.07, 0.22, 0.05), sun_glow, spike_pos, Vector3(0.0, 0.0, rad_to_deg(ang) - 90.0))

	# Sol kol + elinde süzülen ateş küresi
	rig.left_arm_pivot = _make_pivot(rig.torso_pivot, Vector3(-0.38, 0.56, 0.0))
	rig.add_part(rig.left_arm_pivot, _box(0.26, 0.20, 0.30), gold_mat, Vector3(-0.06, 0.06, 0.0), Vector3(0.0, 0.0, 18.0))
	rig.add_part(rig.left_arm_pivot, _cyl(0.08, 0.11, 0.54), crimson_mat, Vector3(-0.08, -0.26, -0.08))
	rig.add_part(rig.left_arm_pivot, _sphere(0.14), sun_glow, Vector3(-0.10, -0.46, -0.28), Vector3.ZERO, Vector3.ONE, false)

	# Sağ kol + GÜNEŞ ASASI (ucunda parlayan minyatür güneş!)
	rig.right_arm_pivot = _make_pivot(rig.torso_pivot, Vector3(0.38, 0.56, 0.0))
	rig.add_part(rig.right_arm_pivot, _box(0.26, 0.20, 0.30), gold_mat, Vector3(0.06, 0.06, 0.0), Vector3(0.0, 0.0, -18.0))
	rig.add_part(rig.right_arm_pivot, _cyl(0.08, 0.11, 0.54), crimson_mat, Vector3(0.08, -0.26, -0.08))

	var staff := _make_pivot(rig.right_arm_pivot, Vector3(0.16, -0.28, -0.24))
	staff.rotation_degrees = Vector3(-16.0, 0.0, 0.0)
	rig.add_part(staff, _cyl(0.04, 0.05, 2.05), gold_mat, Vector3(0.0, 0.18, 0.0))
	rig.add_part(staff, _torus(0.24, 0.30), gold_mat, Vector3(0.0, 1.32, 0.0), Vector3(90.0, 0.0, 0.0))
	rig.add_part(staff, _torus(0.18, 0.22), gold_mat, Vector3(0.0, 1.32, 0.0), Vector3(0.0, 0.0, 90.0))
	rig.add_part(staff, _sphere(0.17), sun_glow, Vector3(0.0, 1.32, 0.0), Vector3.ZERO, Vector3.ONE, false)

	rig.set_arm_rest_rotations(Vector3(-0.35, 0.0, 0.12), Vector3(-0.22, 0.0, -0.10))


# ==============================================================================
# ORTAK YARDIMCILAR
# ==============================================================================

static func _add_hero_ground_ring(rig: StylizedRig, accent: Color) -> void:
	var plane := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(1.9, 1.9)
	var mat := ShaderMaterial.new()
	mat.shader = SPELL_ZONE_SHADER
	mat.set_shader_parameter("zone_color", accent)
	mat.set_shader_parameter("fill_progress", 0.0)
	mat.set_shader_parameter("opacity", 0.72)
	mat.set_shader_parameter("spin_speed", 1.1)
	plane.mesh = q
	plane.material_override = mat
	plane.position = Vector3(0.0, 0.04, 0.0)
	plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(plane)


static func _add_shield_dome(rig: StylizedRig) -> void:
	var dome := MeshInstance3D.new()
	dome.name = "ShieldDome"
	var sphere := SphereMesh.new()
	sphere.radius = 1.22
	sphere.height = 2.44
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.42, 0.9, 1.0, 0.25)
	sphere.material = mat
	dome.mesh = sphere
	dome.position = Vector3(0.0, 1.05, 0.0)
	dome.visible = false
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(dome)
	rig.shield_dome = dome


static func _make_pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var p := Node3D.new()
	p.position = pos
	parent.add_child(p)
	return p


static func _box(sx: float, sy: float, sz: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(sx, sy, sz)
	return b


static func _cyl(top_r: float, bot_r: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top_r
	c.bottom_radius = bot_r
	c.height = h
	c.radial_segments = 12
	return c


static func _sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 14
	s.rings = 10
	return s


static func _torus(inner_r: float, outer_r: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = inner_r
	t.outer_radius = outer_r
	t.rings = 24
	return t
