class_name MobaMinimap
extends Control
## Sağ alttaki Dota 2 / LoL tarzı mini harita. Bütün haritayı sabit çerçevede gösterir (kuzey yukarıda).
## ArenaHud ve DiabloHud ekler, bind_player ile yerel kahramana bağlar.
##
## - Arazi: harita yüklenince tepeden tek bir fotoğraf çekilir (_bake_terrain), sonra hep o çizilir.
## - Savaş sisi: arazi sisin altından soluk görünür. Düşman sadece canlı bir dostun (kahraman, bot,
##   takip eden sivil) görüş alanındaysa çizilir. Siste kalan boss da görünmez.
## - Alt basılıyken dost kahramanlar portre rozeti olur. Alt + sol tık ping atar.
## - Sol tık / sürükleme kamerayı taşır, sağ tık kahramanı yürütür.
## - Boyut Ayarlar'dan gelir (SettingsManager.minimap_size), harita sınırları TopDownCamera'dan.
##
## Çizim üç katmandır: _terrain (arazi ve sis), _ground (kamera çerçevesi, haritadan taşmaz) ve _icons.
##
## Ağ notu: sadece görüntüdür, her bilgisayarda yerelde çalışır. Yürüme emri ve ping, Player
## üzerinden sunucuya gider; ping sunucudan add_ping ile geri gelir.

const GROUP: StringName = &"moba_minimaps"

# --- Yerleşim (arayüz birimi) ---
## Ekran kenarından uzaklık. FRAME ile birlikte 20 eder: haritaya tıklarken kenar kaydırma başlamaz.
const EDGE_MARGIN: float = 12.0
## ArenaHud ve DiabloHud'un ortadaki alt paneli bu kadar sağa uzanır.
const BOTTOM_PANEL_HALF_WIDTH: float = 360.0
const PANEL_GAP: float = 8.0
## Çok uzun haritalarda (Sefer 1) kısa kenar seçilen boyutun en az bu kadarıdır, uzun kenar seçileni aşar.
const MIN_SHORT_RATIO: float = 0.4
## Uzun kenar ekran yüksekliğinin bu kadarını geçmez, sağ üstteki görev paneline binmez.
const MAX_HEIGHT_RATIO: float = 0.6

# --- Çizim (ekran pikseli) ---
const FRAME: float = 8.0
const REDRAW_INTERVAL: float = 1.0 / 30.0
const BADGE_RADIUS: float = 11.0
const PORTRAIT_PIXELS: int = 64

# --- Görüş (metre) ---
const HERO_SIGHT: float = 32.0
const NIGHT_VISION_SIGHT: float = 40.0
const CIVILIAN_SIGHT: float = 12.0

# --- Arazi fotoğrafı ---
## Fotoğrafın uzun kenarı (piksel).
const TERRAIN_PIXELS: int = 512
const TERRAIN_CAMERA_HEIGHT: float = 180.0
const TERRAIN_CAMERA_FAR: float = 450.0
## Koddan kurulan arazi ve binalar sahnede tamamlansın diye beklenen kare sayısı.
const TERRAIN_WAIT_FRAMES: int = 3
## Fotoğrafın ortalama parlaklık hedefi ve en fazla kaç kat parlatılacağı.
const TERRAIN_LUMINANCE: float = 0.55
const TERRAIN_MAX_GAIN: float = 2.2
## Fotoğrafta görünmeyecek hareketli birimler.
const UNIT_GROUPS: Array[StringName] = [&"players", &"enemies", &"civilians"]
const COLOR_TERRAIN_EMPTY := Color(0.10, 0.11, 0.13)

## Sis gölgelendiricisindeki sights dizisinin boyutu. Kahramanlar listede önce gelir.
const MAX_SIGHTS: int = 64
const COLOR_FOG := Color(0.04, 0.06, 0.10, 0.50)
## Arazi dokusunun üstüne sis örter, görüş alanlarını yumuşak kenarla açar.
const FOG_SHADER_CODE: String = """
shader_type canvas_item;

// Haritanın dünyadaki yeri: xy köşe, zw boyut (metre).
uniform vec4 bounds;
uniform vec4 fog_color;
// Görüş alanları: x, z, yarıçap (metre).
uniform vec3 sights[64];
uniform int sight_count = 0;

void fragment() {
	vec2 world = bounds.xy + UV * bounds.zw;
	float seen = 0.0;
	for (int i = 0; i < sight_count; i++) {
		float radius = sights[i].z;
		seen = max(seen, 1.0 - smoothstep(radius * 0.8, radius, distance(world, sights[i].xy)));
	}
	COLOR.rgb = mix(COLOR.rgb, fog_color.rgb, fog_color.a * (1.0 - seen));
	// Görüş sınırında ince aydınlık eşik.
	COLOR.rgb += vec3(0.10, 0.11, 0.12) * smoothstep(0.0, 0.25, seen) * (1.0 - smoothstep(0.25, 0.6, seen));
}
"""

