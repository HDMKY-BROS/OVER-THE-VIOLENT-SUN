extends SceneTree
## bridge_01 haritasını kurar ve doğayla giydirir (issue #54, büyük harita: issue #66).
##
## Yerleşim kaynağı: docs/harita/bridge_01-buyuk-harita-eskizi.md ve .png krokisi.
## Harita yaklaşık 480 x 320 m. X batıdan doğuya, Z kuzeyden (-Z) güneye (+Z) artar.
## Batıda orman ve bölgeler (A-H), ortada Velanthe nehri ve köprü, doğuda dağ eteği (L),
## güvenli bölge (I), kuzeyden güneye boşluksuz dağ sırası ve onu kesen tek geçit (J).
## Kuzey dağda gizli başlangıçlı dik patika (M), zirve (N) ve kuzeydoğu köşede mağara
## çıkıntısı (O) var. Askerlerin tarafına (geçidin doğusu) J dışında hiçbir yoldan
## geçilemez: dağ yüzleri sarp (yükseklik haritası), görünmez duvarla kapalı ve navmesh'te
## dağın üstüne bağlantı yok.
##
## Ağaç, çalı ve kayaları elle değil, kurallı rastgele dağıtır: sabit seed,
## gürültüyle kümeler ve açıklıklar, yollardan/işaretçilerden uzak durma,
## farklı boyut ve açılar. Aynı seed her çalıştırmada aynı haritayı verir.
## Sonra navmesh'i yeniden bake eder, ulaşılamayan adacıkları siler, erişim ve
## "J dışında geçiş yok" testlerini yapar ve sahneyi Godot'nun kendi ResourceSaver'ı ile kaydeder.
##
## Kullanım (proje klasöründe):
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://scripts/tools/bridge_scatter.gd
## Sadece test için (kaydetmeden):  ... --script res://scripts/tools/bridge_scatter.gd -- --dry-run
##
## Script tekrar çalıştırılabilir: kendi ürettiği düğümleri silip baştan kurar.

const MAP_PATH: String = "res://scenes/maps/bridge_01.tscn"
const ANIMAL_SCENE_PATH: String = "res://scenes/creatures/ambient_animal.tscn"
const ANIMAL_SCRIPT_PATH: String = "res://scripts/creatures/ambient_animal.gd"
const SCATTER_SCRIPT: Script = preload("res://scripts/world/scatter_layer.gd")
const TERRAIN_SCRIPT: Script = preload("res://scripts/world/heightmap_terrain.gd")
const SEED: int = 54054

# Oynanabilir alan sınırları (görünmez duvarların yeri).
const WEST_X_MIN: float = -240.0
const EAST_X_MAX: float = 240.0
const Z_LIMIT: float = 160.0
# Velanthe nehri: ortası RIVER_X, kıyılar RIVER_X ± BANK_X. Köprü Z = 0'da.
const RIVER_X: float = 40.0
const BANK_X: float = 8.2
# Kenar kuşağının kalınlığı: bu bantta orman/kaya sıklaşır, duvarı saklar.
const BELT: float = 8.0
# Arka plan (oynanmayan ama kameradan görünen) alanın sınırı.
const BACKDROP: float = 34.0

# --- Doğu dağ sırası ---
# Sarp dağ yüzlerinin taban çizgileri. Kuzey dağ ilk çizginin doğusunda/kuzeyinde,
# güney dağ ikinci çizginin doğusunda/güneyinde. İkisinin arasındaki tek boşluk J geçidi.
# Çizgiler haritanın kuzey ve güney kenarını aşar: dağ sırasında boşluk kalmaz.
const NORTH_FACE: Array[Vector2] = [Vector2(86, -182), Vector2(92, -125), Vector2(98, -70), Vector2(103, -25), Vector2(108, 5), Vector2(124, 21), Vector2(140, 27), Vector2(272, 27)]
const SOUTH_FACE: Array[Vector2] = [Vector2(272, 48), Vector2(150, 48), Vector2(135, 55), Vector2(125, 80), Vector2(120, 110), Vector2(117, 182)]
## Dağ yüzünün tepesi (yüz ~2.6 m içinde bu yüksekliğe çıkar) ve dağın iç kısmının yüksekliği.
const FACE_H: float = 8.0
const PEAK_H: float = 26.0
## Yükseklik haritasının kapladığı alan (1 m aralık). Harita dışına taşar, kenarlar görünmesin.
const HM_MIN := Vector2(80.0, -178.0)
const HM_MAX := Vector2(264.0, 178.0)
## Dağ zemini (HeightMapShape3D) bu yükseklikte düz zeminin altına saklanır.
const UNDER_GROUND: float = -0.1
## Dik tırmanış patikası (M): gizli başlangıç (sahte girinti gibi görünür, sonra döner),
## zikzak ve zirve. Her nokta (x, z, yükseklik). Eğim en fazla ~15 derece.
const CLIMB_PATH: Array[Vector3] = [Vector3(84, -127, 0.05), Vector3(99, -127, 0.05), Vector3(106, -138, 1.6),
		Vector3(124, -146, 6.0), Vector3(118, -128, 9.5), Vector3(140, -118, 14.0), Vector3(136, -104, 16.8),
		Vector3(158, -106, 21.0), Vector3(165, -94, 24.4), Vector3(178, -95, 27.8)]
const CLIMB_HW: float = 2.3
## Zirveden mağara çıkıntısına kısa, dar iniş. Zirvenin en dar çıkışı ve iki yanı kayalı
## (issue #68): ilk bakışta öne çıkmaz, oyuncu onu kayaların arasındaki bir aralık sanar.
const DESCENT_PATH: Array[Vector3] = [Vector3(189.4, -100.4, 27.8), Vector3(200, -112, 25.2), Vector3(210, -126, 22.2), Vector3(217.6, -134.6, 20.0)]
const DESCENT_HW: float = 1.4
## İnişin issue #68 öncesi yarı genişliği. Sadece dağ süsünün rastgele dizisi için tutulur
## (bkz. _nearest_feature'ın v1 seçeneği); yolun kendisi DESCENT_HW kadar geniştir.
const DESCENT_HW_V1: float = 2.0
## Dağ eteğindeki sahte girintiler (L): [yüzdeki z, içeri derinlik, z sapması]. Çıkmaz.
const FALSE_RECESSES: Array[Vector3] = [Vector3(-152, 5, 2), Vector3(-98, 7, -3), Vector3(-62, 6, 2), Vector3(-28, 8, -2)]
const RECESS_HW: float = 1.8
## Zirve (N) ve mağara çıkıntısı (O): düz platformlar.
const SUMMIT_POS := Vector2(185, -95)
const SUMMIT_H: float = 27.8
const SUMMIT_R: float = 7.0
const CAVE_LEDGE_POS := Vector2(222, -140)
const CAVE_LEDGE_H: float = 20.0
const CAVE_LEDGE_R: float = 7.5
## Çıkıntının arkasında (kuzeydoğu köşe) yükselen kaya; mağara ağzı bunun yüzünde.
const CAVE_ROCK_POS := Vector2(236, -152)
## Çıkıntının güneybatısı alçalır: çıkıntı boşluğa bakan bir uç olur.
const CAVE_DROP_POS := Vector2(212, -126)
## Mağara ağzındaki yarığın derinliği (m). Yarık kaya yüzüne açılır, içi karanlık; içerisi sonra yapılacak.
const CAVE_CLEFT_DEPTH: float = 5.5
## Zirveden açılan kollar (issue #68): [ad, patika noktaları (x, z, yükseklik), yarı genişlik,
## sondaki düzlüğün merkezi, yarıçapı, yüksekliği]. Patika düzlüğün ortasında biter.
## Hiçbiri dağdan aşağı inmez: yükseklikleri zirveye yakın kalır, düzlüklerin kenarı duvarla kapalı.
const SUMMIT_SPURS: Array = [
	# Manzara çıkıntısı (güneybatı): nehri, köprüyü ve vadiyi gören, boşluğa uzanan balkon.
	["Overlook", [Vector3(182.6, -89.5, 27.8), Vector3(180.5, -84.5, 27.6)], 2.0, Vector2(178, -78), 3.6, 27.5],
	# Küçük düzlük (kuzey): kayalarla çevrili, ortasında bir LootSpot.
	["LootFlat", [Vector3(182.4, -100.4, 27.8), Vector3(179.5, -106.5, 27.5)], 1.6, Vector2(177, -112), 3.4, 27.3],
	# Sahte patika (doğu): gerçek bir yol gibi kıvrılır, uçurumun kenarında biter.
	["FalseTrail", [Vector3(190.8, -93.5, 27.8), Vector3(198, -90, 27.2), Vector3(205, -91.5, 26.8), Vector3(211, -88, 26.4)], 1.6, Vector2(213.2, -87.2), 1.8, 26.3],
]
## Kolların ucunun ötesinde yamaç çöker: [merkez, derinlik, iç yarıçap, dış yarıçap]. Uç boşluğa bakar.
const SPUR_DROPS: Array = [[Vector2(173, -66), 11.0, 5.0, 15.0], [Vector2(222, -85), 12.0, 4.0, 13.0]]
## Goblin mevzisi (K): geçidin hemen üstünde, dağın yamacında küçük bir düzlük. Oyuncu çıkamaz.
const OUTPOST_POS := Vector2(148, 13)
const OUTPOST_H: float = 15.0
const OUTPOST_R: float = 5.0
## Geçitte kayaların düşeceği yer ve oyuncuyu durduracak alan (sadece işaret noktası).
const ROCKFALL_POS := Vector2(150, 37.5)
## Geçit ağzı (geçit x≈140'ta daralır): güvenli bölge ve PlayerBlockZone aynı hizada,
## kaya hattının hemen batısında. Toplanma noktası kaya hattının doğusunda, geçidin içinde.
const PLAYER_BLOCK_POS := Vector2(142, 37.5)
const SAFE_ZONE_POS := Vector2(142, 37.5)
const RALLY_POS := Vector2(176, 37.5)
## Geçit önü meydanı (I): köprü ile geçit arasındaki açık alan.
const MEADOW_POS := Vector2(100, 22)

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

# --- Yollar. Her biri [yarı genişlik, noktalar]. Noktalar Catmull-Rom ile yumuşatılır. ---
const ROAD_HW: float = 3.0
const PATH_HW: float = 1.55
const PATHS: Array = [
	# Kral Yolu, batı: harita kenarından kervana (A), yanık ormandan (B) köprüye.
	[ROAD_HW, [Vector2(-246, 118), Vector2(-205, 111), Vector2(-170, 95), Vector2(-140, 80), Vector2(-107, 63), Vector2(-70, 43), Vector2(-35, 22), Vector2(-10, 7), Vector2(12, 2), Vector2(31, 0)]],
	# Kral Yolu, doğu: köprüden güvenli bölgeye (I), geçitten (J) harita dışına.
	[ROAD_HW, [Vector2(49, 0), Vector2(60, 1), Vector2(72, 8), Vector2(88, 17), Vector2(106, 27), Vector2(124, 34), Vector2(140, 37), Vector2(190, 37.5), Vector2(246, 37.5)]],
	# Kervan (A) -> çiftlik (C)
	[PATH_HW, [Vector2(-178, 104), Vector2(-200, 80), Vector2(-214, 45), Vector2(-208, 10), Vector2(-200, -8)]],
	# Çiftlik (C) -> goblin kampı (H)
	[PATH_HW, [Vector2(-200, -8), Vector2(-190, -45), Vector2(-172, -82), Vector2(-145, -108), Vector2(-112, -120)]],
	# Goblin kampı (H) -> değirmen (E)
	[PATH_HW, [Vector2(-112, -120), Vector2(-80, -128), Vector2(-50, -123), Vector2(-20, -113), Vector2(6, -110), Vector2(24, -108)]],
	# Değirmen (E) -> savaş alanı (D)
	[PATH_HW, [Vector2(6, -110), Vector2(-6, -88), Vector2(-22, -62), Vector2(-38, -34), Vector2(-52, -12)]],
	# Savaş alanı (D) -> Kral Yolu
	[PATH_HW, [Vector2(-52, -12), Vector2(-36, -2), Vector2(-22, 13)]],
	# Çiftlik (C) -> savaş alanı (D)
	[PATH_HW, [Vector2(-200, -8), Vector2(-168, -36), Vector2(-124, -42), Vector2(-86, -36), Vector2(-62, -18), Vector2(-52, -12)]],
	# Goblin kampı (H) -> yanık orman (B) -> Kral Yolu: baskın yönü
	[PATH_HW, [Vector2(-145, -108), Vector2(-138, -62), Vector2(-128, -12), Vector2(-120, 30), Vector2(-110, 65)]],
	# Han/köprü başı (F) -> iskele (G)
	[PATH_HW, [Vector2(-2, 8), Vector2(6, 38), Vector2(13, 72), Vector2(20, 104), Vector2(25, 128)]],
	# Kervan (A) -> güney döngüsü -> iskele (G)
	[PATH_HW, [Vector2(-150, 84), Vector2(-142, 118), Vector2(-110, 138), Vector2(-55, 146), Vector2(-5, 140), Vector2(22, 130)]],
	# Kervandan güneye çıkmaz yol
	[PATH_HW, [Vector2(-208, 112), Vector2(-214, 138), Vector2(-220, 158)]],
	# Dağ eteği (L): kuzeye, bir sahte girintide biten yol. Gizli başlangıcı göstermez.
	[PATH_HW, [Vector2(70, 6), Vector2(68, -30), Vector2(74, -70), Vector2(85, -97)]],
	# Doğu kıyısı, güney: dağın eteğinde biten çıkmaz yol
	[PATH_HW, [Vector2(66, 10), Vector2(68, 48), Vector2(78, 88), Vector2(92, 125)]],
]

