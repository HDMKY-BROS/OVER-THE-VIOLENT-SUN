extends SceneTree
## Kervan arabalarını, enkazı, kütüğü, asıldığı dalı ve at koşumunu modeller (issue #170): tahta, tekerlek parmağı,
## dingil, ok, kayış, perde.
## Sonuç assets/models/caravan/ altındaki .glb dosyalarıdır, oyun sadece onları kullanır.
##
## Kullanım (proje klasöründe):
##   Godot_v4.7.2-stable_win64_console.exe --path . --script res://scripts/tools/caravan_builder.gd
## Pencereli çalışır (--headless ile atın modeli okunamaz). Aynı seed her seferinde aynı arabayı verir.
##
## Arabaların önü -Z, ölçüler metre, sıfır noktası yerde arabanın ortası. Tekerlekler ayrı
## düğümdür ve kendi X ekseni etrafında döner. Hareket etmeyen her şey tek mesh'tir (Body): renkler
## köşelerdedir, böylece araba başına en çok iki malzeme (mat ve demir) çizilir.

const OUT_DIR: String = "res://assets/models/caravan/"
const SEED: int = 170
const WHEEL_RADIUS: float = 0.6
const SPOKES: int = 12
const RIM_SEGMENTS: int = 24

## Renkler depodaki Quaternius ahşaplarıyla aynı aileden (glTF değerleri doğrusaldır).
const COLORS: Dictionary[StringName, Color] = {
	&"Wood": Color(0.159, 0.072, 0.025),
	&"WoodLight": Color(0.190, 0.092, 0.036),
	&"WoodDark": Color(0.112, 0.051, 0.019),
	&"Iron": Color(0.055, 0.050, 0.046),
	&"Canvas": Color(0.330, 0.235, 0.125),
	&"CanvasDark": Color(0.170, 0.110, 0.055),
	&"CanvasRed": Color(0.190, 0.030, 0.018),
	&"Rope": Color(0.300, 0.200, 0.095),
	&"Leather": Color(0.045, 0.020, 0.010),
	&"Barrel": Color(0.200, 0.072, 0.030),
	&"Curtain": Color(0.175, 0.085, 0.045),
	&"CurtainFold": Color(0.105, 0.048, 0.028),
	&"Bark": Color(0.060, 0.034, 0.018),
	&"BarkLight": Color(0.095, 0.056, 0.030),
	&"BarkDark": Color(0.034, 0.020, 0.012),
	&"RingLight": Color(0.420, 0.250, 0.115),
	&"RingDark": Color(0.255, 0.130, 0.052),
	&"Moss": Color(0.048, 0.056, 0.018),
	# Haritadaki çamların gövdesi ve iğneleri (PineTree_2.glb).
	&"PineBark": Color(0.122, 0.056, 0.048),
	&"PineBarkDark": Color(0.092, 0.041, 0.034),
	&"PineNeedle": Color(0.070, 0.122, 0.048),
}

## Depodaki modellerin malzeme adı -> buradaki renk.
const MODEL_COLORS: Dictionary[String, StringName] = {"Wood": &"Wood", "DarkWood": &"WoodDark", "Steel": &"Iron"}
const CRATE: PackedScene = preload("res://assets/models/village/Crate.glb")
const BARREL: PackedScene = preload("res://assets/models/props/Barrel.glb")

## Malzeme (mat ya da demir) -> biriken yüzey.
var _tools: Dictionary[StringName, SurfaceTool] = {}
var _materials: Dictionary[StringName, StandardMaterial3D] = {}
var _random := RandomNumberGenerator.new()


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	_random.seed = SEED
	for key: StringName in [&"Matte", &"Metal"]:
		var material := StandardMaterial3D.new()
		material.resource_name = key
		material.vertex_color_use_as_albedo = true
		material.roughness = 0.9 if key == &"Matte" else 0.55
		_materials[key] = material
	_save(_build_wagon(), "caravan_wagon")
	_save(_build_cart(), "caravan_cart")
	_save(_build_wreck(), "caravan_wreck")
	_save(_build_log(), "ram_log")
	_save(await _build_harness(), "horse_harness")
	# Aynı arabaların başka yüklüsü: konvoy kopya gibi durmasın.
	_save(_build_wagon(true), "caravan_wagon_b")
	_save(_build_cart(true), "caravan_cart_b")
	_save(_build_trap_branch(), "trap_branch")
	quit()


# --- Tip A: kapalı kervan arabası ---

const A_FLOOR: float = 0.98
const A_ROOF: float = 2.98
const A_HALF_LENGTH: float = 1.6
## Kasanın iç yarı genişliği.
const A_HALF_WIDTH: float = 0.98
const A_AXLE_Z: float = 1.02
const A_WHEEL_X: float = 1.16
## Perde rayının yeri.
const CURTAIN_TOP: float = 2.86
const CURTAIN_Z: float = 1.74

## other_load: tavanda denkler yerine sandıklar ve variller.
func _build_wagon(other_load: bool = false) -> Node3D:
	var root := Node3D.new()
	root.name = "CaravanWagon"
	# Şasi: iki uzun kiriş, dingil yatakları ve dingiller.
	for side: int in [-1, 1]:
		_box(&"WoodDark", Vector3(side * 0.62, 0.85, 0.0), Vector3(0.13, 0.15, A_HALF_LENGTH * 2.0 + 0.1))
	for z: float in [-A_AXLE_Z, A_AXLE_Z]:
		_box(&"WoodDark", Vector3(0.0, 0.70, z), Vector3(1.7, 0.16, 0.18))
		_tube(&"Iron", Vector3(-A_WHEEL_X - 0.14, WHEEL_RADIUS, z), Vector3(A_WHEEL_X + 0.14, WHEEL_RADIUS, z), 0.045, 8)
	_planks_z(A_FLOOR - 0.025, -A_HALF_LENGTH, A_HALF_LENGTH, A_HALF_WIDTH + 0.05, 9)
	_build_wagon_walls()
	_build_wagon_benches()
	_build_wagon_front()
	_build_wagon_roof()
	_shafts(-A_HALF_LENGTH - 0.25, -5.05, 0.62)
	if other_load:
		_build_wagon_crates()
	else:
		_build_wagon_luggage()
	_tube(&"WoodDark", Vector3(-1.0, CURTAIN_TOP, CURTAIN_Z), Vector3(1.0, CURTAIN_TOP, CURTAIN_Z), 0.025, 6)
	_commit(root, "Body")
	for side: int in [-1, 1]:
		_curtain(side)
		_commit(root, "CurtainLeft" if side < 0 else "CurtainRight").position = Vector3(side * 0.88, CURTAIN_TOP, CURTAIN_Z)
	_torn_straps(Vector3(0.34, 0.91, -2.05), [Vector3(0.80, 1.43, -1.90), Vector3(1.01, 1.40, -1.92), Vector3(1.01, 0.5, -1.96), Vector3(1.03, 0.02, -2.15), Vector3(0.85, 0.02, -2.7)], -4.24)
	_commit(root, "TornStraps")
	for spot: Array in [["WheelFrontLeft", -1, -1], ["WheelFrontRight", 1, -1], ["WheelRearLeft", -1, 1], ["WheelRearRight", 1, 1]]:
		_wheel(root, spot[0], Vector3(spot[1] * A_WHEEL_X, WHEEL_RADIUS, spot[2] * A_AXLE_Z), spot[1])
	return root


