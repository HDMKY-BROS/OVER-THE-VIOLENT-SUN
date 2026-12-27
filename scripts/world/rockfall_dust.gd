class_name RockfallDust
extends CPUParticles3D
## Kaya düşmesinin tozu ve dumanı (issue #169). Hepsi sadece görüntüdür, her bilgisayarda yereldir.
## Fabrika fonksiyonlarıyla eklenir, işi bitince kendini siler.

const DUST: Color = Color(0.6, 0.55, 0.48)
const SMOKE: Color = Color(0.055, 0.05, 0.048)
const FIRE: Color = Color(1.0, 0.5, 0.16)
const CHIP: Color = Color(0.3, 0.28, 0.27)
const WOOD: Color = Color(0.42, 0.27, 0.15)
const LEAF: Color = Color(0.16, 0.27, 0.17)
const TEXTURE_SIZE: int = 64

## Bütün tozlar aynı malzemeyi paylaşır. Kullanan kalmayınca silinir.
static var _shared_mesh: WeakRef

var _is_stopping: bool = false
var _stop_left: float = 0.0


## Çarpma bulutu. size: bulutun yarıçapı (metre).
static func puff(parent: Node, at: Vector3, size: float) -> void:
	var dust := _create(int(lerpf(4.0, 8.0, clampf(size / 3.0, 0.0, 1.0))), lerpf(1.0, 2.2, clampf(size / 3.0, 0.0, 1.0)), DUST, 0.55)
	dust.one_shot = true
	dust.explosiveness = 0.92
	dust.emission_shape = EMISSION_SHAPE_SPHERE
	dust.emission_sphere_radius = size * 0.5
	dust.spread = 80.0
	dust.initial_velocity_min = size * 0.8
	dust.initial_velocity_max = size * 2.0
	dust.damping_min = size
	dust.damping_max = size * 1.6
	dust.scale_amount_min = size * 0.9
	dust.scale_amount_max = size * 1.7
	dust._start(parent, at + Vector3.UP * size * 0.3)


## Savrulan taş kırıntıları. speed: savrulma hızı (m/s).
static func chips(parent: Node, at: Vector3, count: int, speed: float) -> void:
	var dust := _create(count, 1.1, CHIP, 1.0)
	dust.mesh = _make_chip_mesh()
	dust.one_shot = true
	dust.explosiveness = 0.95
	dust.particle_flag_rotate_y = true
	dust.emission_shape = EMISSION_SHAPE_SPHERE
	dust.emission_sphere_radius = 0.7
	dust.direction = Vector3.UP
	dust.spread = 70.0
	dust.initial_velocity_min = speed * 0.5
	dust.initial_velocity_max = speed * 1.2
	dust.gravity = Vector3.DOWN * 20.0
	dust.angular_velocity_min = -500.0
	dust.angular_velocity_max = 500.0
	dust.scale_amount_min = 0.12
	dust.scale_amount_max = 0.5
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(0.7, 0.9))
	shrink.add_point(Vector2(1.0, 0.0))
	dust.scale_amount_curve = shrink
	dust.color_ramp = null
	dust._start(parent, at)


## Kırılan ahşaptan savrulan kıymıklar. speed: savrulma hızı (m/s).
static func splinters(parent: Node, at: Vector3, count: int, speed: float) -> void:
	var dust := _create_scraps(count, 1.5, Vector3(0.045, 0.03, 0.42), WOOD)
	dust.emission_sphere_radius = 0.6
	dust.spread = 75.0
	dust.initial_velocity_min = speed * 0.4
	dust.initial_velocity_max = speed * 1.2
	dust.gravity = Vector3.DOWN * 14.0
	dust._start(parent, at)


## Sarsılan daldan süzülen yapraklar.
static func leaves(parent: Node, at: Vector3, count: int) -> void:
	var dust := _create_scraps(count, 3.2, Vector3(0.13, 0.012, 0.09), LEAF)
	dust.explosiveness = 0.7
	dust.emission_sphere_radius = 1.4
	dust.spread = 180.0
	dust.initial_velocity_min = 0.6
	dust.initial_velocity_max = 2.4
	dust.damping_min = 0.5
	dust.damping_max = 1.0
	dust.gravity = Vector3.DOWN * 1.5
	dust._start(parent, at)


