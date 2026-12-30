extends SceneTree
## combat_test_01 savaş test haritasını kurar, navmesh'i bake eder, test eder ve kaydeder (issue #75).
##
## Harita bir krallık eğitim kampı: ~120 x 120 m, 1 birim = 1 m. X batıdan doğuya,
## Z kuzeyden (-Z) güneye (+Z) artar. Başlangıç merkezde, 7 bölge etrafında:
##   1 Talim meydanı (merkez)      2 Sur geçitleri (kuzey)     3 Gözetleme surları (kuzeydoğu)
##   4 İkmal deposu (doğu)         5 Hendek köprüsü (batı)     6 Yıkık kışla (güneybatı)
##   7 Tören alanı (güney)
##
## İki katman:
## - "Gameplay": ölçülü, sade collision (StaticBody3D + kutu). Rampa açıları, koridor
##   genişlikleri ve platform yükseklikleri aşağıdaki sabitlerle birebirdir. Navmesh
##   sadece bundan bake edilir ("navigation_source" grubu).
##   Collision'ı olan model (ev, kaya, ağaç) bir Gameplay gövdesinin çocuğudur ve
##   "decor" grubundadır; böylece OcclusionFader onu saydamlaştırabilir. Gövdenin
##   sade kutusu "decor_proxy" grubundadır ve sadece dekor gizlenince görünür.
## - "Decor": collision'ı olmayan süs (çit, sancak, meşale, duvar taşları, ağaç kuşağı).
##   Hiçbiri koridorların, rampaların ve geçitlerin içine taşmaz.
##
## Sadece depodaki modeller kullanılır (assets/models). Eksik parçalar (çadır, okçuluk
## hedefi, ahşap rampa, direk) basit meshlerle yapılır.
##
## Kullanım (proje klasöründe):
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://scripts/tools/combat_test_builder.gd
## Sadece test için (kaydetmeden):  ... -- --dry-run
## Script tekrar çalıştırılabilir: sahneyi her seferinde baştan kurar. Sahneyi editörde elle
## değiştirdiyseniz, bu script çalışınca o değişiklikler gider.

const MAP_PATH: String = "res://scenes/maps/combat_test_01.tscn"
const SCATTER_SCRIPT_PATH: String = "res://scripts/world/scatter_layer.gd"
const MAP_SCRIPT_PATH: String = "res://scripts/levels/combat_test_map.gd"
const SEED: int = 75075

const M: String = "res://assets/models/"
const STONE_WALL: String = M + "dungeon/ModularStoneWall.glb"
const DECO_WALL: String = M + "dungeon/Decorative_Wall.glb"

## Oynanabilir alanın iç sınırı (sur duvarının iç yüzü).
const INNER: float = 55.0
const WALL_H: float = 3.0
const START: Vector3 = Vector3(0.0, 0.0, 8.0)

# Bölge 3 (yükseklik) ölçüleri.
const PLATFORM_LOW_H: float = 2.0
const PLATFORM_HIGH_H: float = 4.0
const RAMP_W: float = 3.0
## [açı, merkez x] — rampalar 2 m platformun güney kenarına (z = -49) çıkar.
const RAMPS: Array = [[10.0, 32.0], [20.0, 36.5], [30.0, 41.0], [45.0, 44.5]]
## [yükseklik, x0] — 3x3 m tek taş basamaklar.
const STEPS: Array = [[0.25, 30.0], [0.5, 35.0], [1.0, 40.0]]
## Rampa yanlarında ve basamak kenarlarında navmesh'ten çıkarılan şeridin yarı genişliği (m).
const NAV_CUT: float = 0.5
## Şeridin rampanın alt ve üst ucundan taşma payı (m).
const NAV_CUT_END: float = 1.0

# Bölge 2 (koridorlar): duvarlar 1 m kalın, koridor genişlikleri 2 / 4 / 6 m.
const CORRIDOR_Z0: float = -48.0
const CORRIDOR_Z1: float = -30.0
## [ad, merkez x, genişlik]
const CORRIDORS: Array = [["A_2m", -6.0, 2.0], ["B_4m", -2.0, 4.0], ["C_6m", 4.0, 6.0]]
## Kapı duvarı (z = -40..-39) üstündeki dar kapılar: [merkez x, açıklık, Arch ölçeği].
## Arch modelinin iç açıklığı 1.0 ölçekte 2.23 m: kapı açıklığı ona göre seçildi.
const GATES: Array = [[11.5, 2.2, 1.0], [16.4, 1.6, 0.75]]

# Bölge 5 (hendek).
const MOAT_X0: float = -49.0
const MOAT_X1: float = -41.0
const MOAT_Z: float = 30.0
const MOAT_DEPTH: float = 3.0
const BRIDGE_W: float = 2.0

# Bölge 6 (yıkık kışla): köşe ve duvar çizgileri (yerel, 1 m kalın, 2.5 m yüksek).
const BARRACKS_O: Vector2 = Vector2(-32.0, 26.0)
const BARRACKS_H: float = 2.5
## [eksen ("x" ya da "z"), başlangıç, bitiş, sabit] — "x": x boyunca uzanır, sabit z.
const BARRACKS_WALLS: Array = [
	["x", 0.0, 7.0, 0.0], ["x", 10.0, 18.0, 0.0], ["x", 0.0, 18.0, 24.0],
	["z", 0.0, 14.0, 0.0], ["z", 17.0, 24.0, 0.0],
	["z", 0.0, 10.0, 18.0], ["z", 13.0, 24.0, 18.0],
	["x", 0.0, 12.0, 8.0], ["z", 8.0, 18.0, 12.0], ["x", 4.0, 12.0, 16.0],
]

## Işınlanma noktaları: [düğüm adı, düğme yazısı, konum].
const TELEPORTS: Array = [
	["Bolge1", "1 Talim meydanı", Vector3(0.0, 0.0, 8.0)],
	["Bolge2", "2 Sur geçitleri", Vector3(0.0, 0.0, -27.0)],
	["Bolge2b", "2b Kuzey avlu", Vector3(4.0, 0.0, -52.0)],
	["Bolge3", "3 Gözetleme surları", Vector3(37.0, 0.0, -34.0)],
	["Bolge4", "4 İkmal deposu", Vector3(28.0, 0.0, 0.0)],
	["Bolge5", "5 Hendek köprüsü", Vector3(-36.0, 0.0, 0.0)],
	["Bolge5b", "5b Karşı kıyı", Vector3(-52.0, 0.0, 0.0)],
	["Bolge6", "6 Yıkık kışla", Vector3(-23.5, 0.0, 23.0)],
	["Bolge7", "7 Tören alanı", Vector3(13.0, 0.0, 40.0)],
]

## Bölge tabelaları: [yazı, konum].
const SIGNS: Array = [
	["1\nTalim Meydanı", Vector3(-4.5, 0.0, 16.8)],
	["2\nSur Geçitleri", Vector3(-10.5, 0.0, -28.0)],
	["3\nGözetleme Surları", Vector3(28.5, 0.0, -26.0)],
	["4\nİkmal Deposu", Vector3(26.0, 0.0, -5.0)],
	["5\nHendek Köprüsü", Vector3(-36.0, 0.0, -4.0)],
	["6\nYıkık Kışla", Vector3(-27.5, 0.0, 23.5)],
	["7\nTören Alanı", Vector3(-6.0, 0.0, 28.0)],
]

var _root: Node3D
var _gameplay: Node3D
var _decor: Node3D
var _rng := RandomNumberGenerator.new()
var _dry_run: bool = false
var _mats: Dictionary = {}
var _aabbs: Dictionary = {}
## Model yolu -> Array[Transform3D] (ScatterLayer ile çizilecek kopyalar).
var _layers: Dictionary = {}
var _layer_shadows: Dictionary = {}


func _initialize() -> void:
	_dry_run = OS.get_cmdline_user_args().has("--dry-run")
	_run.call_deferred()