## Yan duvarlar: altı ve üstü tahta, ortada açık kepenkli pencere. Önü ve arkası açık.
func _build_wagon_walls() -> void:
	var sill: float = 1.92
	var lintel: float = 2.62
	for side: int in [-1, 1]:
		var x: float = side * (A_HALF_WIDTH + 0.025)
		for z: float in [-A_HALF_LENGTH + 0.05, -0.62, 0.62, A_HALF_LENGTH - 0.05]:
			_box(&"WoodDark", Vector3(x + side * 0.015, (A_FLOOR + A_ROOF) * 0.5, z), Vector3(0.10, A_ROOF - A_FLOOR, 0.10))
		# Alt yarı: yatay tahtalar.
		_planks_wall(x, A_FLOOR, sill, -A_HALF_LENGTH + 0.05, A_HALF_LENGTH - 0.05, 5)
		_planks_wall(x, lintel, A_ROOF, -A_HALF_LENGTH + 0.05, A_HALF_LENGTH - 0.05, 2)
		# Pencerenin iki yanı kapalı.
		for z: float in [-1.09, 1.09]:
			_planks_wall(x, sill, lintel, z - 0.46, z + 0.46, 3)
		_box(&"WoodDark", Vector3(x + side * 0.03, sill, 0.0), Vector3(0.13, 0.06, 1.3))
		_box(&"WoodDark", Vector3(x + side * 0.03, lintel, 0.0), Vector3(0.11, 0.06, 1.3))
		# Dışa açık kepenkler.
		for half: int in [-1, 1]:
			var hinge := Transform3D(Basis(Vector3.UP, side * half * 0.22), Vector3(x + side * 0.10, (sill + lintel) * 0.5, half * 0.66))
			for i: int in 3:
				_box_at(&"WoodLight" if i == 1 else &"Wood", hinge * Transform3D(Basis(), Vector3(0.0, 0.0, half * (0.10 + i * 0.195))), Vector3(0.035, 0.60, 0.185))
			for y: float in [-0.19, 0.19]:
				_box_at(&"Iron", hinge * Transform3D(Basis(), Vector3(side * 0.024, y, half * 0.29)), Vector3(0.016, 0.045, 0.56))


## Karşılıklı iki sıra, yan duvarlar boyunca. Oturma yüksekliği 0,46 m.
func _build_wagon_benches() -> void:
	for side: int in [-1, 1]:
		var x: float = side * (A_HALF_WIDTH - 0.25)
		for i: int in 2:
			_box(&"WoodLight" if i == 0 else &"Wood", Vector3(x + side * (0.115 - i * 0.235), A_FLOOR + 0.43, 0.0), Vector3(0.225, 0.055, 2.7 - i * 0.02))
		for z: float in [-1.2, 0.0, 1.2]:
			_box(&"WoodDark", Vector3(x, A_FLOOR + 0.2, z), Vector3(0.36, 0.40, 0.07))
		# Sırtlık.
		_box(&"WoodLight", Vector3(side * (A_HALF_WIDTH - 0.03), A_FLOOR + 0.78, 0.0), Vector3(0.04, 0.16, 2.7))


## Önde sürücü sırası ve ayak tahtası, arkada basamak.
func _build_wagon_front() -> void:
	var z: float = -A_HALF_LENGTH
	for side: int in [-1, 1]:
		_box(&"WoodDark", Vector3(side * 0.62, 0.90, z - 0.32), Vector3(0.10, 0.10, 0.66))
		_box(&"WoodDark", Vector3(side * 0.85, A_FLOOR + 0.19, z - 0.13), Vector3(0.07, 0.38, 0.24))
	for i: int in 3:
		_box(&"Wood", Vector3(0.0, A_FLOOR - 0.01, z - 0.13 - i * 0.2), Vector3(1.86 + _jitter(0.04), 0.045, 0.19))
	_box(&"WoodLight", Vector3(0.0, A_FLOOR + 0.40, z - 0.14), Vector3(1.96, 0.055, 0.32))
	_box_at(&"Wood", Transform3D(Basis(Vector3.RIGHT, 0.5), Vector3(0.0, A_FLOOR + 0.14, z - 0.72)), Vector3(1.86, 0.30, 0.045))
	for side: int in [-1, 1]:
		_box(&"Iron", Vector3(side * 0.40, 0.66, -z + 0.20), Vector3(0.035, 0.46, 0.035))
		_box(&"WoodDark", Vector3(side * 0.40, 0.87, -z + 0.10), Vector3(0.05, 0.05, 0.24))
	_box(&"Wood", Vector3(0.0, 0.45, -z + 0.20), Vector3(1.0, 0.05, 0.26))


func _build_wagon_roof() -> void:
	for z: float in [-1.55, -0.62, 0.62, 1.55]:
		_box(&"WoodDark", Vector3(0.0, A_ROOF + 0.02, z), Vector3(2.2, 0.09, 0.10))
	for i: int in 9:
		var x: float = -1.12 + i * 0.28
		_box(_plank_color(), Vector3(x, A_ROOF + 0.09 + _jitter(0.004), _jitter(0.03)), Vector3(0.272, 0.05, 3.62 + _jitter(0.07)))
	# Yükün kaymasını önleyen alçak korkuluk.
	for side: int in [-1, 1]:
		_box(&"WoodDark", Vector3(side * 1.16, A_ROOF + 0.30, 0.0), Vector3(0.06, 0.06, 3.4))
		for z: float in [-1.6, -0.55, 0.55, 1.6]:
			_box(&"WoodDark", Vector3(side * 1.16, A_ROOF + 0.20, z), Vector3(0.06, 0.20, 0.06))


## Tavandaki denkler, çuvallar ve halatlar.
func _build_wagon_luggage() -> void:
	var y: float = A_ROOF + 0.115
	_bundle(&"Canvas", Transform3D(Basis(Vector3.UP, 0.06), Vector3(-0.42, y + 0.29, -1.02)), Vector3(1.15, 0.58, 0.86))
	_sack(&"CanvasDark", Transform3D(Basis(Vector3.UP, 0.4), Vector3(0.62, y + 0.22, -1.12)), Vector3(0.62, 0.46, 0.78))
	_sack(&"Canvas", Transform3D(Basis(Vector3.UP, -0.3), Vector3(0.58, y + 0.20, -0.42)), Vector3(0.70, 0.42, 0.60))
	_roll(&"CanvasRed", Vector3(-0.98, y + 0.17, -0.18), Vector3(0.72, y + 0.17, -0.06), 0.17)
	_roll(&"CanvasDark", Vector3(-0.92, y + 0.15, 0.20), Vector3(0.88, y + 0.15, 0.24), 0.15)
	_bundle(&"CanvasDark", Transform3D(Basis(Vector3.UP, -0.08), Vector3(0.40, y + 0.24, 0.88)), Vector3(1.20, 0.48, 0.92))
	_sack(&"Canvas", Transform3D(Basis(Vector3.UP, 0.2), Vector3(-0.66, y + 0.24, 0.74)), Vector3(0.66, 0.50, 0.66))
	_sack(&"CanvasDark", Transform3D(Basis(Vector3.UP, 1.1), Vector3(-0.68, y + 0.19, 1.34)), Vector3(0.62, 0.40, 0.50))
	_roll(&"Canvas", Vector3(-0.35, y + 0.46, 0.02), Vector3(0.95, y + 0.45, 0.10), 0.14)
	# Yükün üstünden korkuluğa bağlanan halatlar.
	for rope: Array in [[-1.02, 0.60], [0.86, 0.52]]:
		var z: float = rope[0]
		var top: float = y + rope[1]
		var line: Array[Vector3] = [Vector3(-1.19, y + 0.18, z), Vector3(-0.99, top - 0.03, z), Vector3(0.10, top, z), Vector3(0.96, top - 0.10, z), Vector3(1.19, y + 0.18, z)]
		for i: int in line.size() - 1:
			_tube(&"Rope", line[i], line[i + 1], 0.022, 5)


