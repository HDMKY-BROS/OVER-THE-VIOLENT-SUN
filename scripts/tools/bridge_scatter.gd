extends SceneTree
## bridge_01 haritasını büyütür ve doğayla giydirir (issue #54).
##
## Ağaç, çalı ve kayaları elle değil, kurallı rastgele dağıtır: sabit seed,
## gürültüyle kümeler ve açıklıklar, yollardan/işaretçilerden uzak durma,
## farklı boyut ve açılar. Aynı seed her çalıştırmada aynı haritayı verir.
## Sonra navmesh'i yeniden bake eder, başlangıçtan çıkışa yol olduğunu test eder
## ve sahneyi Godot'nun kendi ResourceSaver'ı ile kaydeder.
##
## Kullanım (proje klasöründe):
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://scripts/tools/bridge_scatter.gd
## Sadece test için (kaydetmeden):  ... --script res://scripts/tools/bridge_scatter.gd -- --dry-run
##
## Script tekrar çalıştırılabilir: kendi ürettiği düğümleri silip baştan kurar.
## Gizli geçidin, sahte girintilerin ve patikanın çarpışma kutularına dokunmaz,
## sadece üstlerini kaya modelleriyle giydirir.

const MAP_PATH: String = "res://scenes/maps/bridge_01.tscn"
const ANIMAL_SCENE_PATH: String = "res://scenes/creatures/ambient_animal.tscn"
const ANIMAL_SCRIPT_PATH: String = "res://scripts/creatures/ambient_animal.gd"
const SCATTER_SCRIPT: Script = preload("res://scripts/world/scatter_layer.gd")
const SEED: int = 54054

# Oynanabilir alan sınırları (görünmez duvarların yeri).
const WEST_X_MIN: float = -96.0
const BANK_X: float = 8.2
const EAST_X_MAX: float = 60.0
const Z_LIMIT: float = 46.0
# Kenar kuşağının kalınlığı: bu bantta orman/kaya sıklaşır, duvarı saklar.
const BELT: float = 8.0
# Arka plan (oynanmayan ama kameradan görünen) alanın sınırı.
const BACKDROP: float = 34.0
# Doğudaki uçurum bloğu (gizli geçit labirenti). Dokunulmaz.
const CLIFF_MIN := Vector2(22.8, -20.2)
const CLIFF_MAX := Vector2(64.2, 20.2)
# Gizli geçit girişinin önü: buraya çarpışmalı hiçbir şey konmaz.
const HIDDEN_KEEP_MIN := Vector2(14.5, 6.0)
const HIDDEN_KEEP_MAX := Vector2(24.0, 16.0)
# Labirent kayalarının kutudan taşma oranı (issue #64). Eskiden 1.14-1.26 idi;
# kayalar koridora taşıp geçidi gözle daralttığı için azaltıldı. Çarpışma değişmez.
const MAZE_ROCK_GROW := Vector2(1.03, 1.09)
const DEFAULT_ROCK_GROW := Vector2(1.14, 1.26)
# Gizli geçidin zemin seviyesindeki giriş salonuna açılan küçük cepler (issue #64).
# [uçurum kutusu, cebin açıldığı yüz, yüz boyunca başlangıç (m), genişlik (m), derinlik (m)]
# Sadece kutunun kendisinden oyulur, kutu en az 0.6 m kalın kalır: yeni bir yol açılmaz.
# Patika (Trail) burada zemin seviyesinde; yükselen kısımda cep açmak boşluk/çukur yaratırdı.
const POCKETS: Array = [
	["Cliff73", "+z", 25.5, 2.5, 1.4],
	["Cliff91", "-z", 25.0, 2.5, 1.6],
]
## Cep kayaları ayrı bir RNG ile dizilir; ana RNG sırası değişmesin, haritanın geri kalanı aynı kalsın.
const POCKET_SEED: int = SEED + 64

const M := "res://assets/models/"
const PINES: Array[String] = [M + "forest/PineTree_1.glb", M + "forest/PineTree_2.glb", M + "forest/PineTree_3.glb"]
const WILLOW: String = M + "forest/Willow_1.glb"
const WILLOW_DEAD: Array[String] = [M + "forest/Willow_Dead_1.glb", M + "forest/Willow_Dead_2.glb"]
const DEAD_TREE: String = M + "forest/CommonTree_Dead_1.glb"
const BIRCH_DEAD: Array[String] = [M + "props/BirchTree_Dead_1.glb", M + "props/BirchTree_Dead_2.glb", M + "props/BirchTree_Dead_3.glb"]
const BUSHES: Array[String] = [M + "forest/Bush_1.glb", M + "forest/Bush_2.glb"]
const STUMP: String = M + "forest/TreeStump_Moss.glb"
const LOG: String = M + "forest/WoodLog_Moss.glb"
const ROCK_MOSS_TALL: String = M + "forest/Rock_Moss_1.glb"
const ROCK_MOSS: String = M + "forest/Rock_Moss_2.glb"
const ROCKS: Array[String] = [M + "props/Rock1.glb", M + "props/Rock2.glb", M + "props/Rock3.glb"]

const TEX := "res://assets/textures/pbr/"

## Ağaç gövdesi çarpışma yarıçapı (model 1.0 ölçeğinde).
const TRUNK_RADIUS: Dictionary = {
	"PineTree_1": 0.16, "PineTree_2": 0.16, "PineTree_3": 0.16, "Willow_1": 0.14,
	"Willow_Dead_1": 0.11, "Willow_Dead_2": 0.12, "CommonTree_Dead_1": 0.12,
	"BirchTree_Dead_1": 0.09, "BirchTree_Dead_2": 0.09, "BirchTree_Dead_3": 0.09,
}

# --- Yollar (orman patikaları). Noktalar Catmull-Rom ile yumuşatılır. ---
const PATHS: Array = [
	# Ana yol: başlangıç açıklığı -> köprü
	[Vector2(-80, 6), Vector2(-72, 3), Vector2(-63, 10), Vector2(-52, 7), Vector2(-43, -2), Vector2(-32, -1), Vector2(-22, 4), Vector2(-14, 1), Vector2(-7.5, 0)],
	# Güney döngüsü (ana yola geri bağlanır)
	[Vector2(-72, 3), Vector2(-70, 17), Vector2(-61, 27), Vector2(-47, 28), Vector2(-35, 16), Vector2(-22, 4)],
	# Kuzey kolu: odun açıklığına çıkmaz yol
	[Vector2(-52, 7), Vector2(-51, -9), Vector2(-58, -21), Vector2(-69, -29)],
	# Kuzeydoğu kolu: nehir kıyısında biten çıkmaz yol
	[Vector2(-51, -9), Vector2(-39, -19), Vector2(-27, -27), Vector2(-15, -33)],
	# Güneybatı çıkmazı: sık ormanda kaybolur
	[Vector2(-61, 27), Vector2(-65, 35), Vector2(-72, 38)],
	# Doğu: köprüden kıyıya
	[Vector2(7.5, 0), Vector2(12, 0.5), Vector2(16, 2.5)],
	# Doğu kuzey çıkmazı (kayalık duvarda biter)
	[Vector2(12, 0.5), Vector2(14, -12), Vector2(17, -26), Vector2(26, -33), Vector2(38, -36)],
	# Doğu güney çıkmazı (gizli geçidin önünden geçer ama onu göstermez)
	[Vector2(16, 2.5), Vector2(15, 15), Vector2(18, 28), Vector2(28, 35), Vector2(40, 37)],
]

# --- Açıklıklar: [merkez, yarıçap] ---
const CLEARINGS: Array = [
	[Vector2(-80, 6), 9.0],     # başlangıç
	[Vector2(-69, -29), 6.5],   # WoodSpot1
	[Vector2(-60, 29), 6.5],    # WoodSpot2
	[Vector2(-39, -20), 5.0],   # WoodSpot3
	[Vector2(-15, -33), 5.5],   # WoodSpot4 (nehir kıyısı çıkmazı)
	[Vector2(-44, -8), 7.0],    # kırık savaş anıtı
	[Vector2(-62, 13), 4.5],    # devrik araba
	[Vector2(-35, 16), 5.0],    # SpawnPoint1
	[Vector2(-80, -13), 6.0],   # geyik çayırı
	[Vector2(-19, 29), 6.0],    # nehir çayırı
	[Vector2(26, -33), 5.0],    # WoodSpot5
	[Vector2(16.5, 2.5), 5.0],  # CampfireSpot
	[Vector2(30, 33), 5.0],     # doğu çayırı
]

# --- Korunan işaretçilerin yeni yerleri ---
const WOOD_SPOTS: Array[Vector2] = [Vector2(-69, -29), Vector2(-60, 29), Vector2(-39, -20), Vector2(-15, -33), Vector2(26, -33)]
const SPAWN_POINTS: Array[Vector2] = [Vector2(-35, 16), Vector2(11.5, 2.5), Vector2(20.5, -9)]
const CAMPFIRE_SPOT := Vector2(16.5, 2.5)
const PLAYER_START := Vector2(-80, 6)
const CART_POS := Vector2(-61.5, 14.0)
const MONUMENT_POS := Vector2(-45, -9)
const ANIMAL_SPOTS: Array[Vector2] = [Vector2(-80, -13), Vector2(-66, -26), Vector2(-19, 29), Vector2(-57, 31), Vector2(-41, -22), Vector2(30, 33), Vector2(28, -31)]

var _rng := RandomNumberGenerator.new()
var _noise_tree := FastNoiseLite.new()
var _noise_bush := FastNoiseLite.new()
var _noise_edge := FastNoiseLite.new()

var _root: Node3D
var _path_samples: Array[Vector3] = []   # x, z, yarı genişlik
var _path_grid: Dictionary = {}
var _occ_grid: Dictionary = {}           # çarpışmalı nesneler (x, z, yarıçap)
var _bush_grid: Dictionary = {}
## "model_yolu|katman" -> { path, transforms: Array[Transform3D], ... }
var _layers: Dictionary = {}
var _aabb_cache: Dictionary = {}
var _dry_run: bool = false


func _initialize() -> void:
	_dry_run = OS.get_cmdline_user_args().has("--dry-run")
	_run.call_deferred()