static func _create_scraps(count: int, life: float, size: Vector3, tint: Color) -> RockfallDust:
	var dust := _create(count, life, tint, 1.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	var scrap := BoxMesh.new()
	scrap.size = size
	scrap.material = mat
	dust.mesh = scrap
	dust.one_shot = true
	dust.explosiveness = 0.95
	dust.particle_flag_rotate_y = true
	dust.emission_shape = EMISSION_SHAPE_SPHERE
	dust.direction = Vector3.UP
	dust.angular_velocity_min = -500.0
	dust.angular_velocity_max = 500.0
	dust.scale_amount_min = 0.6
	dust.scale_amount_max = 1.4
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(0.8, 1.0))
	shrink.add_point(Vector2(1.0, 0.0))
	dust.scale_amount_curve = shrink
	dust.color_ramp = null
	return dust


## Patlama: kısa alev, ardından yükselen koyu duman.
static func blast(parent: Node, at: Vector3) -> void:
	var fire := _create(12, 0.45, FIRE, 0.9)
	fire.one_shot = true
	fire.explosiveness = 1.0
	fire.spread = 90.0
	fire.initial_velocity_min = 3.0
	fire.initial_velocity_max = 9.0
	fire.scale_amount_min = 2.5
	fire.scale_amount_max = 5.0
	fire._start(parent, at)
	var smoke := _create(48, 4.2, SMOKE, 1.0)
	smoke.one_shot = true
	smoke.explosiveness = 0.75
	smoke.emission_shape = EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 2.2
	smoke.spread = 60.0
	smoke.initial_velocity_min = 2.0
	smoke.initial_velocity_max = 8.0
	smoke.gravity = Vector3(0.0, 1.4, 0.0)
	smoke.damping_min = 2.0
	smoke.damping_max = 4.0
	smoke.scale_amount_min = 7.0
	smoke.scale_amount_max = 12.0
	smoke._start(parent, at)


## Tutuşan birinin üstündeki küçük alevler. Çağıran onun altına ekler, stop_after ile biter.
static func flames(parent: Node, at: Vector3) -> RockfallDust:
	var fire := _create(26, 0.5, FIRE, 0.9)
	# Işık saçar: arkasındakinin üstüne eklenir. Dibi sarı, ucu kızıl.
	var glow := QuadMesh.new()
	var material := get_shared_mesh().material.duplicate() as StandardMaterial3D
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.material = material
	fire.mesh = glow
	fire.color_ramp.colors = PackedColorArray([Color(1.0, 0.75, 0.3, 0.0), Color(1.0, 0.62, 0.2, 0.9), Color(1.0, 0.32, 0.08, 0.7), Color(0.6, 0.08, 0.02, 0.0)])
	fire.emission_shape = EMISSION_SHAPE_SPHERE
	fire.emission_sphere_radius = 0.32
	fire.direction = Vector3.UP
	fire.spread = 25.0
	fire.initial_velocity_min = 0.6
	fire.initial_velocity_max = 1.6
	fire.gravity = Vector3.UP * 2.0
	fire.scale_amount_min = 0.45
	fire.scale_amount_max = 0.95
	fire._start(parent, at)
	return fire


## Yanıktan tüten ince duman. stop_after çağrılana kadar sürer.
static func smolder(parent: Node, at: Vector3) -> RockfallDust:
	var smoke := _create(9, 1.8, SMOKE.lightened(0.25), 0.4)
	smoke.emission_shape = EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 0.22
	smoke.direction = Vector3.UP
	smoke.spread = 12.0
	smoke.initial_velocity_min = 0.35
	smoke.initial_velocity_max = 0.7
	smoke.scale_amount_min = 0.4
	smoke.scale_amount_max = 0.9
	smoke._start(parent, at)
	return smoke


## Kopan dağ kenarını bir anda örten toz. size: kapladığı kutu.
static func burst(parent: Node, at: Vector3, size: Vector3) -> void:
	var dust := _create(46, 2.2, DUST.darkened(0.35), 1.0)
	dust.one_shot = true
	dust.explosiveness = 1.0
	dust.emission_shape = EMISSION_SHAPE_BOX
	dust.emission_box_extents = size * 0.5
	dust.spread = 120.0
	dust.initial_velocity_min = 1.0
	dust.initial_velocity_max = 4.5
	dust.damping_min = 1.0
	dust.damping_max = 3.0
	dust.scale_amount_min = 6.0
	dust.scale_amount_max = 9.0
	# Hemen koyulaşır: dağ arkasında değişir.
	dust.color_ramp.offsets = PackedFloat32Array([0.0, 0.03, 0.4, 1.0])
	dust._start(parent, at)