const COLOR_CAMERA := Color(0.95, 0.94, 0.88, 0.75)
const COLOR_OWN := Color(1.0, 0.97, 0.86)
const COLOR_ALLY := Color(0.3, 0.95, 0.55)
const COLOR_ALLY_CORE := Color(0.25, 0.6, 1.0)
const COLOR_DOWNED := Color(1.0, 0.6, 0.12)
const COLOR_CIVILIAN := Color(0.55, 0.95, 0.9)

enum Marker { NPC, DIAMOND, CROSS, BOX, PORTAL }
## Etkileşimli nesnenin işareti ve rengi. NPC ve portal hep görünür, diğerleri kullanılınca kalkar.
const PROP_MARKERS: Dictionary = {
	InteractableProp.PropType.QUEST_NPC: [Marker.NPC, Color(1.0, 0.86, 0.26)],
	InteractableProp.PropType.NPC_SCOUT: [Marker.NPC, Color(1.0, 0.86, 0.26)],
	InteractableProp.PropType.NPC_SEER: [Marker.NPC, Color(1.0, 0.86, 0.26)],
	InteractableProp.PropType.NPC_BLACKSMITH: [Marker.NPC, Color(1.0, 0.86, 0.26)],
	InteractableProp.PropType.LORE_STONE: [Marker.DIAMOND, Color(1.0, 0.9, 0.45)],
	InteractableProp.PropType.RUNE_SHRINE: [Marker.DIAMOND, Color(1.0, 0.42, 0.16)],
	InteractableProp.PropType.SOLAR_BRAZIER: [Marker.DIAMOND, Color(1.0, 0.42, 0.16)],
	InteractableProp.PropType.MOON_TOTEM: [Marker.DIAMOND, Color(0.45, 0.96, 1.0)],
	InteractableProp.PropType.SHRINE_FRENZY: [Marker.DIAMOND, Color(1.0, 0.74, 0.16)],
	InteractableProp.PropType.SHRINE_GREED: [Marker.DIAMOND, Color(1.0, 0.74, 0.16)],
	InteractableProp.PropType.SHRINE_PROTECTION: [Marker.DIAMOND, Color(0.35, 0.85, 1.0)],
	InteractableProp.PropType.HEALING_WELL: [Marker.CROSS, Color(1.0, 0.35, 0.42)],
	InteractableProp.PropType.CHEST: [Marker.BOX, Color(0.95, 0.76, 0.24)],
	InteractableProp.PropType.ACT_PORTAL: [Marker.PORTAL, Color(0.35, 0.98, 0.75)],
}

var _player: Player
var _accent: Color = WarHudStyle.COLOR_BRONZE_LIGHT
var _terrain := Control.new()
var _ground := Control.new()
var _icons := Control.new()
## Haritanın dünyadaki sınırları (X, Z) ve mini haritada kapladığı yer.
var _bounds := Rect2()
var _map_rect := Rect2()
var _px_per_meter: float = 0.0
var _redraw_timer: float = 0.0

var _fog_material := ShaderMaterial.new()
## Haritanın tepeden fotoğrafı. Çekilene kadar düz renk.
var _terrain_texture: ImageTexture
## Fotoğrafı çekilen (ya da çekilmekte olan) harita sınırları.
var _baked_bounds := Rect2()
# Sadece fotoğraf karesinde değiştirilir, _restore_scene geri alır.
var _hidden_units: Array[Node3D] = []
## Uzakta çizilmeyen nesne -> asıl visibility_range_end değeri.
var _range_ends: Dictionary[GeometryInstance3D, float] = {}

var _is_panning: bool = false

# Her çizimden önce _collect_allies ile yenilenir.
var _heroes: Array[Player] = []
var _civilians: Array[Node3D] = []
## Dostların görüş alanları: (X, Z, yarıçap).
var _sights: PackedVector3Array = PackedVector3Array()