func _run() -> void:
	# Autoload'lar (CursorManager gibi) ilk kareden sonra hazır olur. Oyun scriptleri daha önce yüklenirse
	# derlenemez ve sahne, kahramanın scripti olmadan kaydedilir.
	await process_frame
	_rng.seed = SEED
	_root = Node3D.new()
	_root.name = "CombatTest01"
	_root.set_script(load(MAP_SCRIPT_PATH))

	_build_environment()
	_gameplay = _node("Gameplay", _root)
	_gameplay.add_to_group(&"navigation_source", true)
	_decor = _node("Decor", _root)

	_build_ground_and_border()
	_build_zone1_training_yard()
	_build_zone2_corridors()
	_build_zone3_heights()
	_build_zone4_depot()
	_build_zone5_moat()
	_build_zone6_barracks()
	_build_zone7_ceremony()
	_build_camp_surroundings()
	_build_signs()
	_build_teleports()
	_commit_layers()

	var region := NavigationRegion3D.new()
	region.name = "NavigationRegion3D"
	_own(region, _root)
	_root.set("navigation_region", region)

	var ok: bool = await _bake_and_test(region)
	if not ok:
		push_error("[combat_test_builder] Test başarısız, sahne kaydedilmedi.")
		_root.free()
		quit(1)
		return

	_build_runtime_nodes()
	if _dry_run:
		print("[combat_test_builder] --dry-run: kaydedilmedi.")
		_root.free()
		quit(0)
		return
	var out := PackedScene.new()
	var err: int = out.pack(_root)
	if err == OK:
		err = ResourceSaver.save(out, MAP_PATH)
	print("[combat_test_builder] kayıt (%s): %s" % [MAP_PATH, error_string(err)])
	_root.free()
	quit(0 if err == OK else 1)


# ---------------------------------------------------------------------------
# Ortam
# ---------------------------------------------------------------------------

func _build_environment() -> void:
	# Sonbahar: alçak, sıcak renkli güneş ve hafif pus.
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-48.0, 35.0, 0.0)
	sun.light_color = Color(1.0, 0.86, 0.68)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	_own(sun, _root)

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.42, 0.52, 0.66)
	sky_mat.sky_horizon_color = Color(0.86, 0.7, 0.52)
	sky_mat.ground_horizon_color = Color(0.7, 0.56, 0.42)
	sky_mat.ground_bottom_color = Color(0.25, 0.2, 0.15)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.82, 0.68, 0.52)
	env.fog_density = 0.0035
	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	_own(world_env, _root)


# ---------------------------------------------------------------------------
# Zemin ve dış sur
# ---------------------------------------------------------------------------

func _build_ground_and_border() -> void:
	var g: Node3D = _node("Ground", _gameplay)
	var grass: Material = _mat("autumn_grass", Color(0.42, 0.37, 0.22))
	# Zemin 4 m kalın: hendeğin duvarları zeminin yan yüzleridir.
	# Hendek (x -49..-41, z -30..30) zeminde bir boşluktur.
	_box(g, "Main", _rect_center(MOAT_X1, 60.0, -60.0, 60.0, -4.0, 0.0), _rect_size(MOAT_X1, 60.0, -60.0, 60.0, -4.0, 0.0), grass)
	_box(g, "West", _rect_center(-60.0, MOAT_X0, -60.0, 60.0, -4.0, 0.0), _rect_size(-60.0, MOAT_X0, -60.0, 60.0, -4.0, 0.0), grass)
	_box(g, "MoatNorth", _rect_center(MOAT_X0, MOAT_X1, -60.0, -MOAT_Z, -4.0, 0.0), _rect_size(MOAT_X0, MOAT_X1, -60.0, -MOAT_Z, -4.0, 0.0), grass)
	_box(g, "MoatSouth", _rect_center(MOAT_X0, MOAT_X1, MOAT_Z, 60.0, -4.0, 0.0), _rect_size(MOAT_X0, MOAT_X1, MOAT_Z, 60.0, -4.0, 0.0), grass)

	# Haritanın dışı boş görünmesin (sadece görüntü, dekor).
	var backdrop := MeshInstance3D.new()
	backdrop.name = "Backdrop"
	var plane := PlaneMesh.new()
	plane.size = Vector2(300.0, 300.0)
	plane.material = _mat("backdrop", Color(0.33, 0.3, 0.19))
	backdrop.mesh = plane
	backdrop.position = Vector3(0.0, -0.05, 0.0)
	backdrop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_own(backdrop, _decor)

	# Taş sur: 4 kenar, 1 m kalın, 3 m yüksek. Köşelerde kule.
	var b: Node3D = _node("Border", _gameplay)
	var o: float = INNER + 1.0
	_wall_rect(b, "North", -o, o, -o, -INNER, WALL_H, STONE_WALL)
	_wall_rect(b, "South", -o, o, INNER, o, WALL_H, STONE_WALL)
	_wall_rect(b, "West", -o, -INNER, -INNER, INNER, WALL_H, STONE_WALL)
	_wall_rect(b, "East", INNER, o, -INNER, INNER, WALL_H, STONE_WALL)
	var stone: Material = _mat("stone", Color(0.5, 0.49, 0.47))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_box(b, "Tower", Vector3(sx * (INNER + 0.5), 3.0, sz * (INNER + 0.5)), Vector3(4.0, 6.0, 4.0), stone)

	# Surun dışında ağaç kuşağı (collision yok, sadece görüntü).
	var trees: Array[String] = [M + "forest/PineTree_1.glb", M + "forest/PineTree_2.glb", M + "forest/PineTree_3.glb",
			M + "props/BirchTree_Dead_1.glb", M + "props/BirchTree_Dead_2.glb", M + "forest/CommonTree_Dead_1.glb"]
	var t: float = -64.0
	while t <= 64.0:
		for side: int in 4:
			var depth: float = _rng.randf_range(57.5, 66.0)
			var along: float = t + _rng.randf_range(-1.5, 1.5)
			var p := Vector3(along, 0.0, -depth)
			match side:
				1: p = Vector3(along, 0.0, depth)
				2: p = Vector3(-depth, 0.0, along)
				3: p = Vector3(depth, 0.0, along)
			var s: float = _rng.randf_range(2.2, 3.0)
			_layer_add(trees[_rng.randi() % trees.size()], p, Vector3.ONE * s, _rng.randf() * TAU)
		t += 4.5


# ---------------------------------------------------------------------------
# Bölge 1: talim meydanı (merkez, 30 x 30 m düz kum)
# ---------------------------------------------------------------------------