func _run() -> void:
	_rng.seed = SEED
	for n: FastNoiseLite in [_noise_tree, _noise_bush, _noise_edge]:
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.fractal_octaves = 3
	_noise_tree.seed = SEED
	_noise_tree.frequency = 0.045
	_noise_bush.seed = SEED + 1
	_noise_bush.frequency = 0.09
	_noise_edge.seed = SEED + 2
	_noise_edge.frequency = 0.15

	_ensure_animal_scene()
	var packed: PackedScene = load(MAP_PATH)
	_root = packed.instantiate(PackedScene.GEN_EDIT_STATE_MAIN) as Node3D

	_build_path_grid()
	_clean_old()
	_resize_ground_and_river()
	_rebuild_walls()
	_move_markers()
	_carve_pockets()
	_dress_cliffs()
	_dress_pockets()
	_dress_bridge()
	_build_cart()
	_build_monument()
	_build_hidden_entrance_bushes()
	_build_path_mesh()
	_scatter_bank()
	_scatter_east_edges()
	_scatter_west()
	_scatter_east()
	_scatter_backdrop()
	_place_animals()
	_commit_layers()

	var ok: bool = await _bake_and_test()
	if not ok:
		push_error("Erişim testi başarısız, sahne kaydedilmedi.")
		quit(1)
		return
	if _dry_run:
		print("[bridge_scatter] --dry-run: kaydedilmedi.")
		quit(0)
		return
	var out := PackedScene.new()
	var err: int = out.pack(_root)
	if err == OK:
		err = ResourceSaver.save(out, MAP_PATH)
	print("[bridge_scatter] kayıt: ", error_string(err))
	_root.free()
	quit(0 if err == OK else 1)


# ---------------------------------------------------------------------------
# Hazırlık
# ---------------------------------------------------------------------------

func _ensure_animal_scene() -> void:
	if ResourceLoader.exists(ANIMAL_SCENE_PATH):
		return
	var n := Node3D.new()
	n.name = "AmbientAnimal"
	n.set_script(load(ANIMAL_SCRIPT_PATH))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://scenes/creatures"))
	var ps := PackedScene.new()
	ps.pack(n)
	ResourceSaver.save(ps, ANIMAL_SCENE_PATH)
	n.free()
	print("[bridge_scatter] oluşturuldu: ", ANIMAL_SCENE_PATH)


## Bu scriptin daha önce ürettiklerini ve yerine yenisi konan greybox'ları siler.
func _clean_old() -> void:
	for p: String in ["Level/Nature", "Level/Paths", "Level/WestBank/Trees", "Level/WestBank/Cart",
			"Level/WestBank/Crates", "Level/WestBank/BrokenMonument", "Level/WestBank/Road",
			"Level/EastBank/Road", "Level/Props", "Animals", "Level/ExitDecor"]:
		var n: Node = _root.get_node_or_null(p)
		if n:
			n.get_parent().remove_child(n)
			n.free()
	for i: int in range(1, 7):
		var b: Node = _root.get_node_or_null("Level/EastBank/HiddenEntrance/Bush%d" % i)
		if b:
			b.get_parent().remove_child(b)
			b.free()


func _own(n: Node, parent: Node) -> Node:
	parent.add_child(n, true)
	n.owner = _root
	for c: Node in n.find_children("*", "", true, false):
		if c.owner == null:
			c.owner = _root
	return n


func _ensure_node(path: String) -> Node3D:
	var n: Node3D = _root.get_node_or_null(path) as Node3D
	if n:
		return n
	var parent_path: String = path.get_base_dir()
	var parent: Node = _root if parent_path == "" else _root.get_node(parent_path)
	n = Node3D.new()
	n.name = path.get_file()
	_own(n, parent)
	return n


func _world_xf(n: Node3D) -> Transform3D:
	var xf: Transform3D = n.transform
	var p: Node = n.get_parent()
	while p != null and p != _root and p is Node3D:
		xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf


## Modelin (glb) kendi kökü uzayındaki birleşik AABB'si.
func _model_aabb(path: String) -> AABB:
	if _aabb_cache.has(path):
		return _aabb_cache[path]
	var inst: Node3D = (load(path) as PackedScene).instantiate() as Node3D
	var res := AABB()
	var first: bool = true
	for c: Node in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		var xf: Transform3D = Transform3D.IDENTITY
		var n: Node = mi
		while n != inst:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		var a: AABB = xf * mi.get_aabb()
		res = a if first else res.merge(a)
		first = false
	inst.free()
	_aabb_cache[path] = res
	return res


# ---------------------------------------------------------------------------
# Yollar ve dışlama alanları
# ---------------------------------------------------------------------------

func _build_path_grid() -> void:
	for pts: Array in PATHS:
		var n: int = pts.size()
		for i: int in n - 1:
			var p0: Vector2 = pts[maxi(i - 1, 0)]
			var p1: Vector2 = pts[i]
			var p2: Vector2 = pts[i + 1]
			var p3: Vector2 = pts[mini(i + 2, n - 1)]
			var seg_len: float = p1.distance_to(p2)
			var steps: int = maxi(2, ceili(seg_len / 0.8))
			for s: int in steps:
				var t: float = float(s) / float(steps)
				var p: Vector2 = _catmull(p0, p1, p2, p3, t)
				var w: float = 1.55 + 0.55 * _noise_edge.get_noise_2d(p.x * 0.6, p.y * 0.6)
				_path_samples.append(Vector3(p.x, p.y, w))
		var last: Vector2 = pts[n - 1]
		_path_samples.append(Vector3(last.x, last.y, 1.4))
	for i: int in _path_samples.size():
		var key := Vector2i(floori(_path_samples[i].x / 4.0), floori(_path_samples[i].y / 4.0))
		if not _path_grid.has(key):
			_path_grid[key] = PackedInt32Array()
		var arr: PackedInt32Array = _path_grid[key]
		arr.append(i)
		_path_grid[key] = arr


func _catmull(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2: float = t * t
	var t3: float = t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)


## Yol kenarına uzaklık (yolun içindeyse negatif).
func _path_edge_dist(p: Vector2) -> float:
	var best: float = 999.0
	var c := Vector2i(floori(p.x / 4.0), floori(p.y / 4.0))
	for dx: int in range(-2, 3):
		for dz: int in range(-2, 3):
			var key := Vector2i(c.x + dx, c.y + dz)
			if not _path_grid.has(key):
				continue
			for i: int in _path_grid[key]:
				var s: Vector3 = _path_samples[i]
				best = minf(best, p.distance_to(Vector2(s.x, s.y)) - s.z)
	return best


## Açıklık kenarına uzaklık (içindeyse negatif). Kenar gürültüyle düzensizdir.
func _clearing_edge_dist(p: Vector2) -> float:
	var best: float = 999.0
	for c: Array in CLEARINGS:
		var center: Vector2 = c[0]
		var r: float = c[1]
		r *= 1.0 + 0.22 * _noise_edge.get_noise_2d(p.x * 1.3 + center.x, p.y * 1.3 + center.y)
		best = minf(best, p.distance_to(center) - r)
	return best


func _in_rect(p: Vector2, a: Vector2, b: Vector2) -> bool:
	return p.x >= a.x and p.x <= b.x and p.y >= a.y and p.y <= b.y


## Bir noktanın oynanabilir alan kenarına uzaklığı (dışarıdaysa negatif).
func _west_inner_dist(p: Vector2) -> float:
	return minf(minf(p.x - WEST_X_MIN, -BANK_X - p.x), Z_LIMIT - absf(p.y))


func _east_inner_dist(p: Vector2) -> float:
	return minf(minf(p.x - BANK_X, EAST_X_MAX - p.x), Z_LIMIT - absf(p.y))


## Dış kenara (nehir hariç) uzaklık: kenar kuşağı bununla seçilir.
func _west_border_dist(p: Vector2) -> float:
	return minf(p.x - WEST_X_MIN, Z_LIMIT - absf(p.y))


func _east_border_dist(p: Vector2) -> float:
	return minf(EAST_X_MAX - p.x, Z_LIMIT - absf(p.y))


func _grid_free(grid: Dictionary, p: Vector2, r: float) -> bool:
	var c := Vector2i(floori(p.x / 2.0), floori(p.y / 2.0))
	for dx: int in range(-3, 4):
		for dz: int in range(-3, 4):
			var key := Vector2i(c.x + dx, c.y + dz)
			if not grid.has(key):
				continue
			for q: Vector3 in grid[key]:
				if p.distance_to(Vector2(q.x, q.y)) < (r + q.z):
					return false
	return true


func _grid_add(grid: Dictionary, p: Vector2, r: float) -> void:
	var key := Vector2i(floori(p.x / 2.0), floori(p.y / 2.0))
	if not grid.has(key):
		grid[key] = []
	(grid[key] as Array).append(Vector3(p.x, p.y, r))


## Çarpışmalı bir nesnenin buraya konup konamayacağı (yol, açıklık, işaretçi, geçit).
func _blocked_for_solid(p: Vector2, margin: float) -> bool:
	if _path_edge_dist(p) < margin:
		return true
	if _clearing_edge_dist(p) < margin * 0.5:
		return true
	if _in_rect(p, HIDDEN_KEEP_MIN, HIDDEN_KEEP_MAX):
		return true
	if _in_rect(p, CLIFF_MIN - Vector2(0.5, 0.5), CLIFF_MAX + Vector2(0.5, 0.5)):
		return true
	if absf(p.x) < BANK_X + 1.0:
		return true
	if absf(p.y) < 4.5 and absf(p.x) < 14.0:
		return true   # köprü başları
	for m: Vector2 in _marker_spots():
		if p.distance_to(m) < 2.5 + margin:
			return true
	return false


func _marker_spots() -> Array[Vector2]:
	var out: Array[Vector2] = []
	out.append_array(WOOD_SPOTS)
	out.append_array(SPAWN_POINTS)
	out.append_array(ANIMAL_SPOTS)
	out.append(CAMPFIRE_SPOT)
	out.append(PLAYER_START)
	return out


# ---------------------------------------------------------------------------
# Zemin, nehir, duvarlar, işaretçiler
# ---------------------------------------------------------------------------

