class_name HeroAnimator
extends Node
## Kahramanın tek resimden (sprite) yapılan canlı hareketleri.
## Elimizde kare kare çizilmiş animasyon yok. Bu yüzden resim esnetilir,
## eğilir, zıplatılır ve parlatılır:
## - Boşta: hafif nefes alma.
## - Yürürken: adım zıplaması, yürüdüğü yöne eğilme ve sallanma.
## - Saldırırken: yay gerildikçe geriye yaslanma ve yayda buz ışığı,
##   ok çıkınca geri tepme.
## - Yetenek kullanınca: kısa bir esneme ve buz parlaması.
## - Hızlı giderken (E sıçraması): havaya kalkma.
## - Hasar alınca: kırmızı yanıp sönme. Ölünce: yere yığılıp solma.
## Ayrıca resmin altına yumuşak bir gölge koyar.
##
## Kahramanın alt düğümüdür. Kahramanın Sprite düğümünü kendisi döndürür
## (billboard yerine), böylece eğme ve esnetme yapılabilir.
##
## Ağ notu: sadece görüntüdür, her bilgisayarda yerelde çalışır.
## Hareketi konum farkından ölçer, böylece istemcide de çalışır.

## Okun resimde çıktığı yer (resmin genişliğine ve boyuna oranla).
## x: merkezden sağa, y: ayaklardan yukarı. Resimde kahraman sağa bakar.
@export var bow_point: Vector2 = Vector2(0.40, 0.70)

@export_group("Yürüme")
## Saniyede atılan adım sayısı (1 m/s hızda). Hız arttıkça artar.
@export_range(0.1, 5.0, 0.05) var steps_per_meter: float = 0.55
@export_range(0.0, 0.5, 0.01, "suffix:m") var step_bounce: float = 0.09
@export_range(0.0, 30.0, 0.5, "suffix:°") var walk_lean: float = 7.0
@export_range(0.0, 15.0, 0.5, "suffix:°") var walk_sway: float = 3.0

@export_group("Saldırı")
@export_range(0.0, 30.0, 0.5, "suffix:°") var draw_lean: float = 6.0
@export_range(0.0, 30.0, 0.5, "suffix:°") var recoil_lean: float = 9.0

const BOW_GLOW_COLOR: Color = Color(0.55, 0.88, 1.0)

var _hero: Hero
var _sprite: Sprite3D
var _shadow: MeshInstance3D
var _bow_glow: MeshInstance3D
var _bow_glow_material := StandardMaterial3D.new()

var _last_position: Vector3
var _speed: float = 0.0
var _move_side: float = 0.0
var _time: float = 0.0
var _step_phase: float = 0.0
var _walk_amount: float = 0.0
var _air: float = 0.0
var _draw: float = 0.0
## Kısa süreli darbeler (her karede sönümlenir).
var _recoil: float = 0.0
var _cast: float = 0.0
var _hurt: float = 0.0
var _dead: bool = false
var _death: float = 0.0
var _previous_health: int = 0


func _ready() -> void:
	_hero = get_parent() as Hero
	_sprite = _hero.get_node("Sprite") as Sprite3D
	_last_position = _hero.global_position
	# Resmi bu betik kameraya çevirecek. Gölgeyi de kendi koyuyoruz.
	_sprite.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sprite.top_level = true
	_build_shadow()
	_build_bow_glow()

	var attack := _hero.get_node_or_null("MeleeAttack") as RangedAttack
	if attack != null:
		attack.attacked.connect(_on_attacked)
	_hero.skill_cooldown_started.connect(_on_skill_used)
	# Not: alt düğümler üstten önce hazır olur, _hero.health henüz boş olabilir.
	var health := _hero.get_node("Health") as Health
	health.health_changed.connect(_on_health_changed)
	health.died.connect(_on_died)
	_previous_health = health.current_health