var _pings: Array[Ping] = []
## Portre yolu -> yuvarlak kesilmiş küçük doku. Dosyası yoksa null.
var _portraits: Dictionary[String, Texture2D] = {}


class Ping:
	var hero: ArpgHeroData
	var color: Color
	var world_pos: Vector3
	var start_msec: int

	func get_age() -> float:
		return float(Time.get_ticks_msec() - start_msec) / 1000.0


func _ready() -> void:
	add_to_group(GROUP)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var fog_shader := Shader.new()
	fog_shader.code = FOG_SHADER_CODE
	_fog_material.shader = fog_shader
	_fog_material.set_shader_parameter(&"fog_color", COLOR_FOG)
	_terrain.material = _fog_material
	_terrain.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var empty := Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
	empty.fill(COLOR_TERRAIN_EMPTY)
	_terrain_texture = ImageTexture.create_from_image(empty)
	_terrain.draw.connect(_draw_terrain)
	_ground.clip_contents = true
	_ground.draw.connect(_draw_ground)
	_icons.draw.connect(_draw_icons)
	# Portreler küçültülünce pürüzlü görünmesin.
	_icons.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for layer: Control in [_terrain, _ground, _icons]:
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(layer)
	SettingsManager.changed.connect(_update_layout)
	get_viewport().size_changed.connect(_update_layout)
	_update_layout()


## Harita fotoğraf çekilirken kapanırsa sahne gizli kalmasın.
func _exit_tree() -> void:
	_restore_scene()


func bind_player(player: Player, accent: Color = WarHudStyle.COLOR_BRONZE_LIGHT) -> void:
	_player = player
	_accent = accent
	queue_redraw()


## Tam ekran bir menü (kahraman seçimi, ayarlar, ölüm ekranı) açık mı?
func is_menu_open() -> bool:
	var camera: TopDownCamera = TopDownCamera.active_camera
	return camera != null and camera.is_menu_open()


## Player._show_ping her bilgisayarda çağırır. Harita gizliyken de kaydedilir, açılınca kalan süresi görünür.
func add_ping(hero_id: String, color: Color, world_pos: Vector3) -> void:
	_drop_old_pings()
	var ping := Ping.new()
	ping.hero = HeroCatalog.get_by_net_id(hero_id)
	ping.color = color
	ping.world_pos = world_pos
	ping.start_msec = Time.get_ticks_msec()
	_pings.append(ping)


func _process(delta: float) -> void:
	_redraw_timer -= delta
	if _redraw_timer > 0.0 or not is_visible_in_tree():
		return
	# Saniyede 30 çizim yeter. Konum ve sis aynı anda hesaplandığı için düşman siste görünüp kaybolmaz.
	_redraw_timer = REDRAW_INTERVAL
	if _read_bounds() != _bounds:
		_update_layout()
	if _bounds.has_area() and _baked_bounds != _bounds:
		_bake_terrain()
	_collect_allies()
	_drop_old_pings()
	_fog_material.set_shader_parameter(&"sights", _sights.slice(0, MAX_SIGHTS))
	_fog_material.set_shader_parameter(&"sight_count", mini(_sights.size(), MAX_SIGHTS))
	_ground.queue_redraw()
	_icons.queue_redraw()


# --- Boyut ve koordinatlar ---

