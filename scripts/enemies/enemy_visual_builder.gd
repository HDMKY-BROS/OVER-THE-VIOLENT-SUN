class_name EnemyVisualBuilder
extends RefCounted
## 5 farklı Horde düşman arketipi (Melee Creep, 4 Bacaklı Köz Tazısı, Süzülen Gölge Okçusu,
## Obsidyen Golem, Kanatlı Güneş Muhafızı Boss) için eklemli, animasyonlu LoL 3D modelleri oluşturur.

const SPELL_ZONE_SHADER: Shader = preload("res://scenes/shaders/spell_zone.gdshader")


static func apply_enemy_visuals(enemy: Node3D, default_mesh: MeshInstance3D, archetype: EnemyArchetype) -> StylizedRig:
	var old_rig := enemy.get_node_or_null("EnemyRig")
	if old_rig != null:
		old_rig.queue_free()

	if default_mesh != null:
		default_mesh.visible = false

	var rig := StylizedRig.new()
	rig.name = "EnemyRig"
	enemy.add_child(rig)

	match archetype.id:
		"runner":
			_build_runner_hound(rig, archetype)
		"ranged":
			_build_ranged_acolyte(rig, archetype)
		"golem":
			_build_obsidian_golem(rig, archetype)
		"boss":
			_build_sun_boss(rig, archetype)
		_:
			_build_melee_creep(rig, archetype)

	return rig


# ==============================================================================
# 1. KÜL SÜRÜNGENİ — LoL Tarzı Kapüşonlu Yakın Dövüş Minyonu
# ==============================================================================

static func _build_melee_creep(rig: StylizedRig, a: EnemyArchetype) -> void:
	rig.rig_style = StylizedRig.RigStyle.BIPED
	var cloak := StylizedRig.make_unit_material(Color(0.58, 0.13, 0.15), a.accent_color, 0.15, 0.56)
	var armor := StylizedRig.make_unit_material(Color(0.22, 0.19, 0.24), a.accent_color, 0.45, 0.4)
	var steel := StylizedRig.make_unit_material(Color(0.62, 0.64, 0.70), Color(1.0, 0.85, 0.7), 0.7, 0.28)
	var eye_glow := StylizedRig.make_unit_material(Color(1.0, 0.72, 0.18), Color.WHITE, 0.0, 0.2, Color(1.0, 0.62, 0.1), 2.8)

	rig.body_pivot = Node3D.new()
	rig.add_child(rig.body_pivot)

	rig.left_leg_pivot = _make_pivot(rig.body_pivot, Vector3(-0.14, 0.55, 0.0))
	rig.right_leg_pivot = _make_pivot(rig.body_pivot, Vector3(0.14, 0.55, 0.0))
	for leg: Node3D in [rig.left_leg_pivot, rig.right_leg_pivot]:
		rig.add_part(leg, _cyl(0.08, 0.09, 0.50), armor, Vector3(0.0, -0.26, 0.0))
		rig.add_part(leg, _box(0.14, 0.10, 0.22), armor, Vector3(0.0, -0.49, -0.04))

	rig.torso_pivot = _make_pivot(rig.body_pivot, Vector3(0.0, 0.56, 0.0))
	rig.add_part(rig.torso_pivot, _cyl(0.24, 0.30, 0.58), cloak, Vector3(0.0, 0.30, 0.0))
	rig.add_part(rig.torso_pivot, _box(0.46, 0.24, 0.38), armor, Vector3(0.0, 0.44, 0.0))

	rig.head_pivot = _make_pivot(rig.torso_pivot, Vector3(0.0, 0.60, 0.0))
	rig.add_part(rig.head_pivot, _cyl(0.04, 0.24, 0.36), cloak, Vector3(0.0, 0.18, 0.02), Vector3(-12.0, 0.0, 0.0))
	rig.add_part(rig.head_pivot, _sphere(0.042), eye_glow, Vector3(-0.06, 0.14, -0.15))
	rig.add_part(rig.head_pivot, _sphere(0.042), eye_glow, Vector3(0.06, 0.14, -0.15))
	# İki küçük boynuz
	rig.add_part(rig.head_pivot, _cyl(0.015, 0.045, 0.20), armor, Vector3(-0.16, 0.28, -0.02), Vector3(-15.0, 0.0, 32.0))
	rig.add_part(rig.head_pivot, _cyl(0.015, 0.045, 0.20), armor, Vector3(0.16, 0.28, -0.02), Vector3(-15.0, 0.0, -32.0))

	# Sol kol + küçük yuvarlak kalkan
	rig.left_arm_pivot = _make_pivot(rig.torso_pivot, Vector3(-0.32, 0.48, 0.0))
	rig.add_part(rig.left_arm_pivot, _cyl(0.07, 0.07, 0.42), armor, Vector3(-0.05, -0.18, -0.05))
	rig.add_part(rig.left_arm_pivot, _cyl(0.28, 0.28, 0.07), armor, Vector3(-0.14, -0.26, -0.20), Vector3(0.0, 0.0, 90.0))

	# Sağ kol + kıvrık satır bıçak
	rig.right_arm_pivot = _make_pivot(rig.torso_pivot, Vector3(0.32, 0.48, 0.0))
	rig.add_part(rig.right_arm_pivot, _cyl(0.07, 0.07, 0.42), armor, Vector3(0.05, -0.18, -0.05))
	rig.add_part(rig.right_arm_pivot, _box(0.06, 0.14, 0.72), steel, Vector3(0.06, -0.34, -0.44), Vector3(12.0, 0.0, 0.0))

	rig.set_arm_rest_rotations(Vector3(-0.2, 0.0, 0.08), Vector3(-0.3, 0.0, -0.08))