func _build_zone1_training_yard() -> void:
	var z: Node3D = _node("Zone1_TrainingYard", _gameplay)
	_flat_visual(z, "Sand", Vector3(0.0, 0.02, 0.0), Vector2(30.0, 30.0), _mat("sand", Color(0.78, 0.67, 0.47)))

	# Çit: her kenarda ortası 6 m açık. Collision ince kutu (0.2 m, 1 m yüksek).
	var fence_body: Node3D = _node("Fence", z)
	var segments: Array = [[-15.0, -3.0], [3.0, 15.0]]
	for seg: Array in segments:
		var a: float = seg[0]
		var c: float = seg[1]
		_fence_line(fence_body, Vector3(a, 0.0, -15.0), Vector3(c, 0.0, -15.0))
		_fence_line(fence_body, Vector3(a, 0.0, 15.0), Vector3(c, 0.0, 15.0))
		_fence_line(fence_body, Vector3(-15.0, 0.0, a), Vector3(-15.0, 0.0, c))
		_fence_line(fence_body, Vector3(15.0, 0.0, a), Vector3(15.0, 0.0, c))

	# Eğitim kuklaları (Armor_Black direk üstünde).
	var dummies: Node3D = _node("Dummies", _root)
	var dummy_scene: PackedScene = load("res://scenes/debug/training_dummy.tscn")
	for i: int in 3:
		var d := dummy_scene.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
		d.name = "TrainingDummy%d" % (i + 1)
		d.position = [Vector3(-6.0, 0.0, -8.0), Vector3(0.0, 0.0, -10.0), Vector3(6.0, 0.0, -8.0)][i]
		_own(d, dummies)

	# Çitin dışında: silah rafı, sancaklar, kamp ateşi (collision yok).
	var wood: Material = _mat("wood", Color(0.45, 0.31, 0.18))
	var rack: Node3D = _node("WeaponRack", _decor)
	rack.position = Vector3(-17.5, 0.0, 0.0)
	for zz: float in [-2.5, 2.5]:
		_cyl_visual(rack, "Post", Vector3(0.0, 0.8, zz), 0.07, 1.6, wood)
	_box_visual(rack, "Bar", Vector3(0.0, 1.45, 0.0), Vector3(0.12, 0.12, 5.4), wood)
	_model(M + "props/Sword_Big.glb", rack, Vector3(0.15, 0.0, -1.2), Vector3.ONE * 0.22, 0.0)
	_model(M + "props/Sword_Big.glb", rack, Vector3(0.15, 0.0, -0.4), Vector3.ONE * 0.22, 0.2)
	_model(M + "props/Shield_Heater.glb", rack, Vector3(0.2, 0.3, 0.8), Vector3.ONE * 0.35, PI * 0.5)
	_model(M + "props/Shield_Heater.glb", rack, Vector3(0.2, 0.3, 1.8), Vector3.ONE * 0.35, PI * 0.5)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_model(M + "dungeon/Banner.glb", _decor, Vector3(sx * 17.0, 0.0, sz * 17.0), Vector3.ONE, PI * 0.25 * sx * sz)
	_model(M + "props/Bonfire_Lit.glb", _decor, Vector3(-18.0, 0.0, 9.0), Vector3.ONE * 4.0, 0.0)
	for x: float in [-3.8, 3.8]:
		_model(M + "props/Torch.glb", _decor, Vector3(x, 0.0, 15.8), Vector3.ONE, 0.0)


func _fence_line(parent: Node3D, a: Vector3, b: Vector3) -> void:
	var along_x: bool = absf(b.x - a.x) > absf(b.z - a.z)
	var length: float = a.distance_to(b)
	var size := Vector3(length, 1.0, 0.2) if along_x else Vector3(0.2, 1.0, length)
	_box(parent, "FenceCollision", (a + b) * 0.5 + Vector3.UP * 0.5, size, null, true)
	# Fence modeli 0.79 m: 3 kat ölçekle ~1 m yüksek, parçalar kenarı tam doldurur.
	var count: int = ceili(length / 2.4)
	var step: float = length / float(count)
	var dir: Vector3 = (b - a).normalized()
	for i: int in count:
		var p: Vector3 = a + dir * (step * (float(i) + 0.5))
		_model(M + "village/Fence.glb", _decor, p, Vector3(step / 0.79, 3.0, 3.0), 0.0 if along_x else PI * 0.5)


# ---------------------------------------------------------------------------
# Bölge 2: sur geçitleri (2 / 4 / 6 m koridorlar, dar kapılar, kuzey avlu)
# ---------------------------------------------------------------------------

func _build_zone2_corridors() -> void:
	var z: Node3D = _node("Zone2_Corridors", _gameplay)
	# Koridor duvarları (x aralıkları): W0 [-8,-7], W1 [-5,-4], W2 [0,1], W3 [7,8].
	# W0 kuzey sura kadar uzar, böylece avluya sadece koridorlardan ve kapılardan girilir.
	_wall_rect(z, "W0", -8.0, -7.0, -INNER, CORRIDOR_Z1, WALL_H, STONE_WALL)
	_wall_rect(z, "W1", -5.0, -4.0, CORRIDOR_Z0, CORRIDOR_Z1, WALL_H, STONE_WALL)
	_wall_rect(z, "W2", 0.0, 1.0, CORRIDOR_Z0, CORRIDOR_Z1, WALL_H, STONE_WALL)
	_wall_rect(z, "W3", 7.0, 8.0, CORRIDOR_Z0, CORRIDOR_Z1, WALL_H, STONE_WALL)
	# Doğu kapalı avlu: doğu duvarı ve dar kapılı kapı duvarı (z -40..-39).
	_wall_rect(z, "EastWall", 20.0, 21.0, -INNER, -39.0, WALL_H, STONE_WALL)
	var x: float = 8.0
	var i: int = 0
	for gate: Array in GATES:
		var cx: float = gate[0]
		var opening: float = gate[1]
		_wall_rect(z, "GateWall%d" % i, x, cx - opening * 0.5, -40.0, -39.0, WALL_H, STONE_WALL)
		# Arch'ın ayakları kapının iki yanındaki duvarın üstüne oturur, açıklığa taşmaz.
		_model(M + "dungeon/Arch.glb", _decor, Vector3(cx, 0.0, -39.5), Vector3.ONE * float(gate[2]), 0.0)
		x = cx + opening * 0.5
		i += 1
	_wall_rect(z, "GateWall%d" % i, x, 20.0, -40.0, -39.0, WALL_H, STONE_WALL)
	# Kapalı kapı süsü (Arch_Door açılmaz): doğu duvarına gömülü.
	_model(M + "dungeon/Arch_Door.glb", _decor, Vector3(20.5, 0.0, -47.5), Vector3.ONE, PI * 0.5)
	# Koridor ağızlarında meşaleler (koridorların dışında).
	_model(M + "props/Torch.glb", _decor, Vector3(-8.8, 0.0, -29.0), Vector3.ONE, 0.0)
	_model(M + "props/Torch.glb", _decor, Vector3(8.8, 0.0, -29.0), Vector3.ONE, 0.0)


# ---------------------------------------------------------------------------
# Bölge 3: gözetleme surları (rampalar, basamaklar, 2 m ve 4 m platform)
# ---------------------------------------------------------------------------