## Seçilen boyut gerçek ekran pikselidir. Arayüz 1152 genişliğe göre kurulup pencereye büyütüldüğü için
## (project.godot, stretch) harita bu büyütmenin tersiyle ölçeklenir: 190 px her pencerede 190 pikseldir.
## Seçilen boyut uzun kenardır, kısa kenar haritanın en-boy oranından gelir: çerçevede boşluk kalmaz.
## Tek istisna çok uzun haritalardır (MIN_SHORT_RATIO).
## Sağda yeterli yer yoksa alt panele binmeyecek kadar küçülür. Arayüz 1152 birimden dar olmadığından
## sol alttaki CameraHud'a hiç ulaşmaz.
func _update_layout() -> void:
	_bounds = _read_bounds()
	var stretch: float = get_viewport().get_stretch_transform().get_scale().x
	var free_width: float = get_viewport_rect().size.x * 0.5 - BOTTOM_PANEL_HALF_WIDTH - PANEL_GAP - EDGE_MARGIN
	var world_size: Vector2 = _bounds.size if _bounds.has_area() else Vector2.ONE
	var chosen: float = float(SettingsManager.minimap_size)
	var pixels: float = maxf(
		(chosen - FRAME * 2.0) / maxf(world_size.x, world_size.y),
		(chosen * MIN_SHORT_RATIO - FRAME * 2.0) / minf(world_size.x, world_size.y)
	)
	var free_height: float = get_viewport_rect().size.y * MAX_HEIGHT_RATIO
	pixels = minf(pixels, (floorf(free_width * stretch) - FRAME * 2.0) / world_size.x)
	pixels = minf(pixels, (floorf(free_height * stretch) - FRAME * 2.0) / world_size.y)
	_px_per_meter = pixels if _bounds.has_area() else 0.0
	_map_rect = Rect2(Vector2.ONE * FRAME, world_size * pixels)
	var outer: Vector2 = _map_rect.size + Vector2.ONE * FRAME * 2.0
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	offset_right = -EDGE_MARGIN
	offset_bottom = -EDGE_MARGIN
	offset_left = -EDGE_MARGIN - outer.x
	offset_top = -EDGE_MARGIN - outer.y
	pivot_offset = outer
	scale = Vector2.ONE / stretch
	for layer: Control in [_terrain, _ground]:
		layer.position = _map_rect.position
		layer.size = _map_rect.size
	_fog_material.set_shader_parameter(&"bounds", Vector4(_bounds.position.x, _bounds.position.y, _bounds.size.x, _bounds.size.y))
	queue_redraw()
	_terrain.queue_redraw()


## Harita sınırları kameradan okunur; kamera yoksa boştur.
func _read_bounds() -> Rect2:
	var camera: TopDownCamera = TopDownCamera.active_camera
	if camera == null:
		return Rect2()
	return Rect2(camera.map_bounds_min, camera.map_bounds_max - camera.map_bounds_min).abs()


## Dünya noktasının mini haritadaki yeri. Sınırın biraz dışındaki nesne kenarda durur.
func world_to_map(world_pos: Vector3) -> Vector2:
	var at: Vector2 = _map_rect.position + (Vector2(world_pos.x, world_pos.z) - _bounds.position) * _px_per_meter
	return at.clamp(_map_rect.position, _map_rect.end)


func map_to_world(map_pos: Vector2) -> Vector3:
	var at: Vector2 = _bounds.position + (map_pos.clamp(_map_rect.position, _map_rect.end) - _map_rect.position) / _px_per_meter
	return Vector3(at.x, 0.0, at.y)


# --- Arazi fotoğrafı ---

## Haritayı tepeden bir kez çeker ve dokuya çevirir. Sonrasında ekran kartına ek yük kalmaz.
func _bake_terrain() -> void:
	_baked_bounds = _bounds
	# Ekransız (headless) çalışmada görüntü üretilmez, düz renk kalır.
	if DisplayServer.get_name() == "headless":
		return
	var bounds: Rect2 = _bounds
	for i: int in TERRAIN_WAIT_FRAMES:
		await get_tree().process_frame
	var viewport: SubViewport = _create_terrain_viewport(bounds)
	add_child(viewport)
	# Oyun kodunun işi bittikten sonra, tam çizimden önce gizle: birimler sadece bu karede görünmez.
	await RenderingServer.frame_pre_draw
	_prepare_scene()
	await RenderingServer.frame_post_draw
	_restore_scene()
	var image: Image = viewport.get_texture().get_image()
	viewport.queue_free()
	# Bu arada sınırlar değiştiyse yeni fotoğraf zaten çekiliyor.
	if image == null or image.is_empty() or bounds != _baked_bounds:
		return
	_brighten_terrain(image)
	image.generate_mipmaps()
	_terrain_texture = ImageTexture.create_from_image(image)
	_terrain.queue_redraw()


## Koyu haritalarda (orman, zindan) yollar sisin altında da seçilsin: ortalama parlaklığı hedefe çeker,
## renkleri canlandırır. Zaten aydınlık olan haritayı karartmaz.
func _brighten_terrain(image: Image) -> void:
	var average := image.duplicate() as Image
	average.resize(1, 1, Image.INTERPOLATE_TRILINEAR)
	var luminance: float = maxf(average.get_pixel(0, 0).get_luminance(), 0.01)
	image.adjust_bcs(clampf(TERRAIN_LUMINANCE / luminance, 1.0, TERRAIN_MAX_GAIN), 1.0, 1.25)