# --- Açıklıklar: [merkez, yarıçap] ---
const CLEARINGS: Array = [
	[Vector2(-182, 102), 16.0],  # A kervan
	[Vector2(-200, -8), 17.0],   # C çiftlik
	[Vector2(-55, -10), 13.0],   # D eski savaş alanı
	[Vector2(16, -110), 11.0],   # E değirmen
	[Vector2(2, 12), 12.0],      # F han + köprü başı
	[Vector2(24, 132), 9.0],     # G balıkçı iskelesi
	[Vector2(-110, -122), 13.0], # H goblin kampı
	[Vector2(-110, 52), 7.0],    # B yanık orman içi
	[Vector2(-226, -132), 8.0],  # geyik çayırları
	[Vector2(-160, -146), 7.0],
	[Vector2(-30, -148), 8.0],
	[Vector2(-82, 12), 7.0],
	[Vector2(-130, 136), 8.0],
	[Vector2(-42, 62), 6.0],
	[Vector2(-150, 80), 5.0],    # kraterler
	[Vector2(-75, 55), 5.0],
	[Vector2(-120, -55), 5.0],
	[Vector2(0, -35), 5.0],
	[Vector2(-30, 100), 5.0],
	[Vector2(100, 22), 14.0],    # I güvenli bölge
	[Vector2(75, -80), 6.0],     # L krater
	[Vector2(70, -40), 6.0],     # L çayır
	[Vector2(98, 95), 6.0],      # doğu krater
	[Vector2(95, 115), 8.0],     # doğu çayırı
]

## Yanık orman (B): bu elips içinde ağaçlar kuru/yanık, çalı seyrek.
const BURNED_CENTER := Vector2(-110, 60)
const BURNED_RADII := Vector2(55, 40)

# --- İşaret noktaları ---
## Kahraman başlangıcı: kervanın ortası, Kral Yolu üstünde.
const PLAYER_START := Vector2(-186, 102)
## HordeSpawner'ın kullandığı 3 krater (başlangıca yakın, A-B arası).
const SPAWN_POINTS: Array[Vector2] = [Vector2(-150, 80), Vector2(-75, 55), Vector2(-120, -55)]
## Diğer yanık kraterler (ileride güneş yaratığı spawn'u, issue listesi 12).
const CRATERS: Array[Vector2] = [Vector2(0, -35), Vector2(-30, 100), Vector2(75, -80), Vector2(98, 95)]
const MONUMENT_POS := Vector2(8, -9)
## Kervan arabaları: Kral Yolu üstündeki x ve yolun hangi yanında (+1/-1). İlki devrik.
const CARAVAN_CARTS: Array[Vector2] = [Vector2(-212, 1), Vector2(-198, -1), Vector2(-176, 1), Vector2(-163, -1), Vector2(-150, 1)]
const ANIMAL_SPOTS: Array[Vector2] = [Vector2(-226, -132), Vector2(-160, -146), Vector2(-30, -148), Vector2(-82, 12), Vector2(-130, 136), Vector2(-42, 62), Vector2(95, 115), Vector2(70, -40)]
## Bölge merkezleri (krokideki harfler): [ad, konum, açıklama].
const REGIONS: Array = [
	["A_Kervan", Vector2(-182, 102), "Kral Yolu'nda dizilmiş arabalar, baskın burada başlar"],
	["B_YanikOrman", Vector2(-110, 60), "Kraterler, kül, kuru ağaçlar"],
	["C_Ciftlik", Vector2(-200, -8), "Terk edilmiş çiftlik"],
	["D_SavasAlani", Vector2(-55, -10), "Eski savaş alanı, kemikler"],
	["E_Degirmen", Vector2(16, -110), "Nehir kıyısında değirmen"],
	["F_HanKopruBasi", Vector2(2, 12), "Yol hanı, kırık savaş anıtı, köprü başı"],
	["G_Iskele", Vector2(24, 132), "Balıkçı iskelesi"],
	["H_GoblinKampi", Vector2(-110, -122), "Goblin baskın kampı / kurt inleri"],
	["I_GuvenliBolge", MEADOW_POS, "Köprünün karşısı, askerlerin barikatı"],
	["J_DagGecidi", Vector2(190, 37.5), "Dağ sırasını kesen tek geçit; askerlerin tarafına tek yol"],
	["K_GoblinMevzisi", OUTPOST_POS, "Geçidin üstü, kuzey dağın yamacı (oyuncu çıkamaz)"],
	["L_DagEtegi", Vector2(78, -60), "Sarp kaya yüzü ve sahte girintiler"],
	["M_DikPatika", Vector2(99, -127), "Gizli başlangıç; zikzakla zirveye çıkar"],
	["N_Zirve", SUMMIT_POS, "Manzara noktası; kuzeydoğuda aşağıda mağara görünür"],
	["O_Magara", CAVE_LEDGE_POS, "Kuzeydoğu köşede, yoldan görünmeyen çıkıntıda mağara ağzı"],
]
## Saklanan sivil grupları: [bölge, konum, kişi sayısı]. Toplam 20.
const CIVILIAN_SPOTS: Array = [
	["A", Vector2(-176, 94), 6], ["C", Vector2(-190, -22), 4], ["E", Vector2(10, -100), 3],
	["G", Vector2(15, 125), 3], ["D", Vector2(-56, -24), 2], ["B", Vector2(-116, 42), 2],
]
## Loot / inceleme noktaları: [bölge, konum]. Dağdakiler en yakın patika/platforma çekilir.
const LOOT_SPOTS: Array = [
	["A", Vector2(-200, 125)], ["A", Vector2(-215, 135)], ["A", Vector2(-150, 106)], ["A", Vector2(-196, 94)], ["A", Vector2(-160, 92)],
	["B", Vector2(-140, 12)], ["B", Vector2(-90, 78)], ["B", Vector2(-120, 92)],
	["C", Vector2(-225, -70)], ["C", Vector2(-200, -45)], ["C", Vector2(-212, -20)], ["C", Vector2(-186, 4)],
	["D", Vector2(-70, -25)], ["D", Vector2(-60, 2)], ["D", Vector2(-40, -12)],
	["E", Vector2(20, -118)], ["E", Vector2(4, -122)],
	["F", Vector2(-5, 3)], ["F", Vector2(-15, 22)], ["F", Vector2(14, 18)],
	["G", Vector2(15, 140)], ["G", Vector2(30, 122)],
	["H", Vector2(-100, -140)], ["H", Vector2(-112, -132)], ["H", Vector2(-125, -118)],
	["W", Vector2(-100, -80)], ["W", Vector2(-40, -80)], ["W", Vector2(-90, 140)], ["W", Vector2(15, 100)], ["W", Vector2(-150, 30)], ["W", Vector2(-230, 60)],
	["I", Vector2(92, 32)], ["I", Vector2(108, 12)],
	["L", Vector2(78, -110)], ["L", Vector2(95, 60)], ["L", Vector2(65, 130)], ["L", Vector2(105, 120)],
	["L", Vector2(92, -151)], ["L", Vector2(100, -100)], ["L", Vector2(103, -61)],
	["M", Vector2(123, -144)], ["M", Vector2(139, -117)], ["M", Vector2(157, -105)],
	["N", Vector2(184, -91)], ["N", Vector2(188, -98)], ["N", Vector2(177, -112)],
	["O", Vector2(204, -117)], ["O", Vector2(220, -136)], ["O", Vector2(225, -142)],
]

var _rng := RandomNumberGenerator.new()
## Zirve ve mağara süsleri kendi rastgele dizisini kullanır (issue #68): _rng'den sayı
## çekmezler, böylece haritanın geri kalanı (orman, kayalar) birebir aynı kalır.
var _decor_rng := RandomNumberGenerator.new()
var _noise_tree := FastNoiseLite.new()
var _noise_bush := FastNoiseLite.new()
var _noise_edge := FastNoiseLite.new()
var _noise_mtn := FastNoiseLite.new()     # dağ gövdesinin büyük dalgaları
var _noise_jag := FastNoiseLite.new()     # dağ yüzeyinin pürüzü (sarp, yürünemez)

var _root: Node3D
var _path_samples: Array[Vector3] = []   # x, z, yarı genişlik
var _path_grid: Dictionary = {}
var _occ_grid: Dictionary = {}           # çarpışmalı nesneler (x, z, yarıçap)
var _bush_grid: Dictionary = {}
## "model_yolu|katman" -> { path, transforms: Array[Transform3D], ... }
var _layers: Dictionary = {}
var _aabb_cache: Dictionary = {}
var _dry_run: bool = false
## İşaret noktalarının ızgarası (doğa bunların çevresini boş bırakır).
var _marker_grid: Dictionary = {}
## Dağ patikaları: her parça [a: Vector2, b: Vector2, ha, hb, yarı genişlik]. Izgarada aranır.
var _feat_segs: Array = []
var _feat_grid: Dictionary = {}
## Yumuşatılmış dağ patikaları (duvar ve test için): [noktalar: Array[Vector3], yarı genişlik].
var _feat_lines: Array = []
## Düz platformlar: [merkez, yarıçap, yükseklik].
var _platforms: Array = []


func _initialize() -> void:
	_dry_run = OS.get_cmdline_user_args().has("--dry-run")
	_run.call_deferred()


func _run() -> void:
	_rng.seed = SEED
	_decor_rng.seed = SEED + 68
	for n: FastNoiseLite in [_noise_tree, _noise_bush, _noise_edge]:
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.fractal_octaves = 3
	_noise_tree.seed = SEED
	_noise_tree.frequency = 0.045
	_noise_bush.seed = SEED + 1
	_noise_bush.frequency = 0.09
	_noise_edge.seed = SEED + 2
	_noise_edge.frequency = 0.15
	_noise_mtn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_mtn.seed = SEED + 3
	_noise_mtn.frequency = 0.02
	_noise_jag.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_jag.seed = SEED + 4
	_noise_jag.frequency = 0.12
	_noise_jag.fractal_octaves = 2

	_ensure_animal_scene()
	var packed: PackedScene = load(MAP_PATH)
	_root = packed.instantiate(PackedScene.GEN_EDIT_STATE_MAIN) as Node3D

	_build_path_grid()
	_build_features()
	_build_marker_grid()
	_clean_old()
	_resize_ground_and_river()
	_build_mountains()
	_rebuild_walls()
	_build_mountain_walls()
	_move_markers()
	_place_map_markers()
	_dress_bridge()
	_build_caravan()
	_build_monument()
	_build_cave_mouth()
	_dress_summit()
	_dress_climb_start()
	_build_path_mesh()
	_scatter_bank()
	_dress_mountains()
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
	# Eski küçük haritanın doğu yakası (gizli geçit labirenti, patika, çıkış) büyük
	# haritada yok (issue #66): yerine dağ sırası, J geçidi ve dik patika geldi.
	for p: String in ["Level/Nature", "Level/Paths", "Level/WestBank/Trees", "Level/WestBank/Cart",
			"Level/WestBank/Crates", "Level/WestBank/BrokenMonument", "Level/WestBank/Road",
			"Level/EastBank/Road", "Level/Props", "Animals", "Level/ExitDecor",
			"Level/EastBank/Cliffs", "Level/EastBank/HiddenEntrance", "Level/EastBank/Trail",
			"Level/EastBank/Boulders", "Level/EastBank/FarMountains", "Level/EastBank/Mountains",
			"Level/EastBank/ClimbStart", "Level/EastBank/CaveMouth", "ExitZone", "WoodSpots", "CampfireSpot",
			"Regions", "LootSpots", "CivilianSpots", "Craters", "MapMarkers"]:
		var n: Node = _root.get_node_or_null(p)
		if n:
			n.get_parent().remove_child(n)
			n.free()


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
	for entry: Array in PATHS:
		var hw: float = entry[0]
		var pts: Array = entry[1]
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
				_path_samples.append(Vector3(p.x, p.y, _path_width(hw, p)))
		var last: Vector2 = pts[n - 1]
		_path_samples.append(Vector3(last.x, last.y, hw * 0.9))
	for i: int in _path_samples.size():
		var key := Vector2i(floori(_path_samples[i].x / 4.0), floori(_path_samples[i].y / 4.0))
		if not _path_grid.has(key):
			_path_grid[key] = PackedInt32Array()
		var arr: PackedInt32Array = _path_grid[key]
		arr.append(i)
		_path_grid[key] = arr


## Yolun o noktadaki yarı genişliği: kenar gürültüyle dalgalanır.
func _path_width(hw: float, p: Vector2) -> float:
	return hw + (hw * 0.35) * _noise_edge.get_noise_2d(p.x * 0.6, p.y * 0.6)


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
	return minf(minf(p.x - WEST_X_MIN, (RIVER_X - BANK_X) - p.x), Z_LIMIT - absf(p.y))


## Doğu yakası: nehirle dağ yüzleri arasındaki düzlük (dağın içi dışarı sayılır).
func _east_inner_dist(p: Vector2) -> float:
	return minf(minf(p.x - (RIVER_X + BANK_X), EAST_X_MAX - p.x), minf(Z_LIMIT - absf(p.y), -_massif_sd(p)))


## Dış kenara (nehir hariç) uzaklık: kenar kuşağı bununla seçilir.
func _west_border_dist(p: Vector2) -> float:
	return minf(p.x - WEST_X_MIN, Z_LIMIT - absf(p.y))


func _in_burned_forest(p: Vector2) -> bool:
	var q: Vector2 = (p - BURNED_CENTER) / BURNED_RADII
	return q.length_squared() < 1.0 + 0.25 * _noise_edge.get_noise_2d(p.x * 0.2, p.y * 0.2)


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
	if absf(p.x - RIVER_X) < BANK_X + 1.0:
		return true
	if absf(p.y) < 4.5 and absf(p.x - RIVER_X) < 14.0:
		return true   # köprü başları
	if _massif_sd(p) > -2.5:
		return true   # dağın içi ve yüzün dibi (yüz duvarları ve girintiler açık kalsın)
	if p.distance_to(Vector2(CLIMB_PATH[0].x, CLIMB_PATH[0].z)) < 9.0:
		return true   # gizli başlangıcın önü: çarpışmalı hiçbir şey konmaz
	if _near_marker(p, 2.5 + margin):
		return true
	return false


func _marker_spots() -> Array[Vector2]:
	var out: Array[Vector2] = []
	out.append_array(SPAWN_POINTS)
	out.append_array(CRATERS)
	out.append_array(ANIMAL_SPOTS)
	out.append(PLAYER_START)
	out.append(SAFE_ZONE_POS)
	out.append(PLAYER_BLOCK_POS)
	out.append(ROCKFALL_POS)
	out.append(RALLY_POS)
	for e: Array in LOOT_SPOTS:
		out.append(e[1])
	for e: Array in CIVILIAN_SPOTS:
		out.append(e[1])
	return out


func _build_marker_grid() -> void:
	for m: Vector2 in _marker_spots():
		_grid_add(_marker_grid, m, 0.0)