func _resize_ground_and_river() -> void:
	var west_mat := StandardMaterial3D.new()
	west_mat.albedo_texture = load(TEX + "moss_albedo.png")
	west_mat.albedo_color = Color(0.62, 0.7, 0.55)
	west_mat.normal_enabled = true
	west_mat.normal_texture = load(TEX + "moss_normal.png")
	west_mat.roughness_texture = load(TEX + "moss_rough.png")
	west_mat.uv1_triplanar = true
	west_mat.uv1_world_triplanar = true
	west_mat.uv1_scale = Vector3(0.16, 0.16, 0.16)

	# Doğu: kuru, taşlı toprak (aynı yosun dokusu, gri-kahve tonda).
	var east_mat := StandardMaterial3D.new()
	east_mat.albedo_texture = load(TEX + "moss_albedo.png")
	east_mat.albedo_color = Color(0.78, 0.66, 0.52)
	east_mat.normal_enabled = true
	east_mat.normal_texture = load(TEX + "moss_normal.png")
	east_mat.roughness_texture = load(TEX + "moss_rough.png")
	east_mat.uv1_triplanar = true
	east_mat.uv1_world_triplanar = true
	east_mat.uv1_scale = Vector3(0.11, 0.11, 0.11)

	# Zemin, kameranın göreceği arka planı da kapsayacak kadar geniş.
	# Navmesh sadece oynanabilir alanda bake edilir (filter_baking_aabb).
	var size := Vector3(242.0, 3.0, 500.0)
	_set_box("Level/WestBank/Ground", Vector3(-8.0 - size.x * 0.5, -1.5, 0.0), size, west_mat)
	_set_box("Level/EastBank/Ground", Vector3(8.0 + size.x * 0.5, -1.5, 0.0), size, east_mat)
	var river: StaticBody3D = _root.get_node("River")
	var rmesh := river.get_node("MeshInstance3D") as MeshInstance3D
	var rbox := (rmesh.mesh as BoxMesh).duplicate() as BoxMesh
	rbox.size = Vector3(16.0, 0.2, 500.0)
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.1, 0.22, 0.26)
	water.metallic = 0.3
	water.roughness = 0.06
	rbox.material = water
	rmesh.mesh = rbox
	var rshape := BoxShape3D.new()
	rshape.size = rbox.size
	(river.get_node("CollisionShape3D") as CollisionShape3D).shape = rshape


func _set_box(path: String, pos: Vector3, size: Vector3, mat: Material) -> void:
	var body: Node3D = _root.get_node(path)
	body.position = pos
	var mi := body.get_node("MeshInstance3D") as MeshInstance3D
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	var bs := BoxShape3D.new()
	bs.size = size
	(body.get_node("CollisionShape3D") as CollisionShape3D).shape = bs


func _rebuild_walls() -> void:
	var walls: Node3D = _root.get_node("InvisibleWalls")
	# Navmesh bake'te de engel sayılsınlar ki yol duvarın dışına taşmasın.
	if not walls.is_in_group("navigation_source"):
		walls.add_to_group("navigation_source", true)
	var z_mid: float = (Z_LIMIT + 2.0) * 0.5
	var z_len: float = Z_LIMIT - 2.0
	_set_wall("WestBankNorth", Vector3(-BANK_X, 1.0, -z_mid - 0.0), Vector3(0.4, 2.0, z_len + 2.0))
	_set_wall("WestBankSouth", Vector3(-BANK_X, 1.0, z_mid), Vector3(0.4, 2.0, z_len + 2.0))
	_set_wall("EastBankNorth", Vector3(BANK_X, 1.0, -z_mid), Vector3(0.4, 2.0, z_len + 2.0))
	_set_wall("EastBankSouth", Vector3(BANK_X, 1.0, z_mid), Vector3(0.4, 2.0, z_len + 2.0))
	var west_len: float = -BANK_X - WEST_X_MIN
	_set_wall("BorderWest", Vector3(WEST_X_MIN - 0.2, 2.0, 0.0), Vector3(0.4, 4.0, Z_LIMIT * 2.0 + 1.0))
	_set_wall("BorderNorthWest", Vector3(WEST_X_MIN + west_len * 0.5, 2.0, -Z_LIMIT - 0.2), Vector3(west_len, 4.0, 0.4))
	_set_wall("BorderSouthWest", Vector3(WEST_X_MIN + west_len * 0.5, 2.0, Z_LIMIT + 0.2), Vector3(west_len, 4.0, 0.4))
	var east_len: float = EAST_X_MAX - BANK_X
	_set_wall("BorderNorthEast", Vector3(BANK_X + east_len * 0.5, 2.0, -Z_LIMIT - 0.2), Vector3(east_len, 4.0, 0.4))
	_set_wall("BorderSouthEast", Vector3(BANK_X + east_len * 0.5, 2.0, Z_LIMIT + 0.2), Vector3(east_len, 4.0, 0.4))
	# Yeni: doğu kuzey/güney cepleri ve uçurum bloğunun dış yüzleri.
	# Uçurum bloğunun içine (gizli geçit labirentine) sadece gizli girişten girilebilsin.
	var pocket_len: float = Z_LIMIT - CLIFF_MAX.y
	var pocket_mid: float = CLIFF_MAX.y + pocket_len * 0.5
	_set_wall("BorderEastNorth", Vector3(EAST_X_MAX + 0.2, 2.0, -pocket_mid), Vector3(0.4, 4.0, pocket_len + 0.4))
	_set_wall("BorderEastSouth", Vector3(EAST_X_MAX + 0.2, 2.0, pocket_mid), Vector3(0.4, 4.0, pocket_len + 0.4))
	var block_len: float = CLIFF_MAX.x - CLIFF_MIN.x
	_set_wall("CliffBlockNorth", Vector3(CLIFF_MIN.x + block_len * 0.5, 2.0, CLIFF_MIN.y - 0.2), Vector3(block_len, 4.0, 0.4))
	_set_wall("CliffBlockSouth", Vector3(CLIFF_MIN.x + block_len * 0.5, 2.0, CLIFF_MAX.y + 0.2), Vector3(block_len, 4.0, 0.4))
	_set_wall("CliffBlockEast", Vector3(CLIFF_MAX.x + 0.2, 2.0, 0.0), Vector3(0.4, 4.0, CLIFF_MAX.y * 2.0))


func _set_wall(wall_name: String, pos: Vector3, size: Vector3) -> void:
	var walls: Node3D = _root.get_node("InvisibleWalls")
	var body: StaticBody3D = walls.get_node_or_null(wall_name) as StaticBody3D
	if body == null:
		body = StaticBody3D.new()
		body.name = wall_name
		_own(body, walls)
		var cs := CollisionShape3D.new()
		cs.name = "CollisionShape3D"
		_own(cs, body)
	body.position = pos
	var bs := BoxShape3D.new()
	bs.size = size
	(body.get_node("CollisionShape3D") as CollisionShape3D).shape = bs


func _move_markers() -> void:
	for i: int in WOOD_SPOTS.size():
		var m: Node3D = _root.get_node("WoodSpots/WoodSpot%d" % (i + 1))
		m.position = Vector3(WOOD_SPOTS[i].x, 0.0, WOOD_SPOTS[i].y)
	for i: int in SPAWN_POINTS.size():
		var s: Node3D = _root.get_node("SpawnPoints/SpawnPoint%d" % (i + 1))
		s.position = Vector3(SPAWN_POINTS[i].x, 0.0, SPAWN_POINTS[i].y)
	(_root.get_node("CampfireSpot") as Node3D).position = Vector3(CAMPFIRE_SPOT.x, 0.0, CAMPFIRE_SPOT.y)
	(_root.get_node("Player") as Node3D).position = Vector3(PLAYER_START.x, 0.0, PLAYER_START.y)
	# Kamera büyüyen haritayı görebilsin.
	var cam: Node = _root.get_node("TopDownCamera")
	cam.set("use_map_bounds", true)
	cam.set("map_bounds_min", Vector2(WEST_X_MIN + 6.0, -Z_LIMIT + 6.0))
	cam.set("map_bounds_max", Vector2(EAST_X_MAX + 4.0, Z_LIMIT - 6.0))


# ---------------------------------------------------------------------------
# Katmanlar (MultiMesh)
# ---------------------------------------------------------------------------

func _add_instance(layer: String, model: String, xf: Transform3D, opts: Dictionary = {}) -> void:
	var key: String = model + "|" + layer
	if not _layers.has(key):
		var d: Dictionary = {"model": model, "layer": layer, "list": [] as Array[Transform3D]}
		d.merge(opts)
		_layers[key] = d
	(_layers[key]["list"] as Array[Transform3D]).append(xf)


func _commit_layers() -> void:
	var nature: Node3D = _ensure_node("Level/Nature")
	var keys: Array = _layers.keys()
	keys.sort()
	for key: String in keys:
		var d: Dictionary = _layers[key]
		var group: Node3D = _ensure_node("Level/Nature/" + str(d["layer"]))
		var sl := Node3D.new()
		sl.set_script(SCATTER_SCRIPT)
		sl.name = (d["model"] as String).get_file().get_basename()
		sl.set("source", load(d["model"]))
		sl.set("transforms", _snap_floats(SCATTER_SCRIPT.pack_transforms(d["list"])))
		sl.set("cast_shadows", d.get("shadows", true))
		sl.set("visibility_end", d.get("vis_end", 0.0))
		if d.has("radius"):
			sl.set("collider_radius", d["radius"])
			sl.set("collider_height", d.get("height", 3.0))
		if d.has("box"):
			sl.set("collider_box", d["box"])
			sl.set("collider_box_offset", d.get("box_offset", Vector3.ZERO))
		_own(sl, group)
	var total: int = 0
	for key: String in keys:
		total += (_layers[key]["list"] as Array).size()
	print("[bridge_scatter] katman: %d, kopya: %d" % [keys.size(), total])
	if nature.get_child_count() == 0:
		push_warning("Nature boş kaldı")


## Sahne dosyası küçük kalsın diye sayıları yuvarlar (dönüş 0.001, konum 0.01).
func _snap_floats(arr: PackedFloat32Array) -> PackedFloat32Array:
	for i: int in arr.size():
		var step: float = 0.01 if (i % 12) >= 9 else 0.001
		arr[i] = snappedf(arr[i], step)
	return arr