func _build_zone3_heights() -> void:
	var z: Node3D = _node("Zone3_Heights", _gameplay)
	var stone: Material = _mat("stone", Color(0.5, 0.49, 0.47))
	var wood: Material = _mat("ramp_wood", Color(0.5, 0.35, 0.2))
	var earth: Material = _mat("ramp_earth", Color(0.48, 0.38, 0.26))
	# 2 m sur platformu: x 30..46, z -55..-49.
	_box(z, "Platform2m", _rect_center(30.0, 46.0, -INNER, -49.0, 0.0, PLATFORM_LOW_H), _rect_size(30.0, 46.0, -INNER, -49.0, 0.0, PLATFORM_LOW_H), stone)
	# 4 m sur platformu: x 49..55, z -55..-48.
	_box(z, "Platform4m", _rect_center(49.0, INNER, -INNER, -48.0, 0.0, PLATFORM_HIGH_H), _rect_size(49.0, INNER, -INNER, -48.0, 0.0, PLATFORM_HIGH_H), stone)

	var i: int = 0
	for r: Array in RAMPS:
		var deg: float = r[0]
		var cx: float = r[1]
		var run: float = PLATFORM_LOW_H / tan(deg_to_rad(deg))
		_ramp(z, "Ramp%ddeg" % int(deg), Vector3(cx, 0.0, -49.0 + run), Vector3(cx, PLATFORM_LOW_H, -49.0), RAMP_W, wood if i % 2 == 0 else earth)
		i += 1
	# 4 m platforma 20° rampa: x 50.5..53.5.
	var run_high: float = PLATFORM_HIGH_H / tan(deg_to_rad(20.0))
	_ramp(z, "Ramp20deg_4m", Vector3(52.0, 0.0, -48.0 + run_high), Vector3(52.0, PLATFORM_HIGH_H, -48.0), RAMP_W, wood)

	# Tek taş basamaklar (3 x 3 m), z -31..-28.
	for s: Array in STEPS:
		var h: float = s[0]
		var x0: float = s[1]
		_box(z, "Step%dcm" % roundi(h * 100.0), _rect_center(x0, x0 + 3.0, -31.0, -28.0, 0.0, h), _rect_size(x0, x0 + 3.0, -31.0, -28.0, 0.0, h), stone)
		# Basamağa yürüyerek çıkılmaz: kapsül 0.25 m dik kenara takılıyordu.
		var a := Vector3(x0 - NAV_CUT, h * 0.5, -31.0 - NAV_CUT)
		var b := Vector3(x0 + 3.0 + NAV_CUT, h * 0.5, -28.0 + NAV_CUT)
		_nav_cut(z, "Step%dcmNavCut" % roundi(h * 100.0), [a, Vector3(b.x, a.y, a.z), b, Vector3(a.x, a.y, b.z)])

	# Rampa ve basamakların ölçüsünü yerde gösteren küçük yazılar (görüntü).
	for r: Array in RAMPS:
		_floor_text(z, "%d°" % int(r[0]), Vector3(float(r[1]), 0.05, -49.0 + PLATFORM_LOW_H / tan(deg_to_rad(float(r[0]))) + 1.2))
	_floor_text(z, "20° → 4 m", Vector3(52.0, 0.05, -48.0 + run_high + 1.2))
	for s: Array in STEPS:
		_floor_text(z, "%s m" % str(s[0]), Vector3(float(s[1]) + 1.5, 0.05, -26.8))

	# Çan kulesi (gözetleme kulesi): platformların yanında, yerde.
	_model_obstacle(z, "BellTower", M + "dungeon/Bell_Tower.glb", Vector3(47.5, 0.0, -41.5), Vector3.ONE * 1.6, 0.0)
	# Platformların üstünde, kenardan uzakta sancaklar.
	_model(M + "dungeon/Banner.glb", _decor, Vector3(34.0, PLATFORM_LOW_H, -54.4), Vector3.ONE, 0.0)
	_model(M + "dungeon/Banner.glb", _decor, Vector3(42.0, PLATFORM_LOW_H, -54.4), Vector3.ONE, 0.0)


# ---------------------------------------------------------------------------
# Bölge 4: ikmal deposu (küçük / orta / büyük engeller)
# ---------------------------------------------------------------------------

func _build_zone4_depot() -> void:
	var z: Node3D = _node("Zone4_Depot", _gameplay)
	# Küçük (x ~30-34): sandık (0.8 m) ve fıçı.
	var crate: String = M + "village/Crate.glb"
	var barrel: String = M + "props/Barrel.glb"
	for p: Vector3 in [Vector3(30.0, 0.0, -13.0), Vector3(30.9, 0.0, -13.0), Vector3(30.45, 0.8, -13.0),
			Vector3(32.5, 0.0, -5.0), Vector3(33.4, 0.0, -5.0), Vector3(31.0, 0.0, 12.0), Vector3(31.0, 0.0, 12.9), Vector3(31.0, 0.8, 12.45)]:
		_model_obstacle(z, "Crate", crate, p, Vector3.ONE * 5.0, 0.0, 1.0)
	for p: Vector3 in [Vector3(33.5, 0.0, -4.0), Vector3(30.0, 0.0, 3.5), Vector3(31.0, 0.0, 4.4), Vector3(33.0, 0.0, 8.0)]:
		_model_obstacle(z, "Barrel", barrel, p, Vector3.ONE * 0.8, 0.0, 0.9, true)

	# Orta (x ~37-43).
	_model_obstacle(z, "Cart", M + "props/Cart.glb", Vector3(39.0, 0.0, -12.0), Vector3.ONE * 3.0, 0.3)
	_model_obstacle(z, "Rock1", M + "props/Rock1.glb", Vector3(41.0, 0.0, -5.0), Vector3.ONE * 2.5, 0.0)
	_model_obstacle(z, "Rock2", M + "props/Rock2.glb", Vector3(38.0, 0.0, 1.0), Vector3.ONE * 3.0, 0.8)
	_model_obstacle(z, "Rock3", M + "props/Rock3.glb", Vector3(42.0, 0.0, 6.0), Vector3.ONE * 2.5, 2.0)
	_model_obstacle(z, "Well", M + "props/Well.glb", Vector3(38.0, 0.0, 9.0), Vector3.ONE * 2.0, 0.0)
	_model_obstacle(z, "MarketStand", M + "village/MarketStand_1.glb", Vector3(39.5, 0.0, 15.0), Vector3.ONE * 2.5, 0.0)

	# Büyük (x ~44-55): kahramanı kapatıp saydamlaşma testi için.
	_model_obstacle(z, "Blacksmith", M + "village/Blacksmith.glb", Vector3(50.0, 0.0, -12.0), Vector3.ONE * 2.0, 0.0)
	_model_obstacle(z, "House2", M + "village/House_2.glb", Vector3(50.0, 0.0, -1.0), Vector3.ONE * 2.2, 0.0)
	_model_obstacle(z, "House3", M + "village/House_3.glb", Vector3(52.0, 0.0, 8.0), Vector3.ONE * 2.5, 0.0)
	_model_obstacle(z, "House4", M + "village/House_4.glb", Vector3(45.5, 0.0, 14.0), Vector3.ONE * 2.5, 0.0)
	_model_obstacle(z, "StatueHorse", M + "dungeon/Statue_Horse.glb", Vector3(45.5, 0.0, 5.0), Vector3.ONE, 0.0)


# ---------------------------------------------------------------------------
# Bölge 5: hendek köprüsü (8 m geniş, 3 m derin hendek, 2 m köprü)
# ---------------------------------------------------------------------------

func _build_zone5_moat() -> void:
	var z: Node3D = _node("Zone5_Moat", _gameplay)
	var dark: Material = _mat("moat_dark", Color(0.06, 0.07, 0.08), 1.0)
	# Hendek tabanı (y = -3). Güney ucunda 20° çıkış rampası (ana tarafa çıkar).
	_box(z, "MoatFloor", _rect_center(MOAT_X0, MOAT_X1, -MOAT_Z, MOAT_Z, -4.0, -MOAT_DEPTH), _rect_size(MOAT_X0, MOAT_X1, -MOAT_Z, MOAT_Z, -4.0, -MOAT_DEPTH), dark)
	var run: float = MOAT_DEPTH / tan(deg_to_rad(20.0))
	_ramp(z, "MoatExitRamp20deg", Vector3(-45.0, -MOAT_DEPTH, MOAT_Z - run), Vector3(-45.0, 0.0, MOAT_Z), MOAT_X1 - MOAT_X0, dark)
	# Köprü: 2 m geniş, korkuluksuz, iki yanı boşluk. Kıyılara 0.5 m biner.
	_box(z, "Bridge", Vector3(-45.0, -0.15, 0.0), Vector3(MOAT_X1 - MOAT_X0 + 1.0, 0.3, BRIDGE_W), _mat("bridge_wood", Color(0.46, 0.32, 0.19)))
	# Karşı kıyı (x -55..-49, z -30..30) sadece köprüden girilir: kuzey ve güneyi duvarlı.
	_wall_rect(z, "PocketNorth", -INNER, MOAT_X0, -MOAT_Z - 1.0, -MOAT_Z, WALL_H, STONE_WALL)
	_wall_rect(z, "PocketSouth", -INNER, MOAT_X0, MOAT_Z, MOAT_Z + 1.0, WALL_H, STONE_WALL)
	# Köprü başlarında direk ve meşale (köprünün dışında, collision yok).
	var wood: Material = _mat("wood", Color(0.45, 0.31, 0.18))
	for x: float in [MOAT_X0 - 0.75, MOAT_X1 + 0.75]:
		for zz: float in [-1.2, 1.2]:
			_cyl_visual(_decor, "BridgePost", Vector3(x, 0.6, zz), 0.12, 1.2, wood)
	_model(M + "props/Torch.glb", _decor, Vector3(-39.5, 0.0, 2.3), Vector3.ONE, 0.0)
	_model(M + "props/Torch.glb", _decor, Vector3(-39.5, 0.0, -2.3), Vector3.ONE, 0.0)