func _near_marker(p: Vector2, r: float) -> bool:
	return not _grid_free(_marker_grid, p, r)


# ---------------------------------------------------------------------------
# Dağ sırası: yüzler, patikalar, platformlar (issue #66)
# ---------------------------------------------------------------------------

## Kapalı bir dağ bölgesine işaretli uzaklık: içerideyse pozitif, dışarıdaysa negatif.
func _poly_sd(p: Vector2, face: Array[Vector2], closing: Vector2) -> float:
	var best: float = INF
	for i: int in face.size() - 1:
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, face[i], face[i + 1])))
	var poly := PackedVector2Array(face)
	poly.append(closing)
	return best if Geometry2D.is_point_in_polygon(p, poly) else -best


## Dağ sırasına işaretli uzaklık (iki dağdan hangisine daha içerideyse).
func _massif_sd(p: Vector2) -> float:
	var n: float = _poly_sd(p, NORTH_FACE, Vector2(272, -182))
	var s: float = _poly_sd(p, SOUTH_FACE, Vector2(272, 182))
	return maxf(n, s)


## Chaikin köşe yumuşatma; uç noktalar yerinde kalır.
func _chaikin(pts: Array[Vector3], iterations: int) -> Array[Vector3]:
	var cur: Array[Vector3] = pts
	for it: int in iterations:
		var out: Array[Vector3] = [cur[0]]
		for i: int in cur.size() - 1:
			out.append(cur[i].lerp(cur[i + 1], 0.25))
			out.append(cur[i].lerp(cur[i + 1], 0.75))
		out.append(cur[cur.size() - 1])
		cur = out
	return cur


## Batı dağ yüzünün verilen z'deki x'i (sahte girintiler için).
func _north_face_x(z: float) -> float:
	for i: int in NORTH_FACE.size() - 1:
		var a: Vector2 = NORTH_FACE[i]
		var b: Vector2 = NORTH_FACE[i + 1]
		if z >= a.y and z <= b.y:
			return lerpf(a.x, b.x, (z - a.y) / (b.y - a.y))
	return NORTH_FACE[0].x


## Dik patikayı, inişi, sahte girintileri ve platformları hazırlar.
func _build_features() -> void:
	# Her çizgi: [noktalar, yarı genişlik, issue #68 öncesi yarı genişlik (yoksa -1)].
	var lines: Array = [[CLIMB_PATH, CLIMB_HW, CLIMB_HW], [DESCENT_PATH, DESCENT_HW, DESCENT_HW_V1]]
	for r: Vector3 in FALSE_RECESSES:
		var fx: float = _north_face_x(r.x)
		var recess: Array[Vector3] = [Vector3(fx - 6.0, r.x, 0.05), Vector3(fx + r.y, r.x + r.z, 0.05)]
		lines.append([recess, RECESS_HW, RECESS_HW])
	# Zirvenin kolları (issue #68): patika sondaki düzlüğün ortasına kadar uzanır.
	for s: Array in SUMMIT_SPURS:
		var spur: Array[Vector3] = []
		for v: Vector3 in s[1]:
			spur.append(v)
		var c: Vector2 = s[3]
		spur.append(Vector3(c.x, c.y, float(s[5])))
		lines.append([spur, float(s[2]), -1.0])
	for l: Array in lines:
		var pts: Array[Vector3] = _chaikin(l[0], 2)
		_feat_lines.append([pts, l[1]])
		for i: int in pts.size() - 1:
			var a: Vector3 = pts[i]
			var b: Vector3 = pts[i + 1]
			var idx: int = _feat_segs.size()
			_feat_segs.append([Vector2(a.x, a.y), Vector2(b.x, b.y), a.z, b.z, float(l[1]), float(l[2])])
			# Parçayı 4 m'lik ızgara hücrelerine kaydet (8 m etki alanıyla aranacak).
			var lo := Vector2i(floori(minf(a.x, b.x) / 4.0), floori(minf(a.y, b.y) / 4.0))
			var hi := Vector2i(floori(maxf(a.x, b.x) / 4.0), floori(maxf(a.y, b.y) / 4.0))
			for gx: int in range(lo.x, hi.x + 1):
				for gz: int in range(lo.y, hi.y + 1):
					var key := Vector2i(gx, gz)
					if not _feat_grid.has(key):
						_feat_grid[key] = PackedInt32Array()
					var arr: PackedInt32Array = _feat_grid[key]
					arr.append(idx)
					_feat_grid[key] = arr
	_platforms = [[SUMMIT_POS, SUMMIT_R, SUMMIT_H], [CAVE_LEDGE_POS, CAVE_LEDGE_R, CAVE_LEDGE_H], [OUTPOST_POS, OUTPOST_R, OUTPOST_H]]
	# Kolların sonundaki düzlükler (3. sıradan sonra). 2. sıra mevzi: oyuncuya kapalı.
	for s: Array in SUMMIT_SPURS:
		_platforms.append([s[3], float(s[4]), float(s[5])])


## En yakın dağ patikası/platformu: Vector2(kenara uzaklık (içerideyse negatif), yükseklik).
## Yakında yoksa x = INF. v1 = true ise issue #68 öncesindeki patikalara bakar (zirve kolları
## yok, iniş eski genişliğinde). Sadece _dress_mountains'in rastgele dizisi kaymasın diye.
func _nearest_feature(p: Vector2, include_outpost: bool = true, v1: bool = false) -> Vector2:
	var best := Vector2(INF, 0.0)
	var c := Vector2i(floori(p.x / 4.0), floori(p.y / 4.0))
	for dx: int in range(-2, 3):
		for dz: int in range(-2, 3):
			var key := Vector2i(c.x + dx, c.y + dz)
			if not _feat_grid.has(key):
				continue
			for i: int in _feat_grid[key]:
				var sg: Array = _feat_segs[i]
				var hw: float = float(sg[5]) if v1 else float(sg[4])
				if hw < 0.0:
					continue
				var a: Vector2 = sg[0]
				var b: Vector2 = sg[1]
				var ab: Vector2 = b - a
				var t: float = clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
				var d: float = p.distance_to(a + ab * t) - hw
				if d < best.x:
					best = Vector2(d, lerpf(sg[2], sg[3], t))
	for k: int in _platforms.size():
		if k == 2 and not include_outpost:
			continue
		if v1 and k > 2:
			break  # zirve kollarının düzlükleri issue #68 ile geldi
		var pl: Array = _platforms[k]
		var d: float = p.distance_to(pl[0]) - float(pl[1])
		if d < best.x:
			best = Vector2(d, pl[2])
	return best


## Dağ yüksekliği. Dağın dışında düz zeminin altında kalır. Gövde sarp ve pürüzlü
## (yürünemez); sadece patikalar, sahte girintiler ve platformlar düz/yürünebilir.
func _mountain_h(p: Vector2) -> float:
	var sd: float = _massif_sd(p)
	if sd <= 0.0:
		return UNDER_GROUND
	# Yüzden içeri doğru yükselen dağ; büyük dalgalar tepeler ve eyerler yapar.
	var base: float = FACE_H + (PEAK_H - FACE_H) * (1.0 - exp(-sd / 22.0)) + 4.0 * _noise_mtn.get_noise_2d(p.x, p.y)
	# Zirve (N) kuzey dağın en yüksek yeri kalsın: çevresi zirveden alçak.
	base = minf(base, SUMMIT_H - 2.5 + 0.12 * maxf(p.distance_to(SUMMIT_POS) - SUMMIT_R, 0.0))
	# Sırt gürültüsü: keskin kıvrımlar, eğim çoğu yerde yürünemeyecek kadar dik.
	var jag: float = (1.0 - absf(_noise_jag.get_noise_2d(p.x, p.y))) * 3.0 - 1.5
	var body: float = base + jag
	body += 16.0 * (1.0 - smoothstep(6.0, 16.0, p.distance_to(CAVE_ROCK_POS)))
	body -= 9.0 * (1.0 - smoothstep(8.0, 22.0, p.distance_to(CAVE_DROP_POS)))
	for drop: Array in SPUR_DROPS:
		body -= float(drop[1]) * (1.0 - smoothstep(float(drop[2]), float(drop[3]), p.distance_to(drop[0])))
	var h: float = lerpf(UNDER_GROUND, body, smoothstep(0.0, 2.6, sd))
	var f: Vector2 = _nearest_feature(p)
	if f.x < 7.0:
		if f.x <= 0.0:
			h = f.y
		else:
			# Kenarda önce kısa bir kaya dudağı, sonra gövdeye yükselen yamaç; aşağı tarafta uçurum.
			var up: float = f.y + minf(3.2 * f.x, 2.6) + 0.8 * maxf(f.x - 0.8, 0.0)
			var lo: float = f.y - 4.0 * f.x
			h = clampf(h, lo, up)
	# Mağara ağzı (issue #68): kaya yüzünde dar, düzensiz bir yarık. Yarığın tabanı çıkıntı
	# hizasında; içini _build_cave_mouth karanlıkla doldurur. Çıkıntının kenar duvarı önünü
	# kapatır, yani yarığa girilmez (mağaranın içi sonra yapılacak).
	var cl: Vector2 = _cave_local(p)
	if cl.y > -1.0 and cl.y < CAVE_CLEFT_DEPTH and absf(cl.x - _cleft_offset(cl.y)) < _cleft_half(cl.y):
		h = minf(h, CAVE_LEDGE_H)
	return h


## Mağara ağzının yerel ekseni: x = ağzın sağına, y = kayanın içine doğru (metre).
## Ağız, çıkıntının kenarının 0.9 m ötesinde ve kayaya bakıyor.
func _cave_mouth_pos() -> Vector2:
	return CAVE_LEDGE_POS + (CAVE_ROCK_POS - CAVE_LEDGE_POS).normalized() * (CAVE_LEDGE_R + 0.9)


func _cave_local(p: Vector2) -> Vector2:
	var dir: Vector2 = (CAVE_ROCK_POS - CAVE_LEDGE_POS).normalized()
	var d: Vector2 = p - _cave_mouth_pos()
	return Vector2(d.dot(Vector2(dir.y, -dir.x)), d.dot(dir))


## Yarığın verilen derinlikteki yarı genişliği: ağızda ~1.5 m, içeride daralır, kenarı dalgalı.
func _cleft_half(depth: float) -> float:
	return lerpf(1.5, 0.55, clampf(depth / CAVE_CLEFT_DEPTH, 0.0, 1.0)) + 0.22 * sin(depth * 2.1)


## Yarık düz gitmez: derinlere doğru hafifçe sağa sola kıvrılır.
func _cleft_offset(depth: float) -> float:
	return 0.35 * sin(depth * 1.3 + 0.6)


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
	var len_z: float = (Z_LIMIT + BACKDROP + 20.0) * 2.0
	var west_edge: float = RIVER_X - 8.0
	var west_size := Vector3(west_edge - (WEST_X_MIN - BACKDROP - 10.0), 3.0, len_z)
	var east_edge: float = RIVER_X + 8.0
	var east_size := Vector3((EAST_X_MAX + 60.0) - east_edge, 3.0, len_z)
	_set_box("Level/WestBank/Ground", Vector3(west_edge - west_size.x * 0.5, -1.5, 0.0), west_size, west_mat)
	_set_box("Level/EastBank/Ground", Vector3(east_edge + east_size.x * 0.5, -1.5, 0.0), east_size, east_mat)
	var river: StaticBody3D = _root.get_node("River")
	river.position.x = RIVER_X
	var rmesh := river.get_node("MeshInstance3D") as MeshInstance3D
	var rbox := (rmesh.mesh as BoxMesh).duplicate() as BoxMesh
	rbox.size = Vector3(16.0, 0.2, len_z)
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
	# Eski küçük haritanın duvarları silinir; köprünün kırık kısmındaki iki duvar köprüyle taşınır.
	for c: Node in walls.get_children():
		if c.name == &"BrokenNorth" or c.name == &"BrokenSouth":
			(c as Node3D).position.x = RIVER_X
			continue
		walls.remove_child(c)
		c.free()
	var z_mid: float = (Z_LIMIT + 2.0) * 0.5
	var z_len: float = Z_LIMIT - 2.0
	for side: float in [-1.0, 1.0]:
		var x: float = RIVER_X + side * BANK_X
		var tag: String = "West" if side < 0.0 else "East"
		_set_wall(tag + "BankNorth", Vector3(x, 1.0, -z_mid), Vector3(0.4, 2.0, z_len + 2.0))
		_set_wall(tag + "BankSouth", Vector3(x, 1.0, z_mid), Vector3(0.4, 2.0, z_len + 2.0))
	var full_x: float = EAST_X_MAX - WEST_X_MIN
	var mid_x: float = (EAST_X_MAX + WEST_X_MIN) * 0.5
	_set_wall("BorderWest", Vector3(WEST_X_MIN - 0.2, 2.0, 0.0), Vector3(0.4, 4.0, Z_LIMIT * 2.0 + 1.0))
	# Doğu kenarı dağların arkasında ve geçidin ağzında (askerler ileride buradan çıkar).
	_set_wall("BorderEast", Vector3(EAST_X_MAX + 0.2, 15.0, 0.0), Vector3(0.4, 34.0, Z_LIMIT * 2.0 + 1.0))
	_set_wall("BorderNorth", Vector3(mid_x, 15.0, -Z_LIMIT - 0.2), Vector3(full_x + 1.0, 34.0, 0.4))
	_set_wall("BorderSouth", Vector3(mid_x, 15.0, Z_LIMIT + 0.2), Vector3(full_x + 1.0, 34.0, 0.4))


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
	for i: int in SPAWN_POINTS.size():
		var sp: Node3D = _root.get_node("SpawnPoints/SpawnPoint%d" % (i + 1))
		sp.position = Vector3(SPAWN_POINTS[i].x, 0.0, SPAWN_POINTS[i].y)
	(_root.get_node("Player") as Node3D).position = Vector3(PLAYER_START.x, 0.0, PLAYER_START.y)
	(_root.get_node("Level/Bridge") as Node3D).position = Vector3(RIVER_X, 0.0, 0.0)
	# Kamera büyüyen haritayı görebilsin.
	var cam: Node = _root.get_node("TopDownCamera")
	cam.set("use_map_bounds", true)
	cam.set("map_bounds_min", Vector2(WEST_X_MIN + 6.0, -Z_LIMIT + 6.0))
	cam.set("map_bounds_max", Vector2(EAST_X_MAX - 4.0, Z_LIMIT - 6.0))