## Yere oturan, hafif eğik, rastgele yönlü bir dönüşüm.
func _ground_xf(p: Vector2, s: Vector3, tilt_deg: float, y: float = 0.0) -> Transform3D:
	var b := Basis(Vector3.UP, _rng.randf() * TAU)
	b = Basis(Vector3.RIGHT, deg_to_rad(_rng.randf_range(-tilt_deg, tilt_deg))) * b
	b = Basis(Vector3.FORWARD, deg_to_rad(_rng.randf_range(-tilt_deg, tilt_deg))) * b
	b = b.scaled_local(s)
	return Transform3D(b, Vector3(p.x, y, p.y))


func _tree_opts(model: String) -> Dictionary:
	return {"radius": TRUNK_RADIUS.get(model.get_file().get_basename(), 0.12), "height": 3.0}


func _box_opts(model: String, shrink: float) -> Dictionary:
	var a: AABB = _model_aabb(model)
	return {"box": a.size * shrink, "box_offset": a.get_center()}


## Bir ağaç dikmeyi dener. Başarılıysa true.
func _try_tree(p: Vector2, model: String, sc: float, spacing: float, solid: bool, layer: String) -> bool:
	var r: float = spacing * 0.5
	if not _grid_free(_occ_grid, p, r):
		return false
	_grid_add(_occ_grid, p, r)
	var jitter := Vector3(_rng.randf_range(0.92, 1.08), _rng.randf_range(0.9, 1.12), _rng.randf_range(0.92, 1.08))
	var xf: Transform3D = _ground_xf(p, jitter * sc, 3.5, -0.05)
	_add_instance(layer, model, xf, _tree_opts(model) if solid else {})
	return true


func _pick_tree(p: Vector2) -> String:
	var near_river: bool = absf(p.x) < 18.0
	var roll: float = _rng.randf()
	if near_river:
		if roll < 0.35:
			return WILLOW
		if roll < 0.5:
			return WILLOW_DEAD[_rng.randi() % 2]
	if roll < 0.78:
		return PINES[_rng.randi() % 3]
	if roll < 0.85:
		return DEAD_TREE
	if roll < 0.93:
		return BIRCH_DEAD[_rng.randi() % 3]
	return WILLOW


func _tree_scale(model: String) -> float:
	if model in PINES:
		return _rng.randf_range(2.3, 3.4)
	if model == WILLOW:
		return _rng.randf_range(2.4, 3.2)
	return _rng.randf_range(2.2, 3.1)


# ---------------------------------------------------------------------------
# Batı orman
# ---------------------------------------------------------------------------

func _scatter_west() -> void:
	var trees: int = 0
	for attempt: int in 26000:
		var p := Vector2(_rng.randf_range(WEST_X_MIN - 2.0, -BANK_X - 2.0), _rng.randf_range(-Z_LIMIT - 2.0, Z_LIMIT + 2.0))
		# Kenar kuşağının iç sınırı gürültüyle dalgalanır, düz bir duvar gibi durmaz.
		var bd: float = _west_border_dist(p) + 6.0 * _noise_edge.get_noise_2d(p.x * 0.25, p.y * 0.25)
		var d: float = _noise_tree.get_noise_2d(p.x, p.y)
		# Gürültü yüksekse sık koru (küme), düşükse açıklık/çayır.
		var prob: float = smoothstep(-0.12, 0.22, d) * 0.95 + 0.03
		var spacing: float = lerpf(7.0, 3.0, smoothstep(-0.05, 0.4, d))
		if bd < BELT:
			prob = 1.0
			spacing = lerpf(2.4, 3.4, clampf(bd / BELT, 0.0, 1.0))
		elif bd < BELT + 12.0:
			var t: float = (bd - BELT) / 12.0
			prob = maxf(prob, 1.0 - t)
			spacing = lerpf(3.4, spacing, t)
		if _blocked_for_solid(p, 1.0 if bd < BELT else 1.7):
			continue
		if _rng.randf() > prob:
			continue
		var model: String = _pick_tree(p)
		if _try_tree(p, model, _tree_scale(model), spacing * _rng.randf_range(0.9, 1.15), true, "WestTrees"):
			trees += 1
	print("[bridge_scatter] batı ağaç: ", trees)

	# Çalılar: kümeler halinde, ağaç kümelerinin ve yolların kenarında daha sık.
	var bushes: int = 0
	for attempt: int in 9000:
		var p := Vector2(_rng.randf_range(WEST_X_MIN, -BANK_X - 1.5), _rng.randf_range(-Z_LIMIT, Z_LIMIT))
		if _path_edge_dist(p) < 0.4 or _clearing_edge_dist(p) < -1.5:
			continue
		var nb: float = _noise_bush.get_noise_2d(p.x, p.y)
		var edge_bonus: float = 0.35 if (_path_edge_dist(p) < 3.5 or absf(_clearing_edge_dist(p)) < 2.5) else 0.0
		if _rng.randf() > smoothstep(0.0, 0.55, nb) * 0.55 + edge_bonus:
			continue
		bushes += _bush_cluster(p, "WestBushes")
	print("[bridge_scatter] batı çalı: ", bushes)

	# Kaya kümeleri
	for i: int in 46:
		var c := Vector2(_rng.randf_range(WEST_X_MIN + 2.0, -BANK_X - 4.0), _rng.randf_range(-Z_LIMIT + 2.0, Z_LIMIT - 2.0))
		_rock_cluster(c, _rng.randi_range(1, 5), 0.7, 2.6, "WestRocks")

	# Kütükler ve devrik gövdeler: odun açıklıklarının kenarında ve seyrek ormanda.
	for spot: Vector2 in WOOD_SPOTS.slice(0, 4):
		for k: int in _rng.randi_range(2, 4):
			var a: float = _rng.randf() * TAU
			var p: Vector2 = spot + Vector2(cos(a), sin(a)) * _rng.randf_range(3.5, 6.5)
			_place_stump_or_log(p, "WestDeadwood")
	for i: int in 34:
		var p := Vector2(_rng.randf_range(WEST_X_MIN + 4.0, -BANK_X - 4.0), _rng.randf_range(-Z_LIMIT + 4.0, Z_LIMIT - 4.0))
		_place_stump_or_log(p, "WestDeadwood")


func _bush_cluster(c: Vector2, layer: String) -> int:
	var placed: int = 0
	var n: int = _rng.randi_range(1, 4)
	for i: int in n:
		var p: Vector2 = c if i == 0 else c + Vector2(_rng.randf_range(-1.6, 1.6), _rng.randf_range(-1.6, 1.6))
		var sc: float = _rng.randf_range(0.9, 1.9)
		if not _grid_free(_bush_grid, p, 0.45 * sc):
			continue
		if _path_edge_dist(p) < 0.3:
			continue
		_grid_add(_bush_grid, p, 0.45 * sc)
		var s := Vector3(sc * _rng.randf_range(0.85, 1.15), sc * _rng.randf_range(0.8, 1.2), sc * _rng.randf_range(0.85, 1.15))
		_add_instance(layer, BUSHES[_rng.randi() % 2], _ground_xf(p, s, 6.0, -0.1), {"shadows": false, "vis_end": 90.0})
		placed += 1
	return placed


func _rock_cluster(c: Vector2, n: int, s_min: float, s_max: float, layer: String) -> void:
	for i: int in n:
		var p: Vector2 = c if i == 0 else c + Vector2(_rng.randf_range(-2.5, 2.5), _rng.randf_range(-2.5, 2.5))
		var sc: float = _rng.randf_range(s_min, s_max) * (1.0 if i == 0 else 0.7)
		var model: String
		var roll: float = _rng.randf()
		if roll < 0.55:
			model = ROCKS[_rng.randi() % 3]
		elif roll < 0.85:
			model = ROCK_MOSS
			sc *= 1.5
		else:
			model = ROCK_MOSS_TALL
			sc *= 1.3
		var a: AABB = _model_aabb(model)
		var foot: float = maxf(a.size.x, a.size.z) * sc * 0.5
		var solid: bool = foot > 0.7
		if solid and (_blocked_for_solid(p, 0.6 + foot) or not _grid_free(_occ_grid, p, foot)):
			continue
		if not solid and _path_edge_dist(p) < 0.2:
			continue
		if solid:
			_grid_add(_occ_grid, p, foot)
		var s := Vector3(sc * _rng.randf_range(0.85, 1.2), sc * _rng.randf_range(0.7, 1.25), sc * _rng.randf_range(0.85, 1.2))
		var xf: Transform3D = _ground_xf(p, s, 12.0, -0.12 * s.y)
		_add_instance(layer + ("Solid" if solid else ""), model, xf, _box_opts(model, 0.8) if solid else {"vis_end": 110.0})


func _place_stump_or_log(p: Vector2, layer: String) -> void:
	var is_log: bool = _rng.randf() < 0.45
	var model: String = LOG if is_log else STUMP
	var sc: float = _rng.randf_range(1.4, 2.2)
	var a: AABB = _model_aabb(model)
	var foot: float = maxf(a.size.x, a.size.z) * sc * 0.5
	if _blocked_for_solid(p, 0.4 + foot) or not _grid_free(_occ_grid, p, foot * 0.8):
		return
	_grid_add(_occ_grid, p, foot * 0.8)
	_add_instance(layer, model, _ground_xf(p, Vector3.ONE * sc, 4.0, -0.03), _box_opts(model, 0.85))


# ---------------------------------------------------------------------------
# Nehir kıyıları
# ---------------------------------------------------------------------------

