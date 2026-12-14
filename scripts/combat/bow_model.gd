class_name BowModel
extends Node3D
## Koddan çizilen yay: tutamak, iki esneyen kol, buz uçlar ve gerilebilen kiriş.
## Hazır model dosyası gerekmez, renkler ve ölçüler aşağıdan ayarlanır.
##
## Kiriş gerçekten çekilir: pull_string_to() ile verilen noktaya (çeken parmaklar)
## gider, release_string() ile titreyerek yerine döner. Kollar çekişe göre esner.
##
## Yerel eksenler: başlangıç noktası tutamak (el), +Y üst kol, -Z okun gittiği yön,
## +Z okçuya doğru (kiriş tarafı). Ölçüler metre.
##
## Sadece görüntüdür, oyunun doğrusunu etkilemez (sunucu / istemci farkı yok).

@export_group("Ölçüler")
## Tutamağın ortasından bir kolun ucuna uzaklık. Yayın boyu bunun iki katı.
@export_range(0.2, 1.5, 0.01, "suffix:m") var limb_length: float = 0.52
## Kirişin dinlenirken tutamaktan uzaklığı.
@export_range(0.05, 0.4, 0.01, "suffix:m") var brace_height: float = 0.15
## Kolun eni ve kalınlığı (tutamak tarafında, uca doğru incelir).
@export_range(0.005, 0.1, 0.001, "suffix:m") var limb_width: float = 0.034
@export_range(0.005, 0.1, 0.001, "suffix:m") var limb_thickness: float = 0.02
## Tam gerilmede kirişin geri çekildiği uzaklık. Kolların esnemesi buna göre.
@export_range(0.1, 1.5, 0.01, "suffix:m") var full_draw: float = 0.48
## Tam gerilmede kolların esneme açısı.
@export_range(0.0, 40.0, 0.5, "suffix:°") var max_flex_degrees: float = 12.0
## Okun yaya dayandığı nokta (tutamağa göre).
@export var arrow_rest: Vector3 = Vector3(0.0, 0.035, 0.0)

@export_group("Renkler")
@export var limb_color: Color = Color(0.07, 0.08, 0.11)
@export var grip_color: Color = Color(0.17, 0.13, 0.12)
@export var ice_color: Color = Color(0.55, 0.85, 1.0)
@export var string_color: Color = Color(0.82, 0.93, 1.0)
## Buz parçalarının parlaklığı.
@export_range(0.0, 8.0, 0.1) var ice_glow: float = 1.2

## Tutamağın yarı boyu. Kollar buradan başlar.
const GRIP_HALF: float = 0.075
const STRING_RADIUS: float = 0.006
const SEGMENTS: int = 18
const SIDES: int = 8
## Bırakılan kirişin yay sabiti ve sönümü: hızlı döner, bir iki kez titrer.
const STRING_STIFFNESS: float = 1600.0
const STRING_DAMPING: float = 40.0

## Kolların dönme noktaları: [üst, alt].
var _limbs: Array[Node3D] = []
## Kirişin bağlandığı uçlar, kolların kendi ekseninde.
var _tips: Array[Vector3] = []
var _string_parts: Array[MeshInstance3D] = []
var _pulling: bool = false
## Kirişin orta noktasının dinlenme yerinden kayması (yerel).
var _nock: Vector3 = Vector3.ZERO
var _nock_velocity: Vector3 = Vector3.ZERO


func _ready() -> void:
	var limb_material := _make_material(limb_color, 0.55, 0.35)
	var ice_material := _make_material(ice_color, 0.0, 0.2, ice_glow)
	var grip_material := _make_material(grip_color, 0.0, 0.85)
	var string_material := StandardMaterial3D.new()
	string_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	string_material.albedo_color = string_color

	_add_grip(limb_material, grip_material, ice_material)
	for side: float in [1.0, -1.0]:
		var pivot := Node3D.new()
		pivot.name = "UpperLimb" if side > 0.0 else "LowerLimb"
		pivot.position = Vector3(0.0, GRIP_HALF * side, 0.0)
		add_child(pivot)
		_limbs.append(pivot)
		_add_mesh(pivot, _tube_mesh(side, 0.0, 1.0, Vector2(1.0, 0.5), Vector2(1.0, 0.6), 0.0), limb_material)
		# Kolun sırtında (hedef tarafı) ince, parlayan buz çizgisi.
		_add_mesh(pivot, _tube_mesh(side, 0.1, 0.9, Vector2(0.35, 0.2), Vector2(0.5, 0.35), 0.75), ice_material)
		var tip: Vector2 = _limb_curve(1.0)
		_tips.append(Vector3(0.0, tip.x * side, tip.y))
		_add_tip_crystal(pivot, side, ice_material)

	for i: int in 2:
		var part := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = STRING_RADIUS
		mesh.bottom_radius = STRING_RADIUS
		mesh.height = 1.0
		mesh.radial_segments = 4
		mesh.rings = 1
		mesh.material = string_material
		part.mesh = mesh
		add_child(part)
		_string_parts.append(part)
	_update_string()