# ---------------------------------------------------------------------------
# Dağ zemini, dağ duvarları, işaret noktaları (issue #66)
# ---------------------------------------------------------------------------

## Dağ sırasını tek bir yükseklik haritası (HeightMapShape3D) olarak kurar.
## Görünen mesh oyun açılınca HeightmapTerrain tarafından bu veriden üretilir.
func _build_mountains() -> void:
	var w: int = int(HM_MAX.x - HM_MIN.x) + 1
	var d: int = int(HM_MAX.y - HM_MIN.y) + 1
	var data := PackedFloat32Array()
	data.resize(w * d)
	for j: int in d:
		for i: int in w:
			data[j * w + i] = snappedf(_mountain_h(Vector2(HM_MIN.x + i, HM_MIN.y + j)), 0.01)
	var hm := HeightMapShape3D.new()
	hm.map_width = w
	hm.map_depth = d
	hm.map_data = data
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = load(TEX + "moss_albedo.png")
	mat.normal_enabled = true
	mat.normal_texture = load(TEX + "moss_normal.png")
	mat.roughness = 0.95
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3(0.12, 0.12, 0.12)
	var body := StaticBody3D.new()
	body.name = "Mountains"
	body.set_script(TERRAIN_SCRIPT)
	body.set("material", mat)
	# Yükseklik haritası şeklin merkezine göre ortalanır.
	body.position = Vector3((HM_MIN.x + HM_MAX.x) * 0.5, 0.0, (HM_MIN.y + HM_MAX.y) * 0.5)
	_own(body, _root.get_node("Level/EastBank"))
	var cs := CollisionShape3D.new()
	cs.name = "CollisionShape3D"
	cs.shape = hm
	_own(cs, body)
	print("[bridge_scatter] dağ yükseklik haritası: %d x %d" % [w, d])


## Sarp yüzler, patika kenarları ve platform kenarları için görünmez duvarlar.
## Hepsi tek bir StaticBody3D altında; navmesh bake'te de engel sayılır.
func _build_mountain_walls() -> void:
	var body := StaticBody3D.new()
	body.name = "Mountain"
	_own(body, _root.get_node("InvisibleWalls"))
	var shapes: Dictionary = {}
	var count: int = 0
	# 1) Dağ yüzleri: dağın 0.7 m dışında, 8 m yüksek. Girinti ve patika ağızları açık kalır.
	for face: Array[Vector2] in [NORTH_FACE, SOUTH_FACE]:
		for i: int in face.size() - 1:
			var a: Vector2 = face[i]
			var b: Vector2 = face[i + 1]
			var seg_len: float = a.distance_to(b)
			var dir: Vector2 = (b - a) / seg_len
			var steps: int = ceili(seg_len / 3.0)
			for k: int in steps:
				var m: Vector2 = a + dir * ((float(k) + 0.5) * seg_len / float(steps))
				if absf(m.y) > Z_LIMIT + 1.0 or m.x > EAST_X_MAX + 1.0:
					continue
				var nrm := Vector2(-dir.y, dir.x)
				if _massif_sd(m + nrm) > _massif_sd(m - nrm):
					nrm = -nrm
				var c: Vector2 = m + nrm * 0.7
				if _nearest_feature(c, false).x < 0.9:
					continue
				_wall_shape(body, shapes, Vector3(c.x, 4.0, c.y), dir, seg_len / float(steps) + 0.5, 8.0, 0.5)
				count += 1
	# 2) Patika ve girinti kenarları: ribbonun iki yanında, yolun yüksekliğinde.
	for line: Array in _feat_lines:
		var pts: Array[Vector3] = line[0]
		var hw: float = line[1]
		for smp: Array in _resample(pts, 1.6):
			var p: Vector3 = smp[0]
			var tan: Vector2 = smp[1]
			var nrm := Vector2(-tan.y, tan.x)
			for side: float in [-1.0, 1.0]:
				var c: Vector2 = Vector2(p.x, p.y) + nrm * side * (hw + 0.45)
				if _massif_sd(c) < -1.2:
					continue
				if _nearest_feature(c, false).x < 0.3:
					continue
				var seg: float = _fit_wall_len(c, tan)
				if seg <= 0.0:
					continue
				_wall_shape(body, shapes, Vector3(c.x, p.z + 1.4, c.y), tan, seg, 5.0, 0.4)
				count += 1
	# 3) Zirve, mağara çıkıntısı ve zirve kollarının sonundaki düzlüklerin kenarı
	#    (patika ağızları hariç). Mevzi (2. sıra) oyuncuya kapalı, onu atla.
	for k: int in _platforms.size():
		if k == 2:
			continue
		var pl: Array = _platforms[k]
		var center: Vector2 = pl[0]
		var ring: float = float(pl[1]) + 0.45
		var steps: int = ceili(TAU * ring / 1.6)
		for s: int in steps:
			var ang: float = TAU * float(s) / float(steps)
			var dir := Vector2(cos(ang), sin(ang))
			var c: Vector2 = center + dir * ring
			if _nearest_line_edge(c) < 0.35:
				continue
			var tan := Vector2(-dir.y, dir.x)
			var seg: float = _fit_wall_len(c, tan)
			if seg <= 0.0:
				continue
			_wall_shape(body, shapes, Vector3(c.x, float(pl[2]) + 1.4, c.y), tan, seg, 5.0, 0.4)
			count += 1
	print("[bridge_scatter] dağ duvarı: %d parça" % count)


## Duvar parçası uzunluğu: uçları bir patikanın içine girmesin diye gerekirse kısalır.
func _fit_wall_len(c: Vector2, tan: Vector2) -> float:
	for seg: float in [2.0, 1.3, 0.7]:
		if _nearest_feature(c + tan * seg * 0.5, false).x >= 0.2 and _nearest_feature(c - tan * seg * 0.5, false).x >= 0.2:
			return seg
	return 0.0


## Sadece patika/girinti çizgilerine (platformlar hariç) kenar uzaklığı.
func _nearest_line_edge(p: Vector2) -> float:
	var best: float = INF
	for line: Array in _feat_lines:
		var pts: Array[Vector3] = line[0]
		for i: int in pts.size() - 1:
			var q: Vector2 = Geometry2D.get_closest_point_to_segment(p, Vector2(pts[i].x, pts[i].y), Vector2(pts[i + 1].x, pts[i + 1].y))
			best = minf(best, p.distance_to(q) - float(line[1]))
	return best


## Çizgiyi eşit aralıklarla örnekler: [nokta (x, z, yükseklik), yön (Vector2)].
func _resample(pts: Array[Vector3], step: float) -> Array:
	var out: Array = []
	var carry: float = step * 0.5
	for i: int in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var seg_len: float = Vector2(a.x, a.y).distance_to(Vector2(b.x, b.y))
		if seg_len < 0.001:
			continue
		var tan: Vector2 = (Vector2(b.x, b.y) - Vector2(a.x, a.y)) / seg_len
		var t: float = carry
		while t < seg_len:
			out.append([a.lerp(b, t / seg_len), tan])
			t += step
		carry = t - seg_len
	return out


func _wall_shape(body: StaticBody3D, cache: Dictionary, pos: Vector3, dir: Vector2, length: float, height: float, thick: float) -> void:
	var size := Vector3(snappedf(length, 0.1), height, thick)
	if not cache.has(size):
		var bs := BoxShape3D.new()
		bs.size = size
		cache[size] = bs
	var cs := CollisionShape3D.new()
	cs.name = "W%d" % body.get_child_count()
	cs.shape = cache[size]
	cs.transform = Transform3D(Basis(Vector3.UP, atan2(-dir.y, dir.x)), pos)
	_own(cs, body)


## Zemindeki nokta: dağın içindeyse dağ yüksekliği, değilse düz zemin.
func _ground_point(p: Vector2) -> Vector3:
	var y: float = 0.0
	if _massif_sd(p) > 0.0:
		y = maxf(_mountain_h(p), 0.0)
	return Vector3(p.x, snappedf(y, 0.01), p.y)


## Dağın içine düşen bir noktayı en yakın patikanın/platformun ortasına doğru çeker.
func _snap_to_walkable(p: Vector2) -> Vector2:
	if _massif_sd(p) <= -0.5:
		return p
	var best_d: float = INF
	var best: Vector2 = p
	for line: Array in _feat_lines:
		var pts: Array[Vector3] = line[0]
		var hw: float = line[1]
		for i: int in pts.size() - 1:
			var q: Vector2 = Geometry2D.get_closest_point_to_segment(p, Vector2(pts[i].x, pts[i].y), Vector2(pts[i + 1].x, pts[i + 1].y))
			var d: float = p.distance_to(q) - hw
			if d < best_d:
				best_d = d
				best = q + (p - q).limit_length(hw * 0.4)
	for k: int in _platforms.size():
		if k == 2:
			continue  # mevzi: oyuncuya kapalı, işaret noktası oraya çekilmez
		var pl: Array = _platforms[k]
		var d: float = p.distance_to(pl[0]) - float(pl[1])
		if d < best_d:
			best_d = d
			best = (pl[0] as Vector2) + (p - (pl[0] as Vector2)).limit_length(float(pl[1]) * 0.6)
	return best


func _marker_group(group_name: String) -> Node3D:
	var n := Node3D.new()
	n.name = group_name
	_own(n, _root)
	return n


func _marker(parent: Node3D, marker_name: String, pos: Vector3, desc: String) -> Marker3D:
	var m := Marker3D.new()
	m.name = marker_name
	m.position = pos
	m.editor_description = desc
	_own(m, parent)
	return m


## Boş işaret noktaları (Marker3D). Görev, sivil, goblin kodu sonra bunları kullanacak.
func _place_map_markers() -> void:
	var regions: Node3D = _marker_group("Regions")
	for r: Array in REGIONS:
		_marker(regions, str(r[0]), _ground_point(_snap_to_walkable(r[1])), str(r[2]))
	# K mevzisi dağın üstünde: platformun yüksekliğinde dursun.
	(regions.get_node("K_GoblinMevzisi") as Node3D).position = Vector3(OUTPOST_POS.x, OUTPOST_H, OUTPOST_POS.y)

	var civ: Node3D = _marker_group("CivilianSpots")
	var total: int = 0
	for e: Array in CIVILIAN_SPOTS:
		# civilian_count: CivilianManager her işarette bu kadar sivil doğurur (issue #71).
		_marker(civ, "CivilianSpot%s" % e[0], _ground_point(e[1]), "Bölge %s: %d sivil saklanıyor" % [e[0], e[2]]).set_meta(&"civilian_count", int(e[2]))
		total += int(e[2])
	print("[bridge_scatter] sivil noktası: %d grup, %d kişi" % [CIVILIAN_SPOTS.size(), total])

	var loot: Node3D = _marker_group("LootSpots")
	var per_region: Dictionary = {}
	for e: Array in LOOT_SPOTS:
		var reg: String = e[0]
		per_region[reg] = int(per_region.get(reg, 0)) + 1
		var p: Vector2 = _snap_to_walkable(e[1])
		_marker(loot, "LootSpot%s%02d" % [reg, per_region[reg]], _ground_point(p), "Loot / inceleme noktası, bölge " + reg)
	print("[bridge_scatter] loot noktası: ", LOOT_SPOTS.size())

	var mm: Node3D = _marker_group("MapMarkers")
	_marker(mm, "RockfallTrigger", _ground_point(ROCKFALL_POS), "J geçidi: kayaların düşüp yolu kapatacağı yer (kaya olayı sonra)")
	_marker(mm, "PlayerBlockZone", _ground_point(PLAYER_BLOCK_POS), "Geçit ağzı, barikatın arkası: Görev 1 boyunca oyuncuları durduracak alan (Area3D + görünmez duvar sonra)")
	_marker(mm, "SafeZone", _ground_point(SAFE_ZONE_POS), "Güvenli bölge: J geçidinin ağzı, sivil buraya girince kurtarılır")
	_marker(mm, "CivilianRallyPoint", _ground_point(RALLY_POS), "Toplanma noktası: kaya hattının doğusu, kurtarılan siviller burada bekler")
	_marker(mm, "GoblinCamp", _ground_point(Vector2(-110, -122)), "Goblin baskın kampı (H)")
	_marker(mm, "GoblinOutpost", Vector3(OUTPOST_POS.x, OUTPOST_H, OUTPOST_POS.y), "Goblin mevzisi (K): geçidin üstü, kayaları buradan yuvarlarlar")
	var start: Vector3 = CLIMB_PATH[1]
	_marker(mm, "ClimbStart", Vector3(start.x, start.z, start.y), "Dik patikanın gizli başlangıcı (M)")
	_marker(mm, "Summit", Vector3(SUMMIT_POS.x, SUMMIT_H, SUMMIT_POS.y), "Zirve (N): kuzeydoğuya bakınca mağara görünür")
	_marker(mm, "CaveLedge", Vector3(CAVE_LEDGE_POS.x, CAVE_LEDGE_H, CAVE_LEDGE_POS.y), "Mağara çıkıntısı (O): son savunma noktası")

	# Kraterler: ilk üçü SpawnPoints'te (HordeSpawner kullanır), gerisi burada.
	var crater_mesh: Mesh = (_root.get_node("SpawnPoints/SpawnPoint1/Crater") as MeshInstance3D).mesh
	var craters: Node3D = _marker_group("Craters")
	for i: int in CRATERS.size():
		var m: Marker3D = _marker(craters, "Crater%d" % (i + 1), _ground_point(CRATERS[i]), "Yanık krater (ileride güneş yaratığı spawn'u)")
		var mi := MeshInstance3D.new()
		mi.name = "Crater"
		mi.mesh = crater_mesh
		mi.position.y = 0.02
		_own(mi, m)