# ==============================================================================
# 2. KÖZ TAZISI — 4 Bacaklı Alevli Avcı Tazı
# ==============================================================================

static func _build_runner_hound(rig: StylizedRig, a: EnemyArchetype) -> void:
	rig.rig_style = StylizedRig.RigStyle.QUADRUPED
	var hide := StylizedRig.make_unit_material(Color(0.22, 0.13, 0.14), a.accent_color, 0.12, 0.52)
	var ember := StylizedRig.make_unit_material(Color(1.0, 0.44, 0.10), Color(1.0, 0.9, 0.4), 0.1, 0.2, Color(1.0, 0.36, 0.06), 2.4)

	rig.body_pivot = Node3D.new()
	rig.add_child(rig.body_pivot)

	# Uzun kaslı gövde + sırt alev dikenleri
	rig.add_part(rig.body_pivot, _box(0.42, 0.36, 0.95), hide, Vector3(0.0, 0.62, 0.0))
	for z_off: float in [-0.26, 0.0, 0.26]:
		rig.add_part(rig.body_pivot, _box(0.10, 0.24, 0.14), ember, Vector3(0.0, 0.86, z_off), Vector3(24.0, 0.0, 0.0))

	# Keskin kurt başı + parlayan gözler + çene
	rig.head_pivot = _make_pivot(rig.body_pivot, Vector3(0.0, 0.72, -0.52))
	rig.add_part(rig.head_pivot, _box(0.32, 0.28, 0.38), hide, Vector3(0.0, 0.04, -0.10))
	rig.add_part(rig.head_pivot, _box(0.20, 0.16, 0.26), hide, Vector3(0.0, -0.02, -0.34))
	rig.add_part(rig.head_pivot, _sphere(0.042), ember, Vector3(-0.09, 0.10, -0.26))
	rig.add_part(rig.head_pivot, _sphere(0.042), ember, Vector3(0.09, 0.10, -0.26))
	# Sivri kulaklar
	rig.add_part(rig.head_pivot, _box(0.07, 0.18, 0.08), ember, Vector3(-0.12, 0.22, 0.02), Vector3(0.0, 0.0, 18.0))
	rig.add_part(rig.head_pivot, _box(0.07, 0.18, 0.08), ember, Vector3(0.12, 0.22, 0.02), Vector3(0.0, 0.0, -18.0))

	# 4 eklemli bacak
	rig.left_leg_pivot = _make_pivot(rig.body_pivot, Vector3(-0.20, 0.52, -0.32))
	rig.right_leg_pivot = _make_pivot(rig.body_pivot, Vector3(0.20, 0.52, -0.32))
	rig.back_left_leg_pivot = _make_pivot(rig.body_pivot, Vector3(-0.20, 0.52, 0.34))
	rig.back_right_leg_pivot = _make_pivot(rig.body_pivot, Vector3(0.20, 0.52, 0.34))
	for leg: Node3D in [rig.left_leg_pivot, rig.right_leg_pivot, rig.back_left_leg_pivot, rig.back_right_leg_pivot]:
		rig.add_part(leg, _cyl(0.07, 0.055, 0.50), hide, Vector3(0.0, -0.25, 0.0))
		rig.add_part(leg, _box(0.10, 0.08, 0.14), ember, Vector3(0.0, -0.48, -0.03))

	# Alevli kuyruk
	rig.cape_pivot = _make_pivot(rig.body_pivot, Vector3(0.0, 0.68, 0.48))
	rig.add_part(rig.cape_pivot, _cyl(0.03, 0.08, 0.55), ember, Vector3(0.0, 0.16, 0.24), Vector3(62.0, 0.0, 0.0))