## Ana sahneyi paylaşan, dik aşağı bakan, tek kare çizen geçici görünüm.
func _create_terrain_viewport(bounds: Rect2) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.world_3d = get_viewport().find_world_3d()
	viewport.size = Vector2i((bounds.size * float(TERRAIN_PIXELS) / maxf(bounds.size.x, bounds.size.y)).round()).maxi(1)
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

	# Haritanın kendi sisi ve karanlığı fotoğrafı karartmasın.
	var environment := Environment.new()
	environment.fog_enabled = false
	environment.volumetric_fog_enabled = false
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = COLOR_TERRAIN_EMPTY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.96, 0.97, 1.0)
	environment.ambient_light_energy = 0.9

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.size = bounds.size.y
	camera.far = TERRAIN_CAMERA_FAR
	camera.environment = environment
	camera.position = Vector3(bounds.get_center().x, TERRAIN_CAMERA_HEIGHT, bounds.get_center().y)
	camera.rotation_degrees.x = -90.0
	viewport.add_child(camera)
	camera.current = true
	return viewport


## Hareketli birimleri gizler. Ağaç ve çalılar normalde uzaktan çizilmez (ScatterLayer.visibility_end),
## tepedeki kamera uzakta olduğu için bu sınırı da kaldırır.
func _prepare_scene() -> void:
	for group: StringName in UNIT_GROUPS:
		for node: Node in get_tree().get_nodes_in_group(group):
			var unit := node as Node3D
			if unit != null and unit.visible:
				unit.visible = false
				_hidden_units.append(unit)
	for layer: Node in get_tree().get_nodes_in_group(ScatterLayer.GROUP):
		for child: Node in layer.get_children(true):
			var part := child as GeometryInstance3D
			if part != null and part.visibility_range_end > 0.0:
				_range_ends[part] = part.visibility_range_end
				part.visibility_range_end = 0.0


func _restore_scene() -> void:
	for unit: Node3D in _hidden_units:
		if is_instance_valid(unit):
			unit.visible = true
	_hidden_units.clear()
	for part: GeometryInstance3D in _range_ends:
		if is_instance_valid(part):
			part.visibility_range_end = _range_ends[part]
	_range_ends.clear()


# --- Görüş ---

## Canlı dostları ve görüş alanlarını toplar. Saklanan sivil görüş vermez, sadece bir dost onu görürse
## haritaya girer. Kurtarılan sivil geçidin arkasındadır, hiç çizilmez.
func _collect_allies() -> void:
	_heroes.clear()
	_civilians.clear()
	_sights.clear()
	for node: Node in get_tree().get_nodes_in_group(&"players"):
		var hero := node as Player
		if hero == null or hero.health.is_dead():
			continue
		_heroes.append(hero)
		# İstemcide stat_block sadece kendi kahramanında vardır; diğerleri normal görüşle sayılır.
		var has_night_vision: bool = hero.stat_block != null and hero.stat_block.race != null and hero.stat_block.race.night_vision
		_add_sight(hero.global_position, NIGHT_VISION_SIGHT if has_night_vision else HERO_SIGHT)
	var hiding: Array[Civilian] = []
	for node: Node in get_tree().get_nodes_in_group(&"civilians"):
		var civilian := node as Civilian
		if civilian == null or not civilian.is_alive() or civilian.health.is_dead():
			continue
		match civilian.get_state():
			Civilian.State.FOLLOWING:
				_civilians.append(civilian)
				_add_sight(civilian.global_position, CIVILIAN_SIGHT)
			Civilian.State.HIDING:
				hiding.append(civilian)
	for civilian: Civilian in hiding:
		if _is_seen(civilian.global_position):
			_civilians.append(civilian)


func _add_sight(world_pos: Vector3, radius: float) -> void:
	_sights.append(Vector3(world_pos.x, world_pos.z, radius))


## Nokta en az bir dostun görüş alanında mı?
func _is_seen(world_pos: Vector3) -> bool:
	for sight: Vector3 in _sights:
		var dx: float = world_pos.x - sight.x
		var dz: float = world_pos.z - sight.y
		if dx * dx + dz * dz <= sight.z * sight.z:
			return true
	return false


# --- Çizim ---