## Okun çıkacağı dünya noktası (RangedAttack kullanır).
func get_bow_world_position() -> Vector3:
	if _sprite == null or not _sprite.visible or _sprite.texture == null:
		return _hero.global_position + Vector3.UP * 1.3
	var size: Vector2 = _sprite_size()
	var side: float = -1.0 if _sprite.flip_h else 1.0
	return _sprite.global_transform * Vector3(side * bow_point.x * size.x, (bow_point.y - 0.5) * size.y, 0.05)


func _process(delta: float) -> void:
	if _sprite == null or not _sprite.visible or _sprite.texture == null:
		_shadow.visible = false
		_bow_glow.visible = false
		return
	var camera: Camera3D = _hero.get_viewport().get_camera_3d()
	if camera == null or not _shadow.is_inside_tree():
		return
	_time += delta
	_measure_motion(delta, camera)
	_update_draw(delta)

	_recoil = move_toward(_recoil, 0.0, delta * 5.0)
	_cast = move_toward(_cast, 0.0, delta * 3.5)
	_hurt = move_toward(_hurt, 0.0, delta * 6.0)
	if _dead:
		_death = minf(_death + delta * 1.6, 1.0)

	# Resim bakış yönü: sağa bakıyorsa +1, sola bakıyorsa -1.
	var facing: float = -1.0 if _sprite.flip_h else 1.0

	# --- Esneme (x: en, y: boy) ---
	var breathe: float = sin(_time * 2.2) * 0.012 * (1.0 - _walk_amount)
	var step: float = absf(sin(_step_phase))
	var squash_y: float = 1.0 + breathe - 0.035 * (1.0 - step) * _walk_amount
	squash_y += 0.03 * _draw - 0.06 * _recoil + 0.10 * _cast_curve()
	var squash_x: float = 1.0 / maxf(squash_y, 0.5)

	# --- Eğilme (derece, + resmin baktığı yöne doğru) ---
	var lean: float = walk_lean * _walk_amount * _move_side
	lean += sin(_step_phase * 2.0) * walk_sway * _walk_amount
	lean += -draw_lean * _draw * facing + -recoil_lean * _recoil * facing
	lean = lerpf(lean, -88.0 * facing, _ease_out(_death))

	# --- Yükseklik ---
	var lift: float = step * step_bounce * _walk_amount + _air * 0.7

	# Kameraya dönük taban, sonra eğme ve esnetme. Dönme noktası ayaklar.
	var basis := Basis(camera.global_basis.get_rotation_quaternion())
	basis = basis * Basis(Vector3.BACK, deg_to_rad(-lean)) * Basis.from_scale(Vector3(squash_x, squash_y, 1.0))
	var feet: Vector3 = _hero.global_position + Vector3.UP * lift
	var half_height: float = _sprite_size().y * 0.5
	_sprite.global_transform = Transform3D(basis, feet + basis * Vector3(0.0, half_height, 0.0))

	# --- Renk: hasar kırmızısı, yetenek parlaması, ölünce solma ---
	var color := Color.WHITE
	color = color.lerp(Color(1.0, 0.35, 0.35), _hurt)
	color = color.lerp(Color(1.5, 1.8, 2.2), _cast * 0.6)
	color.a = 1.0 - _ease_out(maxf(_death - 0.4, 0.0) / 0.6) * 0.75
	_sprite.modulate = color

	# --- Gölge ve yay ışığı ---
	_shadow.visible = true
	_shadow.global_position = Vector3(_hero.global_position.x, _hero.global_position.y + 0.02, _hero.global_position.z)
	var shadow_scale: float = (1.0 - 0.35 * clampf(lift / 0.7, 0.0, 1.0)) * (1.0 - 0.6 * _death)
	_shadow.scale = Vector3(shadow_scale, 1.0, shadow_scale)

	var glow: float = maxf(_draw, _recoil * 1.5)
	_bow_glow.visible = glow > 0.02 and not _dead
	if _bow_glow.visible:
		_bow_glow.global_position = get_bow_world_position()
		_bow_glow.scale = Vector3.ONE * (0.25 + 0.75 * glow)
		_bow_glow_material.albedo_color = Color(BOW_GLOW_COLOR, 0.25 + 0.45 * glow)