## Tavandaki öteki yük: sandıklar, yatık variller, birkaç çuval.
func _build_wagon_crates() -> void:
	var y: float = A_ROOF + 0.115
	_model(CRATE, Transform3D(Basis(Vector3.UP, 0.12).scaled(Vector3.ONE * 3.4), Vector3(-0.52, y, -1.10)), &"WoodLight")
	_model(CRATE, Transform3D(Basis(Vector3.UP, -0.22).scaled(Vector3.ONE * 2.7), Vector3(0.46, y, -1.16)), &"Wood")
	for i: int in 2:
		_model(BARREL, Transform3D(Basis(Vector3.BACK, PI * 0.5).scaled(Vector3.ONE * 0.52), Vector3(0.36, y + 0.24, -0.34 + i * 0.52)), &"Barrel")
	_roll(&"CanvasRed", Vector3(-0.98, y + 0.16, 0.86), Vector3(0.40, y + 0.16, 0.98), 0.16)
	_sack(&"CanvasDark", Transform3D(Basis(Vector3.UP, 0.5), Vector3(-0.62, y + 0.24, -0.20)), Vector3(0.70, 0.50, 0.66))
	_sack(&"Canvas", Transform3D(Basis(Vector3.UP, -0.4), Vector3(0.72, y + 0.20, 1.24)), Vector3(0.58, 0.42, 0.62))


## Arka açıklığın yanında toplanıp iple bağlanmış kalın perde. Asıldığı yerden (sıfır noktası) sallanır.
func _curtain(side: int) -> void:
	var rings: Array[PackedVector3Array] = []
	# Yükseklik, yarı genişlik: üstte büzgülü, ipte dar, altta etekli.
	for level: Array in [[0.02, 0.105], [-0.45, 0.095], [-0.98, 0.050], [-1.06, 0.050], [-1.45, 0.090], [-1.86, 0.100]]:
		var ring := PackedVector3Array()
		for i: int in 14:
			var angle: float = TAU * i / 14.0
			var fold: float = 1.0 if i % 2 == 0 else 0.66
			ring.append(Vector3(cos(angle) * level[1] * fold - side * 0.004 * level[0], level[0], sin(angle) * level[1] * 0.85 * fold))
		rings.append(ring)
	for i: int in rings.size() - 1:
		for k: int in 14:
			var n: int = (k + 1) % 14
			var center := Vector3(0.0, (rings[i][0].y + rings[i + 1][0].y) * 0.5, 0.0)
			var cloth: StringName = &"Curtain" if k % 4 < 2 else &"CurtainFold"
			_triangle(cloth, rings[i][k], rings[i][n], rings[i + 1][n], center)
			_triangle(cloth, rings[i][k], rings[i + 1][n], rings[i + 1][k], center)
	# Eskimiş, eşit olmayan etek.
	for k: int in 7:
		var a: Vector3 = rings[5][k * 2]
		var b: Vector3 = rings[5][(k * 2 + 2) % 14]
		_prism(&"CurtainFold", PackedVector3Array([a, b, b * Vector3(0.86, 1.0, 0.86), a * Vector3(0.86, 1.0, 0.86)]),
				PackedVector3Array([a + Vector3.DOWN * _random.randf_range(0.01, 0.10), b + Vector3.DOWN * _random.randf_range(0.01, 0.10), b * Vector3(0.86, 1.0, 0.86), a * Vector3(0.86, 1.0, 0.86)]))
	_tube(&"Rope", Vector3(0.0, -0.99, 0.0), Vector3(0.0, -1.05, 0.0), 0.062, 10)
	_tube(&"Rope", Vector3(side * 0.05, -1.02, 0.0), Vector3(side * 0.10, -1.02, -0.03), 0.014, 5)


# --- Tip B: açık yük arabası ---

const B_FLOOR: float = 0.86
const B_HALF_LENGTH: float = 1.4
const B_HALF_WIDTH: float = 0.76
const B_WHEEL_X: float = 0.98
const CARGO: Array[String] = ["Crate", "Barrel", "SackA", "SackB"]
## Kopuk kayışların başladığı yerler: CaravanVehicle'ın bağlama noktalarıyla aynı.
const CART_TRACE: Vector3 = Vector3(0.34, 0.91, -1.50)
const CART_REIN: Array[Vector3] = [Vector3(0.72, 1.40, -1.42), Vector3(0.74, 1.30, -1.48), Vector3(0.76, 0.55, -1.52), Vector3(0.78, 0.02, -1.70), Vector3(0.62, 0.02, -2.30)]

## other_load: sandık ve varil yerine üstü bezle örtülü yüksek yük.
func _build_cart(other_load: bool = false) -> Node3D:
	var root := Node3D.new()
	root.name = "CaravanCart"
	_cart_frame(1.0)
	for side: int in [-1, 1]:
		_planks_wall(side * (B_HALF_WIDTH + 0.02), B_FLOOR, B_FLOOR + 0.52, -B_HALF_LENGTH, B_HALF_LENGTH, 3)
	_shafts(-B_HALF_LENGTH + 0.1, -4.45, 0.60)
	if other_load:
		_bundle(&"CanvasDark", Transform3D(Basis(Vector3.UP, 0.04), Vector3(-0.02, B_FLOOR + 0.38, 0.10)), Vector3(1.36, 0.76, 1.10))
		_bundle(&"Canvas", Transform3D(Basis(Vector3.UP, -0.16), Vector3(0.08, B_FLOOR + 0.98, 0.16)), Vector3(1.00, 0.46, 0.84))
		_sack(&"CanvasDark", Transform3D(Basis(Vector3.UP, 0.7), Vector3(-0.36, B_FLOOR + 0.24, 1.02)), Vector3(0.60, 0.48, 0.52))
		_roll(&"CanvasRed", Vector3(-0.10, B_FLOOR + 0.18, 1.12), Vector3(0.66, B_FLOOR + 0.18, 1.02), 0.16)
	else:
		for part: String in CARGO:
			_cargo(part)
	_commit(root, "Body")
	_torn_straps(CART_TRACE, CART_REIN, -3.64)
	_commit(root, "TornStraps")
	for spot: Array in [["WheelLeft", -1], ["WheelRight", 1]]:
		_wheel(root, spot[0], Vector3(spot[1] * B_WHEEL_X, WHEEL_RADIUS, 0.0), spot[1])
	return root


## Kasanın kırılmayan kısmı. left_axle: sol dingil ucunun boyu (1: sağlam, tekerleği taşır).
func _cart_frame(left_axle: float) -> void:
	for side: int in [-1, 1]:
		_box(&"WoodDark", Vector3(side * 0.60, 0.76, 0.0), Vector3(0.11, 0.13, B_HALF_LENGTH * 2.0 + 0.24))
	_box(&"WoodDark", Vector3(0.0, 0.64, 0.0), Vector3(1.5, 0.13, 0.17))
	_tube(&"Iron", Vector3((-B_WHEEL_X - 0.14) * left_axle, WHEEL_RADIUS, 0.0), Vector3(B_WHEEL_X + 0.14, WHEEL_RADIUS, 0.0), 0.045, 8)
	_planks_z(B_FLOOR - 0.025, -B_HALF_LENGTH, B_HALF_LENGTH, B_HALF_WIDTH + 0.03, 7)
	for side: int in [-1, 1]:
		for z: float in [-B_HALF_LENGTH + 0.05, -0.45, 0.45, B_HALF_LENGTH - 0.05]:
			_box(&"WoodDark", Vector3(side * (B_HALF_WIDTH + 0.07), B_FLOOR + 0.24, z), Vector3(0.06, 0.70, 0.09))
	for i: int in 3:
		for z: float in [-B_HALF_LENGTH, B_HALF_LENGTH]:
			_box(_plank_color(), Vector3(0.0, B_FLOOR + 0.086 + i * 0.174, z), Vector3(B_HALF_WIDTH * 2.0 + _jitter(0.02), 0.165, 0.04))
	# Sürücü sırası ve arkalığı.
	_box(&"WoodLight", Vector3(0.0, B_FLOOR + 0.55, -0.98), Vector3(1.66, 0.055, 0.34))
	for side: int in [-1, 1]:
		_box(&"WoodDark", Vector3(side * 0.62, B_FLOOR + 0.72, -0.79), Vector3(0.06, 0.40, 0.06))
	_box(&"Wood", Vector3(0.0, B_FLOOR + 0.85, -0.79), Vector3(1.5, 0.15, 0.045))