## Sadece çerçeve: boyut, harita ya da renk değişince çizilir.
func _draw() -> void:
	var full := Rect2(Vector2.ZERO, size)
	draw_style_box(WarHudStyle.make_forged_panel_style(WarHudStyle.COLOR_IRON, WarHudStyle.COLOR_BRONZE, 2, 6), full)
	draw_rect(_map_rect.grow(1.0), Color(_accent, 0.6), false, 1.0)
	for corner: Vector2 in [Vector2(6.0, 6.0), Vector2(size.x - 6.0, 6.0), Vector2(6.0, size.y - 6.0), size - Vector2(6.0, 6.0)]:
		WarHudStyle.draw_rivet(self, corner, 2.0)


func _draw_terrain() -> void:
	if _px_per_meter > 0.0:
		_terrain.draw_texture_rect(_terrain_texture, Rect2(Vector2.ZERO, _map_rect.size), false)


func _draw_ground() -> void:
	if _px_per_meter <= 0.0:
		return
	# Koordinatlar bütün katmanlarda aynı olsun (world_to_map).
	_ground.draw_set_transform(-_map_rect.position)
	var camera: TopDownCamera = TopDownCamera.active_camera
	if camera == null:
		return
	var view: Rect2 = camera.get_ground_view_rect()
	if view.has_area():
		var corner: Vector2 = _map_rect.position + (view.position - _bounds.position) * _px_per_meter
		_ground.draw_rect(Rect2(corner, view.size * _px_per_meter), COLOR_CAMERA, false, 1.0)


func _draw_icons() -> void:
	if _px_per_meter <= 0.0:
		return
	_draw_gates()
	_draw_props()
	for civilian: Node3D in _civilians:
		if is_instance_valid(civilian):
			_draw_dot(world_to_map(civilian.global_position), 2.2, COLOR_CIVILIAN)
	_draw_enemies()
	_draw_heroes()
	for ping: Ping in _pings:
		_draw_ping(ping)


func _draw_gates() -> void:
	for node: Node in get_tree().get_nodes_in_group(&"locked_gates"):
		var gate := node as LockedGate
		if gate == null:
			continue
		var at: Vector2 = world_to_map(gate.global_position)
		var right: Vector3 = gate.global_basis.x
		var half: Vector2 = Vector2(right.x, right.z).normalized() * clampf(gate.gate_width * 0.5 * _px_per_meter, 4.0, 22.0)
		var color: Color = Color(0.35, 0.88, 1.0, 0.55) if gate.is_open else Color(1.0, 0.25, 0.18, 0.92)
		_icons.draw_line(at - half, at + half, color, 2.5)


func _draw_props() -> void:
	for node: Node in get_tree().get_nodes_in_group(&"interactables"):
		var prop := node as InteractableProp
		if prop == null or not PROP_MARKERS.has(prop.prop_type):
			continue
		var marker: Marker = PROP_MARKERS[prop.prop_type][0]
		var color: Color = PROP_MARKERS[prop.prop_type][1]
		if prop.is_used and marker != Marker.NPC and marker != Marker.PORTAL:
			continue
		var at: Vector2 = world_to_map(prop.global_position)
		match marker:
			Marker.NPC:
				_draw_dot(at, 3.2, color)
				_icons.draw_arc(at, 4.6, 0.0, TAU, 12, Color(0.35, 0.96, 0.72, 0.7), 1.0)
			Marker.DIAMOND:
				_draw_diamond(at, 5.4, WarHudStyle.COLOR_OUTLINE)
				_draw_diamond(at, 4.0, color)
			Marker.CROSS:
				_icons.draw_line(at + Vector2(-3.5, 0.0), at + Vector2(3.5, 0.0), color, 2.0)
				_icons.draw_line(at + Vector2(0.0, -3.5), at + Vector2(0.0, 3.5), color, 2.0)
			Marker.BOX:
				_icons.draw_rect(Rect2(at - Vector2(2.4, 2.4), Vector2(4.8, 4.8)), color)
			Marker.PORTAL:
				_icons.draw_arc(at, 5.0 + _get_pulse() * 1.2, 0.0, TAU, 16, color, 2.0)