## Yere yapışık ilerleyen yatık toz tabakası: göz hizasından dumanın meydana yayıldığı görülür.
static func creeping(parent: Node, at: Vector3, size: Vector3, amount: int) -> RockfallDust:
	var dust := lingering(parent, at, size, amount, 0.5, false)
	var flat := QuadMesh.new()
	flat.size = Vector2(3.2, 0.8)
	flat.material = get_shared_mesh().material
	dust.mesh = flat
	dust.angle_min = 0.0
	dust.angle_max = 0.0
	dust.angular_velocity_min = 0.0
	dust.angular_velocity_max = 0.0
	dust.direction = Vector3.LEFT
	dust.spread = 75.0
	dust.flatness = 1.0
	dust.initial_velocity_min = 1.0
	dust.initial_velocity_max = 3.2
	dust.scale_amount_min = 3.0
	dust.scale_amount_max = 5.0
	return dust


## Havadaki tozu bu sürede söndürüp siler.
func fade_out(seconds: float) -> void:
	var tween: Tween = create_tween()
	tween.tween_property(self, ^"transparency", 1.0, seconds)
	tween.tween_callback(queue_free)


## Yuvarlanan kayanın arkasında kalan toz. Çağıran taşır, stop_after ile biter.
static func trail(parent: Node, size: float) -> RockfallDust:
	var dust := _create(7, 1.2, DUST, 0.5)
	dust.emission_shape = EMISSION_SHAPE_SPHERE
	dust.emission_sphere_radius = size * 0.4
	dust.initial_velocity_min = 0.4
	dust.initial_velocity_max = 1.4
	dust.scale_amount_min = size * 0.7
	dust.scale_amount_max = size * 1.4
	dust._start(parent, Vector3.ZERO)
	dust.emitting = false
	return dust


## from'dan gelip eye'ın üstünden geçen ve ekranı kaplayan dalga. travel_time: göze varma süresi.
static func wave(parent: Node, from: Vector3, eye: Vector3, travel_time: float) -> void:
	var dust := _create(28, travel_time * 1.75, DUST, 0.95)
	dust.one_shot = true
	dust.explosiveness = 0.8
	dust.emission_shape = EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(5.5, 2.2, 1.5)
	dust.direction = Vector3.FORWARD
	dust.spread = 6.0
	var speed: float = from.distance_to(eye) / travel_time
	dust.initial_velocity_min = speed * 0.85
	dust.initial_velocity_max = speed * 1.15
	dust.scale_amount_min = 7.0
	dust.scale_amount_max = 10.0
	dust._start(parent, from)
	dust.look_at(eye)
	# Aynı anda geçidin iki yanına da yayılır, yere yakın kalır.
	var sides := _create(12, travel_time * 2.6, DUST, 0.8)
	sides.one_shot = true
	sides.explosiveness = 0.85
	sides.emission_shape = EMISSION_SHAPE_BOX
	sides.emission_box_extents = Vector3(7.0, 1.0, 1.5)
	sides.direction = Vector3.FORWARD
	sides.spread = 85.0
	sides.flatness = 0.92
	sides.initial_velocity_min = speed * 0.45
	sides.initial_velocity_max = speed * 1.0
	sides.damping_min = speed * 0.15
	sides.damping_max = speed * 0.35
	sides.scale_amount_min = 8.0
	sides.scale_amount_max = 11.0
	sides._start(parent, from)
	sides.look_at(eye)


## Kapanan yolun önünde kalan toz. size: kapladığı kutu. alpha: tek bulutun en koyu hâli.
## prefilled: ilk karede dolu başlar (sahne atlandı). stop_after çağrılana kadar sürer.
static func lingering(parent: Node, at: Vector3, size: Vector3, amount: int, alpha: float, prefilled: bool) -> RockfallDust:
	var dust := _create(amount, 3.9, DUST, alpha)
	dust.emission_shape = EMISSION_SHAPE_BOX
	dust.emission_box_extents = size * 0.5
	dust.spread = 180.0
	dust.initial_velocity_min = 0.2
	dust.initial_velocity_max = 0.9
	dust.scale_amount_min = 4.5
	dust.scale_amount_max = 7.5
	dust.preprocess = 3.0 if prefilled else 0.0
	dust._start(parent, at)
	return dust