## Mağara ağzı (O, issue #68): çıkıntının arkasındaki kaya yüzünde dar, düzensiz bir yarık.
## Yarığı yükseklik haritası açar (_mountain_h); burada iki yanına eğik kayalar, üstüne
## sıkışmış bir kaya, içine dilim dilim karanlık, ağzına birkaç kemik, kuru dal ve yosunlu
## taş konur. Zirveden fark edilsin diye yarıktan ince bir duman yükselir ve içi loş yanar.
## İçerisi yok: çıkıntının kenar duvarı yarığın önünü kapatır (mağara içi sonra yapılacak).
func _build_cave_mouth() -> void:
	# Eski (kemerli) sürüm _rng'den iki sayı çekiyordu. Orman ve kayalar aynı kalsın diye
	# bu iki sayı hâlâ çekilir; mağaranın kendi süsü _decor_rng kullanır.
	_rng.randf()
	_rng.randf()
	var holder := Node3D.new()
	holder.name = "CaveMouth"
	_own(holder, _root.get_node("Level/EastBank"))
	var dir: Vector2 = (CAVE_ROCK_POS - CAVE_LEDGE_POS).normalized()
	var mouth: Vector2 = _cave_mouth_pos()
	holder.position = Vector3(mouth.x, CAVE_LEDGE_H, mouth.y)
	holder.rotation.y = atan2(dir.x, dir.y)
	# Yerel eksen: x = ağzın sağı, y = yukarı, z = kayanın içi (bkz. _cave_local).
	var base: Transform3D = holder.transform

	# Karanlık: yarığın içini 1 m'lik dilimlerle dolduran ışıksız siyah kutular. Her dilim
	# yarığın o derinlikteki genişliğinde ve iki yanındaki kayanın biraz altında kalır;
	# böylece kaya yüzünden taşmaz, yukarıdan bakınca derin, dar bir karanlık görünür.
	var dark := StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.albedo_color = Color(0.01, 0.01, 0.012)
	var z0: float = -0.4
	var slice: int = 0
	while z0 < CAVE_CLEFT_DEPTH:
		var half: float = maxf(_cleft_half(z0), _cleft_half(z0 + 1.0)) + 0.45
		# Yarığın iki yanındaki kaya, çıkıntının kenar yamacı kadar yükselir (bkz. _mountain_h).
		var top: float = 2.6 + 0.8 * maxf(z0 + 0.1, 0.0) - 0.35
		var bm := BoxMesh.new()
		bm.size = Vector3(half * 2.0, top + 0.3, 1.0)
		bm.material = dark
		var hole := MeshInstance3D.new()
		hole.name = "Darkness%d" % slice
		hole.mesh = bm
		hole.position = Vector3(_cleft_offset(z0 + 0.5), (top - 0.3) * 0.5, z0 + 0.5)
		hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_own(hole, holder)
		z0 += 1.0
		slice += 1

	# Loş ışık: yarığın ağzında, sıcak ve sönük. Ağzın kayalarını ve önünü hafifçe aydınlatır.
	var light := OmniLight3D.new()
	light.name = "FaintLight"
	light.light_color = Color(1.0, 0.6, 0.3)
	light.light_energy = 1.6
	light.omni_range = 8.0
	light.position = Vector3(0.3, 1.2, 0.2)
	_own(light, holder)
	_own(_cave_smoke(), holder)

	# Yarığın kayaları. Yan kayalar tepeleri içe doğru eğik durur, üstte bir kaya sıkışmış.
	var off: float = _cleft_offset(0.5)
	var half0: float = _cleft_half(0.5)
	var layer: String = "CaveMouthRocks"
	_decor_sized(layer, ROCK_MOSS_TALL, base, Vector3(off - half0 - 1.2, -0.3, 0.5), Vector3(2.8, 6.5, 3.2), Vector3(0, 20, -7))
	_decor_sized(layer, ROCKS[1], base, Vector3(off + half0 + 1.2, -0.3, 0.7), Vector3(2.6, 5.4, 3.0), Vector3(4, -25, 9))
	_decor_sized(layer, ROCKS[2], base, Vector3(off + 0.2, 2.3, 1.0), Vector3(4.6, 1.9, 2.8), Vector3(6, 35, 10))
	_decor_sized(layer, ROCKS[0], base, Vector3(off - half0 - 3.6, -0.6, 1.8), Vector3(3.6, 4.2, 3.4), Vector3(0, 70, 0))
	_decor_sized(layer, ROCK_MOSS, base, Vector3(off + half0 + 3.4, -0.5, 1.9), Vector3(3.4, 3.6, 3.2), Vector3(0, -40, 5))
	# Eşikte birkaç düşmüş taş.
	_decor_sized(layer, ROCKS[0], base, Vector3(off - 1.0, -0.1, -0.8), Vector3(0.9, 0.6, 0.8), Vector3(0, 30, 0))
	_decor_sized(layer, ROCKS[2], base, Vector3(off + 1.1, -0.1, -1.1), Vector3(0.7, 0.5, 0.7), Vector3(0, 110, 0))
	_decor_sized(layer, ROCKS[1], base, Vector3(off - 0.2, -0.1, -0.3), Vector3(0.6, 0.4, 0.6), Vector3(0, 200, 0))

	# Ağzın önünde az sayıda ayrıntı: kemik, kafatası, kuru dal, yosunlu taş.
	var details: String = "CaveMouthDetails"
	_decor_scaled(details, M + "props/Bones.glb", base, Vector3(off - 1.7, 0.0, -1.7), Vector3.ONE * 0.9, Vector3(0, 40, 0))
	_decor_scaled(details, M + "props/Bones.glb", base, Vector3(off + 0.8, 0.0, -2.6), Vector3.ONE * 0.7, Vector3(0, 160, 0))
	_decor_scaled(details, M + "props/Skull.glb", base, Vector3(off + 1.5, 0.0, -1.9), Vector3.ONE * 0.8, Vector3(-12, 215, 8))
	_decor_sized(details, BIRCH_DEAD[1], base, Vector3(off + 0.3, 0.08, -2.2), Vector3(0.25, 2.2, 0.25), Vector3(88, 75, 0))
	_decor_sized(details, BIRCH_DEAD[2], base, Vector3(off + half0 + 0.1, 0.0, -0.6), Vector3(0.2, 1.7, 0.2), Vector3(-25, 0, 30))
	_decor_sized(details, ROCK_MOSS, base, Vector3(off - half0 - 0.5, -0.1, -1.0), Vector3(0.9, 0.5, 0.8), Vector3(0, 15, 0))
	_decor_sized(details, ROCK_MOSS, base, Vector3(off + half0 + 0.6, -0.1, -1.5), Vector3(0.7, 0.4, 0.7), Vector3(0, 250, 0))


## Yarıktan yükselen ince duman: zirveden bakınca "aşağıda bir şey var" ipucu. Sadece görüntü.
func _cave_smoke() -> CPUParticles3D:
	var puff := Gradient.new()
	puff.offsets = PackedFloat32Array([0.0, 1.0])
	puff.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = puff
	tex.width = 64
	tex.height = 64
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_texture = tex
	var quad := QuadMesh.new()
	quad.size = Vector2(1.6, 1.6)
	quad.material = mat
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	fade.colors = PackedColorArray([Color(0.62, 0.6, 0.58, 0.0), Color(0.62, 0.6, 0.58, 0.3), Color(0.7, 0.68, 0.66, 0.0)])
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.35))
	grow.add_point(Vector2(1.0, 1.0))
	var smoke := CPUParticles3D.new()
	smoke.name = "ThinSmoke"
	# Yarığın üst ağzından, karanlığın hemen üstünden çıkar.
	smoke.position = Vector3(_cleft_offset(2.9), 4.6, 2.9)
	smoke.amount = 14
	smoke.lifetime = 8.0
	smoke.preprocess = 8.0
	smoke.mesh = quad
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 0.5
	smoke.direction = Vector3.UP
	smoke.spread = 10.0
	# Hafif rüzgâr (dünya ekseninde): duman zirveye (güneybatıya) doğru savrulur, oradan seçilir.
	var to_summit: Vector2 = (SUMMIT_POS - _cave_mouth_pos()).normalized() * 0.12
	smoke.gravity = Vector3(to_summit.x, 0.05, to_summit.y)
	smoke.initial_velocity_min = 0.45
	smoke.initial_velocity_max = 0.7
	smoke.scale_amount_min = 2.4
	smoke.scale_amount_max = 2.8
	smoke.scale_amount_curve = grow
	smoke.color_ramp = fade
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return smoke


## Modeli metre cinsinden boyutla (genişlik, yükseklik, derinlik; dönmeden önceki eksenler)
## koyar. Modelin tabanının ortası base uzayındaki pos'a oturur. Çarpışmasız ScatterLayer
## kopyası olur: kamerayla kahraman arasına girince OcclusionFader onu saydamlaştırır.
func _decor_sized(layer: String, model: String, base: Transform3D, pos: Vector3, size: Vector3, rot_deg: Vector3) -> void:
	var a: AABB = _model_aabb(model)
	_decor_scaled(layer, model, base, pos, Vector3(size.x / a.size.x, size.y / a.size.y, size.z / a.size.z), rot_deg)


func _decor_scaled(layer: String, model: String, base: Transform3D, pos: Vector3, sc: Vector3, rot_deg: Vector3) -> void:
	var a: AABB = _model_aabb(model)
	var b: Basis = Basis.from_euler(rot_deg * (PI / 180.0)).scaled_local(sc)
	var foot := Vector3(a.get_center().x, a.position.y, a.get_center().z)
	_add_instance(layer, model, base * Transform3D(b, pos - b * foot), {"shadows": layer != "CaveMouthDetails"})


## Zirvenin görüntüsü (issue #68): kenarında farklı boyda kayalar, kolların ağzı açık.
## Mağara yolunun ağzı iki büyük kayanın arasında kalır ve yol boyunca iki yanı kayalıdır;
## manzara çıkıntısı, düzlük ve sahte patikanın sonu da birkaç kayayla giydirilir.
## Hepsi çarpışmasız (kenarları zaten görünmez duvar kapatıyor) ve saydamlaşabilir.
func _dress_summit() -> void:
	var n: int = 0
	# 1) Zirvenin kenarı: patika ağızları dışında, kenar boyunca dizili kayalar.
	var steps: int = 16
	for s: int in steps:
		var ang: float = TAU * (float(s) + _decor_rng.randf_range(-0.25, 0.25)) / float(steps)
		var wid: float = _decor_rng.randf_range(2.0, 3.8)
		var c: Vector2 = SUMMIT_POS + Vector2(cos(ang), sin(ang)) * (SUMMIT_R + 0.9 + wid * 0.45)
		n += _summit_rock(c, wid, wid * _decor_rng.randf_range(0.55, 1.0))
	# 2) Mağara yolu: ağzında iki büyük kaya (kapı gibi değil, sıradan bir aralık gibi),
	#    sonra yol boyunca iki yanda kayalar. Yol bu kayaların arasından dar geçer.
	var descent: Array[Vector3] = _feat_lines[1][0]
	for smp: Array in _resample(descent, 3.2):
		var p: Vector3 = smp[0]
		var tan: Vector2 = smp[1]
		var nrm := Vector2(-tan.y, tan.x)
		var near_top: bool = Vector2(p.x, p.y).distance_to(SUMMIT_POS) < SUMMIT_R + 5.0
		for side: float in [-1.0, 1.0]:
			if not near_top and _decor_rng.randf() < 0.25:
				continue
			var wid: float = _decor_rng.randf_range(3.0, 3.8) if near_top else _decor_rng.randf_range(1.8, 3.2)
			var c: Vector2 = Vector2(p.x, p.y) + nrm * side * (DESCENT_HW + 0.65 + wid * 0.5)
			n += _summit_rock(c, wid, wid * _decor_rng.randf_range(0.8, 1.15))
	# 3) Kolların sonundaki düzlüklerin kenarı.
	for s: Array in SUMMIT_SPURS:
		var center: Vector2 = s[3]
		var r: float = float(s[4])
		var out: Vector2 = (center - SUMMIT_POS).normalized()
		match str(s[0]):
			"Overlook":
				# Balkonun iki yanında birer kaya ve kenarda tek bir kuru ağaç; önü açık, manzaraya bakar.
				for a: float in [-1.3, 1.3]:
					n += _summit_rock(center + out.rotated(a) * (r + 1.6), 2.4, 1.6)
				var t: Vector2 = center + out.rotated(0.7) * (r + 0.9)
				_decor_scaled("SummitTrees", DEAD_TREE, Transform3D.IDENTITY, Vector3(t.x, _mountain_h(t) - 0.3, t.y), Vector3.ONE * 2.2, Vector3(6, _decor_rng.randf() * 360.0, -4))
			"LootFlat":
				# Kayalarla çevrili küçük düzlük, ağzı zirveye bakar.
				for k: int in 9:
					var ang: float = TAU * float(k) / 9.0 + _decor_rng.randf_range(-0.15, 0.15)
					var wid: float = _decor_rng.randf_range(1.8, 3.0)
					n += _summit_rock(center + Vector2(cos(ang), sin(ang)) * (r + 0.9 + wid * 0.45), wid, wid * _decor_rng.randf_range(0.6, 1.1))
			"FalseTrail":
				# Yolun bittiği yerde kopmuş kenar: uçurumun ağzında birkaç dağınık taş.
				for k: int in 5:
					var q: Vector2 = center + out.rotated(_decor_rng.randf_range(-0.9, 0.9)) * (r + _decor_rng.randf_range(0.8, 2.2))
					n += _summit_rock(q, _decor_rng.randf_range(0.6, 1.3), _decor_rng.randf_range(0.4, 0.8), 0.0)
	print("[bridge_scatter] zirve süsü: ", n)


## Zirvede bir kaya koymayı dener: patikanın ya da düzlüğün üstüne taşacaksa koymaz.
## Kaya, zeminin biraz içine gömülür. Konduysa 1 döner.
func _summit_rock(c: Vector2, wid: float, hgt: float, clearance: float = 0.15) -> int:
	if _nearest_feature(c, false).x < wid * 0.5 + clearance:
		return 0
	var model: String = ROCKS[_decor_rng.randi() % 3] if _decor_rng.randf() < 0.7 else ROCK_MOSS
	var y: float = _mountain_h(c) - hgt * 0.3
	var rot := Vector3(_decor_rng.randf_range(-8.0, 8.0), _decor_rng.randf() * 360.0, _decor_rng.randf_range(-8.0, 8.0))
	_decor_sized("SummitRocks", model, Transform3D.IDENTITY, Vector3(c.x, y, c.y), Vector3(wid, hgt, wid * _decor_rng.randf_range(0.8, 1.1)), rot)
	return 1