## Siste kalan düşman hiçbir türde çizilmez, kenarda ok da yoktur.
func _draw_enemies() -> void:
	for node: Node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy == null or enemy.health.is_dead() or not Faction.is_hostile(Faction.Id.PLAYERS, enemy.faction):
			continue
		if not _is_seen(enemy.global_position):
			continue
		var at: Vector2 = world_to_map(enemy.global_position)
		if enemy.is_boss:
			var radius: float = 6.5 + _get_pulse()
			_draw_diamond(at, radius + 3.8, WarHudStyle.COLOR_OUTLINE)
			_draw_diamond(at, radius + 2.2, Color(1.0, 0.78, 0.24))
			_draw_diamond(at, radius, Color(1.0, 0.2, 0.12))
		elif enemy.is_miniboss:
			_draw_diamond(at, 7.0, WarHudStyle.COLOR_OUTLINE)
			_draw_diamond(at, 5.4, Color(0.78, 0.32, 1.0))
		elif enemy.is_elite:
			_draw_dot(at, 3.8, Color(1.0, 0.66, 0.16))
		else:
			_draw_dot(at, 2.6, Color(1.0, 0.2, 0.2))


func _draw_heroes() -> void:
	var show_portraits: bool = Input.is_key_pressed(KEY_ALT) and not is_menu_open()
	var own: Player = null
	for hero: Player in _heroes:
		if not is_instance_valid(hero):
			continue
		if hero == _player:
			own = hero  # En üstte görünsün diye en son çizilir.
			continue
		var at: Vector2 = world_to_map(hero.global_position)
		if show_portraits and hero.arpg_hero_data != null:
			_draw_badge(at, BADGE_RADIUS, hero.arpg_hero_data, false)
		else:
			_draw_dot(at, 4.6, COLOR_DOWNED if hero.is_down() else COLOR_ALLY)
			_icons.draw_circle(at, 2.6, COLOR_ALLY_CORE)
	if own == null:
		return
	if show_portraits and own.arpg_hero_data != null:
		_draw_badge(world_to_map(own.global_position), BADGE_RADIUS, own.arpg_hero_data, true)
	else:
		_draw_own_arrow(own)


## Kendi kahramanın: parlak halka ve baktığı yöne dönük ok.
func _draw_own_arrow(hero: Player) -> void:
	var at: Vector2 = world_to_map(hero.global_position)
	var color: Color = COLOR_DOWNED if hero.is_down() else COLOR_OWN
	var forward := Vector2(-hero.global_basis.z.x, -hero.global_basis.z.z).normalized()
	var side := Vector2(-forward.y, forward.x)
	_icons.draw_circle(at, 7.0, Color(color, 0.25))
	_icons.draw_arc(at, 7.0, 0.0, TAU, 20, color, 1.2, true)
	var points := PackedVector2Array([at + forward * 8.5, at - forward * 5.0 + side * 5.0, at - forward * 2.5, at - forward * 5.0 - side * 5.0])
	_icons.draw_colored_polygon(points, color)
	points.append(points[0])
	_icons.draw_polyline(points, WarHudStyle.COLOR_OUTLINE, 1.2, true)