## Kasadaki yükün bir parçası.
func _cargo(part: String) -> void:
	match part:
		"Crate":
			_model(CRATE, Transform3D(Basis(Vector3.UP, 0.105).scaled(Vector3.ONE * 3.6), Vector3(-0.36, 0.868, 0.12)), &"Wood")
		"Barrel":
			_model(BARREL, Transform3D(Basis().scaled(Vector3.ONE * 0.6), Vector3(0.36, 0.867, 0.2)), &"Barrel")
		"SackA":
			_sack(&"Canvas", Transform3D(Basis(), Vector3(-0.40, B_FLOOR + 0.23, 0.98)), Vector3(0.62, 0.46, 0.56))
		"SackB":
			_sack(&"CanvasDark", Transform3D(Basis(), Vector3(0.38, B_FLOOR + 0.21, 1.02)), Vector3(0.66, 0.42, 0.52))


# --- Enkaz: kütüğün vurduğu yük arabası ---

## Her parça arabanın kendi yerine göre modellenir: hepsi sıfır dönüşümdeyken araba sağlam görünür,
## dağılmış hâli caravan_wreck.tscn'dedir.
func _build_wreck() -> Node3D:
	var root := Node3D.new()
	root.name = "CaravanWreck"
	_cart_frame(0.78)
	var x: float = B_HALF_WIDTH + 0.02
	var height: float = 0.52 / 3.0
	# Sol duvarın üst tahtası ve kütüğün vurduğu sağ duvarın iki tahtası kırık.
	_planks_wall(-x, B_FLOOR, B_FLOOR + height * 2.0, -B_HALF_LENGTH, B_HALF_LENGTH, 2)
	_planks_wall(x, B_FLOOR, B_FLOOR + height, -B_HALF_LENGTH, B_HALF_LENGTH, 1)
	_broken_board(-x, B_FLOOR + height * 2.5, height, -B_HALF_LENGTH, -0.35)
	_broken_board(x, B_FLOOR + height * 1.5, height, -B_HALF_LENGTH, 0.20)
	_broken_board(x, B_FLOOR + height * 2.5, height, -B_HALF_LENGTH, -0.10)
	_shafts(-B_HALF_LENGTH + 0.1, -4.45, 0.60, -1)
	_commit(root, "Body")
	_broken_board(-x, B_FLOOR + height * 2.5, height, B_HALF_LENGTH, -0.35)
	_commit(root, "BoardA")
	_broken_board(x, B_FLOOR + height * 1.5, height, B_HALF_LENGTH, 0.20)
	_commit(root, "BoardB")
	_broken_board(x, B_FLOOR + height * 2.5, height, B_HALF_LENGTH, -0.10)
	_commit(root, "BoardC")
	for side: int in [-1, 1]:
		_shaft_end(side)
		_commit(root, "ShaftLeft" if side < 0 else "ShaftRight")
	for part: String in CARGO:
		_cargo(part)
		_commit(root, part)
	for side: int in [-1, 1]:
		_wheel(root, "WheelLeft" if side < 0 else "WheelRight", Vector3(side * B_WHEEL_X, WHEEL_RADIUS, 0.0), side)
	_torn_straps(CART_TRACE, CART_REIN, -3.64, true)
	_commit(root, "TornStraps")
	return root


## Ucu kıymık kıymık kırık tahta: sağlam ucu from_z, kırığı to_z yakınında.
func _broken_board(x: float, y: float, height: float, from_z: float, to_z: float) -> void:
	var away: float = signf(to_z - from_z)
	for i: int in 4:
		# İki yarının dişleri birbirine oturur.
		var tooth: float = [0.10, -0.06, 0.14, -0.02][i]
		var end_z: float = to_z + tooth
		var strip: float = (height - 0.006) / 4.0
		var at: float = y - height * 0.5 + 0.003 + strip * (i + 0.5)
		_box(&"Wood", Vector3(x, at, (from_z + end_z) * 0.5), Vector3(0.042, strip, absf(end_z - from_z)))
		_box(&"RingLight", Vector3(x, at, end_z - away * 0.012), Vector3(0.043, strip * 0.96, 0.03))


# --- Kütük ---

const LOG_HALF: float = 1.75
const LOG_RADIUS: float = 0.38
const LOG_SIDES: int = 16

## Dolu kütük, uzunluğu Z ekseninde. İki ucunda halkalı kesit, dışında kabuk, budaklar ve yosun.
func _build_log() -> Node3D:
	var root := Node3D.new()
	root.name = "RamLog"
	var stations: Array[float] = [-LOG_HALF, -LOG_HALF + 0.05, -1.2, -0.5, 0.35, 0.8, LOG_HALF - 0.05, LOG_HALF]
	var rings: Array[PackedVector3Array] = []
	for k: int in stations.size():
		var is_end: bool = k == 0 or k == stations.size() - 1
		var ring := PackedVector3Array()
		for i: int in LOG_SIDES:
			var angle: float = TAU * i / LOG_SIDES
			# Kabuk olukları: bir çıkık, bir girik.
			var radius: float = LOG_RADIUS * (1.0 if i % 2 == 0 else 0.93) * (0.93 if is_end else 1.0) + _jitter(0.010)
			ring.append(Vector3(cos(angle) * radius, sin(angle) * radius, stations[k]))
		rings.append(ring)
	for k: int in rings.size() - 1:
		for i: int in LOG_SIDES:
			var n: int = (i + 1) % LOG_SIDES
			# Kabuk şerit şerittir: renk kütük boyunca aynı, arada bir soyulmuş yer.
			var bark: StringName = [&"Bark", &"BarkDark", &"Bark", &"BarkDark", &"BarkLight", &"BarkDark", &"Bark"][i % 7]
			if (i * 5 + k * 7) % 23 == 0:
				bark = &"BarkLight"
			elif (i == 3 and k in [1, 2, 3, 5]) or (i == 4 and k in [2, 3]):
				bark = &"Moss"
			var center := Vector3(0.0, 0.0, (stations[k] + stations[k + 1]) * 0.5)
			_triangle(bark, rings[k][i], rings[k][n], rings[k + 1][n], center)
			_triangle(bark, rings[k][i], rings[k + 1][n], rings[k + 1][i], center)
	for end: int in [-1, 1]:
		_log_section(end)
	for knot: Array in [[0.5, -0.9, 0.16], [2.5, 0.35, 0.12], [3.9, -0.3, 0.14], [5.3, 1.05, 0.18]]:
		var ray := Vector3(cos(knot[0]), sin(knot[0]), 0.0)
		var from: Vector3 = ray * (LOG_RADIUS - 0.06) + Vector3(0.0, 0.0, knot[1])
		var to: Vector3 = ray * (LOG_RADIUS + knot[2] * 0.5) + Vector3(0.0, 0.0, knot[1] + 0.05)
		_cone(&"BarkDark", from, to, 0.105, 0.065, 8)
		_cone(&"RingLight", to, to + from.direction_to(to) * 0.008, 0.052, 0.050, 8)
	# Askı halatları (iki sarım) ve gergi halatı (SwingingLog.HANG_TIE, TAIL_TIE).
	for z: float in [-1.22, 1.22]:
		_rope_wrap(Vector3(0.0, 0.0, z), Vector3.BACK, LOG_RADIUS + 0.02, Vector3.UP)
	_rope_wrap(Vector3(0.0, 0.0, 1.55), Vector3.BACK, LOG_RADIUS + 0.01, Vector3.DOWN)
	_commit(root, "Log")
	return root


## Üç tur sarılmış halat ve düğümü. knot: düğümün olduğu yan.
func _rope_wrap(at: Vector3, axis: Vector3, radius: float, knot: Vector3) -> void:
	const TURN_SIDES: int = 12
	var side: Vector3 = axis.cross(knot).normalized()
	for turn: int in 3:
		var center: Vector3 = at + axis * (turn - 1) * 0.075
		for i: int in TURN_SIDES:
			var a: Vector3 = knot.rotated(axis, TAU * i / TURN_SIDES) * radius
			var b: Vector3 = knot.rotated(axis, TAU * (i + 1.08) / TURN_SIDES) * radius
			_tube(&"Rope", center + a, center + b, 0.04, 6)
	# Düğüm: iki kat sarılı topak ve kısa artık uç.
	var bulge: Vector3 = at + knot * (radius + 0.03)
	_cone(&"Rope", bulge - side * 0.11, bulge, 0.045, 0.08, 7)
	_cone(&"Rope", bulge, bulge + side * 0.11, 0.08, 0.045, 7)
	_tube(&"Rope", bulge + side * 0.09, bulge + side * 0.24 + axis * 0.09 + Vector3.DOWN * 0.1, 0.028, 6)