## Yoğun yer dumanının üstünde ağır ağır dışarı sürüklenen iri bulutlar. Az sayıda ve büyük.
static func drifting(parent: Node, at: Vector3, spread_radius: float, amount: int) -> RockfallDust:
	var dust := _create(amount, 5.0, DUST, 0.34)
	dust.emission_shape = EMISSION_SHAPE_RING
	dust.emission_ring_axis = Vector3.UP
	dust.emission_ring_radius = spread_radius
	dust.emission_ring_inner_radius = 0.0
	dust.emission_ring_height = 1.5
	dust.spread = 180.0
	dust.flatness = 1.0
	dust.initial_velocity_min = 0.4
	dust.initial_velocity_max = 1.2
	dust.scale_amount_min = 8.0
	dust.scale_amount_max = 13.0
	dust.preprocess = 2.5
	dust._start(parent, at)
	return dust


## Bu süre sonra yeni toz çıkmaz, havadaki dağılınca düğüm silinir.
func stop_after(seconds: float) -> void:
	_stop_left = seconds
	_is_stopping = true


func _process(delta: float) -> void:
	if not _is_stopping:
		return
	_stop_left -= delta
	if _stop_left <= 0.0:
		emitting = false
	if _stop_left <= -lifetime:
		queue_free()


func _start(parent: Node, at: Vector3) -> void:
	parent.add_child(self)
	global_position = at
	if one_shot:
		finished.connect(queue_free)
	emitting = true


static func _create(count: int, life: float, tint: Color, alpha: float) -> RockfallDust:
	var dust := RockfallDust.new()
	# Yeri verilene kadar püskürmesin (_start), yoksa bulut ebeveynin olduğu yerde çıkar.
	dust.emitting = false
	dust.mesh = get_shared_mesh()
	dust.amount = count
	dust.lifetime = life
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dust.gravity = Vector3.ZERO
	dust.angle_min = -180.0
	dust.angle_max = 180.0
	dust.angular_velocity_min = -14.0
	dust.angular_velocity_max = 14.0
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.45))
	grow.add_point(Vector2(1.0, 1.0))
	dust.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.12, 0.45, 1.0])
	fade.colors = PackedColorArray([Color(tint, 0.0), Color(tint, alpha), Color(tint, alpha * 0.7), Color(tint, 0.0)])
	dust.color_ramp = fade
	return dust


static func _make_chip_mesh() -> Mesh:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = CHIP
	var chip := PrismMesh.new()
	chip.size = Vector3(1.0, 0.8, 0.7)
	chip.material = mat
	return chip


## GateSequence harita boyunca elinde tutar: doku sahnenin ortasında yeniden üretilmesin.
static func get_shared_mesh() -> QuadMesh:
	var cached: QuadMesh = _shared_mesh.get_ref() as QuadMesh if _shared_mesh != null else null
	if cached != null:
		return cached
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _make_texture()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	# Yere ve kayaya girdiği yerde çizgi olmasın, kameranın içinden geçerken birden kaybolmasın.
	mat.proximity_fade_enabled = true
	mat.proximity_fade_distance = 1.2
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = 0.4
	mat.distance_fade_max_distance = 2.2
	var quad := QuadMesh.new()
	quad.material = mat
	_shared_mesh = weakref(quad)
	return quad


## Kenarı yumuşak, içi pütürlü duman lekesi. Kodda üretilir, dosya gerekmez.
static func _make_texture() -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.055
	var image := Image.create(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	for y: int in TEXTURE_SIZE:
		for x: int in TEXTURE_SIZE:
			var from_center: float = Vector2(x + 0.5, y + 0.5).distance_to(Vector2.ONE * TEXTURE_SIZE * 0.5) / (TEXTURE_SIZE * 0.5)
			var grain: float = noise.get_noise_2d(x, y)
			var alpha: float = smoothstep(1.0, 0.25, from_center + grain * 0.35) * smoothstep(1.0, 0.85, from_center)
			var light: float = clampf(0.88 + grain * 0.35, 0.0, 1.0)
			image.set_pixel(x, y, Color(light, light, light, alpha))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