## Dik patikanın gizli başlangıcı: ağzı çalılar ve kayalarla yarı kapalı (sadece görüntü).
func _dress_climb_start() -> void:
	var holder := Node3D.new()
	holder.name = "ClimbStart"
	_own(holder, _root.get_node("Level/EastBank"))
	var spots: Array[Vector3] = [Vector3(89.2, 0, -131.6), Vector3(90.4, 0, -122.6), Vector3(93.0, 0, -132.3),
			Vector3(92.6, 0, -121.8), Vector3(87.2, 0, -124.0), Vector3(86.6, 0, -127.6), Vector3(88.0, 0, -130.4)]
	for i: int in spots.size():
		var sc: float = _rng.randf_range(1.5, 2.0)
		_place_glb(holder, BUSHES[i % 2], spots[i] - Vector3(0, 0.1, 0), Vector3(0, _rng.randf() * 360.0, 0), Vector3(sc, sc * _rng.randf_range(0.9, 1.2), sc), "Bush%d" % (i + 1))
	_place_glb(holder, ROCK_MOSS_TALL, Vector3(91.6, -0.2, -133.4), Vector3(0, 40, 0), Vector3(2.6, 3.0, 2.6), "CoverRock")


# ---------------------------------------------------------------------------
# Dağın görüntüsü: yüz kayaları, gövde kayaları, seyrek çam (çarpışmasız)
# ---------------------------------------------------------------------------

func _dress_mountains() -> void:
	var n: int = 0
	# Yüzün dibine dikili dev kayalar: sarp kaya yüzü görünümü.
	for face: Array[Vector2] in [NORTH_FACE, SOUTH_FACE]:
		for i: int in face.size() - 1:
			var a: Vector2 = face[i]
			var b: Vector2 = face[i + 1]
			var seg_len: float = a.distance_to(b)
			var dir: Vector2 = (b - a) / seg_len
			var t: float = 0.0
			while t < seg_len:
				t += _rng.randf_range(3.0, 5.5)
				var m: Vector2 = a + dir * minf(t, seg_len)
				if absf(m.y) > Z_LIMIT + 22.0 or m.x > HM_MAX.x:
					continue
				var nrm := Vector2(-dir.y, dir.x)
				if _massif_sd(m + nrm) < _massif_sd(m - nrm):
					nrm = -nrm
				var model: String = ROCKS[_rng.randi() % 3]
				var a_box: AABB = _model_aabb(model)
				# Ölçü metre cinsinden: genişlik ve yükseklik, modelin kendi boyuna bölünür.
				var wid: float = _rng.randf_range(5.0, 9.0)
				var hgt: float = _rng.randf_range(FACE_H + 1.0, FACE_H + 7.0)
				# Kaya yüz çizgisine kadar gelir ama yüz duvarını (0.7 m dışarıda) geçmez.
				var c: Vector2 = m + nrm * (wid * 0.42)
				# Atlama kararı issue #68 öncesi patikalara göre verilir (rastgele dizi kaymasın,
				# orman aynı kalsın); koyma kararı bugünkü patikalara göre.
				if _nearest_feature(c, false, true).x < wid * 0.6 + 1.0:
					continue
				var s := Vector3(wid / a_box.size.x, hgt / a_box.size.y, wid / a_box.size.z)
				var xf: Transform3D = _ground_xf(c, s, 6.0, -0.4 - a_box.position.y * s.y)
				if _nearest_feature(c, false).x >= wid * 0.6 + 1.0:
					_add_instance("MountainFaceRocks", model, xf, {})
					n += 1
	# Gövdeye dağılmış kayalar ve alçak yamaçlarda seyrek çam.
	for attempt: int in 3000:
		var p := Vector2(_rng.randf_range(HM_MIN.x, HM_MAX.x), _rng.randf_range(HM_MIN.y, HM_MAX.y))
		var sd: float = _massif_sd(p)
		if sd < 4.0:
			continue
		var f: float = _nearest_feature(p).x
		# Rastgele sayı çeken kararlar issue #68 öncesi patikalara (f_v1) göre verilir; böylece
		# zirveye eklenen kollar ormanın ve diğer kayaların yerini değiştirmez.
		var f_v1: float = _nearest_feature(p, true, true).x
		var h: float = _mountain_h(p)
		if _rng.randf() < 0.3 and sd < 30.0 and f_v1 > 4.0:
			if _rng.randf() < 0.5:
				var tm: String = PINES[_rng.randi() % 3]
				var txf: Transform3D = _ground_xf(p, Vector3.ONE * _rng.randf_range(2.2, 3.2), 4.0, h - 0.2)
				if f > 4.0:
					_add_instance("MountainTrees", tm, txf, {})
					n += 1
			continue
		var model: String = ROCKS[_rng.randi() % 3] if _rng.randf() < 0.75 else ROCK_MOSS
		var a_box: AABB = _model_aabb(model)
		var wid: float = _rng.randf_range(2.5, 7.0)
		var hgt: float = wid * _rng.randf_range(0.5, 1.0)
		if f_v1 < wid * 0.6 + 1.2:
			continue
		var s := Vector3(wid / a_box.size.x, hgt / a_box.size.y, wid / a_box.size.z)
		var xf: Transform3D = _ground_xf(p, s, 14.0, h - 0.3 * hgt - a_box.position.y * s.y)
		if f >= wid * 0.6 + 1.2:
			_add_instance("MountainRocks", model, xf, {"vis_end": 160.0})
			n += 1
	print("[bridge_scatter] dağ süsü: ", n)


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
	var near_river: bool = absf(p.x - RIVER_X) < 18.0
	var roll: float = _rng.randf()
	if _in_burned_forest(p):
		# Yanık orman (B): kuru, yanmış gövdeler; arada tek tük kurumuş çam.
		if roll < 0.4:
			return DEAD_TREE
		if roll < 0.8:
			return BIRCH_DEAD[_rng.randi() % 3]
		if roll < 0.9:
			return WILLOW_DEAD[_rng.randi() % 2]
		return PINES[_rng.randi() % 3]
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
	# Deneme sayısı alanla ölçeklenir (eski küçük haritada 26000 idi).
	for attempt: int in 200000:
		var p := Vector2(_rng.randf_range(WEST_X_MIN - 2.0, RIVER_X - BANK_X - 2.0), _rng.randf_range(-Z_LIMIT - 2.0, Z_LIMIT + 2.0))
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
		if bd >= BELT and _in_burned_forest(p):
			prob *= 0.6   # yanık ormanda ağaçlar seyrek
		if _rng.randf() > prob:
			continue
		var model: String = _pick_tree(p)
		if _try_tree(p, model, _tree_scale(model), spacing * _rng.randf_range(0.9, 1.15), true, "WestTrees"):
			trees += 1
	print("[bridge_scatter] batı ağaç: ", trees)

	# Çalılar: kümeler halinde, ağaç kümelerinin ve yolların kenarında daha sık.
	var bushes: int = 0
	for attempt: int in 45000:
		var p := Vector2(_rng.randf_range(WEST_X_MIN, RIVER_X - BANK_X - 1.5), _rng.randf_range(-Z_LIMIT, Z_LIMIT))
		if _path_edge_dist(p) < 0.4 or _clearing_edge_dist(p) < -1.5:
			continue
		if _in_burned_forest(p) and _rng.randf() < 0.75:
			continue
		var nb: float = _noise_bush.get_noise_2d(p.x, p.y)
		var edge_bonus: float = 0.35 if (_path_edge_dist(p) < 3.5 or absf(_clearing_edge_dist(p)) < 2.5) else 0.0
		if _rng.randf() > smoothstep(0.0, 0.55, nb) * 0.55 + edge_bonus:
			continue
		bushes += _bush_cluster(p, "WestBushes")
	print("[bridge_scatter] batı çalı: ", bushes)

	# Kaya kümeleri
	for i: int in 380:
		var c := Vector2(_rng.randf_range(WEST_X_MIN + 2.0, RIVER_X - BANK_X - 4.0), _rng.randf_range(-Z_LIMIT + 2.0, Z_LIMIT - 2.0))
		_rock_cluster(c, _rng.randi_range(1, 5), 0.7, 2.6, "WestRocks")

	# Kütükler ve devrik gövdeler: bölge açıklıklarının kenarında ve seyrek ormanda.
	for ci: int in 8:
		var spot: Vector2 = CLEARINGS[ci][0]
		var rad: float = CLEARINGS[ci][1]
		for k: int in _rng.randi_range(2, 4):
			var a: float = _rng.randf() * TAU
			var p: Vector2 = spot + Vector2(cos(a), sin(a)) * (rad + _rng.randf_range(0.5, 3.5))
			_place_stump_or_log(p, "WestDeadwood")
	for i: int in 280:
		var p := Vector2(_rng.randf_range(WEST_X_MIN + 4.0, RIVER_X - BANK_X - 4.0), _rng.randf_range(-Z_LIMIT + 4.0, Z_LIMIT - 4.0))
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
			var x: float = RIVER_X + side * (BANK_X + _rng.randf_range(-0.6, 0.9))
			var model: String = ROCKS[_rng.randi() % 3] if _rng.randf() < 0.7 else ROCK_MOSS
			var sc: float = _rng.randf_range(1.4, 3.2)
			_add_instance("BankRocks", model, _ground_xf(Vector2(x, z), Vector3(sc, sc * _rng.randf_range(0.8, 1.5), sc), 18.0, -_rng.randf_range(0.2, 0.9)), {"vis_end": 120.0})
			if _rng.randf() < 0.35:
				var bx: float = RIVER_X + side * (BANK_X + _rng.randf_range(1.0, 3.0))
				_bush_cluster(Vector2(bx, z + _rng.randf_range(-1.0, 1.0)), "BankBushes")
			# Kıyıya eğilen söğütler (batıda daha çok).
			if _rng.randf() < (0.22 if side < 0.0 else 0.08):
				var tp := Vector2(RIVER_X + side * (BANK_X + _rng.randf_range(2.2, 4.5)), z)
				if absf(tp.y) > 5.0 and _path_edge_dist(tp) > 1.5 and not _near_marker(tp, 3.0):
					var m: String = WILLOW if _rng.randf() < 0.6 else WILLOW_DEAD[_rng.randi() % 2]
					_try_tree(tp, m, _tree_scale(m), 3.2, absf(tp.y) < Z_LIMIT, "BankTrees")


# ---------------------------------------------------------------------------
# Doğu yakası
# ---------------------------------------------------------------------------

func _scatter_east() -> void:
	# Doğu düzlüğü (L, I, güney kıyı, J geçidi): kaya kümeleri ana karakter.
	for i: int in 140:
		var c := Vector2(_rng.randf_range(RIVER_X + BANK_X + 2.0, EAST_X_MAX - 1.0), _rng.randf_range(-Z_LIMIT + 1.0, Z_LIMIT - 1.0))
		if _massif_sd(c) > -3.0:
			continue
		var big: bool = _massif_sd(c) > -9.0 or _rng.randf() < 0.3
		_rock_cluster(c, _rng.randi_range(2, 5), 1.0 if big else 0.6, 3.0 if big else 2.0, "EastRocks")
	# Seyrek kuru ağaçlar ve dağ dibinde çam.
	var trees: int = 0
	for attempt: int in 9000:
		var p := Vector2(_rng.randf_range(RIVER_X + BANK_X + 1.0, EAST_X_MAX), _rng.randf_range(-Z_LIMIT - 3.0, Z_LIMIT + 3.0))
		var inner: float = _east_inner_dist(p)
		if inner < 0.0 or _blocked_for_solid(p, 1.6):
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
	for attempt: int in 5000:
		var p := Vector2(_rng.randf_range(RIVER_X + BANK_X + 1.5, EAST_X_MAX), _rng.randf_range(-Z_LIMIT, Z_LIMIT))
		if _east_inner_dist(p) < 1.0 or _path_edge_dist(p) < 0.5:
			continue
		if _rng.randf() > smoothstep(0.1, 0.6, _noise_bush.get_noise_2d(p.x, p.y)) * 0.6:
			continue
		_bush_cluster(p, "EastBushes")
	# Kemikler ve kafatası: eski savaş alanında (D) ve çıkmaz yolların sonlarında.
	var remains: Array[Vector2] = [Vector2(85, -97), Vector2(92, 125), Vector2(-220, 158), Vector2(-112, -128), Vector2(-104, -116)]
	for k: int in 12:
		remains.append(Vector2(-55, -10) + Vector2(_rng.randf_range(-11.0, 11.0), _rng.randf_range(-11.0, 11.0)))
	for p: Vector2 in remains:
		var q: Vector2 = p + Vector2(_rng.randf_range(-1.5, 1.5), _rng.randf_range(-1.5, 1.5))
		if _near_marker(q, 1.5) or _path_edge_dist(q) < 0.3:
			continue
		_add_instance("Remains", M + "props/Bones.glb", _ground_xf(q, Vector3.ONE * _rng.randf_range(0.8, 1.1), 3.0, -0.02), {"shadows": false})
		if _rng.randf() < 0.6:
			_add_instance("Remains", M + "props/Skull.glb", _ground_xf(q + Vector2(1.1, 0.4), Vector3.ONE * 0.8, 20.0, -0.04), {"shadows": false})


# ---------------------------------------------------------------------------
# Arka plan (oynanmayan alan): sadece görüntü, çarpışma yok.
# ---------------------------------------------------------------------------