func _scatter_bank() -> void:
	for side: float in [-1.0, 1.0]:
		var z: float = -Z_LIMIT - BACKDROP
		while z < Z_LIMIT + BACKDROP:
			z += _rng.randf_range(1.2, 3.4)
			if absf(z) < 3.2:
				continue  # köprü
			# Kıyı kenarına yarı gömülü kayalar (görsel).
			var x: float = side * (BANK_X + _rng.randf_range(-0.6, 0.9))
			var model: String = ROCKS[_rng.randi() % 3] if _rng.randf() < 0.7 else ROCK_MOSS
			var sc: float = _rng.randf_range(1.4, 3.2)
			_add_instance("BankRocks", model, _ground_xf(Vector2(x, z), Vector3(sc, sc * _rng.randf_range(0.8, 1.5), sc), 18.0, -_rng.randf_range(0.2, 0.9)), {"vis_end": 120.0})
			if _rng.randf() < 0.35:
				var bx: float = side * (BANK_X + _rng.randf_range(1.0, 3.0))
				_bush_cluster(Vector2(bx, z + _rng.randf_range(-1.0, 1.0)), "BankBushes")
			# Kıyıya eğilen söğütler (batıda daha çok).
			if _rng.randf() < (0.22 if side < 0.0 else 0.08):
				var tp := Vector2(side * (BANK_X + _rng.randf_range(2.2, 4.5)), z)
				if absf(tp.y) > 5.0 and not _in_rect(tp, HIDDEN_KEEP_MIN, HIDDEN_KEEP_MAX) and _path_edge_dist(tp) > 1.5:
					var m: String = WILLOW if _rng.randf() < 0.6 else WILLOW_DEAD[_rng.randi() % 2]
					_try_tree(tp, m, _tree_scale(m), 3.2, absf(tp.y) < Z_LIMIT, "BankTrees")


# ---------------------------------------------------------------------------
# Doğu kayalık
# ---------------------------------------------------------------------------

## Doğu ceplerini kapatan kaya duvarları (kuzey, güney ve doğu kenarı).
func _scatter_east_edges() -> void:
	var lines: Array = [
		[Vector2(BANK_X + 2.0, -Z_LIMIT - 1.5), Vector2(EAST_X_MAX + 4.0, -Z_LIMIT - 1.5)],
		[Vector2(BANK_X + 2.0, Z_LIMIT + 1.5), Vector2(EAST_X_MAX + 4.0, Z_LIMIT + 1.5)],
		[Vector2(EAST_X_MAX + 2.0, -Z_LIMIT - 2.0), Vector2(EAST_X_MAX + 2.0, CLIFF_MIN.y)],
		[Vector2(EAST_X_MAX + 2.0, CLIFF_MAX.y), Vector2(EAST_X_MAX + 2.0, Z_LIMIT + 2.0)],
	]
	for ln: Array in lines:
		var a: Vector2 = ln[0]
		var b: Vector2 = ln[1]
		var length: float = a.distance_to(b)
		var dir: Vector2 = (b - a).normalized()
		var nrm := Vector2(-dir.y, dir.x)
		# İkinci sıra haritanın dışına doğru.
		if nrm.dot((a + b) * 0.5 - Vector2(34.0, 0.0)) < 0.0:
			nrm = -nrm
		var t: float = 0.0
		while t < length:
			t += _rng.randf_range(2.6, 5.0)
			for row: int in 2:
				var off: float = _rng.randf_range(1.0, 3.5) + (4.5 if row == 1 else 0.0)
				var p: Vector2 = a + dir * t + nrm * off
				var tall: bool = _rng.randf() < 0.7
				var model: String = ROCKS[_rng.randi() % 3] if tall else ROCK_MOSS
				var sc: float = _rng.randf_range(4.5, 7.5)
				var s := Vector3(sc * _rng.randf_range(0.8, 1.3), sc * (_rng.randf_range(1.6, 2.8) if tall else _rng.randf_range(0.8, 1.3)), sc * _rng.randf_range(0.8, 1.3))
				_add_instance("EastCliffWall", model, _ground_xf(p, s, 8.0, -0.6), _box_opts(model, 0.7))


func _scatter_east() -> void:
	# Kaya kümeleri: kayalığın ana karakteri.
	for i: int in 48:
		var c := Vector2(_rng.randf_range(BANK_X + 2.0, EAST_X_MAX - 1.0), _rng.randf_range(-Z_LIMIT + 1.0, Z_LIMIT - 1.0))
		if _in_rect(c, CLIFF_MIN, CLIFF_MAX):
			continue
		var big: bool = _east_border_dist(c) < 6.0 or _rng.randf() < 0.3
		_rock_cluster(c, _rng.randi_range(2, 5), 1.0 if big else 0.6, 3.0 if big else 2.0, "EastRocks")
	# Seyrek kuru ağaçlar ve kenarlarda çam.
	var trees: int = 0
	for attempt: int in 6000:
		var p := Vector2(_rng.randf_range(BANK_X + 1.0, EAST_X_MAX + 3.0), _rng.randf_range(-Z_LIMIT - 3.0, Z_LIMIT + 3.0))
		if _in_rect(p, CLIFF_MIN - Vector2(1.0, 1.0), CLIFF_MAX + Vector2(1.0, 1.0)):
			continue
		var inner: float = _east_border_dist(p)
		if _blocked_for_solid(p, 1.6):
			continue
		var d: float = _noise_tree.get_noise_2d(p.x + 200.0, p.y)
		var prob: float = smoothstep(0.1, 0.6, d) * 0.25 + (0.2 if inner < BELT * 0.6 else 0.0)
		if _rng.randf() > prob:
			continue
		var roll: float = _rng.randf()
		var model: String
		if inner < BELT * 0.6 and roll < 0.55:
			model = PINES[_rng.randi() % 3]
		elif roll < 0.7:
			model = BIRCH_DEAD[_rng.randi() % 3]
		elif roll < 0.85:
			model = DEAD_TREE
		else:
			model = WILLOW_DEAD[_rng.randi() % 2]
		if _try_tree(p, model, _tree_scale(model), 3.4, true, "EastTrees"):
			trees += 1
	print("[bridge_scatter] doğu ağaç: ", trees)
	for attempt: int in 2200:
		var p := Vector2(_rng.randf_range(BANK_X + 1.5, EAST_X_MAX), _rng.randf_range(-Z_LIMIT, Z_LIMIT))
		if _in_rect(p, CLIFF_MIN, CLIFF_MAX) or _path_edge_dist(p) < 0.5:
			continue
		if _rng.randf() > smoothstep(0.1, 0.6, _noise_bush.get_noise_2d(p.x, p.y)) * 0.6:
			continue
		_bush_cluster(p, "EastBushes")
	# Kemikler ve kafatası: çıkmaz yolların sonlarında ve seyrek.
	for p: Vector2 in [Vector2(37, -36), Vector2(39, 36.5), Vector2(-14, -34.5), Vector2(31, -20.8), Vector2(13, 22)]:
		var q: Vector2 = p + Vector2(_rng.randf_range(-1.5, 1.5), _rng.randf_range(-1.5, 1.5))
		_add_instance("Remains", M + "props/Bones.glb", _ground_xf(q, Vector3.ONE * _rng.randf_range(0.8, 1.1), 3.0, -0.02), {"shadows": false})
		if _rng.randf() < 0.6:
			_add_instance("Remains", M + "props/Skull.glb", _ground_xf(q + Vector2(1.1, 0.4), Vector3.ONE * 0.8, 20.0, -0.04), {"shadows": false})


# ---------------------------------------------------------------------------
# Arka plan (oynanmayan alan): sadece görüntü, çarpışma yok.
# ---------------------------------------------------------------------------

func _scatter_backdrop() -> void:
	var n: int = 0
	for attempt: int in 16000:
		var p := Vector2(_rng.randf_range(WEST_X_MIN - BACKDROP, -BANK_X - 3.0), _rng.randf_range(-Z_LIMIT - BACKDROP, Z_LIMIT + BACKDROP))
		if _west_inner_dist(p) > -1.0:
			continue
		var d: float = _noise_tree.get_noise_2d(p.x, p.y)
		if _rng.randf() > 0.75 + 0.25 * d:
			continue
		var model: String = PINES[_rng.randi() % 3] if _rng.randf() < 0.85 else _pick_tree(p)
		if _try_tree(p, model, _tree_scale(model) * 1.1, 2.6, false, "BackdropTrees"):
			n += 1
	# Doğuda uçurum duvarlarının arkasında büyük kayalar ve seyrek çam.
	for attempt: int in 2600:
		var p := Vector2(_rng.randf_range(BANK_X + 3.0, EAST_X_MAX + BACKDROP), _rng.randf_range(-Z_LIMIT - BACKDROP, Z_LIMIT + BACKDROP))
		if _east_inner_dist(p) > -6.0 or _in_rect(p, CLIFF_MIN - Vector2(2, 2), Vector2(100, CLIFF_MAX.y + 2.0)):
			continue
		if _rng.randf() < 0.3:
			if _try_tree(p, PINES[_rng.randi() % 3], _rng.randf_range(2.6, 3.6), 3.0, false, "BackdropTrees"):
				n += 1
		elif _rng.randf() < 0.25:
			var sc: float = _rng.randf_range(6.0, 13.0)
			var bm: String = ROCKS[_rng.randi() % 3] if _rng.randf() < 0.6 else ROCK_MOSS
			_add_instance("EastBackdropRocks", bm, _ground_xf(p, Vector3(sc, sc * _rng.randf_range(1.0, 2.4), sc), 8.0, -0.8), {})
	print("[bridge_scatter] arka plan ağaç: ", n)
	# Uzak dağlar: greybox prizmaların yerine dev kayalar.
	var fm: Node3D = _root.get_node("Level/EastBank/FarMountains")
	for c: Node in fm.get_children():
		var mi := c as MeshInstance3D
		if mi == null or c.name == "TrailContinues":
			continue
		mi.visible = false
		var aabb: AABB = mi.transform * mi.get_aabb()
		var top: float = aabb.end.y
		for k: int in 4:
			var q := Vector2(aabb.position.x + _rng.randf() * aabb.size.x, aabb.position.z + _rng.randf() * aabb.size.z)
			if absf(q.y + 10.0) < 6.0 and q.x < 82.0:
				continue  # patikanın devamı görünür kalsın
			var sc: float = maxf(aabb.size.x, aabb.size.z) * _rng.randf_range(0.7, 1.1)
			var hy: float = top * _rng.randf_range(0.6, 1.0) / 0.42
			_add_instance("FarMountains", ROCKS[_rng.randi() % 3], _ground_xf(q, Vector3(sc, hy, sc), 6.0, -1.0), {})
	for k: int in 40:
		var q := Vector2(_rng.randf_range(66.0, 110.0), _rng.randf_range(-60.0, 60.0))
		if absf(q.y + 10.0) < 9.0 and q.x < 84.0:
			continue
		var sc: float = _rng.randf_range(8.0, 18.0)
		_add_instance("FarMountains", ROCKS[_rng.randi() % 3], _ground_xf(q, Vector3(sc, sc * _rng.randf_range(1.5, 3.5), sc), 6.0, -1.0), {})