## Konum farkından hız ve ekranda sağa/sola gidişi ölçer.
func _measure_motion(delta: float, camera: Camera3D) -> void:
	var moved: Vector3 = _hero.global_position - _last_position
	_last_position = _hero.global_position
	moved.y = 0.0
	var speed_now: float = moved.length() / maxf(delta, 0.0001)
	_speed = lerpf(_speed, speed_now, 1.0 - exp(-12.0 * delta))

	var walking: bool = _speed > 0.4 and not _dead
	_walk_amount = move_toward(_walk_amount, 1.0 if walking else 0.0, delta * 6.0)
	if walking:
		_step_phase += delta * TAU * 0.5 * maxf(_speed, 1.0) * steps_per_meter
		var screen_x: float = moved.normalized().dot(camera.global_basis.x) if moved.length() > 0.0001 else 0.0
		_move_side = lerpf(_move_side, signf(screen_x) * minf(absf(screen_x) * 1.5, 1.0), 1.0 - exp(-10.0 * delta))
	# Normal yürüyüşten çok hızlıysa (sıçrama) havaya kalk.
	var flying: bool = _speed > _hero.move_speed * 1.6
	_air = move_toward(_air, 1.0 if flying else 0.0, delta * (8.0 if flying else 5.0))


## Yay gerilmesi: düşmana saldırırken bir sonraki oka kadar yavaşça artar.
func _update_draw(delta: float) -> void:
	var attack := _hero._attack
	var target: Enemy = _hero._attack_target
	var attacking: bool = (not _dead and target != null and is_instance_valid(target)
			and not target.health.is_dead() and attack.is_in_range(_hero, target))
	if attacking:
		var interval: float = 1.0 / maxf(attack.attack_speed, 0.01)
		var goal: float = clampf(1.0 - attack._cooldown / interval, 0.0, 1.0)
		_draw = move_toward(_draw, goal, delta * 6.0)
	else:
		_draw = move_toward(_draw, 0.0, delta * 4.0)


func _on_attacked(_target: Node3D) -> void:
	_draw = 0.0
	_recoil = 1.0


func _on_skill_used(_skill_index: int, _duration: float) -> void:
	_cast = 1.0
	_draw = 0.0



func _on_health_changed(current: int, _maximum: int) -> void:
	if current < _previous_health:
		_hurt = 1.0
	_previous_health = current


func _on_died() -> void:
	_dead = true


## Yetenek esnemesi: önce hızlı uzar, sonra yerine oturur.
func _cast_curve() -> float:
	return sin(_cast * PI) * _cast


func _ease_out(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return 1.0 - (1.0 - t) * (1.0 - t)


func _sprite_size() -> Vector2:
	return Vector2(_sprite.texture.get_width(), _sprite.texture.get_height()) * _sprite.pixel_size


func _build_shadow() -> void:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0, 0, 0, 0.55))
	gradient.set_color(1, Color(0, 0, 0, 0.0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_texture = texture
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(1.3, 0.8)
	mesh.material = material
	_shadow = MeshInstance3D.new()
	_shadow.name = "Shadow"
	_shadow.mesh = mesh
	_shadow.top_level = true
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hero.add_child.call_deferred(_shadow)


func _build_bow_glow() -> void:
	_bow_glow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bow_glow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_bow_glow_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_bow_glow_material.no_depth_test = true
	var mesh := SphereMesh.new()
	mesh.radius = 0.1
	mesh.height = 0.2
	mesh.material = _bow_glow_material
	_bow_glow = MeshInstance3D.new()
	_bow_glow.name = "BowGlow"
	_bow_glow.mesh = mesh
	_bow_glow.top_level = true
	_bow_glow.visible = false
	_bow_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hero.add_child.call_deferred(_bow_glow)