# ==============================================================================
# 3. GÖLGE OKÇUSU — Süzülen Mor Büyücü Minyon (LoL Caster Minion)
# ==============================================================================

static func _build_ranged_acolyte(rig: StylizedRig, a: EnemyArchetype) -> void:
	rig.rig_style = StylizedRig.RigStyle.FLOATING_MAGE
	rig.base_hover_height = 0.22

	var robe := StylizedRig.make_unit_material(Color(0.28, 0.10, 0.44), a.accent_color, 0.12, 0.58)
	var trim := StylizedRig.make_unit_material(Color(0.65, 0.52, 0.78), a.accent_color, 0.55, 0.32)
	var void_glow := StylizedRig.make_unit_material(Color(0.95, 0.30, 1.0), Color.WHITE, 0.1, 0.15, Color(0.88, 0.20, 1.0), 3.0)

	rig.body_pivot = Node3D.new()
	rig.add_child(rig.body_pivot)

	rig.torso_pivot = _make_pivot(rig.body_pivot, Vector3(0.0, 0.68, 0.0))
	rig.add_part(rig.torso_pivot, _cyl(0.18, 0.36, 0.86), robe, Vector3(0.0, -0.18, 0.0))
	rig.add_part(rig.torso_pivot, _cyl(0.24, 0.18, 0.42), robe, Vector3(0.0, 0.38, 0.0))
	rig.add_part(rig.torso_pivot, _torus(0.22, 0.28), trim, Vector3(0.0, 0.54, 0.0))

	rig.head_pivot = _make_pivot(rig.torso_pivot, Vector3(0.0, 0.60, 0.0))
	rig.add_part(rig.head_pivot, _cyl(0.03, 0.25, 0.42), robe, Vector3(0.0, 0.22, 0.02), Vector3(-16.0, 0.0, 0.0))
	rig.add_part(rig.head_pivot, _sphere(0.045), void_glow, Vector3(-0.06, 0.16, -0.15))
	rig.add_part(rig.head_pivot, _sphere(0.045), void_glow, Vector3(0.06, 0.16, -0.15))

	rig.left_arm_pivot = _make_pivot(rig.torso_pivot, Vector3(-0.30, 0.48, 0.0))
	rig.add_part(rig.left_arm_pivot, _cyl(0.07, 0.10, 0.46), robe, Vector3(-0.06, -0.22, -0.06))

	rig.right_arm_pivot = _make_pivot(rig.torso_pivot, Vector3(0.30, 0.48, 0.0))
	rig.add_part(rig.right_arm_pivot, _cyl(0.07, 0.10, 0.46), robe, Vector3(0.06, -0.22, -0.06))
	# Büyücü asası
	rig.add_part(rig.right_arm_pivot, _cyl(0.03, 0.04, 1.55), trim, Vector3(0.12, -0.05, -0.22), Vector3(-15.0, 0.0, 0.0))
	rig.add_part(rig.right_arm_pivot, _sphere(0.14), void_glow, Vector3(0.12, 0.72, -0.40), Vector3.ZERO, Vector3.ONE, false)

	# Etrafında dönen büyü kristali
	rig.orbit_pivot = _make_pivot(rig.torso_pivot, Vector3(0.0, 0.42, 0.0))
	rig.add_part(rig.orbit_pivot, _box(0.14, 0.24, 0.14), void_glow, Vector3(0.58, 0.0, 0.0), Vector3(25.0, 35.0, 20.0), Vector3.ONE, false)

	rig.set_arm_rest_rotations(Vector3(-0.25, 0.0, 0.12), Vector3(-0.20, 0.0, -0.12))