# ---------------------------------------------------------------------------
# Uçurumlar, köprü, araba, anıt, gizli giriş
# ---------------------------------------------------------------------------

## Uçurum kutularını kaya modelleriyle giydirir. Çarpışma kutuları aynen kalır;
## kutunun kendisi koyu taş malzemeyle hafif küçültülüp çekirdek olarak durur.
func _dress_cliffs() -> void:
	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_texture = load(TEX + "moss_albedo.png")
	core_mat.albedo_color = Color(0.42, 0.42, 0.42)
	core_mat.normal_enabled = true
	core_mat.normal_texture = load(TEX + "moss_normal.png")
	core_mat.roughness = 0.95
	core_mat.uv1_triplanar = true
	core_mat.uv1_world_triplanar = true
	core_mat.uv1_scale = Vector3(0.12, 0.12, 0.12)
	var cont := _root.get_node("Level/EastBank/FarMountains/TrailContinues") as MeshInstance3D
	cont.material_override = core_mat
	var bodies: Array[Node] = []
	bodies.append_array(_root.get_node("Level/EastBank/Cliffs").get_children())
	bodies.append_array(_root.get_node("Level/EastBank/Boulders").get_children())
	for n: String in ["Overhang", "CoverRock", "CoverRockTop"]:
		bodies.append(_root.get_node("Level/EastBank/HiddenEntrance/" + n))
	for b: Node in bodies:
		var body := b as StaticBody3D
		if body == null:
			continue
		var cs := body.get_node_or_null("CollisionShape3D") as CollisionShape3D
		var mi := body.get_node_or_null("MeshInstance3D") as MeshInstance3D
		if cs == null or not (cs.shape is BoxShape3D):
			continue
		var size: Vector3 = (cs.shape as BoxShape3D).size
		if mi:
			mi.material_override = core_mat
			mi.scale = Vector3(0.8, 0.94, 0.8)
		if body.has_meta(&"pocket_piece"):
			continue  # _dress_pockets diker
		if body.has_meta(&"pocket_orig_size"):
			# Cep açılmış kutu: RNG sırası eskisiyle aynı kalsın diye eski boyutla "kuru"
			# çalıştır (kaya eklemez). Asıl kayaları _dress_pockets diker.
			_fit_rock(Transform3D.IDENTITY, body.get_meta(&"pocket_orig_size"), MAZE_ROCK_GROW, true)
			continue
		var xf: Transform3D = _world_xf(body) * cs.transform
		var grow: Vector2 = MAZE_ROCK_GROW if body.get_parent().name == &"Cliffs" else DEFAULT_ROCK_GROW
		_fit_rock(xf, size, grow)


## Kutuyu üst üste kaya katmanlarıyla doldurur. Yassı kayalar dikey uzatılınca
## sivri piramide döndüğü için uzun kutular birkaç katmana bölünür.
## dry = true: sadece RNG'yi aynı sayıda ilerletir, kaya eklemez.
func _fit_rock(box_xf: Transform3D, size: Vector3, grow_range: Vector2 = DEFAULT_ROCK_GROW, dry: bool = false) -> void:
	var min_xz: float = minf(size.x, size.z)
	var layers: int = clampi(ceili(size.y / maxf(min_xz * 0.6, 0.5)), 1, 6)
	var layer_h: float = size.y / float(layers)
	var bottom: float = -size.y * 0.5
	var rot: Basis = box_xf.basis.orthonormalized()
	var square: bool = absf(size.x - size.z) < 0.3
	for li: int in layers:
		var model: String = ROCKS[_rng.randi() % 3]
		var a: AABB = _model_aabb(model)
		# Kare tabanlı kutularda 90° dönüş de serbest, diğerlerinde sadece 180°.
		var steps: int = _rng.randi_range(0, 3) if square else _rng.randi_range(0, 1) * 2
		var model_size: Vector3 = a.size
		if steps % 2 == 1:
			model_size = Vector3(a.size.z, a.size.y, a.size.x)
		var grow_xz: float = _rng.randf_range(grow_range.x, grow_range.y) * (1.0 - 0.06 * float(li) / float(layers))
		var h: float = layer_h * _rng.randf_range(1.5, 1.8)
		var s := Vector3(size.x * grow_xz / model_size.x, h / model_size.y, size.z * grow_xz / model_size.z)
		if steps % 2 == 1:
			s = Vector3(s.z, s.y, s.x)
		var tilt := Basis(Vector3.RIGHT, deg_to_rad(_rng.randf_range(-4.0, 4.0))) * Basis(Vector3.FORWARD, deg_to_rad(_rng.randf_range(-4.0, 4.0)))
		var basis: Basis = rot * tilt * Basis(Vector3.UP, steps * PI * 0.5) * Basis.from_scale(s)
		# Katmanın merkezi: alttan yukarı, en üst katman kutunun tepesine taşar.
		var center_y: float = bottom + layer_h * (float(li) + 0.5) + (layer_h * 0.15 if li == layers - 1 else 0.0)
		var center: Vector3 = box_xf * Vector3(_rng.randf_range(-0.1, 0.1), center_y, _rng.randf_range(-0.1, 0.1))
		var origin: Vector3 = center - basis * a.get_center()
		if not dry:
			_add_instance("CliffRocks", model, Transform3D(basis, origin), {})


## Gizli geçidin giriş salonuna POCKETS'taki cepleri oyar (issue #64). Tekrar
## çalıştırılabilir: önce eski parçaları silip kutuları ilk boyutlarına döndürür.
## Kutu parçalara bölünür: asıl kutu ilk parça olur, diğerleri "<ad>Pocket<n>" adıyla eklenir.
func _carve_pockets() -> void:
	var cliffs: Node3D = _root.get_node("Level/EastBank/Cliffs")
	for c: Node in cliffs.get_children():
		if c.has_meta(&"pocket_piece"):
			cliffs.remove_child(c)
			c.free()
	for c: Node in cliffs.get_children():
		if c.has_meta(&"pocket_orig_size"):
			_set_cliff_box(c as StaticBody3D, c.get_meta(&"pocket_orig_pos"), c.get_meta(&"pocket_orig_size"))
			c.remove_meta(&"pocket_orig_size")
			c.remove_meta(&"pocket_orig_pos")
	for p: Array in POCKETS:
		var body := cliffs.get_node(str(p[0])) as StaticBody3D
		var cs := body.get_node("CollisionShape3D") as CollisionShape3D
		if not body.transform.basis.is_equal_approx(Basis.IDENTITY) or not cs.transform.is_equal_approx(Transform3D.IDENTITY):
			push_error("Cep atlandı, kutu döndürülmüş: %s" % p[0])
			continue
		var size: Vector3 = (cs.shape as BoxShape3D).size
		var pos: Vector3 = body.position
		var box := Rect2(pos.x - size.x * 0.5, pos.z - size.z * 0.5, size.x, size.z)
		var face: String = p[1]
		var start: float = p[2]
		var width: float = p[3]
		var depth: float = p[4]
		var hole: Rect2
		match face:
			"+z": hole = Rect2(start, box.end.y - depth, width, depth)
			"-z": hole = Rect2(start, box.position.y, width, depth)
			"+x": hole = Rect2(box.end.x - depth, start, depth, width)
			"-x": hole = Rect2(box.position.x, start, depth, width)
		var thick: float = (size.z if face.ends_with("z") else size.x) - depth
		if thick < 0.6:
			push_error("Cep atlandı, kutu çok incelirdi: %s" % p[0])
			continue
		body.set_meta(&"pocket_orig_size", size)
		body.set_meta(&"pocket_orig_pos", pos)
		var pieces: Array[Rect2] = _rect_subtract(box, hole)
		for i: int in pieces.size():
			var r: Rect2 = pieces[i]
			var center := Vector3(r.get_center().x, pos.y, r.get_center().y)
			var piece_size := Vector3(r.size.x, size.y, r.size.y)
			if i == 0:
				_set_cliff_box(body, center, piece_size)
				continue
			var extra: StaticBody3D = _box_body(cliffs, "%sPocket%d" % [p[0], i], center, 0.0, piece_size)
			extra.set_meta(&"pocket_piece", true)
			var mi := MeshInstance3D.new()
			mi.name = "MeshInstance3D"
			var bm := BoxMesh.new()
			bm.size = piece_size
			mi.mesh = bm
			_own(mi, extra)
		print("[bridge_scatter] cep: %s %s, %d parça" % [p[0], face, pieces.size()])


## Kutunun yerini ve boyutunu (çarpışma ve çekirdek mesh) değiştirir.
func _set_cliff_box(body: StaticBody3D, pos: Vector3, size: Vector3) -> void:
	body.position = pos
	var bs := BoxShape3D.new()
	bs.size = size
	(body.get_node("CollisionShape3D") as CollisionShape3D).shape = bs
	var mi := body.get_node_or_null("MeshInstance3D") as MeshInstance3D
	if mi != null and mi.mesh is BoxMesh:
		var bm := (mi.mesh as BoxMesh).duplicate() as BoxMesh
		bm.size = size
		mi.mesh = bm


## b'den r'yi çıkarınca kalan dikdörtgenler (en fazla 4).
func _rect_subtract(b: Rect2, r: Rect2) -> Array[Rect2]:
	var out: Array[Rect2] = []
	r = b.intersection(r)
	if r.has_area() == false:
		out.append(b)
		return out
	if r.position.x > b.position.x:
		out.append(Rect2(b.position.x, b.position.y, r.position.x - b.position.x, b.size.y))
	if r.end.x < b.end.x:
		out.append(Rect2(r.end.x, b.position.y, b.end.x - r.end.x, b.size.y))
	if r.position.y > b.position.y:
		out.append(Rect2(r.position.x, b.position.y, r.size.x, r.position.y - b.position.y))
	if r.end.y < b.end.y:
		out.append(Rect2(r.position.x, r.end.y, r.size.x, b.end.y - r.end.y))
	return out