# --- Kütüğün asıldığı dal ---

## Gövdeden yarı boyda çıkıp yükselen kalın çam dalı. Sıfır noktası iki düğümün ortası, gövde +Z'de.
func _build_trap_branch() -> Node3D:
	var root := Node3D.new()
	root.name = "TrapBranch"
	var points: Array[Vector3] = [Vector3(0.0, -2.75, 4.2), Vector3(-0.07, -1.75, 3.35), Vector3(0.06, -0.75, 2.2), Vector3(0.0, -0.1, 1.0), Vector3(0.0, 0.0, 0.45), Vector3(0.0, 0.0, -0.45), Vector3(0.08, 0.12, -1.2), Vector3(-0.06, 0.5, -1.95)]
	var radii: Array[float] = [0.27, 0.23, 0.205, 0.185, 0.175, 0.16, 0.12, 0.05]
	for i: int in points.size() - 1:
		_cone(&"PineBark" if i % 2 == 0 else &"PineBarkDark", points[i], points[i + 1], radii[i], radii[i + 1], 8)
	# Yan dallar: kökü, ucu.
	for twig: Array in [[2, Vector3(1.0, -0.2, 1.75)], [3, Vector3(-0.95, 0.45, 0.75)], [6, Vector3(0.85, 0.4, -1.75)], [6, Vector3(-0.75, 0.1, -1.65)]]:
		_cone(&"PineBarkDark", points[twig[0]], twig[1], 0.07, 0.03, 6)
		_needles(twig[1], points[twig[0]].direction_to(twig[1]), 0.42)
	_needles(points[-1], points[-2].direction_to(points[-1]), 0.5)
	for z: float in [-0.45, 0.45]:
		_rope_wrap(Vector3(0.0, 0.0, z), Vector3.BACK, 0.19, Vector3.DOWN)
	_commit(root, "Branch")
	return root


## Çam iğnesi öbeği: üst üste iki basık koni.
func _needles(at: Vector3, along: Vector3, size: float) -> void:
	for step: int in 2:
		var base: Vector3 = at + along * size * (step * 0.7 - 0.6)
		_cone(&"PineNeedle", base, base + along * size * 1.1, size * (0.8 - step * 0.25), 0.02, 7)


## Kesit: iç içe yaş halkaları, dışa hafif bombeli.
func _log_section(end: int) -> void:
	var radii: Array[float] = [0.352, 0.315, 0.285, 0.235, 0.210, 0.150, 0.125, 0.060, 0.0]
	for k: int in radii.size() - 1:
		var color: StringName = &"BarkLight" if k == 0 else (&"RingLight" if k % 2 == 1 else &"RingDark")
		for i: int in LOG_SIDES:
			var a := Vector2.from_angle(TAU * i / LOG_SIDES)
			var b := Vector2.from_angle(TAU * (i + 1) / LOG_SIDES)
			var out: float = end * (LOG_HALF + 0.012 * (1.0 - radii[k] / 0.352))
			var into: float = end * (LOG_HALF + 0.012 * (1.0 - radii[k + 1] / 0.352))
			var inside := Vector3(0.0, 0.0, end * (LOG_HALF - 1.0))
			_triangle(color, Vector3(a.x * radii[k], a.y * radii[k], out), Vector3(b.x * radii[k], b.y * radii[k], out), Vector3(b.x * radii[k + 1], b.y * radii[k + 1], into), inside)
			_triangle(color, Vector3(a.x * radii[k], a.y * radii[k], out), Vector3(b.x * radii[k + 1], b.y * radii[k + 1], into), Vector3(a.x * radii[k + 1], a.y * radii[k + 1], into), inside)


# --- Ortak parçalar ---

## İki ok: arabanın altından atın omzuna uzanır. from_z arabada, to_z atın önünde.
## stop_at 0 değilse sadece ilk parça (kırık ok: gövdede kalan).
func _shafts(from_z: float, to_z: float, from_x: float, stop_at: int = 0) -> void:
	for side: int in [-1, 1]:
		var points: Array[Vector3] = _shaft_points(side, from_z, to_z, from_x)
		_cone(&"Wood", points[0], points[1], SHAFT_RADII[0], SHAFT_RADII[1], 7)
		if stop_at != 0:
			_splinters(points[1], points[0].direction_to(points[1]), SHAFT_RADII[1])
			continue
		_shaft_front(points)
	# Okları birbirine bağlayan, koşum kayışlarının takıldığı ara tahta.
	_box(&"WoodDark", Vector3(0.0, 0.86, from_z - 0.20), Vector3(from_x * 2.0 + 0.16, 0.09, 0.09))
	for side: int in [-1, 1]:
		_box(&"Iron", Vector3(side * 0.40, 0.86, from_z - 0.255), Vector3(0.05, 0.06, 0.04))


const SHAFT_RADII: Array[float] = [0.052, 0.050, 0.044, 0.036]

func _shaft_points(side: int, from_z: float, to_z: float, from_x: float) -> Array[Vector3]:
	return [Vector3(side * from_x, 0.80, from_z + 0.35), Vector3(side * 0.50, 0.92, from_z - 0.75), Vector3(side * 0.41, 1.12, to_z + 0.95), Vector3(side * 0.43, 1.14, to_z)]


func _shaft_front(points: Array[Vector3]) -> void:
	for i: int in [1, 2]:
		_cone(&"Wood", points[i], points[i + 1], SHAFT_RADII[i], SHAFT_RADII[i + 1], 7)
	_cone(&"Iron", points[3] + Vector3(0.0, 0.0, 0.10), points[3] - Vector3(0.0, 0.0, 0.015), 0.045, 0.040, 7)


## Yük arabasının kırılan okunun ön parçası.
func _shaft_end(side: int) -> void:
	var points: Array[Vector3] = _shaft_points(side, -B_HALF_LENGTH + 0.1, -4.45, 0.60)
	_shaft_front(points)
	_splinters(points[1], points[2].direction_to(points[1]), SHAFT_RADII[1])


## Kırık uçtaki açık renkli kıymıklar.
func _splinters(at: Vector3, along: Vector3, radius: float) -> void:
	for i: int in 4:
		var around: Vector3 = (Basis(along, TAU * i / 4.0) * Vector3.UP.slide(along).normalized()) * radius * 0.5
		_cone(&"RingLight", at + around - along * 0.03, at + around * 0.8 + along * [0.14, 0.07, 0.11, 0.05][i], radius * 0.45, 0.004, 4)


## Kopan koşumdan arabada kalanlar: ok halkaları, yere sarkan çekme kayışları ve dizginler.
## on_ground: enkazda oklar yerde olduğu için sadece yerdeki kayışlar.
func _torn_straps(trace: Vector3, rein: Array[Vector3], loop_z: float, on_ground: bool = false) -> void:
	for side: int in [-1, 1]:
		var mirror := Vector3(side, 1.0, 1.0)
		if on_ground:
			var coil: Array[Vector3] = []
			for i: int in 7:
				coil.append(Vector3(side * 0.55 + sin(i * 1.3) * 0.28, 0.015, trace.z - 1.2 - i * 0.24 + cos(i * 1.7) * 0.10))
			_line(coil, 0.034)
			continue
		_line([trace * mirror, trace * mirror + Vector3(side * 0.02, -0.55, -0.16), Vector3(side * 0.38, 0.02, trace.z - 0.36), Vector3(side * 0.18, 0.02, trace.z - 0.95), Vector3(side * 0.30, 0.02, trace.z - 1.35)], 0.034)
		var hanging: Array[Vector3] = []
		for point: Vector3 in rein:
			hanging.append(point * mirror)
		_line(hanging, 0.022)
		_shaft_loop(side, loop_z)
		_line([Vector3(side * 0.42, 1.06, loop_z), Vector3(side * 0.43, 0.70, loop_z + 0.03), Vector3(side * 0.40, 0.42, loop_z - 0.02)], 0.045)