## Yuvarlak portre rozeti (WarHudStyle.ShieldBossPortrait'in küçüğü). Portre dosyası yoksa adın baş harfi.
func _draw_badge(at: Vector2, radius: float, hero: ArpgHeroData, is_own: bool) -> void:
	_icons.draw_circle(at, radius + (4.0 if is_own else 3.0), WarHudStyle.COLOR_OUTLINE)
	if is_own:
		_icons.draw_circle(at, radius + 3.2, Color.WHITE)
	_icons.draw_circle(at, radius + 2.0, hero.accent_color)
	_icons.draw_circle(at, radius, hero.primary_color.darkened(0.45))
	var face := Rect2(at - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
	var portrait: Texture2D = _get_portrait(hero.portrait_path)
	if portrait != null:
		_icons.draw_texture_rect(portrait, face, false)
	else:
		WarHudStyle.draw_centered_text(_icons, hero.display_name.left(1), face, roundi(radius * 1.4), hero.accent_color.lightened(0.25))


## Genişleyip sönen halkalar, ortada ünlemli elmas, yanında atanın rozeti.
func _draw_ping(ping: Ping) -> void:
	var age: float = ping.get_age()
	var fade: float = clampf(1.0 - age / VfxHelper.PING_DURATION, 0.0, 1.0)
	var at: Vector2 = world_to_map(ping.world_pos)
	for i: int in 2:
		var progress: float = fposmod(age * 0.9 + float(i) * 0.5, 1.0)
		_icons.draw_arc(at, 5.0 + progress * 17.0, 0.0, TAU, 24, Color(ping.color, (1.0 - progress) * fade), 2.0, true)
	_draw_diamond(at, 8.0, WarHudStyle.COLOR_OUTLINE)
	_draw_diamond(at, 6.5, ping.color)
	_icons.draw_line(at + Vector2(0.0, -4.0), at + Vector2(0.0, 1.0), Color.WHITE, 1.8)
	_icons.draw_circle(at + Vector2(0.0, 3.2), 1.0, Color.WHITE)
	var badge_area: Rect2 = Rect2(Vector2.ZERO, size).grow(-10.0)
	_draw_badge((at + Vector2(14.0, -12.0)).clamp(badge_area.position, badge_area.end), 6.5, ping.hero, false)


## Renkli arazinin üstünde seçilsin diye koyu kenarlı nokta.
func _draw_dot(at: Vector2, radius: float, color: Color) -> void:
	_icons.draw_circle(at, radius + 1.2, WarHudStyle.COLOR_OUTLINE)
	_icons.draw_circle(at, radius, color)


func _draw_diamond(at: Vector2, radius: float, color: Color) -> void:
	_icons.draw_colored_polygon(PackedVector2Array([
		at + Vector2(0.0, -radius), at + Vector2(radius, 0.0), at + Vector2(0.0, radius), at + Vector2(-radius, 0.0),
	]), color)


## Boss ve portal için -1 ile 1 arası nabız.
func _get_pulse() -> float:
	return sin(float(Time.get_ticks_msec()) * 0.005)


func _drop_old_pings() -> void:
	while not _pings.is_empty() and _pings[0].get_age() >= VfxHelper.PING_DURATION:
		_pings.pop_front()


## Dosya sadece ilk istendiğinde yüklenir; büyük portre yerine küçük, yuvarlak kopyası tutulur.
func _get_portrait(path: String) -> Texture2D:
	if not _portraits.has(path):
		_portraits[path] = _bake_portrait(path)
	return _portraits[path]


## Portrenin ortasındaki kareyi küçültür ve daire biçiminde keser.
func _bake_portrait(path: String) -> Texture2D:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var source := load(path) as Texture2D
	var image: Image = source.get_image() if source != null else null
	if image == null or image.is_empty():
		return null
	if image.is_compressed():
		image.decompress()
	var side: int = mini(image.get_width(), image.get_height())
	image = image.get_region(Rect2i((image.get_size() - Vector2i.ONE * side) / 2, Vector2i.ONE * side))
	image.convert(Image.FORMAT_RGBA8)
	image.resize(PORTRAIT_PIXELS, PORTRAIT_PIXELS, Image.INTERPOLATE_LANCZOS)
	var radius: float = PORTRAIT_PIXELS * 0.5
	for y: int in PORTRAIT_PIXELS:
		for x: int in PORTRAIT_PIXELS:
			var distance: float = Vector2(x + 0.5 - radius, y + 0.5 - radius).length()
			image.set_pixel(x, y, Color(image.get_pixel(x, y), clampf(radius - distance, 0.0, 1.0)))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


# --- Fare ---

## Haritanın üstündeki tıklamalar burada biter, arkadaki 3D zemine geçmez.
func _gui_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion != null:
		accept_event()
		if _is_panning and motion.button_mask & MOUSE_BUTTON_MASK_LEFT and not motion.alt_pressed:
			_move_camera(motion.position)
		return

	var click := event as InputEventMouseButton
	if click == null or not click.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
		return
	accept_event()
	if click.button_index == MOUSE_BUTTON_LEFT:
		_is_panning = false
	# Haritanın yanındaki boş çerçeveye tıklamak bir şey yapmaz.
	if not click.pressed or is_menu_open() or not _map_rect.has_point(click.position):
		return

	if click.button_index == MOUSE_BUTTON_LEFT and click.alt_pressed:
		if is_instance_valid(_player):
			_player.send_ping(_player.get_ground_point(map_to_world(click.position)))
	elif click.button_index == MOUSE_BUTTON_LEFT:
		_is_panning = true
		_move_camera(click.position)
	elif click.button_index == MOUSE_BUTTON_RIGHT and not click.alt_pressed and is_instance_valid(_player):
		_player.order_move_from_minimap(map_to_world(click.position))


## Serbest kamera tıklanan yerde kalır. Kilitli kamera tuş basılıyken oraya bakar, bırakılınca kahramana
## döner; kilit ayarı değişmez (TopDownCamera.peek_at).
func _move_camera(map_pos: Vector2) -> void:
	var camera: TopDownCamera = TopDownCamera.active_camera
	if camera != null and _px_per_meter > 0.0 and not is_menu_open():
		camera.peek_at(map_to_world(map_pos))
