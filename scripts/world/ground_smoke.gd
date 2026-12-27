class_name GroundSmoke
extends SmokeCover
## Kaya düşmesinin yere yayılan dumanı (issue #169). Geçidin ağzından sağa sola açılarak yayılır,
## bir süre yoğun kalır, sonra düzensiz dağılır. İçindekiler siluet gibi seçilir.
##
## Tek bir yatay yüzeydir (ground_smoke.gdshader): duman ne kadar kalınsa altı o kadar örtülür.
## Kamera duman seviyesinin altındayken çizilmez, orada RockfallDust bulutları vardır.
##
## Ağ notu: görüntüsü her bilgisayarda yereldir. Iska kuralı SmokeCover'dadır.

const SHADER: Shader = preload("res://scripts/world/ground_smoke.gdshader")

## Dumanın yerden yüksekliği.
@export_range(0.5, 10.0, 0.1, "suffix:m") var height: float = 3.4
## Geçitten çıkıp reach kadar yayılması.
@export_range(0.1, 10.0, 0.1, "suffix:s") var spread_time: float = 3.2
## Kontrol oyuncudayken yoğun kaldığı süre ve ardından dağılma süresi.
@export_range(0.0, 20.0, 0.1, "suffix:s") var dense_time: float = 4.5
@export_range(0.1, 20.0, 0.1, "suffix:s") var clear_time: float = 4.7
## Duman yoğunken üstünde sürüklenen iri bulutlar.
@export_range(0, 60) var cloud_count: int = 8

enum Stage { OFF, HOLDING, CLEARING, DONE }

var _stage: Stage = Stage.OFF
var _time: float = 0.0
var _sheet: MeshInstance3D
var _material: ShaderMaterial
var _clouds: RockfallDust


func _ready() -> void:
	set_process(false)
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"noise", _make_noise())
	_material.set_shader_parameter(&"reach", reach)
	_material.set_shader_parameter(&"dense_part", DENSE_PART)
	_material.set_shader_parameter(&"height", height)
	# Can çubukları ve tıklama işareti dumanın üstüne çizilsin.
	_material.render_priority = -1
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * reach * 2.4
	plane.material = _material
	_sheet = MeshInstance3D.new()
	_sheet.mesh = plane
	_sheet.position.y = height
	_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sheet.visible = false
	add_child(_sheet)


## Duman geçitten yayılmaya başlar ve clear_later çağrılana kadar kalır.
## already_spread: ilk karede her yeri kaplar (sahne atlandı).
func spread(already_spread: bool) -> void:
	if _stage != Stage.OFF:
		return
	_stage = Stage.HOLDING
	_time = 0.0
	front = reach if already_spread else 0.0
	_set_density(1.0)
	_sheet.visible = true
	set_process(true)
	_update_look()


## Kontrol oyuncuya geçti: dense_time sonra dağılmaya başlar.
func clear_later() -> void:
	if _stage == Stage.OFF:
		spread(true)
	if _stage != Stage.HOLDING:
		return
	_stage = Stage.CLEARING
	_time = 0.0
	# Sahne yayılırken atlandıysa oyuncu yine dolu dumanın içinde başlar.
	front = reach
	if cloud_count > 0:
		_clouds = RockfallDust.drifting(self, global_position + Vector3.UP * height, reach * 0.62, cloud_count)
		_clouds.stop_after(dense_time)


func _process(delta: float) -> void:
	front = minf(front + reach / spread_time * delta, reach)
	if _stage == Stage.CLEARING:
		_time += delta
		_set_density(1.0 - clampf((_time - dense_time) / clear_time, 0.0, 1.0))
		if density <= 0.0:
			_stage = Stage.DONE
			_sheet.visible = false
			set_process(false)
			return
	_update_look()


func _update_look() -> void:
	_material.set_shader_parameter(&"density", density)
	_material.set_shader_parameter(&"front", front)


func _make_noise() -> NoiseTexture2D:
	var source := FastNoiseLite.new()
	source.seed = 11
	source.frequency = 0.018
	source.fractal_octaves = 4
	var texture := NoiseTexture2D.new()
	texture.width = 256
	texture.height = 256
	texture.seamless = true
	texture.generate_mipmaps = true
	texture.noise = source
	return texture