func _scatter_backdrop() -> void:
	var n: int = 0
	for attempt: int in 52000:
		var p := Vector2(_rng.randf_range(WEST_X_MIN - BACKDROP, RIVER_X - BANK_X - 3.0), _rng.randf_range(-Z_LIMIT - BACKDROP, Z_LIMIT + BACKDROP))
		if _west_inner_dist(p) > -1.0:
			continue
		var d: float = _noise_tree.get_noise_2d(p.x, p.y)
		if _rng.randf() > 0.75 + 0.25 * d:
			continue
		var model: String = PINES[_rng.randi() % 3] if _rng.randf() < 0.85 else _pick_tree(p)
		if _try_tree(p, model, _tree_scale(model) * 1.1, 2.6, false, "BackdropTrees"):
			n += 1
	# Doğu yakasının kuzey ve güney ucu (nehirle dağ arası, harita dışı).
	for attempt: int in 5000:
		var p := Vector2(_rng.randf_range(RIVER_X + BANK_X + 3.0, HM_MAX.x), _rng.randf_range(-Z_LIMIT - BACKDROP, Z_LIMIT + BACKDROP))
		if absf(p.y) < Z_LIMIT + 1.0 or _massif_sd(p) > -2.0:
			continue
		if _rng.randf() < 0.6 and _try_tree(p, PINES[_rng.randi() % 3], _rng.randf_range(2.6, 3.6), 3.0, false, "BackdropTrees"):
			n += 1
	print("[bridge_scatter] arka plan ağaç: ", n)
	# Uzak dağlar: yükseklik haritasının ötesinde dev kayalar (ufuk çizgisi).
	for k: int in 70:
		var q := Vector2(_rng.randf_range(HM_MAX.x - 6.0, HM_MAX.x + 40.0), _rng.randf_range(HM_MIN.y - 20.0, HM_MAX.y + 20.0))
		if absf(q.y - 37.5) < 12.0:
			continue  # geçidin devamı görünür kalsın
		var sc: float = _rng.randf_range(10.0, 20.0)
		_add_instance("FarMountains", ROCKS[_rng.randi() % 3], _ground_xf(q, Vector3(sc, sc * _rng.randf_range(1.5, 3.2), sc), 6.0, 6.0), {})
	for k: int in 50:
		var q := Vector2(_rng.randf_range(HM_MIN.x + 10.0, HM_MAX.x), (HM_MIN.y - _rng.randf_range(2.0, 30.0)) if k % 2 == 0 else (HM_MAX.y + _rng.randf_range(2.0, 30.0)))
		var sc: float = _rng.randf_range(9.0, 16.0)
		_add_instance("FarMountains", ROCKS[_rng.randi() % 3], _ground_xf(q, Vector3(sc, sc * _rng.randf_range(1.2, 2.6), sc), 6.0, 4.0), {})


# ---------------------------------------------------------------------------
# Köprü, kervan, anıt
# ---------------------------------------------------------------------------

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


## Kral Yolu'nun batı kolunda verilen x'teki nokta ve yön.
func _road_at(x: float) -> Array:
	var pts: Array = PATHS[0][1]
	for i: int in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		if x >= a.x and x <= b.x:
			return [a.lerp(b, (x - a.x) / (b.x - a.x)), (b - a).normalized()]
	return [Vector2(x, 0.0), Vector2.RIGHT]


## Kervan (A): Kral Yolu'nun iki yanında arabalar; ilki devrik. Yol ortası açık kalır.
func _build_caravan() -> void:
	var props: Node3D = _ensure_node("Level/Props")
	var caravan := Node3D.new()
	caravan.name = "Caravan"
	_own(caravan, props)
	for i: int in CARAVAN_CARTS.size():
		var spec: Vector2 = CARAVAN_CARTS[i]
		var road: Array = _road_at(spec.x)
		var dir: Vector2 = road[1]
		var nrm := Vector2(-dir.y, dir.x) * spec.y
		var p: Vector2 = (road[0] as Vector2) + nrm * 6.0
		var yaw: float = rad_to_deg(atan2(-dir.y, dir.x)) + _rng.randf_range(-25.0, 25.0)
		_build_cart(caravan, "Cart%d" % (i + 1), p, yaw, i == 0 or i == 3, nrm)


func _build_cart(parent: Node3D, cart_name: String, pos: Vector2, yaw: float, overturned: bool, outward: Vector2) -> void:
	var cart := Node3D.new()
	cart.name = cart_name
	cart.position = Vector3(pos.x, 0.0, pos.y)
	cart.rotation_degrees.y = yaw
	_own(cart, parent)
	if overturned:
		_place_glb(cart, M + "props/Cart.glb", Vector3(0.0, 0.85, 0.0), Vector3(0.0, 0.0, 78.0), Vector3.ONE * 3.6, "CartModel")
		_box_body(cart, "CartBody", Vector3(0.0, 0.9, 0.0), 0.0, Vector3(2.9, 1.8, 3.4))
	else:
		_place_glb(cart, M + "props/Cart.glb", Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 3.6, "CartModel")
		_box_body(cart, "CartBody", Vector3(0.0, 0.9, 0.0), 0.0, Vector3(2.4, 1.8, 3.6))
	# Dökülen yük: yolun dış tarafına.
	var out_local: Vector3 = cart.transform.basis.inverse() * Vector3(outward.x, 0.0, outward.y)
	_place_glb(cart, M + "props/Barrel.glb", out_local * 2.4 + Vector3(0.0, 0.45, 0.8), Vector3(90.0, 0.0, 30.0), Vector3.ONE * 0.85, "BarrelFallen")
	for k: int in _rng.randi_range(1, 3):
		var p: Vector3 = out_local * _rng.randf_range(2.2, 3.4) + Vector3(_rng.randf_range(-1.6, 1.6), 0.0, _rng.randf_range(-1.6, 1.6)).slide(out_local.normalized())
		_place_glb(cart, M + "village/Crate.glb", p, Vector3(0.0, _rng.randf() * 90.0, 0.0), Vector3.ONE * 5.6, "Crate%d" % (k + 1))
		_box_body(cart, "CrateBody%d" % (k + 1), p + Vector3(0, 0.45, 0), 0.0, Vector3(0.85, 0.9, 0.85))
	if overturned:
		_place_glb(cart, M + "props/Coin_Pile.glb", out_local * 1.5 + Vector3(0.0, 0.0, -1.9), Vector3.ZERO, Vector3.ONE * 2.0, "SpilledCoins")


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


## Patikaların zemin şeridi: kenarları saydamlaşan tek bir mesh.
func _build_path_mesh() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for entry: Array in PATHS:
		var hw: float = entry[0]
		var pts: Array = entry[1]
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
				samples.append(Vector3(p.x, p.y, _path_width(hw, p)))
		var last: Vector2 = pts[n - 1]
		# Kral Yolu köprüye ve harita kenarına tam genişlikte varır; patikalar sivrilerek biter.
		samples.append(Vector3(last.x, last.y, hw if hw >= ROAD_HW else 0.6))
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
# Navmesh bake ve testler
# ---------------------------------------------------------------------------

## Sahnenin bir kopyasını ağaca koyar, navmesh'i bake eder, ulaşılamayan adacıkları
## siler, testleri yapar ve sonucu asıl sahnenin NavigationRegion3D'sine yazar.
func _bake_and_test() -> bool:
	var world := Node3D.new()
	world.name = "BakeWorld"
	root.add_child(world)
	world.add_child(_root.get_node("Level").duplicate())
	world.add_child(_root.get_node("InvisibleWalls").duplicate())
	world.add_child(_root.get_node("River").duplicate())
	# ScatterLayer ve HeightmapTerrain kendilerini bir sonraki karede kurar.
	for i: int in 4:
		await physics_frame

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
	# Sadece oynanabilir alan (arka plan zemini ve dağın harita dışı kısmı bake edilmesin).
	nm.filter_baking_aabb = AABB(Vector3(WEST_X_MIN - 1.0, -2.0, -Z_LIMIT - 1.0), Vector3(EAST_X_MAX - WEST_X_MIN + 2.0, 36.0, Z_LIMIT * 2.0 + 2.0))
	var src := NavigationMeshSourceGeometryData3D.new()
	var t0: int = Time.get_ticks_msec()
	NavigationServer3D.parse_source_geometry_data(nm, src, world)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	print("[bridge_scatter] navmesh: %d köşe, %d poligon, %d ms" % [nm.get_vertices().size(), nm.get_polygon_count(), Time.get_ticks_msec() - t0])
	var start := Vector3(PLAYER_START.x, 0.0, PLAYER_START.y)
	var removed: int = _prune_islands(nm, start)
	print("[bridge_scatter] ulaşılamayan navmesh adacığı silindi: %d poligon, kalan %d" % [removed, nm.get_polygon_count()])
	region_src.navigation_mesh = nm

	var region := NavigationRegion3D.new()
	region.navigation_mesh = nm
	world.add_child(region)
	var map: RID = region.get_navigation_map()
	for i: int in 600:
		await physics_frame
		if NavigationServer3D.map_get_closest_point(map, start).distance_to(start) < 1.0:
			print("[bridge_scatter] navigasyon haritası hazır (%d kare)" % i)
			break

	var ok: bool = true
	# 1) Başlangıçtan bütün işaret noktalarına yürünerek varılabilmeli.
	var targets: Array = []
	for group: String in ["SpawnPoints", "Craters", "LootSpots", "CivilianSpots", "MapMarkers", "Regions", "Animals"]:
		for c: Node in _root.get_node(group).get_children():
			if c.name == &"GoblinOutpost" or c.name == &"K_GoblinMevzisi":
				continue  # mevzi dağın üstünde, oyuncu çıkamaz (bilerek)
			targets.append([group + "/" + str(c.name), (c as Node3D).position])
	var fails: int = 0
	for t: Array in targets:
		var tp: Vector3 = t[1]
		var path: PackedVector3Array = _full_path(map, start, tp)
		var reach: float = path[path.size() - 1].distance_to(tp) if path.size() > 0 else 999.0
		if reach > 1.5:
			fails += 1
			print("[bridge_scatter] TEST HATA erişilemiyor: %s %s kalan=%.2f m" % [t[0], str(tp), reach])
	print("[bridge_scatter] TEST erişim: %d noktanın %d tanesine varılıyor" % [targets.size(), targets.size() - fails])
	if fails > 0:
		ok = false
	# 2) Mağaraya giden yol gizli başlangıçtan ve zirveden geçmeli.
	var cave := Vector3(CAVE_LEDGE_POS.x, CAVE_LEDGE_H, CAVE_LEDGE_POS.y)
	var cpath: PackedVector3Array = _full_path(map, start, cave)
	var clen: float = 0.0
	var via_start: bool = false
	var via_summit: bool = false
	for i: int in cpath.size():
		if i > 0:
			clen += cpath[i - 1].distance_to(cpath[i])
		var q := Vector2(cpath[i].x, cpath[i].z)
		via_start = via_start or q.distance_to(Vector2(CLIMB_PATH[1].x, CLIMB_PATH[1].y)) < 5.0
		via_summit = via_summit or q.distance_to(SUMMIT_POS) < SUMMIT_R + 1.0
	print("[bridge_scatter] TEST başlangıç->mağara: %.0f m, gizli başlangıçtan=%s, zirveden=%s" % [clen, via_start, via_summit])
	if not via_start or not via_summit or cpath.is_empty() or cpath[cpath.size() - 1].distance_to(cave) > 1.5:
		ok = false
	# 2b) Zirve birkaç yöne açılmalı ve mağara zirveden görünmeli (issue #68).
	ok = _summit_tests(map, world) and ok
	# 3) Navmesh bağlantısı: askerlerin tarafına tek yol J geçidi; dağa tek yol gizli patika;
	#    dağın gövdesinde (patika dışında) navmesh yok.
	ok = _nav_graph_tests(nm, start) and ok
	# 4) Fizik testi: navmesh'ten bağımsız, çarpışmalara bakarak yürünebilirlik taraması.
	ok = _physics_flood_test(world) and ok
	world.queue_free()
	return ok


## Zirve testleri (issue #68):
## a) Zirveden tırmanış patikasına, mağaraya ve her kolun sonuna yürünerek varılır; yolların
##    zirveden çıktığı yönler en az 3 ayrı yöne (aralarında en az 30°) dağılır. Kolların
##    yolu zirveden 3 m'den fazla alçalmaz (dağdan aşağı inen kol yok).
## b) Zirvenin kuzeydoğu kenarından bakınca mağara ağzındaki ışık ve duman kayaya takılmaz.
func _summit_tests(map: RID, world: Node3D) -> bool:
	var ok: bool = true
	var top := Vector3(SUMMIT_POS.x, SUMMIT_H, SUMMIT_POS.y)
	var climb: Vector3 = CLIMB_PATH[CLIMB_PATH.size() - 3]
	var targets: Array = [["tırmanış patikası", Vector3(climb.x, climb.z, climb.y), false],
			["mağara çıkıntısı", Vector3(CAVE_LEDGE_POS.x, CAVE_LEDGE_H, CAVE_LEDGE_POS.y), false]]
	for s: Array in SUMMIT_SPURS:
		var c: Vector2 = s[3]
		targets.append([str(s[0]), Vector3(c.x, float(s[5]), c.y), true])
	var bearings: Array[float] = []
	for t: Array in targets:
		var tp: Vector3 = t[1]
		var path: PackedVector3Array = _full_path(map, top, tp)
		var reach: float = path[path.size() - 1].distance_to(tp) if path.size() > 0 else 999.0
		var lowest: float = INF
		var exit_dir: float = NAN
		for q: Vector3 in path:
			lowest = minf(lowest, q.y)
			if is_nan(exit_dir) and Vector2(q.x, q.z).distance_to(SUMMIT_POS) > SUMMIT_R + 0.5:
				# 0 = kuzey (-Z), 90 = doğu (+X)
				exit_dir = fposmod(rad_to_deg(atan2(q.x - SUMMIT_POS.x, SUMMIT_POS.y - q.z)), 360.0)
		print("[bridge_scatter] TEST zirve -> %s: kalan=%.2f m, çıkış yönü=%.0f°, en alçak=%.1f m" % [t[0], reach, exit_dir, lowest])
		if reach > 1.5 or is_nan(exit_dir):
			ok = false
			continue
		if bool(t[2]) and lowest < SUMMIT_H - 3.0:
			print("[bridge_scatter] TEST HATA kol dağdan aşağı iniyor: ", t[0])
			ok = false
		bearings.append(exit_dir)
	bearings.sort()
	var dirs: int = 0
	for i: int in bearings.size():
		var gap: float = bearings[i] - bearings[i - 1] if i > 0 else bearings[0] + 360.0 - bearings[bearings.size() - 1]
		if gap >= 30.0 or bearings.size() == 1:
			dirs += 1
	print("[bridge_scatter] TEST zirveden ayrı çıkış yönü: %d (en az 3 olmalı)" % dirs)
	if dirs < 3:
		ok = false

	# b) Görüş: göz yüksekliğinden (1.7 m) ağızdaki ışığa ve dumanın üstüne ışın. Sadece
	#    yükseklik haritası (kaya) engel sayılır; görünmez duvarlar ve süsler sayılmaz.
	var mouth: Node3D = _root.get_node("Level/EastBank/CaveMouth")
	var aims: Array[Vector3] = [mouth.transform * Vector3(0.3, 1.2, 0.2), mouth.transform * Vector3(0.0, 7.0, 3.0)]
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var dir_ne: Vector2 = (_cave_mouth_pos() - SUMMIT_POS).normalized()
	var seen: int = 0
	var tries: int = 0
	for k: int in 5:
		var e: Vector2 = SUMMIT_POS + dir_ne.rotated(deg_to_rad(-40.0 + 20.0 * k)) * (SUMMIT_R - 1.0)
		for aim: Vector3 in aims:
			tries += 1
			if _terrain_clear(space, Vector3(e.x, SUMMIT_H + 1.7, e.y), aim):
				seen += 1
	print("[bridge_scatter] TEST zirveden mağara ağzı görünüyor: %d / %d bakışta (en az 1 olmalı)" % [seen, tries])
	if seen == 0:
		ok = false
	return ok