# ==============================================================================
# 4. OBSİDYEN GOLEM — Volkanik Kaya Devi (LoL Red/Blue Sentinel)
# ==============================================================================

static func _build_obsidian_golem(rig: StylizedRig, a: EnemyArchetype) -> void:
	rig.rig_style = StylizedRig.RigStyle.BIPED
	var rock := StylizedRig.make_unit_material(Color(0.20, 0.21, 0.26), Color(1.0, 0.55, 0.22), 0.2, 0.72)
	var dark_rock := StylizedRig.make_unit_material(Color(0.12, 0.13, 0.17), a.accent_color, 0.25, 0.78)
	var magma := StylizedRig.make_unit_material(Color(1.0, 0.42, 0.08), Color(1.0, 0.9, 0.5), 0.1, 0.2, Color(1.0, 0.35, 0.04), 3.0)

	rig.body_pivot = Node3D.new()
	rig.add_child(rig.body_pivot)

	rig.left_leg_pivot = _make_pivot(rig.body_pivot, Vector3(-0.26, 0.62, 0.0))
	rig.right_leg_pivot = _make_pivot(rig.body_pivot, Vector3(0.26, 0.62, 0.0))
	for leg: Node3D in [rig.left_leg_pivot, rig.right_leg_pivot]:
		rig.add_part(leg, _box(0.28, 0.58, 0.30), dark_rock, Vector3(0.0, -0.30, 0.0))
		rig.add_part(leg, _box(0.32, 0.16, 0.38), rock, Vector3(0.0, -0.54, -0.05))

	# Dev kaya gövdesi + parlayan magma çekirdeği
	rig.torso_pivot = _make_pivot(rig.body_pivot, Vector3(0.0, 0.64, 0.0))
	rig.add_part(rig.torso_pivot, _box(0.56, 0.28, 0.44), dark_rock, Vector3(0.0, 0.14, 0.0))
	rig.add_part(rig.torso_pivot, _box(0.92, 0.68, 0.62), rock, Vector3(0.0, 0.58, 0.0))
	rig.add_part(rig.torso_pivot, _box(0.34, 0.38, 0.66), magma, Vector3(0.0, 0.56, 0.0))
	rig.add_part(rig.torso_pivot, _box(0.68, 0.10, 0.66), magma, Vector3(0.0, 0.58, 0.0))

	# Omuzların arasına gömülü taş kafa + tek alev göz yarığı
	rig.head_pivot = _make_pivot(rig.torso_pivot, Vector3(0.0, 0.90, -0.06))
	rig.add_part(rig.head_pivot, _box(0.38, 0.32, 0.36), dark_rock, Vector3(0.0, 0.14, 0.0))
	rig.add_part(rig.head_pivot, _box(0.28, 0.09, 0.20), magma, Vector3(0.0, 0.16, -0.14))

	# İki dev kaya kolu ve yumrukları
	rig.left_arm_pivot = _make_pivot(rig.torso_pivot, Vector3(-0.62, 0.78, 0.0))
	rig.right_arm_pivot = _make_pivot(rig.torso_pivot, Vector3(0.62, 0.78, 0.0))
	for i: int in 2:
		var arm: Node3D = rig.left_arm_pivot if i == 0 else rig.right_arm_pivot
		var s: float = -1.0 if i == 0 else 1.0
		rig.add_part(arm, _box(0.46, 0.42, 0.48), rock, Vector3(s * 0.08, 0.06, 0.0), Vector3(0.0, 0.0, -s * 14.0))
		rig.add_part(arm, _box(0.26, 0.52, 0.26), dark_rock, Vector3(s * 0.12, -0.32, -0.04))
		rig.add_part(arm, _box(0.34, 0.36, 0.34), rock, Vector3(s * 0.14, -0.68, -0.08))
		rig.add_part(arm, _box(0.36, 0.10, 0.36), magma, Vector3(s * 0.14, -0.68, -0.08))

	rig.set_arm_rest_rotations(Vector3(-0.15, 0.0, 0.08), Vector3(-0.15, 0.0, -0.08))