# ---------------------------------------------------------------------------
# Bölge 6: yıkık kışla (yarı yıkık iç mekan, mini labirent)
# ---------------------------------------------------------------------------

func _build_zone6_barracks() -> void:
	var z: Node3D = _node("Zone6_Barracks", _gameplay)
	var o: Vector2 = BARRACKS_O
	# Duvar kalınlığı 1 m, uçlar 0.5 m uzatılır (köşeler kapansın). Kapılar 2 m kalır.
	var i: int = 0
	for w: Array in BARRACKS_WALLS:
		var a: float = w[1]
		var b: float = w[2]
		var c: float = w[3]
		if w[0] == "x":
			_wall_rect(z, "Wall%d" % i, o.x + a - 0.5, o.x + b + 0.5, o.y + c - 0.5, o.y + c + 0.5, BARRACKS_H, DECO_WALL)
		else:
			_wall_rect(z, "Wall%d" % i, o.x + c - 0.5, o.x + c + 0.5, o.y + a - 0.5, o.y + b + 0.5, BARRACKS_H, DECO_WALL)
		i += 1
	# Sütunlar (silindir collision) ve kırık sütunlar (kutu collision).
	for p: Vector2 in [Vector2(4.0, 4.0), Vector2(14.0, 4.0), Vector2(15.0, 20.0)]:
		_model_obstacle(z, "Column", M + "dungeon/Column.glb", Vector3(o.x + p.x, 0.0, o.y + p.y), Vector3.ONE * 0.6, 0.0, 0.9, true)
	for p: Vector2 in [Vector2(8.0, 12.0), Vector2(15.0, 15.5), Vector2(7.0, 20.0)]:
		_model_obstacle(z, "ColumnBroken", M + "dungeon/Column_Broken.glb", Vector3(o.x + p.x, 0.0, o.y + p.y), Vector3.ONE * 0.6, _rng.randf() * TAU)
	# Giriş süsü: güney duvarın dış yüzünde (iç alana taşmaz).
	_model(M + "dungeon/Entrance.glb", _decor, Vector3(o.x + 9.0, 0.0, o.y + 24.5 + 0.25), Vector3.ONE, PI * 0.5)


# ---------------------------------------------------------------------------
# Bölge 7: tören alanı (geniş düz alan, az dekor: performans ölçümü)
# ---------------------------------------------------------------------------

func _build_zone7_ceremony() -> void:
	var z: Node3D = _node("Zone7_Ceremony", _gameplay)
	_flat_visual(z, "Flagstones", Vector3(13.0, 0.02, 40.0), Vector2(34.0, 28.0), _mat("flagstone", Color(0.56, 0.53, 0.48)))
	# Kenarlarda sadece meşale ve sancak.
	var x: float = -4.0
	while x <= 30.0:
		_model(M + "props/Torch.glb", _decor, Vector3(x, 0.0, 25.5), Vector3.ONE, 0.0)
		x += 8.5
	for p: Vector3 in [Vector3(-5.0, 0.0, 54.0), Vector3(31.0, 0.0, 54.0)]:
		_model(M + "dungeon/Banner.glb", _decor, p, Vector3.ONE, 0.0)


# ---------------------------------------------------------------------------
# Kamp çevresi: yemekhane (Inn), çadırlar, okçuluk hedefleri, ağaçlar.
# Test bölgelerinin dışında kalır.
# ---------------------------------------------------------------------------

func _build_camp_surroundings() -> void:
	var z: Node3D = _node("Camp", _gameplay)
	_model_obstacle(z, "Inn", M + "village/Inn.glb", Vector3(-30.0, 0.0, -47.0), Vector3.ONE * 2.2, 0.0)
	_model(M + "village/Cauldron.glb", _decor, Vector3(-23.5, 0.0, -44.5), Vector3.ONE * 3.0, 0.0)
	_model(M + "village/Bench_1.glb", _decor, Vector3(-23.5, 0.0, -42.0), Vector3.ONE * 3.0, 0.0)

	# Çadırlar (basit üçgen prizma, kumaş rengi) — collision kutu.
	var cloths: Array[Color] = [Color(0.8, 0.74, 0.6), Color(0.62, 0.22, 0.16), Color(0.8, 0.74, 0.6)]
	var tx: Array[float] = [-36.0, -30.0, -24.0]
	for i: int in 3:
		var size := Vector3(3.2, 2.3, 3.6)
		var body: StaticBody3D = _box(z, "Tent", Vector3(tx[i], size.y * 0.5, -36.0), size * Vector3(0.9, 1.0, 0.9), null, true)
		var tent := MeshInstance3D.new()
		tent.name = "TentMesh"
		var prism := PrismMesh.new()
		prism.size = size
		prism.material = _mat("cloth%d" % i, cloths[i])
		tent.mesh = prism
		tent.add_to_group(&"decor", true)
		_own(tent, body)

	# Okçuluk hedefleri (görüntü): direkli ayak + renkli halkalar.
	var wood: Material = _mat("wood", Color(0.45, 0.31, 0.18))
	for x: float in [-26.0, -22.0, -18.0]:
		var target: Node3D = _node("ArcheryTarget", _decor)
		target.position = Vector3(x, 0.0, -31.0)
		for lx: float in [-0.45, 0.45]:
			_cyl_visual(target, "Leg", Vector3(lx, 0.7, 0.15), 0.05, 1.4, wood)
		var rings: Array = [[0.6, Color(0.9, 0.88, 0.8)], [0.4, Color(0.75, 0.15, 0.12)], [0.18, Color(0.95, 0.8, 0.2)]]
		var k: int = 0
		for ring: Array in rings:
			var disc := MeshInstance3D.new()
			disc.name = "Ring"
			var cyl := CylinderMesh.new()
			cyl.top_radius = ring[0]
			cyl.bottom_radius = ring[0]
			cyl.height = 0.1
			cyl.material = _mat("target%d" % k, ring[1])
			disc.mesh = cyl
			disc.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			disc.position = Vector3(0.0, 1.3, 0.05 + 0.02 * k)
			_own(disc, target)
			k += 1

	# Sur içindeki ağaçlar (köşelerde): gövde silindiri collision.
	var tree_models: Array[String] = [M + "forest/PineTree_1.glb", M + "forest/PineTree_2.glb", M + "props/BirchTree_Dead_1.glb", M + "props/BirchTree_Dead_3.glb"]
	for p: Vector3 in [Vector3(42.0, 0.0, 30.0), Vector3(48.0, 0.0, 27.0), Vector3(52.0, 0.0, 34.0), Vector3(44.0, 0.0, 40.0),
			Vector3(50.0, 0.0, 46.0), Vector3(41.0, 0.0, 50.0), Vector3(47.5, 0.0, 52.0),
			Vector3(-50.0, 0.0, 40.0), Vector3(-45.0, 0.0, 48.0), Vector3(-38.0, 0.0, 52.0), Vector3(-52.0, 0.0, 50.0),
			Vector3(-45.0, 0.0, -40.0), Vector3(-51.0, 0.0, -46.0)]:
		var body: StaticBody3D = _cyl_body(z, "Tree", p, 0.35, 4.0)
		var model: Node3D = _model(tree_models[_rng.randi() % tree_models.size()], body, Vector3.ZERO, Vector3.ONE * _rng.randf_range(2.3, 2.8), _rng.randf() * TAU)
		model.add_to_group(&"decor", true)


# ---------------------------------------------------------------------------
# Tabelalar ve ışınlanma noktaları
# ---------------------------------------------------------------------------