## İki nokta arasında dağın yükseklik haritası (kaya) yoksa true. Diğer çarpışmalar atlanır.
func _terrain_clear(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	var skip: Array[RID] = []
	for i: int in 64:
		var hit: Dictionary = space.intersect_ray(q)
		if hit.is_empty():
			return true
		var col: Object = hit["collider"]
		if col is Node and (col as Node).name == &"Mountains":
			return false
		skip.append(hit["rid"])
		q.exclude = skip
	return false


## Arama sınırı olmadan yol (Godot varsayılanı 4096 poligonda aramayı keser; bu harita büyük).
func _full_path(map: RID, from: Vector3, to: Vector3) -> PackedVector3Array:
	var params := NavigationPathQueryParameters3D.new()
	params.map = map
	params.start_position = from
	params.target_position = to
	params.path_search_max_polygons = 0
	var result := NavigationPathQueryResult3D.new()
	NavigationServer3D.query_path(params, result)
	return result.path


## Askerlerin tarafı: geçitte, kayaların düşeceği yerin doğusu (yerde, dağın üstü değil).
func _is_soldier_side(p: Vector3) -> bool:
	return p.x > ROCKFALL_POS.x + 4.0 and p.z > 20.0 and p.z < 55.0 and p.y < 3.0


## Poligon komşulukları (ortak kenar = aynı iki köşe konumu). Godot da kenarları böyle bağlar.
func _nav_graph(nm: NavigationMesh) -> Dictionary:
	var verts: PackedVector3Array = nm.get_vertices()
	var keys: Array[Vector3i] = []
	for v: Vector3 in verts:
		keys.append(Vector3i(roundi(v.x * 20.0), roundi(v.y * 20.0), roundi(v.z * 20.0)))
	var edge_owner: Dictionary = {}
	var adj: Array[PackedInt32Array] = []
	var centers := PackedVector3Array()
	for pi: int in nm.get_polygon_count():
		adj.append(PackedInt32Array())
		var poly: PackedInt32Array = nm.get_polygon(pi)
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
		centers.append(c / float(poly.size()))
	return {"adj": adj, "centers": centers}


func _nav_nearest_poly(g: Dictionary, p: Vector3) -> int:
	var centers: PackedVector3Array = g["centers"]
	var best: int = -1
	var best_d: float = INF
	for i: int in centers.size():
		var d: float = centers[i].distance_squared_to(p)
		if d < best_d:
			best_d = d
			best = i
	return best


## blocked[i] = 1 olan poligonlardan geçmeden başlangıçtan varılan poligonlar.
func _nav_flood(g: Dictionary, from: int, blocked: PackedByteArray) -> PackedByteArray:
	var adj: Array[PackedInt32Array] = g["adj"]
	var seen := PackedByteArray()
	seen.resize(adj.size())
	if from < 0 or blocked[from] == 1:
		return seen
	var stack := PackedInt32Array([from])
	seen[from] = 1
	while not stack.is_empty():
		var cur: int = stack[stack.size() - 1]
		stack.resize(stack.size() - 1)
		for nb: int in adj[cur]:
			if seen[nb] == 0 and blocked[nb] == 0:
				seen[nb] = 1
				stack.append(nb)
	return seen


## Başlangıçla bağlantısı olmayan navmesh parçalarını siler (dağın tepesindeki düzlükler,
## mevzi vb.). Böylece oraya sağ tıkla yol bulunmaz. Silinen poligon sayısını döndürür.
func _prune_islands(nm: NavigationMesh, start: Vector3) -> int:
	var g: Dictionary = _nav_graph(nm)
	var blocked := PackedByteArray()
	blocked.resize(nm.get_polygon_count())
	var keep: PackedByteArray = _nav_flood(g, _nav_nearest_poly(g, start), blocked)
	var verts: PackedVector3Array = nm.get_vertices()
	var polys: Array[PackedInt32Array] = []
	for i: int in nm.get_polygon_count():
		polys.append(nm.get_polygon(i))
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


func _nav_graph_tests(nm: NavigationMesh, start: Vector3) -> bool:
	var ok: bool = true
	var g: Dictionary = _nav_graph(nm)
	var centers: PackedVector3Array = g["centers"]
	var n: int = centers.size()
	var from: int = _nav_nearest_poly(g, start)
	var none := PackedByteArray()
	none.resize(n)
	var all_reach: PackedByteArray = _nav_flood(g, from, none)
	# a) Geçidi kayaların yerinde kes: askerlerin tarafı kopmalı.
	var cut_pass := PackedByteArray()
	cut_pass.resize(n)
	var soldier_total: int = 0
	for i: int in n:
		var c: Vector3 = centers[i]
		if absf(c.x - ROCKFALL_POS.x) < 3.0 and c.z > 20.0 and c.z < 55.0:
			cut_pass[i] = 1
		if _is_soldier_side(c) and all_reach[i] == 1:
			soldier_total += 1
	var after_cut: PackedByteArray = _nav_flood(g, from, cut_pass)
	var soldier_leak: int = 0
	for i: int in n:
		if after_cut[i] == 1 and _is_soldier_side(centers[i]):
			soldier_leak += 1
	print("[bridge_scatter] TEST askerlerin tarafı: açıkken %d poligon, geçit kesilince bağlı kalan %d (0 olmalı)" % [soldier_total, soldier_leak])
	if soldier_total == 0 or soldier_leak > 0:
		ok = false
	# b) Gizli başlangıcı kes: zirve ve mağara kopmalı (dağa başka çıkış yok).
	var cut_climb := PackedByteArray()
	cut_climb.resize(n)
	var cs := Vector2(CLIMB_PATH[1].x, CLIMB_PATH[1].y)
	for i: int in n:
		if Vector2(centers[i].x, centers[i].z).distance_to(cs) < 3.5:
			cut_climb[i] = 1
	var after_climb: PackedByteArray = _nav_flood(g, from, cut_climb)
	var mountain_leak: int = 0
	var mountain_total: int = 0
	for i: int in n:
		if centers[i].y > 3.0 and _massif_sd(Vector2(centers[i].x, centers[i].z)) > 3.0:
			mountain_total += all_reach[i]
			mountain_leak += after_climb[i]
	print("[bridge_scatter] TEST dağ: %d poligon, gizli başlangıç kesilince bağlı kalan %d (0 olmalı)" % [mountain_total, mountain_leak])
	if mountain_total == 0 or mountain_leak > 0:
		ok = false
	# c) Dağın içinde patika/platform dışında navmesh olmamalı (aşağı inen yamaç yok).
	var stray: int = 0
	for i: int in n:
		var q := Vector2(centers[i].x, centers[i].z)
		if all_reach[i] == 1 and _massif_sd(q) > 1.5 and _nearest_feature(q, false).x > 0.8:
			stray += 1
			if stray <= 5:
				print("[bridge_scatter] TEST HATA dağ gövdesinde navmesh: ", centers[i])
	print("[bridge_scatter] TEST dağ gövdesinde patika dışı navmesh: %d (0 olmalı)" % stray)
	if stray > 0:
		ok = false
	return ok


## Çarpışmalara bakan bağımsız test: haritayı 1 m'lik ızgarayla tarar. Komşu hücreye
## ancak yükseklik farkı küçükse (≤ 0.45 m) ve arada duvar/engel yoksa geçilebilir sayılır.
## Sonra başlangıçtan yayılarak (1) normalde, (2) J geçidi kesilince, (3) gizli başlangıç
## kesilince nerelere varıldığına bakar.
func _physics_flood_test(world: Node3D) -> bool:
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var nx: int = int(EAST_X_MAX - WEST_X_MIN)
	var nz: int = int(Z_LIMIT * 2.0)
	var t0: int = Time.get_ticks_msec()
	var hts := PackedFloat32Array()
	hts.resize(nx * nz)
	var q := PhysicsRayQueryParameters3D.new()
	for j: int in nz:
		for i: int in nx:
			var x: float = WEST_X_MIN + 0.5 + i
			var z: float = -Z_LIMIT + 0.5 + j
			q.from = Vector3(x, 60.0, z)
			q.to = Vector3(x, -5.0, z)
			var hit: Dictionary = space.intersect_ray(q)
			hts[j * nx + i] = (hit["position"] as Vector3).y if hit.has("position") else -99.0
	# Kenar geçilebilirliği: bit 1 = doğu komşu, bit 2 = güney komşu.
	var pass_bits := PackedByteArray()
	pass_bits.resize(nx * nz)
	for j: int in nz:
		for i: int in nx:
			var k: int = j * nx + i
			var h: float = hts[k]
			if h < -50.0:
				continue
			for dir: int in 2:
				var ni: int = i + (1 if dir == 0 else 0)
				var nj: int = j + (1 if dir == 1 else 0)
				if ni >= nx or nj >= nz:
					continue
				var h2: float = hts[nj * nx + ni]
				if h2 < -50.0 or absf(h2 - h) > 0.45:
					continue
				var y: float = maxf(h, h2) + 0.6
				q.from = Vector3(WEST_X_MIN + 0.5 + i, y, -Z_LIMIT + 0.5 + j)
				q.to = Vector3(WEST_X_MIN + 0.5 + ni, y, -Z_LIMIT + 0.5 + nj)
				if space.intersect_ray(q).is_empty():
					pass_bits[k] |= (1 if dir == 0 else 2)
	print("[bridge_scatter] fizik taraması: %d hücre, %d ms" % [nx * nz, Time.get_ticks_msec() - t0])

	var cell_of := func(p: Vector2) -> int:
		return clampi(int(p.y + Z_LIMIT), 0, nz - 1) * nx + clampi(int(p.x - WEST_X_MIN), 0, nx - 1)
	var start: int = cell_of.call(PLAYER_START)
	var summit: int = cell_of.call(SUMMIT_POS)
	var cave: int = cell_of.call(CAVE_LEDGE_POS)
	var soldier: int = cell_of.call(Vector2(220, 37.5))
	var ok: bool = true

	var blocked := PackedByteArray()
	blocked.resize(nx * nz)
	var r0: PackedByteArray = _grid_flood(pass_bits, nx, nz, start, blocked)
	var stray: int = 0
	for j: int in nz:
		for i: int in nx:
			if r0[j * nx + i] == 0:
				continue
			var p := Vector2(WEST_X_MIN + 0.5 + i, -Z_LIMIT + 0.5 + j)
			if _massif_sd(p) > 1.5 and _nearest_feature(p, false).x > 0.8:
				stray += 1
				if stray <= 5:
					print("[bridge_scatter] TEST HATA dağ gövdesine çıkılabiliyor: ", p, " y=", hts[j * nx + i])
	print("[bridge_scatter] TEST fizik normal: zirve=%s mağara=%s askerlerin tarafı=%s, dağ gövdesinde yürünen hücre=%d (0 olmalı)" % [r0[summit] == 1, r0[cave] == 1, r0[soldier] == 1, stray])
	if r0[summit] == 0 or r0[cave] == 0 or r0[soldier] == 0 or stray > 0:
		ok = false

	for j: int in nz:
		for i: int in nx:
			var x: float = WEST_X_MIN + 0.5 + i
			var z: float = -Z_LIMIT + 0.5 + j
			if absf(x - ROCKFALL_POS.x) < 2.0 and z > 20.0 and z < 55.0:
				blocked[j * nx + i] = 1
	var r1: PackedByteArray = _grid_flood(pass_bits, nx, nz, start, blocked)
	var leak: int = 0
	for j: int in nz:
		for i: int in nx:
			var k: int = j * nx + i
			if r1[k] == 1 and _is_soldier_side(Vector3(WEST_X_MIN + 0.5 + i, hts[k], -Z_LIMIT + 0.5 + j)):
				leak += 1
	print("[bridge_scatter] TEST fizik J kesilince: askerlerin tarafında varılan hücre=%d (0 olmalı)" % leak)
	if leak > 0:
		ok = false

	blocked.fill(0)
	var cs := Vector2(CLIMB_PATH[1].x, CLIMB_PATH[1].y)
	for j: int in nz:
		for i: int in nx:
			if Vector2(WEST_X_MIN + 0.5 + i, -Z_LIMIT + 0.5 + j).distance_to(cs) < 4.0:
				blocked[j * nx + i] = 1
	var r2: PackedByteArray = _grid_flood(pass_bits, nx, nz, start, blocked)
	print("[bridge_scatter] TEST fizik gizli başlangıç kesilince: zirve=%s mağara=%s (ikisi de false olmalı)" % [r2[summit] == 1, r2[cave] == 1])
	if r2[summit] == 1 or r2[cave] == 1:
		ok = false
	return ok


func _grid_flood(bits: PackedByteArray, nx: int, nz: int, from: int, blocked: PackedByteArray) -> PackedByteArray:
	var seen := PackedByteArray()
	seen.resize(nx * nz)
	if blocked[from] == 1:
		return seen
	var stack := PackedInt32Array([from])
	seen[from] = 1
	while not stack.is_empty():
		var k: int = stack[stack.size() - 1]
		stack.resize(stack.size() - 1)
		var i: int = k % nx
		var nbs: Array[int] = []
		if bits[k] & 1:
			nbs.append(k + 1)
		if bits[k] & 2:
			nbs.append(k + nx)
		if i > 0 and bits[k - 1] & 1:
			nbs.append(k - 1)
		if k >= nx and bits[k - nx] & 2:
			nbs.append(k - nx)
		for nb: int in nbs:
			if seen[nb] == 0 and blocked[nb] == 0:
				seen[nb] = 1
				stack.append(nb)
	return seen