func _process(delta: float) -> void:
	if not _pulling:
		# Bırakılan kiriş sönümlü bir yay gibi yerine döner.
		var step: float = minf(delta, 1.0 / 30.0)
		_nock_velocity += (-STRING_STIFFNESS * _nock - STRING_DAMPING * _nock_velocity) * step
		_nock += _nock_velocity * step
	_update_string()


## Kirişi bu noktaya (dünya konumu) çeker. Gerilirken her karede çağrılır.
func pull_string_to(global_point: Vector3) -> void:
	var target: Vector3 = to_local(global_point)
	# Kiriş yayın önüne geçemez, çok uzağa da gidemez.
	target.z = maxf(target.z, brace_height)
	_nock = (target - _rest_nock()).limit_length(full_draw * 1.5)
	_nock_velocity = Vector3.ZERO
	_pulling = true


## Kirişi bırakır: titreyerek yerine döner.
func release_string() -> void:
	_pulling = false


## Kirişin orta noktası (okun arka ucu buraya oturur), dünya konumu.
func get_nock_global() -> Vector3:
	return to_global(_rest_nock() + _nock)


## Kiriş dinlenirken orta noktası, dünya konumu.
func get_rest_nock_global() -> Vector3:
	return to_global(_rest_nock())


## Okun yaya dayandığı nokta, dünya konumu.
func get_arrow_rest_global() -> Vector3:
	return to_global(arrow_rest)


## Kiriş ne kadar gerili: 0 dinlenme, 1 tam gerili.
func get_draw_amount() -> float:
	return clampf(_nock.z / full_draw, 0.0, 1.0)


func _rest_nock() -> Vector3:
	return Vector3(0.0, 0.0, brace_height)


func _update_string() -> void:
	if _limbs.size() < 2:
		return
	var flex: float = deg_to_rad(max_flex_degrees) * get_draw_amount()
	_limbs[0].rotation.x = flex
	_limbs[1].rotation.x = -flex
	var nock: Vector3 = _rest_nock() + _nock
	for i: int in 2:
		_place_segment(_string_parts[i], _limbs[i].transform * _tips[i], nock)