func _build_signs() -> void:
	var signs: Node3D = _node("Signs", _root)
	var wood: Material = _mat("wood", Color(0.45, 0.31, 0.18))
	var board_mat: Material = _mat("sign_board", Color(0.58, 0.42, 0.25))
	for s: Array in SIGNS:
		var sign: Node3D = _node("ZoneSign", signs)
		sign.position = s[1]
		_cyl_visual(sign, "Post", Vector3(0.0, 1.1, 0.0), 0.07, 2.2, wood)
		_box_visual(sign, "Board", Vector3(0.0, 2.0, 0.0), Vector3(1.4, 0.8, 0.08), board_mat)
		var label := Label3D.new()
		label.name = "Label"
		label.text = s[0]
		label.position = Vector3(0.0, 3.0, 0.0)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 72
		label.outline_size = 16
		label.pixel_size = 0.01
		label.modulate = Color(1.0, 0.9, 0.62)
		label.outline_modulate = Color(0.1, 0.07, 0.04)
		_own(label, sign)


func _build_teleports() -> void:
	var points: Node3D = _node("TeleportPoints", _root)
	for t: Array in TELEPORTS:
		var m := Marker3D.new()
		m.name = t[0]
		m.position = t[2]
		m.set_meta(&"label", t[1])
		_own(m, points)


# ---------------------------------------------------------------------------
# Kahraman, kamera, ölüm ekranı, debug paneli (HUD ve stat sistemi: combat_test_map.gd)
# ---------------------------------------------------------------------------