## Okun geçtiği deri halka.
func _shaft_loop(side: int, z: float) -> void:
	for i: int in 8:
		var a: float = TAU * i / 8.0
		var b: float = TAU * (i + 1) / 8.0
		var center := Vector3(side * 0.42, 1.125, z)
		_flat(&"Leather", center + Vector3(cos(a), sin(a), 0.0) * 0.062, center + Vector3(cos(b), sin(b), 0.0) * 0.062, 0.06, 0.016)


func _line(points: Array[Vector3], width: float) -> void:
	for i: int in points.size() - 1:
		_flat(&"Leather", points[i], points[i + 1], width, 0.012)


## Parmaklı tekerlek. side: arabanın hangi yanında, poyranın çıkıntısı dışa bakar.
func _wheel(root: Node3D, wheel_name: String, at: Vector3, side: int) -> void:
	var tire: float = WHEEL_RADIUS
	var outer: float = WHEEL_RADIUS - 0.018
	var inner: float = WHEEL_RADIUS - 0.095
	for i: int in RIM_SEGMENTS:
		var a: float = TAU * i / RIM_SEGMENTS
		var b: float = TAU * (i + 1) / RIM_SEGMENTS
		# İspitin her parçası üç segment, tonu değişir.
		@warning_ignore("integer_division")
		_arc(&"Wood" if (i / 4) % 2 == 0 else &"WoodLight", a, b, inner, outer, 0.042)
		_arc(&"Iron", a, b, outer, tire, 0.046)
	for i: int in SPOKES:
		var turn := Basis(Vector3.RIGHT, TAU * (i + 0.5) / SPOKES)
		_cone(&"Wood" if i % 2 == 0 else &"WoodLight", turn * Vector3(0.0, 0.09, 0.0), turn * Vector3(0.0, inner + 0.01, 0.0), 0.032, 0.024, 5)
	_tube(&"WoodDark", Vector3(-0.10, 0.0, 0.0), Vector3(0.10, 0.0, 0.0), 0.115, 12)
	_cone(&"WoodDark", Vector3(side * 0.10, 0.0, 0.0), Vector3(side * 0.17, 0.0, 0.0), 0.095, 0.070, 12)
	_tube(&"Iron", Vector3(side * 0.085, 0.0, 0.0), Vector3(side * 0.112, 0.0, 0.0), 0.122, 12)
	_tube(&"Iron", Vector3(side * 0.165, 0.0, 0.0), Vector3(side * 0.185, 0.0, 0.0), 0.045, 8)
	_commit(root, wheel_name).position = at


func _arc(material: StringName, a: float, b: float, inner: float, outer: float, half_width: float) -> void:
	var near := PackedVector3Array()
	var far := PackedVector3Array()
	for corner: Array in [[a, inner], [a, outer], [b, outer], [b, inner]]:
		var y: float = cos(corner[0]) * corner[1]
		var z: float = sin(corner[0]) * corner[1]
		near.append(Vector3(-half_width, y, z))
		far.append(Vector3(half_width, y, z))
	_prism(material, near, far)


## Zemin: arabanın boyunca uzanan tahtalar.
func _planks_z(y: float, from_z: float, to_z: float, half_width: float, count: int) -> void:
	var width: float = half_width * 2.0 / count
	for i: int in count:
		_box(_plank_color(), Vector3(-half_width + width * (i + 0.5), y + _jitter(0.004), (from_z + to_z) * 0.5), Vector3(width - 0.012, 0.05, to_z - from_z + _jitter(0.05)))


## Yan duvar: yatay tahtalar.
func _planks_wall(x: float, from_y: float, to_y: float, from_z: float, to_z: float, count: int) -> void:
	var height: float = (to_y - from_y) / count
	for i: int in count:
		_box(_plank_color(), Vector3(x + _jitter(0.006), from_y + height * (i + 0.5), (from_z + to_z) * 0.5), Vector3(0.042, height - 0.006, to_z - from_z))


func _plank_color() -> StringName:
	return [&"Wood", &"Wood", &"WoodLight", &"WoodDark"][_random.randi() % 4] if _random.randf() < 0.75 else &"WoodLight"


func _jitter(size: float) -> float:
	return _random.randf_range(-size, size)


## Köşeleri kırık, halatla bağlı denk.
func _bundle(material: StringName, at: Transform3D, size: Vector3) -> void:
	var rings: Array[PackedVector3Array] = []
	for level: Array in [[-0.5, 0.86], [-0.36, 1.0], [0.30, 0.99], [0.5, 0.80]]:
		rings.append(_rounded_ring(at, size, level[0], level[1]))
	for i: int in 3:
		_prism(material, rings[i], rings[i + 1])
	for z: float in [-0.27, 0.27]:
		_strap(at, size, z, false)
	_strap(at, size, 0.0, true)