## Cep açılmış kutuları ve parçalarını kendi RNG'siyle kayayla giydirir.
func _dress_pockets() -> void:
	var main_rng: RandomNumberGenerator = _rng
	_rng = RandomNumberGenerator.new()
	_rng.seed = POCKET_SEED
	for c: Node in _root.get_node("Level/EastBank/Cliffs").get_children():
		if not (c.has_meta(&"pocket_orig_size") or c.has_meta(&"pocket_piece")):
			continue
		var body := c as StaticBody3D
		var cs := body.get_node("CollisionShape3D") as CollisionShape3D
		_fit_rock(_world_xf(body) * cs.transform, (cs.shape as BoxShape3D).size, MAZE_ROCK_GROW)
	_rng = main_rng


func _place_glb(parent: Node3D, model: String, pos: Vector3, rot_deg: Vector3, sc: Vector3, node_name: String) -> Node3D:
	var inst: Node3D = (load(model) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	inst.name = node_name
	inst.position = pos
	inst.rotation_degrees = rot_deg
	inst.scale = sc
	parent.add_child(inst, true)
	inst.owner = _root
	return inst


func _box_body(parent: Node3D, node_name: String, pos: Vector3, yaw_deg: float, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	body.rotation_degrees.y = yaw_deg
	_own(body, parent)
	var cs := CollisionShape3D.new()
	cs.name = "CollisionShape3D"
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	_own(cs, body)
	return body


func _dress_bridge() -> void:
	var cobble := StandardMaterial3D.new()
	cobble.albedo_texture = load(TEX + "cobble_diff.jpg")
	cobble.albedo_color = Color(0.62, 0.6, 0.56)
	cobble.normal_enabled = true
	cobble.normal_texture = load(TEX + "cobble_nor.jpg")
	cobble.roughness_texture = load(TEX + "cobble_rough.jpg")
	cobble.uv1_triplanar = true
	cobble.uv1_world_triplanar = true
	cobble.uv1_scale = Vector3(0.45, 0.45, 0.45)
	var bridge: Node3D = _root.get_node("Level/Bridge")
	for n: String in ["DeckWest", "DeckBroken", "DeckEast"]:
		(bridge.get_node(n + "/MeshInstance3D") as MeshInstance3D).material_override = cobble
	(bridge.get_node("FallenPiece") as MeshInstance3D).material_override = cobble
	# Eski dekor düğümlerini sil (yeniden çalıştırmada çoğalmasın).
	var old: Node = bridge.get_node_or_null("Decor")
	if old:
		bridge.remove_child(old)
		old.free()
	var decor := Node3D.new()
	decor.name = "Decor"
	_own(decor, bridge)
	# Korkuluklar: taş çit parçaları. Çarpışma kutuları (Rail*) aynen kalır.
	var fence: String = M + "village/Fence.glb"
	for rail: String in ["RailWestNorth", "RailEastNorth", "RailWestSouth", "RailEastSouth"]:
		var r: Node3D = bridge.get_node(rail)
		(r.get_node("MeshInstance3D") as MeshInstance3D).visible = false
		var broken_end: float = 1.0 if rail.begins_with("RailWest") else -1.0
		for k: int in 3:
			var x: float = r.position.x + (k - 1) * 2.3
			var is_broken: bool = (k == 2 and broken_end > 0.0) or (k == 0 and broken_end < 0.0)
			if is_broken and rail.ends_with("North"):
				continue  # kırık uçta eksik parça
			var tilt: float = _rng.randf_range(-6.0, 6.0) if is_broken else _rng.randf_range(-1.5, 1.5)
			_place_glb(decor, fence, Vector3(x, 0.0, r.position.z), Vector3(tilt, _rng.randf_range(-2.0, 2.0), 0.0), Vector3(2.9, 2.6, 4.0), rail + "Fence%d" % k)
	# Ayaklar: taş sütunlar.
	for pn: String in ["PillarWest", "PillarEast"]:
		var pm: MeshInstance3D = bridge.get_node(pn)
		pm.visible = false
		_place_glb(decor, M + "dungeon/Column.glb", Vector3(pm.position.x, -3.6, 0.0), Vector3.ZERO, Vector3(0.62, 0.62, 1.5), pn + "Column")
	# Moloz: kaya.
	for rn: String in ["Rubble1", "Rubble2"]:
		var rb: Node3D = bridge.get_node(rn)
		(rb.get_node("MeshInstance3D") as MeshInstance3D).visible = false
		_place_glb(decor, ROCKS[_rng.randi() % 3], rb.position - Vector3(0, 0.2, 0), Vector3(0, _rng.randf() * 360.0, 0), Vector3(0.95, 1.1, 0.95), rn + "Rock")
	# Kırık parçadan nehre düşmüş taşlar.
	_place_glb(decor, M + "dungeon/Column_Broken.glb", Vector3(0.6, -1.25, 2.6), Vector3(0, 70, 8), Vector3.ONE * 0.8, "FallenColumn")


func _build_cart() -> void:
	var props: Node3D = _ensure_node("Level/Props")
	var cart := Node3D.new()
	cart.name = "Cart"
	cart.position = Vector3(CART_POS.x, 0.0, CART_POS.y)
	cart.rotation_degrees.y = 23.0
	_own(cart, props)
	# Devrik araba: yan yatmış.
	_place_glb(cart, M + "props/Cart.glb", Vector3(0.0, 0.85, 0.0), Vector3(0.0, 0.0, 78.0), Vector3.ONE * 3.6, "CartModel")
	_box_body(cart, "CartBody", Vector3(0.0, 0.9, 0.0), 0.0, Vector3(2.9, 1.8, 3.4))
	_place_glb(cart, M + "props/Barrel.glb", Vector3(2.2, 0.45, 1.6), Vector3(90.0, 0.0, 30.0), Vector3.ONE * 0.85, "BarrelFallen")
	_place_glb(cart, M + "props/Barrel.glb", Vector3(-2.0, 0.0, -1.3), Vector3(0.0, 40.0, 0.0), Vector3.ONE * 0.9, "Barrel")
	_box_body(cart, "BarrelBody", Vector3(-2.0, 0.5, -1.3), 0.0, Vector3(0.9, 1.0, 0.9))
	for k: int in 3:
		var p := Vector3(_rng.randf_range(1.5, 3.4), 0.0, _rng.randf_range(-2.6, -0.8))
		_place_glb(cart, M + "village/Crate.glb", p, Vector3(0.0, _rng.randf() * 90.0, 0.0), Vector3.ONE * 5.6, "Crate%d" % (k + 1))
		_box_body(cart, "CrateBody%d" % (k + 1), p + Vector3(0, 0.45, 0), 0.0, Vector3(0.85, 0.9, 0.85))
	_place_glb(cart, M + "props/Coin_Pile.glb", Vector3(-1.2, 0.0, 1.9), Vector3.ZERO, Vector3.ONE * 2.0, "SpilledCoins")


func _build_monument() -> void:
	var props: Node3D = _ensure_node("Level/Props")
	var mon := Node3D.new()
	mon.name = "BrokenMonument"
	mon.position = Vector3(MONUMENT_POS.x, 0.0, MONUMENT_POS.y)
	mon.rotation_degrees.y = -17.0
	_own(mon, props)
	_place_glb(mon, M + "dungeon/Pedestal.glb", Vector3.ZERO, Vector3.ZERO, Vector3(1.25, 0.9, 1.25), "Pedestal")
	_box_body(mon, "PedestalBody", Vector3(0, 1.0, 0), 0.0, Vector3(2.3, 2.0, 2.3))
	_place_glb(mon, M + "dungeon/Column_Broken2.glb", Vector3(0.0, 1.95, 0.0), Vector3(0, 25, 0), Vector3(0.55, 0.75, 0.55), "BrokenColumn")
	_place_glb(mon, M + "dungeon/Column_Broken.glb", Vector3(2.4, 0.0, 1.3), Vector3(0, 115, 0), Vector3.ONE * 1.1, "FallenTop")
	_box_body(mon, "FallenTopBody", Vector3(2.4, 0.7, 1.3), 115.0, Vector3(1.3, 1.4, 2.6))
	# Devrik dev kılıç ve kalkan: savaş anıtının parçaları.
	_place_glb(mon, M + "props/Sword_Big.glb", Vector3(-1.5, 0.15, 2.2), Vector3(90, 0, 62), Vector3.ONE * 0.75, "FallenSword")
	_place_glb(mon, M + "props/Shield_Heater.glb", Vector3(-1.9, 0.95, -1.2), Vector3(-25, 40, 0), Vector3.ONE * 0.7, "Shield")
	_place_glb(mon, M + "props/Armor_Black.glb", Vector3(1.6, 0.5, -1.9), Vector3(0, -60, 85), Vector3.ONE * 0.8, "Armor")
	_place_glb(mon, M + "props/Skull.glb", Vector3(-0.4, 0.0, 2.9), Vector3(0, 200, 0), Vector3.ONE * 0.8, "Skull")
	_place_glb(mon, M + "props/Bones.glb", Vector3(3.6, 0.0, -0.8), Vector3(0, 30, 0), Vector3.ONE * 0.9, "Bones")


func _build_hidden_entrance_bushes() -> void:
	# Eski küre çalıların yerine aynı konumlarda gerçek çalı modelleri (girişi saklar).
	var he: Node3D = _root.get_node("Level/EastBank/HiddenEntrance")
	var spots: Array[Vector3] = [Vector3(23, 0, 13.4), Vector3(22.4, 0, 14.3), Vector3(23.4, 0, 14.6), Vector3(22.9, 0, 8.9), Vector3(23.4, 0, 8.1), Vector3(20.3, 0, 13.3)]
	for i: int in spots.size():
		var sc: float = _rng.randf_range(1.5, 1.9)
		_place_glb(he, BUSHES[i % 2], spots[i] - Vector3(0, 0.1, 0), Vector3(0, _rng.randf() * 360.0, 0), Vector3(sc, sc * _rng.randf_range(0.9, 1.2), sc), "Bush%d" % (i + 1))


## Patikaların zemin şeridi: kenarları saydamlaşan tek bir mesh.
func _build_path_mesh() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for pts: Array in PATHS:
		var samples: Array[Vector3] = []
		var n: int = pts.size()
		for i: int in n - 1:
			var p0: Vector2 = pts[maxi(i - 1, 0)]
			var p1: Vector2 = pts[i]
			var p2: Vector2 = pts[i + 1]
			var p3: Vector2 = pts[mini(i + 2, n - 1)]
			var steps: int = maxi(2, ceili(p1.distance_to(p2) / 1.2))
			for s: int in steps:
				var p: Vector2 = _catmull(p0, p1, p2, p3, float(s) / float(steps))
				samples.append(Vector3(p.x, p.y, 1.55 + 0.55 * _noise_edge.get_noise_2d(p.x * 0.6, p.y * 0.6)))
		var last: Vector2 = pts[n - 1]
		samples.append(Vector3(last.x, last.y, 0.6))
		for i: int in samples.size() - 1:
			var a := Vector2(samples[i].x, samples[i].y)
			var b := Vector2(samples[i + 1].x, samples[i + 1].y)
			var d: Vector2 = (b - a).normalized()
			var nrm := Vector2(-d.y, d.x)
			var wa: float = samples[i].z
			var wb: float = samples[i + 1].z
			var ring_a: Array[Vector3] = _path_ring(a, nrm, wa)
			var ring_b: Array[Vector3] = _path_ring(b, nrm, wb)
			var alpha: Array[float] = [0.0, 1.0, 1.0, 0.0]
			for k: int in 3:
				_quad(st, ring_a[k], ring_a[k + 1], ring_b[k + 1], ring_b[k], alpha[k], alpha[k + 1])
	st.index()
	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture = load(TEX + "cobble_diff.jpg")
	mat.albedo_color = Color(0.55, 0.47, 0.36)
	mat.roughness = 0.95
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3(0.3, 0.3, 0.3)
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.name = "Paths"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_own(mi, _root.get_node("Level"))


func _path_ring(c: Vector2, nrm: Vector2, w: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for f: float in [-1.0 - 0.6, -0.55, 0.55, 1.0 + 0.6]:
		var q: Vector2 = c + nrm * w * f
		out.append(Vector3(q.x, 0.02, q.y))
	return out


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, alpha_ad: float, alpha_bc: float) -> void:
	var ca := Color(1, 1, 1, alpha_ad)
	var cb := Color(1, 1, 1, alpha_bc)
	for v: Array in [[a, ca], [c, cb], [b, cb], [a, ca], [d, ca], [c, cb]]:
		st.set_color(v[1])
		st.add_vertex(v[0])


func _place_animals() -> void:
	var holder := Node3D.new()
	holder.name = "Animals"
	_own(holder, _root)
	var scene: PackedScene = load(ANIMAL_SCENE_PATH)
	for i: int in ANIMAL_SPOTS.size():
		var a: Node3D = scene.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
		a.name = "Stag%d" % (i + 1)
		a.position = Vector3(ANIMAL_SPOTS[i].x, 0.0, ANIMAL_SPOTS[i].y)
		a.rotation.y = _rng.randf() * TAU
		a.set("model_scale", _rng.randf_range(0.36, 0.44))
		holder.add_child(a, true)
		a.owner = _root


# ---------------------------------------------------------------------------
# Navmesh bake ve erişim testi
# ---------------------------------------------------------------------------

## Sahnenin bir kopyasını ağaca koyar, navmesh'i bake eder, yolları test eder ve
## sonucu asıl sahnenin NavigationRegion3D'sine yazar.
func _bake_and_test() -> bool:
	var world := Node3D.new()
	world.name = "BakeWorld"
	root.add_child(world)
	world.add_child(_root.get_node("Level").duplicate())
	world.add_child(_root.get_node("InvisibleWalls").duplicate())
	world.add_child(_root.get_node("River").duplicate())
	for i: int in 3:
		await physics_frame

	_place_exit_decor(world)

	var region_src: NavigationRegion3D = _root.get_node("NavigationRegion3D")
	var nm := NavigationMesh.new()
	var old: NavigationMesh = region_src.navigation_mesh
	nm.geometry_parsed_geometry_type = old.geometry_parsed_geometry_type
	nm.geometry_source_geometry_mode = old.geometry_source_geometry_mode
	nm.geometry_source_group_name = old.geometry_source_group_name
	nm.agent_height = old.agent_height
	nm.agent_radius = old.agent_radius
	nm.agent_max_climb = old.agent_max_climb
	nm.agent_max_slope = old.agent_max_slope
	nm.cell_size = old.cell_size
	nm.cell_height = old.cell_height
	# Sadece oynanabilir alan (arka plan zemini bake edilmesin).
	nm.filter_baking_aabb = AABB(Vector3(WEST_X_MIN - 1.0, -2.0, -Z_LIMIT - 1.0), Vector3(CLIFF_MAX.x - WEST_X_MIN + 3.0, 24.0, Z_LIMIT * 2.0 + 2.0))
	var src := NavigationMeshSourceGeometryData3D.new()
	var t0: int = Time.get_ticks_msec()
	NavigationServer3D.parse_source_geometry_data(nm, src, world)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	print("[bridge_scatter] navmesh: %d köşe, %d poligon, %d ms" % [nm.get_vertices().size(), nm.get_polygon_count(), Time.get_ticks_msec() - t0])
	region_src.navigation_mesh = nm

	var region := NavigationRegion3D.new()
	region.navigation_mesh = nm
	world.add_child(region)
	var map: RID = region.get_navigation_map()
	var start := Vector3(PLAYER_START.x, 0.0, PLAYER_START.y)
	# Bölge eşzamansız işlenir: harita güncellenene kadar bekle.
	for i: int in 600:
		await physics_frame
		if NavigationServer3D.map_get_closest_point(map, start).distance_to(start) < 1.0:
			print("[bridge_scatter] navigasyon haritası hazır (%d kare)" % i)
			break

	var exit_pos: Vector3 = (_root.get_node("ExitZone") as Node3D).position
	var ok: bool = true
	var path: PackedVector3Array = NavigationServer3D.map_get_path(map, start, exit_pos, true)
	var reach: float = path[path.size() - 1].distance_to(exit_pos) if path.size() > 0 else 999.0
	var length: float = 0.0
	var via_hidden: bool = false
	for i: int in range(1, path.size()):
		length += path[i - 1].distance_to(path[i])
		if Vector2(path[i].x, path[i].z).distance_to(Vector2(22.0, 11.0)) < 4.5:
			via_hidden = true
	print("[bridge_scatter] TEST başlangıç->çıkış: nokta=%d uzunluk=%.1f m, çıkışa kalan=%.2f m, gizli geçitten=%s" % [path.size(), length, reach, via_hidden])
	if reach > 2.5 or not via_hidden:
		ok = false
	for i: int in SPAWN_POINTS.size():
		var sp := Vector3(SPAWN_POINTS[i].x, 0.0, SPAWN_POINTS[i].y)
		var p2: PackedVector3Array = NavigationServer3D.map_get_path(map, sp, start, true)
		var r2: float = p2[p2.size() - 1].distance_to(start) if p2.size() > 0 else 999.0
		var snap: float = NavigationServer3D.map_get_closest_point(map, sp).distance_to(sp)
		print("[bridge_scatter] TEST SpawnPoint%d -> oyuncu: kalan=%.2f m, navmesh'e uzaklık=%.2f" % [i + 1, r2, snap])
		if r2 > 2.5 or snap > 1.0:
			ok = false
	for i: int in WOOD_SPOTS.size():
		var wp := Vector3(WOOD_SPOTS[i].x, 0.0, WOOD_SPOTS[i].y)
		var p3: PackedVector3Array = NavigationServer3D.map_get_path(map, start, wp, true)
		var r3: float = p3[p3.size() - 1].distance_to(wp) if p3.size() > 0 else 999.0
		print("[bridge_scatter] TEST oyuncu -> WoodSpot%d: kalan=%.2f m" % [i + 1, r3])
		if r3 > 2.5:
			ok = false
	# Labirentin dışından (kuzey/güney ceplerinden) çıkışa gizli geçit dışında yol olmamalı:
	# gizli geçit kutusunu kapatınca çıkış erişilemez olmalı. Bunu yolun gizli
	# geçitten geçmesiyle zaten doğruladık; ek olarak kuzey ve güney cepleri test edilir.
	for pocket: Vector3 in [Vector3(40, 0, -32), Vector3(40, 0, 32)]:
		var pp: PackedVector3Array = NavigationServer3D.map_get_path(map, pocket, exit_pos, true)
		var hidden_ok: bool = false
		for q: Vector3 in pp:
			if Vector2(q.x, q.z).distance_to(Vector2(22.0, 11.0)) < 4.5:
				hidden_ok = true
		print("[bridge_scatter] TEST cep %s -> çıkış: gizli geçitten=%s" % [str(pocket), hidden_ok])
		if not hidden_ok:
			ok = false
	world.queue_free()
	return ok


## Çıkışa taş kemer ve iki meşale koyar. Patika yüksekliği ışın ile bulunur.
func _place_exit_decor(world: Node3D) -> void:
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var x: float = 56.6
	var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 30.0, -10.0), Vector3(x, -5.0, -10.0)))
	var y: float = (hit["position"] as Vector3).y if hit.has("position") else 5.0
	var decor := Node3D.new()
	decor.name = "ExitDecor"
	_own(decor, _root.get_node("Level"))
	_place_glb(decor, M + "dungeon/Arch.glb", Vector3(x, y, -10.0), Vector3(0, 90, 0), Vector3(0.95, 0.95, 0.95), "ExitArch")
	for zs: float in [-1.0, 1.0]:
		var tp := Vector3(x - 0.9, 0.0, -10.0 + zs * 2.35)
		var th: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(tp + Vector3(0, 30, 0), tp - Vector3(0, 5, 0)))
		var ty: float = (th["position"] as Vector3).y if th.has("position") else y
		_place_glb(decor, M + "props/Torch.glb", Vector3(tp.x, ty + 0.77, tp.z), Vector3.ZERO, Vector3.ONE, "ExitTorch%s" % ("N" if zs < 0 else "S"))
	var light := OmniLight3D.new()
	light.name = "ExitLight"
	light.light_color = Color(1.0, 0.7, 0.35)
	light.light_energy = 2.2
	light.omni_range = 9.0
	light.position = Vector3(x - 1.2, y + 2.4, -10.0)
	_own(light, decor)
	print("[bridge_scatter] çıkış kemeri yüksekliği: %.2f" % y)