# ==============================================================================
# 5. GÜNEŞ MUHAFIZI — ARENA BOSS (KANATLI KOLEZYUM TİTANI)
# ==============================================================================

static func _build_sun_boss(rig: StylizedRig, a: EnemyArchetype) -> void:
	rig.rig_style = StylizedRig.RigStyle.BIPED
	var plate := StylizedRig.make_unit_material(Color(0.34, 0.08, 0.10), Color(1.0, 0.82, 0.28), 0.62, 0.3)
	var obsidian := StylizedRig.make_unit_material(Color(0.11, 0.09, 0.14), Color(1.0, 0.55, 0.15), 0.45, 0.38)
	var gold := StylizedRig.make_unit_material(Color(0.95, 0.68, 0.20), Color.WHITE, 0.8, 0.22)
	var blaze := StylizedRig.make_unit_material(Color(1.0, 0.52, 0.08), Color.WHITE, 0.1, 0.15, Color(1.0, 0.42, 0.06), 3.4)

	# Boss ayak altı dönen ateş rün halkası
	var ring_plane := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(2.8, 2.8)
	var ring_mat := ShaderMaterial.new()
	ring_mat.shader = SPELL_ZONE_SHADER
	ring_mat.set_shader_parameter("zone_color", Color(1.0, 0.34, 0.1))
	ring_mat.set_shader_parameter("fill_progress", 0.0)
	ring_mat.set_shader_parameter("opacity", 0.85)
	ring_mat.set_shader_parameter("spin_speed", -1.6)
	ring_plane.mesh = q
	ring_plane.material_override = ring_mat
	ring_plane.position = Vector3(0.0, 0.04, 0.0)
	ring_plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(ring_plane)

	rig.body_pivot = Node3D.new()
	rig.add_child(rig.body_pivot)

	rig.left_leg_pivot = _make_pivot(rig.body_pivot, Vector3(-0.24, 0.72, 0.0))
	rig.right_leg_pivot = _make_pivot(rig.body_pivot, Vector3(0.24, 0.72, 0.0))
	for leg: Node3D in [rig.left_leg_pivot, rig.right_leg_pivot]:
		rig.add_part(leg, _cyl(0.14, 0.16, 0.40), obsidian, Vector3(0.0, -0.20, 0.0))
		rig.add_part(leg, _cyl(0.15, 0.13, 0.38), plate, Vector3(0.0, -0.54, 0.0))
		rig.add_part(leg, _box(0.22, 0.15, 0.34), gold, Vector3(0.0, -0.68, -0.05))

	rig.torso_pivot = _make_pivot(rig.body_pivot, Vector3(0.0, 0.74, 0.0))
	rig.add_part(rig.torso_pivot, _box(0.84, 0.62, 0.50), plate, Vector3(0.0, 0.48, 0.0))
	rig.add_part(rig.torso_pivot, _box(0.52, 0.40, 0.54), gold, Vector3(0.0, 0.50, 0.0))
	rig.add_part(rig.torso_pivot, _sphere(0.14), blaze, Vector3(0.0, 0.50, -0.28))

	# Arkadan açılan parlayan alev kanatları!
	rig.cape_pivot = _make_pivot(rig.torso_pivot, Vector3(0.0, 0.68, 0.24))
	for side: float in [-1.0, 1.0]:
		rig.add_part(rig.cape_pivot, _box(0.95, 0.18, 0.08), gold, Vector3(side * 0.58, 0.26, 0.08), Vector3(12.0, -side * 24.0, side * 28.0))
		rig.add_part(rig.cape_pivot, _box(0.85, 0.14, 0.06), blaze, Vector3(side * 0.55, 0.04, 0.10), Vector3(14.0, -side * 24.0, side * 14.0), Vector3.ONE, false)
		rig.add_part(rig.cape_pivot, _box(0.72, 0.12, 0.06), blaze, Vector3(side * 0.48, -0.18, 0.12), Vector3(16.0, -side * 24.0, side * 2.0), Vector3.ONE, false)

	# Boynuzlu titan miğferi & parlayan taç
	rig.head_pivot = _make_pivot(rig.torso_pivot, Vector3(0.0, 0.82, 0.0))
	rig.add_part(rig.head_pivot, _cyl(0.22, 0.24, 0.40), obsidian, Vector3(0.0, 0.20, 0.0))
	rig.add_part(rig.head_pivot, _box(0.32, 0.09, 0.22), blaze, Vector3(0.0, 0.22, -0.15))
	rig.add_part(rig.head_pivot, _cyl(0.03, 0.07, 0.45), gold, Vector3(-0.22, 0.42, 0.0), Vector3(-12.0, 0.0, 30.0))
	rig.add_part(rig.head_pivot, _cyl(0.03, 0.07, 0.45), gold, Vector3(0.22, 0.42, 0.0), Vector3(-12.0, 0.0, -30.0))

	rig.orbit_pivot = _make_pivot(rig.head_pivot, Vector3(0.0, 0.48, 0.0))
	rig.add_part(rig.orbit_pivot, _torus(0.34, 0.42), blaze, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)

	# Sol kol
	rig.left_arm_pivot = _make_pivot(rig.torso_pivot, Vector3(-0.56, 0.68, 0.0))
	rig.add_part(rig.left_arm_pivot, _box(0.42, 0.38, 0.46), gold, Vector3(-0.08, 0.06, 0.0), Vector3(0.0, 0.0, 18.0))
	rig.add_part(rig.left_arm_pivot, _cyl(0.13, 0.12, 0.62), obsidian, Vector3(-0.10, -0.30, -0.06))
	rig.add_part(rig.left_arm_pivot, _box(0.24, 0.24, 0.26), blaze, Vector3(-0.12, -0.62, -0.12))

	# Sağ kol + DEV ALEV BÜYÜK KILICI (Greatsword)
	rig.right_arm_pivot = _make_pivot(rig.torso_pivot, Vector3(0.56, 0.68, 0.0))
	rig.add_part(rig.right_arm_pivot, _box(0.42, 0.38, 0.46), gold, Vector3(0.08, 0.06, 0.0), Vector3(0.0, 0.0, -18.0))
	rig.add_part(rig.right_arm_pivot, _cyl(0.13, 0.12, 0.62), obsidian, Vector3(0.10, -0.30, -0.06))

	var sword := _make_pivot(rig.right_arm_pivot, Vector3(0.12, -0.52, -0.22))
	sword.rotation_degrees = Vector3(-58.0, 0.0, 0.0)
	rig.add_part(sword, _cyl(0.04, 0.05, 0.55), obsidian, Vector3(0.0, 0.0, 0.0))
	rig.add_part(sword, _box(0.46, 0.10, 0.14), gold, Vector3(0.0, 0.28, 0.0))
	rig.add_part(sword, _box(0.20, 1.55, 0.07), plate, Vector3(0.0, 1.08, 0.0))
	rig.add_part(sword, _box(0.24, 1.48, 0.04), blaze, Vector3(0.0, 1.08, 0.0), Vector3.ZERO, Vector3.ONE, false)

	rig.set_arm_rest_rotations(Vector3(-0.18, 0.0, 0.12), Vector3(-0.32, 0.0, -0.10))


# ==============================================================================
# YARDIMCILAR
# ==============================================================================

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
	c.radial_segments = 10
	return c


static func _sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 12
	s.rings = 8
	return s


static func _torus(inner_r: float, outer_r: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = inner_r
	t.outer_radius = outer_r
	t.rings = 24
	return t