func _build_runtime_nodes() -> void:
	var enemies: Node3D = _node("Enemies", _root)
	enemies.position = Vector3.ZERO

	var player := (load("res://scenes/player/player.tscn") as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	player.name = "Player"
	player.position = START
	_own(player, _root)

	var camera := (load("res://scenes/camera/moba_camera.tscn") as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	camera.name = "MobaCamera"
	_own(camera, _root)
	camera.set("target", player)
	var lo := Vector2(-INNER, -INNER)
	var hi := Vector2(INNER, INNER)
	camera.set("map_bounds_min", lo)
	camera.set("map_bounds_max", hi)

	var death := (load("res://scenes/ui/death_screen.tscn") as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	death.name = "DeathScreen"
	_own(death, _root)
	death.set("player", player)

	var panel := (load("res://scenes/debug/combat_debug_panel.tscn") as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	panel.name = "CombatDebugPanel"
	_own(panel, _root)


# ---------------------------------------------------------------------------
# Navmesh bake ve testler
# ---------------------------------------------------------------------------

func _bake_and_test(region_dst: NavigationRegion3D) -> bool:
	var world := Node3D.new()
	world.name = "BakeWorld"
	root.add_child(world)
	world.add_child(_gameplay.duplicate())
	for i: int in 3:
		await physics_frame

	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	nm.geometry_source_group_name = &"navigation_source"
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.agent_height = 1.8
	nm.agent_radius = 0.5
	nm.agent_max_climb = 0.25
	# 45° rampa yürünemez kalsın: 40°'den dik yüzeyler navmesh'e girmez.
	nm.agent_max_slope = 40.0
	# Varsayılan 1.3, yolu duvar ve ev köşelerinden içeri kestiriyordu.
	nm.edge_max_error = 0.5
	# Rampalarda ağın yüksekliği eğimi yakından izlesin (varsayılan 6).
	nm.detail_sample_distance = 3.0
	nm.filter_baking_aabb = AABB(Vector3(-INNER - 1.0, -5.0, -INNER - 1.0), Vector3(INNER * 2.0 + 2.0, 12.0, INNER * 2.0 + 2.0))
	var src := NavigationMeshSourceGeometryData3D.new()
	var t0: int = Time.get_ticks_msec()
	NavigationServer3D.parse_source_geometry_data(nm, src, world)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	print("[combat_test_builder] navmesh: %d köşe, %d poligon, %d ms" % [nm.get_vertices().size(), nm.get_polygon_count(), Time.get_ticks_msec() - t0])
	var removed: int = _prune_islands(nm, START)
	print("[combat_test_builder] ulaşılamayan adacık (çatı, yüksek basamak, duvar üstü) silindi: %d poligon, kalan %d" % [removed, nm.get_polygon_count()])
	region_dst.navigation_mesh = nm

	var region := NavigationRegion3D.new()
	region.navigation_mesh = nm
	world.add_child(region)
	var map: RID = region.get_navigation_map()
	for i: int in 600:
		await physics_frame
		if NavigationServer3D.map_get_iteration_id(map) == 0:
			continue  # harita henüz ilk kez eşitlenmedi
		if NavigationServer3D.map_get_closest_point(map, START).distance_to(START) < 1.0:
			break

	var ok: bool = true
	# 1) Başlangıçtan bütün ışınlanma noktalarına ve platformlara yürünebilmeli.
	var targets: Array = []
	for t: Array in TELEPORTS:
		targets.append([t[1], t[2]])
	targets.append(["2 m platform", Vector3(38.0, PLATFORM_LOW_H, -52.0)])
	targets.append(["4 m platform", Vector3(52.0, PLATFORM_HIGH_H, -51.5)])
	targets.append(["hendek tabanı", Vector3(-45.0, -MOAT_DEPTH, -10.0)])
	targets.append(["kışla iç cep", Vector3(BARRACKS_O.x + 6.0, 0.0, BARRACKS_O.y + 12.0)])
	for t: Array in targets:
		var reach: float = _reach(map, START, t[1])
		var good: bool = reach < 1.0
		print("[combat_test_builder] TEST yürünür %-22s varış farkı %.2f m %s" % [t[0], reach, "OK" if good else "HATA"])
		ok = ok and good

	# 2) Rampalar: 10/20/30° üstü navmesh'te, 45° değil.
	for r: Array in RAMPS:
		var deg: float = r[0]
		var run: float = PLATFORM_LOW_H / tan(deg_to_rad(deg))
		var mid := Vector3(float(r[1]), PLATFORM_LOW_H * 0.5, -49.0 + run * 0.5)
		var d: float = NavigationServer3D.map_get_closest_point(map, mid).distance_to(mid)
		var walkable: bool = d < 0.5
		var good: bool = walkable == (deg < 40.0)
		print("[combat_test_builder] TEST rampa %2d°: navmesh'e uzaklık %.2f m -> %s %s" % [int(deg), d, "yürünür" if walkable else "yürünmez", "OK" if good else "HATA"])
		ok = ok and good

	# 3) Koridorlar ve dar kapılar: içinden düz geçilebilmeli (dolanmadan).
	for c: Array in CORRIDORS:
		var cx: float = c[1]
		var length: float = _path_length(map, Vector3(cx, 0.0, CORRIDOR_Z1 + 1.0), Vector3(cx, 0.0, CORRIDOR_Z0 - 2.0))
		var good: bool = length < (CORRIDOR_Z1 - CORRIDOR_Z0) + 5.0
		print("[combat_test_builder] TEST koridor %s: yol %.1f m %s" % [c[0], length, "OK" if good else "HATA"])
		ok = ok and good
	for g: Array in GATES:
		var gx: float = g[0]
		var length: float = _path_length(map, Vector3(gx, 0.0, -36.0), Vector3(gx, 0.0, -43.0))
		var good: bool = length < 9.0
		print("[combat_test_builder] TEST kapı %.1f m: yol %.1f m %s" % [float(g[1]), length, "OK" if good else "HATA"])
		ok = ok and good

	# 4) Karşı kıyıya sadece köprüden gidilir.
	var path: PackedVector3Array = NavigationServer3D.map_get_path(map, Vector3(-52.0, 0.0, -20.0), Vector3(-36.0, 0.0, -20.0), true)
	var via_bridge: bool = path.size() > 0
	for p: Vector3 in path:
		if p.x < MOAT_X1 - 0.5 and p.x > MOAT_X0 + 0.5 and absf(p.z) > BRIDGE_W * 0.5 + 0.1:
			via_bridge = false
	print("[combat_test_builder] TEST karşı kıyı -> köprü: %s" % ("OK" if via_bridge else "HATA"))
	ok = ok and via_bridge

	# 5) Basamaklar: hiçbirine yürüyerek çıkılmaz (_nav_cut).
	for s: Array in STEPS:
		var top := Vector3(float(s[1]) + 1.5, float(s[0]), -29.5)
		var d: float = NavigationServer3D.map_get_closest_point(map, top).distance_to(top)
		print("[combat_test_builder] BİLGİ basamak %.2f m: üstü %s (uzaklık %.2f)" % [float(s[0]), "navmesh'te" if d < 0.3 else "navmesh'te değil", d])

	world.queue_free()
	await process_frame
	return ok


func _reach(map: RID, from: Vector3, to: Vector3) -> float:
	var path: PackedVector3Array = NavigationServer3D.map_get_path(map, from, to, true)
	if path.is_empty():
		return 999.0
	return path[path.size() - 1].distance_to(to)


func _path_length(map: RID, from: Vector3, to: Vector3) -> float:
	var path: PackedVector3Array = NavigationServer3D.map_get_path(map, from, to, true)
	if path.is_empty() or path[path.size() - 1].distance_to(to) > 1.0:
		return 999.0
	var total: float = 0.0
	for i: int in range(1, path.size()):
		total += path[i - 1].distance_to(path[i])
	return total


## Başlangıçla bağlantısı olmayan navmesh parçalarını siler (çatılar, duvar üstleri,
## çıkılamayan basamaklar). Böylece oraya ne tıklanır ne de düşman doğar.
## (bridge_scatter.gd'deki yöntemle aynı.)
func _prune_islands(nm: NavigationMesh, start: Vector3) -> int:
	var verts: PackedVector3Array = nm.get_vertices()
	var keys: Array[Vector3i] = []
	for v: Vector3 in verts:
		keys.append(Vector3i(roundi(v.x * 20.0), roundi(v.y * 20.0), roundi(v.z * 20.0)))
	var edge_owner: Dictionary = {}
	var adj: Array[PackedInt32Array] = []
	var polys: Array[PackedInt32Array] = []
	var best: int = -1
	var best_d: float = INF
	for pi: int in nm.get_polygon_count():
		adj.append(PackedInt32Array())
		var poly: PackedInt32Array = nm.get_polygon(pi)
		polys.append(poly)
		var c := Vector3.ZERO
		for k: int in poly.size():
			c += verts[poly[k]]
			var ka: Vector3i = keys[poly[k]]
			var kb: Vector3i = keys[poly[(k + 1) % poly.size()]]
			var ek: String = str(ka) + str(kb) if str(ka) < str(kb) else str(kb) + str(ka)
			if edge_owner.has(ek):
				var other: int = edge_owner[ek]
				adj[pi].append(other)
				adj[other].append(pi)
			else:
				edge_owner[ek] = pi
		c /= float(poly.size())
		if c.distance_squared_to(start) < best_d:
			best_d = c.distance_squared_to(start)
			best = pi
	var keep := PackedByteArray()
	keep.resize(polys.size())
	if best < 0:
		return 0
	var stack := PackedInt32Array([best])
	keep[best] = 1
	while not stack.is_empty():
		var cur: int = stack[stack.size() - 1]
		stack.resize(stack.size() - 1)
		for nb: int in adj[cur]:
			if keep[nb] == 0:
				keep[nb] = 1
				stack.append(nb)
	var remap: Dictionary = {}
	var new_verts := PackedVector3Array()
	var new_polys: Array[PackedInt32Array] = []
	for i: int in polys.size():
		if keep[i] == 0:
			continue
		var np := PackedInt32Array()
		for vi: int in polys[i]:
			if not remap.has(vi):
				remap[vi] = new_verts.size()
				new_verts.append(verts[vi])
			np.append(remap[vi])
		new_polys.append(np)
	nm.clear_polygons()
	nm.set_vertices(new_verts)
	for np: PackedInt32Array in new_polys:
		nm.add_polygon(np)
	return polys.size() - new_polys.size()


# ---------------------------------------------------------------------------
# Yardımcılar: düğüm, malzeme, kutu, rampa, duvar, model
# ---------------------------------------------------------------------------

func _own(n: Node, parent: Node) -> Node:
	parent.add_child(n, true)
	n.owner = _root
	for c: Node in n.find_children("*", "", true, false):
		if c.owner == null:
			c.owner = _root
	return n


func _node(node_name: String, parent: Node) -> Node3D:
	var n := Node3D.new()
	n.name = node_name
	_own(n, parent)
	return n


func _mat(key: String, color: Color, roughness: float = 0.9) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	_mats[key] = m
	return m


func _rect_center(x0: float, x1: float, z0: float, z1: float, y0: float, y1: float) -> Vector3:
	return Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)


func _rect_size(x0: float, x1: float, z0: float, z1: float, y0: float, y1: float) -> Vector3:
	return Vector3(x1 - x0, y1 - y0, z1 - z0)


## Kutu collision'lı gövde. material null ise görüntüsü "decor_proxy" (sadece dekor gizlenince görünür).
func _box(parent: Node3D, node_name: String, center: Vector3, size: Vector3, material: Material, proxy: bool = false) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = center
	_own(body, parent)
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	_own(shape, body)
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	if material == null or proxy:
		mi.material_override = _mat("proxy", Color(0.6, 0.6, 0.66))
		mi.visible = false
		mi.add_to_group(&"decor_proxy", true)
	else:
		mesh.material = material
	_own(mi, body)
	return body


## Silindir collision'lı gövde (ağaç gövdesi, sütun). Görüntüsü proxy.
func _cyl_body(parent: Node3D, node_name: String, base: Vector3, radius: float, height: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = base
	_own(body, parent)
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var cyl := CylinderShape3D.new()
	cyl.radius = radius
	cyl.height = height
	shape.shape = cyl
	shape.position = Vector3.UP * height * 0.5
	_own(shape, body)
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mi.mesh = mesh
	mi.position = Vector3.UP * height * 0.5
	mi.material_override = _mat("proxy", Color(0.6, 0.6, 0.66))
	mi.visible = false
	mi.add_to_group(&"decor_proxy", true)
	_own(mi, body)
	return body


## p0 (alt uç, yerde) ile p1 (üst uç, platform kenarı) arasında eğik kutu. Üst yüzü tam p0-p1 çizgisindedir.
func _ramp(parent: Node3D, node_name: String, p0: Vector3, p1: Vector3, width: float, material: Material) -> StaticBody3D:
	var thickness: float = 0.4
	var fwd: Vector3 = (p1 - p0).normalized()
	var right: Vector3 = Vector3.UP.cross(fwd).normalized()
	var up: Vector3 = fwd.cross(right).normalized()
	var body := StaticBody3D.new()
	body.name = node_name
	body.transform = Transform3D(Basis(right, up, fwd), (p0 + p1) * 0.5 - up * thickness * 0.5)
	_own(body, parent)
	var size := Vector3(width, thickness, p0.distance_to(p1))
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	_own(shape, body)
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	mi.mesh = mesh
	_own(mi, body)
	# Navmesh 0.25 m tırmanma payıyla rampaya yandan da çıkılır sanıyor, kahraman çıkamayıp sıkışıyordu.
	for side: float in [-0.5, 0.5]:
		var half: float = size.z * 0.5 + NAV_CUT_END
		var strip: Array[Vector3] = []
		for corner: Vector2 in [Vector2(-NAV_CUT, -half), Vector2(NAV_CUT, -half), Vector2(NAV_CUT, half), Vector2(-NAV_CUT, half)]:
			strip.append(body.transform * Vector3(width * side + corner.x, thickness * 0.5, corner.y))
		_nav_cut(parent, node_name + ("NavCutA" if side < 0.0 else "NavCutB"), strip)
	return body


## Verilen dörtgeni navmesh'ten çıkarır. Görüntüsü ve collision'ı yoktur, kaçınmaya karışmaz.
func _nav_cut(parent: Node3D, node_name: String, corners: Array[Vector3]) -> void:
	var low: float = INF
	var high: float = -INF
	var outline := PackedVector3Array()
	for c: Vector3 in corners:
		low = minf(low, c.y)
		high = maxf(high, c.y)
		outline.append(Vector3(c.x, 0.0, c.z))
	var cut := NavigationObstacle3D.new()
	cut.name = node_name
	cut.avoidance_enabled = false
	cut.affect_navigation_mesh = true
	cut.carve_navigation_mesh = true
	cut.vertices = outline
	cut.height = high - low + 3.0
	cut.position = Vector3(0.0, low - 1.5, 0.0)
	_own(cut, parent)


## Gameplay duvarı (kutu collision, proxy görüntü) + üstüne giydirilen taş modeller (Decor, ScatterLayer).
func _wall_rect(parent: Node3D, node_name: String, x0: float, x1: float, z0: float, z1: float, height: float, model: String) -> void:
	_box(parent, node_name, _rect_center(x0, x1, z0, z1, 0.0, height), _rect_size(x0, x1, z0, z1, 0.0, height), null, true)
	var along_x: bool = (x1 - x0) >= (z1 - z0)
	var length: float = (x1 - x0) if along_x else (z1 - z0)
	var thick: float = (z1 - z0) if along_x else (x1 - x0)
	var aabb: AABB = _model_aabb(model)
	# Modelin uzun ekseni: ModularStoneWall Z, Decorative_Wall X boyunca.
	var model_long_z: bool = aabb.size.z > aabb.size.x
	var piece: float = aabb.size.z if model_long_z else aabb.size.x
	var count: int = maxi(ceili(length / piece), 1)
	var step: float = length / float(count)
	for i: int in count:
		var t: float = step * (float(i) + 0.5)
		var p := Vector3(x0 + t, 0.0, (z0 + z1) * 0.5) if along_x else Vector3((x0 + x1) * 0.5, 0.0, z0 + t)
		var s: Vector3
		var rot: float
		if model_long_z:
			s = Vector3(thick / aabb.size.x, height / aabb.size.y, step / aabb.size.z)
			rot = PI * 0.5 if along_x else 0.0
		else:
			s = Vector3(step / aabb.size.x, height / aabb.size.y, thick / aabb.size.z)
			rot = 0.0 if along_x else PI * 0.5
		_layer_add(model, p, s, rot)


## Modelden engel: Gameplay gövdesi (kutu ya da silindir collision, model ölçüsünün shrink katı)
## ve çocuğu olarak model ("decor" grubunda, OcclusionFader saydamlaştırabilsin).
func _model_obstacle(parent: Node3D, node_name: String, path: String, base: Vector3, s: Vector3, rot: float, shrink: float = 0.92, cylinder: bool = false) -> StaticBody3D:
	var aabb: AABB = _model_aabb(path)
	var size: Vector3 = aabb.size * s
	var body: StaticBody3D
	if cylinder:
		body = _cyl_body(parent, node_name, base, minf(size.x, size.z) * 0.5 * shrink, size.y)
	else:
		var box_size := Vector3(size.x * shrink, size.y, size.z * shrink)
		body = _box(parent, node_name, base + Vector3.UP * size.y * 0.5, box_size, null, true)
		# Kutu gövde merkezde; modeli tabana göre yerleştirmek için gövde konumunu tabana çek.
		body.position = base
		for c: Node in body.get_children():
			(c as Node3D).position = Vector3.UP * size.y * 0.5
	body.rotation.y = rot
	var model: Node3D = _model(path, body, Vector3.ZERO, s, 0.0)
	model.add_to_group(&"decor", true)
	return body


## Modelin (1.0 ölçekte) birleşik AABB'si. Sonuç önbelleğe alınır.
func _model_aabb(path: String) -> AABB:
	if _aabbs.has(path):
		return _aabbs[path]
	var inst: Node = (load(path) as PackedScene).instantiate()
	var acc: Array = []
	_collect_aabb(inst, Transform3D.IDENTITY, acc)
	inst.free()
	var a: AABB = acc[0] if not acc.is_empty() else AABB(Vector3(-0.5, 0.0, -0.5), Vector3.ONE)
	_aabbs[path] = a
	return a


func _collect_aabb(n: Node, xf: Transform3D, acc: Array) -> void:
	var t: Transform3D = xf
	if n is Node3D:
		t = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var a: AABB = t * (n as MeshInstance3D).mesh.get_aabb()
		if acc.is_empty():
			acc.append(a)
		else:
			acc[0] = (acc[0] as AABB).merge(a)
	for c: Node in n.get_children():
		_collect_aabb(c, t, acc)


## Modelin tabanının ortası base noktasına oturacak dönüşüm (ölçek s, Y etrafında dönüş rot).
## Böylece modellerin farklı orijinleri (merkezde, köşede) yerleşimi bozmaz.
func _model_xform(path: String, base: Vector3, s: Vector3, rot: float) -> Transform3D:
	var aabb: AABB = _model_aabb(path)
	var basis := Basis(Vector3.UP, rot) * Basis.from_scale(s)
	var bottom_center := Vector3(aabb.get_center().x, aabb.position.y, aabb.get_center().z)
	return Transform3D(basis, base - basis * bottom_center)


func _model(path: String, parent: Node3D, base: Vector3, s: Vector3, rot: float) -> Node3D:
	var inst := (load(path) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	inst.name = path.get_file().get_basename()
	inst.transform = _model_xform(path, base, s, rot)
	_own(inst, parent)
	return inst


func _layer_add(path: String, base: Vector3, s: Vector3, rot: float) -> void:
	if not _layers.has(path):
		var list: Array[Transform3D] = []
		_layers[path] = list
	(_layers[path] as Array).append(_model_xform(path, base, s, rot))


## Biriken kopyaları her model için bir ScatterLayer (MultiMesh) olarak Decor'a ekler.
func _commit_layers() -> void:
	var holder: Node3D = _node("Instanced", _decor)
	var keys: Array = _layers.keys()
	keys.sort()
	for key: String in keys:
		var sl := Node3D.new()
		sl.set_script(load(SCATTER_SCRIPT_PATH))
		sl.name = key.get_file().get_basename()
		sl.set("source", load(key))
		sl.set("transforms", load(SCATTER_SCRIPT_PATH).pack_transforms(_layers[key]))
		sl.set("cast_shadows", true)
		_own(sl, holder)


func _flat_visual(parent: Node3D, node_name: String, center: Vector3, size: Vector2, material: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var plane := PlaneMesh.new()
	plane.size = size
	plane.material = material
	mi.mesh = plane
	mi.position = center
	_own(mi, parent)


func _box_visual(parent: Node3D, node_name: String, center: Vector3, size: Vector3, material: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	mi.mesh = mesh
	mi.position = center
	_own(mi, parent)


func _cyl_visual(parent: Node3D, node_name: String, center: Vector3, radius: float, height: float, material: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.material = material
	mi.mesh = mesh
	mi.position = center
	_own(mi, parent)


## Yere yatık ölçü yazısı (ör. "20°"). Sadece görüntü.
func _floor_text(parent: Node3D, text: String, pos: Vector3) -> void:
	var label := Label3D.new()
	label.name = "MeasureLabel"
	label.text = text
	label.position = pos
	label.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	label.font_size = 96
	label.pixel_size = 0.01
	label.modulate = Color(1.0, 0.95, 0.8)
	label.outline_size = 12
	label.outline_modulate = Color(0.1, 0.07, 0.04)
	_own(label, parent)