## İnce silindiri a ile b noktaları arasına yerleştirir (silindirin boyu 1).
func _place_segment(part: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var span: Vector3 = b - a
	var length: float = span.length()
	if length < 0.0001:
		part.visible = false
		return
	part.visible = true
	var y_axis: Vector3 = span / length
	var x_axis: Vector3 = y_axis.cross(Vector3.FORWARD)
	if x_axis.length_squared() < 0.0001:
		x_axis = y_axis.cross(Vector3.RIGHT)
	x_axis = x_axis.normalized()
	var z_axis: Vector3 = x_axis.cross(y_axis)
	part.transform = Transform3D(Basis(x_axis, y_axis * length, z_axis), (a + b) * 0.5)


# --- Şekil ---

## Kolun orta çizgisi: x tutamaktan uzaklık, y okçuya doğru (kiriş tarafı).
## s: 0 kolun başı (tutamak), 1 ucu. Uçlar hafifçe geri kıvrılır (recurve).
func _limb_curve(s: float) -> Vector2:
	var points: Array[Vector2] = _curve_points()
	var u: float = 1.0 - s
	return points[0] * (3.0 * u * u * s) + points[1] * (3.0 * u * s * s) + points[2] * (s * s * s)


func _limb_tangent(s: float) -> Vector2:
	var points: Array[Vector2] = _curve_points()
	var u: float = 1.0 - s
	return points[0] * (3.0 * u * u) + (points[1] - points[0]) * (6.0 * u * s) + (points[2] - points[1]) * (3.0 * s * s)


## Bezier eğrisinin denetim noktaları (ilki başlangıç noktası, 0).
func _curve_points() -> Array[Vector2]:
	var reach: float = limb_length - GRIP_HALF
	return [Vector2(reach * 0.45, 0.0), Vector2(reach * 0.82, brace_height * 1.25), Vector2(reach, brace_height)]


## Kol boyunca uzanan, uca doğru incelen boru. side: 1 üst kol, -1 alt kol.
## width_scale / thickness_scale: başta ve sonda kol eni ve kalınlığına oran.
## back_shift: borunun kolun sırtına (hedef tarafı) kayması, kalınlığa oran.
func _tube_mesh(side: float, s_from: float, s_to: float, width_scale: Vector2, thickness_scale: Vector2, back_shift: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in SEGMENTS + 1:
		var t: float = float(i) / SEGMENTS
		var s: float = lerpf(s_from, s_to, t)
		var point: Vector2 = _limb_curve(s)
		var direction: Vector2 = _limb_tangent(s).normalized()
		var center := Vector3(0.0, point.x * side, point.y)
		var across := Vector3.RIGHT
		# Kolun sırtı: eğriye dik, hedefe (-Z) bakan yön.
		var back := Vector3(0.0, direction.y * side, -direction.x)
		var half_width: float = limb_width * 0.5 * lerpf(width_scale.x, width_scale.y, s)
		var half_thickness: float = limb_thickness * 0.5 * lerpf(thickness_scale.x, thickness_scale.y, s)
		var base_thickness: float = limb_thickness * 0.5 * lerpf(1.0, 0.6, s)
		center += back * base_thickness * back_shift
		for j: int in SIDES:
			var angle: float = TAU * j / SIDES
			var normal: Vector3 = across * (cos(angle) / half_width) + back * (sin(angle) / half_thickness)
			tool.set_normal(normal.normalized())
			tool.add_vertex(center + across * cos(angle) * half_width + back * sin(angle) * half_thickness)
	for i: int in SEGMENTS:
		for j: int in SIDES:
			var a: int = i * SIDES + j
			var b: int = i * SIDES + (j + 1) % SIDES
			var c: int = a + SIDES
			var d: int = b + SIDES
			for index: int in [a, b, c, b, d, c]:
				tool.add_index(index)
	return tool.commit()


func _add_grip(limb_material: Material, grip_material: Material, ice_material: Material) -> void:
	# Deri sarılı tutamak.
	var grip := CylinderMesh.new()
	grip.top_radius = 0.019
	grip.bottom_radius = 0.019
	grip.height = GRIP_HALF * 2.0 + 0.02
	grip.radial_segments = 10
	_add_mesh(self, grip, grip_material)
	# Tutamağın sırtındaki kara metal parça ve üstünde buz taşı.
	var riser := BoxMesh.new()
	riser.size = Vector3(0.026, GRIP_HALF * 2.0 + 0.07, 0.022)
	_add_mesh(self, riser, limb_material).position = Vector3(0.0, 0.0, -0.016)
	var gem := SphereMesh.new()
	gem.radius = 0.014
	gem.height = 0.028
	gem.radial_segments = 8
	gem.rings = 4
	_add_mesh(self, gem, ice_material).position = Vector3(0.0, GRIP_HALF + 0.015, -0.03)


## Kolun ucunda, uca doğru sivrilen buz kristali.
func _add_tip_crystal(pivot: Node3D, side: float, ice_material: Material) -> void:
	var crystal := CylinderMesh.new()
	crystal.top_radius = 0.0
	crystal.bottom_radius = 0.016
	crystal.height = 0.075
	crystal.radial_segments = 4
	crystal.rings = 1
	var tip: Vector2 = _limb_curve(1.0)
	var direction: Vector2 = _limb_tangent(1.0).normalized()
	var along := Vector3(0.0, direction.x * side, direction.y)
	var x_axis := Vector3.RIGHT
	var basis := Basis(x_axis, along, x_axis.cross(along))
	var position_now := Vector3(0.0, tip.x * side, tip.y) + along * crystal.height * 0.4
	_add_mesh(pivot, crystal, ice_material).transform = Transform3D(basis, position_now)


func _add_mesh(parent: Node3D, mesh: Mesh, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	parent.add_child(instance)
	return instance


func _make_material(color: Color, metallic: float, roughness: float, glow: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	# Kolların iç yüzü de çizilsin (borunun yönü ne olursa olsun görünür).
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if glow > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = glow
	return material