func _rounded_ring(at: Transform3D, size: Vector3, level: float, spread: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for corner: Vector2 in [Vector2(-0.5, -0.36), Vector2(-0.36, -0.5), Vector2(0.36, -0.5), Vector2(0.5, -0.36), Vector2(0.5, 0.36), Vector2(0.36, 0.5), Vector2(-0.36, 0.5), Vector2(-0.5, 0.36)]:
		out.append(at * Vector3(corner.x * size.x * spread, level * size.y, corner.y * size.z * spread))
	return out


## Dengi saran halat.
func _strap(at: Transform3D, size: Vector3, offset: float, along: bool) -> void:
	var half: float = (size.z if along else size.x) * 0.5
	var line: Array[Vector2] = [Vector2(-half - 0.012, -0.30), Vector2(-half - 0.012, 0.30), Vector2(-half * 0.80, 0.515), Vector2(half * 0.80, 0.515), Vector2(half + 0.012, 0.30), Vector2(half + 0.012, -0.30)]
	for i: int in line.size() - 1:
		var a := Vector3(offset * size.x if along else line[i].x, line[i].y * size.y, line[i].x if along else offset * size.z)
		var b := Vector3(offset * size.x if along else line[i + 1].x, line[i + 1].y * size.y, line[i + 1].x if along else offset * size.z)
		_tube(&"Rope", at * a, at * b, 0.018, 5)


## Dolu çuval: altı yayvan, ağzı bağlı.
func _sack(material: StringName, at: Transform3D, size: Vector3) -> void:
	var rings: Array[PackedVector3Array] = []
	for level: Array in [[-0.5, 0.72], [-0.32, 1.0], [0.05, 0.96], [0.34, 0.70], [0.50, 0.22]]:
		var ring := PackedVector3Array()
		for i: int in 9:
			var angle: float = TAU * i / 9.0
			var bump: float = 1.0 + 0.06 * sin(i * 2.4 + level[0] * 7.0)
			ring.append(at * Vector3(cos(angle) * size.x * 0.5 * level[1] * bump, level[0] * size.y, sin(angle) * size.z * 0.5 * level[1] * bump))
		rings.append(ring)
	for i: int in rings.size() - 1:
		_prism(material, rings[i], rings[i + 1])
	_cone(material, at * Vector3(0.0, 0.48 * size.y, 0.0), at * Vector3(0.02, 0.72 * size.y, 0.01), 0.045, 0.085, 7)
	_tube(&"Rope", at * Vector3(0.0, 0.50 * size.y, 0.0), at * Vector3(0.0, 0.56 * size.y, 0.0), 0.062, 7)


## Rulo yapılmış, iki yerinden bağlı kumaş.
func _roll(material: StringName, from: Vector3, to: Vector3, radius: float) -> void:
	_tube(material, from, to, radius, 10)
	_tube(&"WoodDark" if material == &"Canvas" else &"Canvas", from.lerp(to, -0.006), from.lerp(to, 1.006), radius * 0.45, 8)
	for at: float in [0.22, 0.78]:
		_tube(&"Rope", from.lerp(to, at - 0.012), from.lerp(to, at + 0.012), radius + 0.012, 10)


# --- Koşum ---

## Kayışlar atın bekleme pozundaki gövdesinden kesit alınarak biçimlenir, bu yüzden tam oturur.
## Her düğümün adı "Kemik__parça", dönüşümü kemiğin tersidir: BoneAttachment3D'ye doğrudan takılır.
func _build_harness() -> Node3D:
	var root := Node3D.new()
	root.name = "HorseHarness"
	var horse: StageActor = StageActor.create_horse(Color.WHITE)
	get_root().add_child(horse)
	var player := horse.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	player.play(&"Idle")
	player.seek(0.0, true)
	player.pause()
	await process_frame
	await process_frame
	var skeleton := horse.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var points: PackedVector3Array = _skin_points(horse, skeleton)

	# Hamut: boynun dibinde kalın yastık, tahta kulakları ve halkaları.
	var collar := Transform3D(Basis(Vector3.RIGHT, -0.50), Vector3(0.0, 1.42, -0.80))
	var ring: PackedVector3Array = _slice(points, collar, 0.07, 0.35, 0.06)
	_loop(&"Leather", ring, collar.basis.z, 0.075, 0.075)
	_loop(&"WoodDark", _grow(ring, 0.045), collar.basis.z, 0.030, 0.045)
	var top: float = -INF
	for point: Vector3 in ring:
		top = maxf(top, point.y)
	for side: int in [-1, 1]:
		_cone(&"WoodDark", Vector3(side * 0.05, top - 0.02, -0.66), Vector3(side * 0.10, top + 0.17, -0.63), 0.026, 0.018, 6)
		_tube(&"Iron", Vector3(side * 0.315, 1.20, -0.745), Vector3(side * 0.365, 1.20, -0.745), 0.035, 7)
	_commit_bone(root, skeleton, "Torso3", "Collar")

	# Sırt yastığı, kolan ve okların geçtiği halkalar.
	var girth := Transform3D(Basis(), Vector3(0.0, 1.30, -0.14))
	ring = _slice(points, girth, 0.05, 0.36, 0.008)
	_loop(&"Leather", ring, Vector3.BACK, 0.055, 0.022)
	var pad := PackedVector3Array()
	for point: Vector3 in _grow(ring, 0.022):
		if point.y > 1.42:
			pad.append(point)
	_open_strip(&"CanvasRed", pad, Vector3.BACK, 0.30, 0.035)
	_open_strip(&"Leather", _grow_from(pad, Vector3(0.0, 1.3, -0.14), 0.035), Vector3.BACK, 0.10, 0.02)
	for side: int in [-1, 1]:
		_flat(&"Leather", Vector3(side * 0.285, 1.42, -0.14), Vector3(side * 0.41, 1.19, -0.14), 0.06, 0.016)
		_flat(&"Leather", Vector3(side * 0.41, 1.06, -0.14), Vector3(side * 0.20, 1.00, -0.14), 0.045, 0.014)
	_commit_bone(root, skeleton, "Torso2", "Saddle")
	# Halkalar ayrı: koşum kopunca okta kalır.
	for side: int in [-1, 1]:
		_shaft_loop(side, -0.14)
	_commit_bone(root, skeleton, "Torso2", "ShaftLoops")

	# Sağrı kayışı ve sırt boyunca giden kayış.
	var hip := Transform3D(Basis(), Vector3(0.0, 1.35, 0.42))
	var strap := PackedVector3Array()
	for point: Vector3 in _slice(points, hip, 0.05, 0.36, 0.008):
		if point.y > 1.16:
			strap.append(point)
	_open_strip(&"Leather", strap, Vector3.BACK, 0.05, 0.018)
	var rump := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 1.20, 0.40))
	var breech := PackedVector3Array()
	for point: Vector3 in _slice(points, rump, 0.05, 0.75, 0.010):
		if point.z > 0.38:
			breech.append(point)
	_open_strip(&"Leather", breech, Vector3.UP, 0.075, 0.020)
	_commit_bone(root, skeleton, "Torso", "Breeching")

	# Başlık: burunluk, alınlık, yanak kayışları ve gem halkaları.
	var direction: Vector3 = Vector3(0.0, -0.62, -1.0).normalized()
	var facing := Basis.looking_at(direction)
	var nose: PackedVector3Array = _slice(points, Transform3D(facing, Vector3(0.0, 1.86, -1.44)), 0.035, 0.24, 0.007)
	var brow: PackedVector3Array = _slice(points, Transform3D(facing, Vector3(0.0, 2.02, -1.20)), 0.04, 0.30, 0.007)
	_loop(&"Leather", nose, facing.z, 0.030, 0.014)
	_loop(&"Leather", brow, facing.z, 0.030, 0.014)
	for side: int in [-1, 1]:
		var low: Vector3 = _widest(nose, side)
		_flat(&"Leather", low, _widest(brow, side), 0.032, 0.014)
		_tube(&"Iron", low + Vector3(side * 0.004, 0.0, 0.0), low + Vector3(side * 0.022, 0.0, 0.0), 0.032, 8)
	_commit_bone(root, skeleton, "Head", "Bridle")
	horse.queue_free()
	return root


## Modelin o anki pozdaki bütün köşeleri (dünya).
func _skin_points(horse: Node3D, skeleton: Skeleton3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	for node: Node in horse.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		var bones: Array[Transform3D] = []
		for bind: int in part.skin.get_bind_count():
			var bone: int = part.skin.get_bind_bone(bind)
			if bone < 0:
				bone = skeleton.find_bone(part.skin.get_bind_name(bind))
			bones.append(skeleton.global_transform * skeleton.get_bone_global_pose(bone) * part.skin.get_bind_pose(bind))
		for surface: int in part.mesh.get_surface_count():
			var arrays: Array = part.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var skin_bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			@warning_ignore("integer_division")
			var per_vertex: int = skin_bones.size() / vertices.size()
			var posed := PackedVector3Array()
			for i: int in vertices.size():
				var at := Vector3.ZERO
				for k: int in per_vertex:
					at += bones[skin_bones[i * per_vertex + k]] * vertices[i] * weights[i * per_vertex + k]
				posed.append(at)
			# Üçgenlerin kenarları da örneklenir: büyük üçgenlerin ortası kesitte kaybolmasın.
			for i: int in range(0, indices.size(), 3):
				for k: int in 3:
					var a: Vector3 = posed[indices[i + k]]
					var b: Vector3 = posed[indices[i + (k + 1) % 3]]
					for step: int in 8:
						out.append(a.lerp(b, step / 8.0))
	return out


## Düzlemin yakınındaki noktaların dış çizgisi. plane.z düzlemin dikmesi, max_radius bacakları eler.
func _slice(points: PackedVector3Array, plane: Transform3D, thickness: float, max_radius: float, gap: float) -> PackedVector3Array:
	var flat := PackedVector2Array()
	var inverse: Transform3D = plane.affine_inverse()
	for point: Vector3 in points:
		var local: Vector3 = inverse * point
		if absf(local.z) < thickness and Vector2(local.x, local.y).length() < max_radius:
			flat.append(Vector2(local.x, local.y))
	var hull: PackedVector2Array = Geometry2D.convex_hull(flat)
	var out := PackedVector3Array()
	var center := Vector2.ZERO
	for i: int in hull.size() - 1:
		center += hull[i] / (hull.size() - 1)
	# Eşit açılı 20 noktaya indirilir.
	for i: int in 20:
		var ray: Vector2 = Vector2.from_angle(TAU * i / 20.0)
		for k: int in hull.size() - 1:
			var hit: Variant = Geometry2D.segment_intersects_segment(center, center + ray * 3.0, hull[k], hull[k + 1])
			if hit != null:
				var at: Vector2 = (hit as Vector2) + ray * gap
				out.append(plane * Vector3(at.x, at.y, 0.0))
				break
	return out


func _grow(ring: PackedVector3Array, size: float) -> PackedVector3Array:
	var center := Vector3.ZERO
	for point: Vector3 in ring:
		center += point / ring.size()
	return _grow_from(ring, center, size)


func _grow_from(ring: PackedVector3Array, center: Vector3, size: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for point: Vector3 in ring:
		out.append(point + center.direction_to(point) * size)
	return out


func _widest(ring: PackedVector3Array, side: int) -> Vector3:
	var best: Vector3 = ring[0]
	for point: Vector3 in ring:
		if point.x * side > best.x * side:
			best = point
	return best


## Kapalı kayış. axis kayışın eni yönünde, height dışa doğru kalınlık.
func _loop(material: StringName, ring: PackedVector3Array, axis: Vector3, width: float, height: float) -> void:
	var center := Vector3.ZERO
	for point: Vector3 in ring:
		center += point / ring.size()
	for i: int in ring.size():
		_strip_part(material, ring[i], ring[(i + 1) % ring.size()], center, axis, width, height)


## Açık kayış: ring'in ardışık noktaları (en büyük boşluk atlanır).
func _open_strip(material: StringName, ring: PackedVector3Array, axis: Vector3, width: float, height: float) -> void:
	var center := Vector3.ZERO
	for point: Vector3 in ring:
		center += point / ring.size()
	var widest: int = 0
	for i: int in ring.size():
		if ring[i].distance_to(ring[(i + 1) % ring.size()]) > ring[widest].distance_to(ring[(widest + 1) % ring.size()]):
			widest = i
	for i: int in ring.size():
		if i != widest:
			_strip_part(material, ring[i], ring[(i + 1) % ring.size()], center, axis, width, height)


func _strip_part(material: StringName, a: Vector3, b: Vector3, center: Vector3, axis: Vector3, width: float, height: float) -> void:
	var out_a: Vector3 = center.direction_to(a).slide(axis).normalized() * height
	var out_b: Vector3 = center.direction_to(b).slide(axis).normalized() * height
	var half: Vector3 = axis.normalized() * width * 0.5
	_prism(material, PackedVector3Array([a - half, a + half, a + half + out_a, a - half + out_a]), PackedVector3Array([b - half, b + half, b + half + out_b, b - half + out_b]))


## İki nokta arasında yassı kayış.
func _flat(material: StringName, a: Vector3, b: Vector3, width: float, height: float) -> void:
	var along: Vector3 = a.direction_to(b)
	var side: Vector3 = Vector3.BACK if absf(along.z) < 0.7 else Vector3.UP
	side = side.slide(along).normalized()
	_box_at(material, Transform3D(Basis(side, along, side.cross(along)), (a + b) * 0.5), Vector3(width, a.distance_to(b), height))


# --- Geometri ---

func _box(material: StringName, at: Vector3, size: Vector3) -> void:
	_box_at(material, Transform3D(Basis(), at), size)


func _box_at(material: StringName, at: Transform3D, size: Vector3) -> void:
	var h: Vector3 = size * 0.5
	var low := PackedVector3Array()
	var high := PackedVector3Array()
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		low.append(at * Vector3(corner.x * h.x, -h.y, corner.y * h.z))
		high.append(at * Vector3(corner.x * h.x, h.y, corner.y * h.z))
	_prism(material, low, high)


func _tube(material: StringName, from: Vector3, to: Vector3, radius: float, sides: int) -> void:
	_cone(material, from, to, radius, radius, sides)


func _cone(material: StringName, from: Vector3, to: Vector3, from_radius: float, to_radius: float, sides: int) -> void:
	var along: Vector3 = from.direction_to(to)
	var u: Vector3 = along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
	var v: Vector3 = along.cross(u)
	var low := PackedVector3Array()
	var high := PackedVector3Array()
	for i: int in sides:
		var ray: Vector3 = u * cos(TAU * i / sides) + v * sin(TAU * i / sides)
		low.append(from + ray * from_radius)
		high.append(to + ray * to_radius)
	_prism(material, low, high)


## Aynı sayıda köşeli iki dışbükey yüz arasındaki katı. Yüzler düz gölgelenir (low-poly).
func _prism(material: StringName, low: PackedVector3Array, high: PackedVector3Array) -> void:
	var center := Vector3.ZERO
	for i: int in low.size():
		center += (low[i] + high[i]) / (low.size() * 2.0)
	for i: int in range(1, low.size() - 1):
		_triangle(material, low[0], low[i], low[i + 1], center)
		_triangle(material, high[0], high[i], high[i + 1], center)
	for i: int in low.size():
		var k: int = (i + 1) % low.size()
		_triangle(material, low[i], low[k], high[k], center)
		_triangle(material, low[i], high[k], high[i], center)


func _triangle(material: StringName, a: Vector3, b: Vector3, c: Vector3, center: Vector3) -> void:
	# Godot'da ön yüz saat yönündedir.
	var normal: Vector3 = (c - a).cross(b - a)
	if normal.length_squared() < 0.0000000001:
		return
	if normal.dot((a + b + c) / 3.0 - center) < 0.0:
		var swap: Vector3 = b
		b = c
		c = swap
		normal = -normal
	var surface: StringName = &"Metal" if material == &"Iron" else &"Matte"
	if not _tools.has(surface):
		_tools[surface] = SurfaceTool.new()
		_tools[surface].begin(Mesh.PRIMITIVE_TRIANGLES)
	for point: Vector3 in [a, b, c]:
		_tools[surface].set_color(COLORS[material])
		_tools[surface].set_normal(normal.normalized())
		_tools[surface].add_vertex(point)


## Depodaki hazır modeli kendi yüzeylerimize katar. wood: modelin "Wood" malzemesinin rengi.
func _model(scene: PackedScene, at: Transform3D, wood: StringName) -> void:
	var instance: Node3D = scene.instantiate() as Node3D
	for node: Node in instance.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		var to_root: Transform3D = part.transform
		var parent: Node = part.get_parent()
		while parent != null and parent is Node3D:
			to_root = (parent as Node3D).transform * to_root
			parent = parent.get_parent()
		for surface: int in part.mesh.get_surface_count():
			var source: String = part.mesh.surface_get_material(surface).resource_name
			var color: StringName = wood if source == "Wood" else MODEL_COLORS.get(source, wood)
			var arrays: Array = part.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for i: int in range(0, indices.size(), 3):
				var normal: Vector3 = normals[indices[i]] + normals[indices[i + 1]] + normals[indices[i + 2]]
				var a: Vector3 = vertices[indices[i]]
				var inside: Vector3 = (a + vertices[indices[i + 1]] + vertices[indices[i + 2]]) / 3.0 - normal
				_triangle(color, at * to_root * a, at * to_root * vertices[indices[i + 1]], at * to_root * vertices[indices[i + 2]], at * to_root * inside)
	instance.free()


## Biriken yüzeyleri tek mesh yapıp root'a ekler.
func _commit(root: Node3D, part_name: String, to_local := Transform3D.IDENTITY) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	for material: StringName in _tools:
		_tools[material].set_material(_materials[material])
		_tools[material].index()
		_tools[material].commit(mesh)
	_tools.clear()
	var part := MeshInstance3D.new()
	part.name = part_name
	part.mesh = mesh
	part.transform = to_local
	root.add_child(part)
	part.owner = root
	return part


func _commit_bone(root: Node3D, skeleton: Skeleton3D, bone: String, part_name: String) -> void:
	var pose: Transform3D = skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone))
	_commit(root, "%s__%s" % [bone, part_name], pose.affine_inverse())


func _save(root: Node3D, file_name: String) -> void:
	var triangles: int = 0
	for node: Node in root.get_children():
		triangles += (node as MeshInstance3D).mesh.get_faces().size() / 3
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var error: Error = document.append_from_scene(root, state)
	if error == OK:
		error = document.write_to_filesystem(state, OUT_DIR + file_name + ".glb")
	print("%s: %d üçgen, %s" % [file_name, triangles, error_string(error)])
	root.free()
