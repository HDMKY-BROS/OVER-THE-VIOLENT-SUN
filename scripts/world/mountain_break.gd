class_name MountainBreak
extends Node3D
## Patlamayla dağın kenarından kopan parça (issue #169): girintili oyuk, taze koyu kaya,
## kenarında çatlak ve moloz.
##
## Sahnedeki yükseklik verisi hiç değişmez. Harita açılınca verinin kopyası alçaltılır ve oyuklu
## görüntü arka planda hazırlanır. break_open() görüntüyü ve çarpışmayı aynı karede değiştirir.
## Harita yeniden açılınca dağ eski hâlindedir.
##
## Ağ notu: her bilgisayarda aynı veriden ve sabit tohumla yapılır, ağdan bir şey gönderilmez.

const SEED: int = 73
const FRESH_ROCK: Color = Color(0.27, 0.225, 0.2)
const DARK_ROCK: Color = Color(0.125, 0.105, 0.098)
## Moloz dokusuzdur, dağla aynı koyulukta görünsün diye daha koyu.
const RUBBLE: Color = Color(0.15, 0.137, 0.13)
const CRACK: Color = Color(0.035, 0.03, 0.03)
## Oyuk sayılan en az derinlik oranı (0..1).
const CARVED: float = 0.12
const CRACK_COUNT: int = 9
const FLOOR_RUBBLE: int = 22
const RIM_RUBBLE: int = 14

@export var terrain: HeightmapTerrain
## Bu düğümün altındaki ağaç ve taşlardan oyukta kalanlar gizlenir (ScatterLayer).
@export var scatter_root: Node3D
## Bunun altındakiler gizlenmez, kırılır: dibi yerinde kalır.
@export var cliff_rocks: Node3D
@export var rubble_models: Array[PackedScene] = []

@export_group("Ayarlar")
## Oyuğun bu düğümden doğuya ve batıya, dağın içine ve yola doğru uzaklığı.
@export_range(1.0, 20.0, 0.1, "suffix:m") var half_width: float = 7.1
@export_range(1.0, 20.0, 0.1, "suffix:m") var back_depth: float = 6.6
@export_range(1.0, 10.0, 0.1, "suffix:m") var front_depth: float = 3.6
## Tabanın yüksekliği. Ön dudak yoldan tırmanılamayacak kadar yüksek kalmalı.
@export_range(1.0, 20.0, 0.1, "suffix:m") var front_height: float = 3.9
@export_range(1.0, 20.0, 0.1, "suffix:m") var back_height: float = 7.2
## Toz kenarı kapladıktan sonra dağ bu kadar sonra değişir.
@export_range(0.0, 1.0, 0.01, "suffix:s") var swap_delay: float = 0.2
## Kırılan dik kayaların yerinde kalan kısmı.
@export_range(0.0, 1.0, 0.05) var stump_height: float = 0.13

var _shape: HeightMapShape3D
var _mesh: ArrayMesh
## Alçaltılmış yükseklikler ve dağın verisinden bu düğüme dönüşüm. Arka plan işi sahne ağacına
## dokunamaz, bunlardan okur.
var _heights: PackedFloat32Array
var _to_here: Transform3D
var _rubble := Node3D.new()
var _task: int = -1
## Oyukla birlikte kalkan ya da kırılan kopyalar: [ScatterLayer, sırası, kalan boyu].
var _broken: Array[Array] = []
## Fizik motoru şekli ilk kullanımda kurar ve bu uzun sürer. Kimseye çarpmayan bu gövde şekli
## harita yüklenirken kurdurur, oyuk açılırken takılma olmaz.
var _warm_body: StaticBody3D
var _is_open: bool = false
var _is_covered: bool = false
var _swap_left: float = -1.0
var _rim_noise := FastNoiseLite.new()
var _floor_noise := FastNoiseLite.new()


func _ready() -> void:
	set_process(false)
	_rim_noise.seed = SEED
	_rim_noise.frequency = 0.14
	_floor_noise.seed = SEED + 1
	_floor_noise.frequency = 0.21
	_rubble.name = "Moloz"
	_rubble.visible = false
	add_child(_rubble)
	if terrain == null:
		push_warning("MountainBreak: terrain atanmamış, dağ kırılmayacak.")
		return
	var source := _collision().shape as HeightMapShape3D
	# map_data kopyadır: sahnedeki kaynak değişmez.
	_heights = source.map_data
	_to_here = global_transform.affine_inverse() * _collision().global_transform
	_carve(_heights, source.map_width, source.map_depth)
	_shape = HeightMapShape3D.new()
	_shape.map_width = source.map_width
	_shape.map_depth = source.map_depth
	_shape.map_data = _heights
	_warm_body = StaticBody3D.new()
	_warm_body.collision_layer = 0
	_warm_body.collision_mask = 0
	var warm_shape := CollisionShape3D.new()
	warm_shape.shape = _shape
	_warm_body.add_child(warm_shape)
	add_child(_warm_body)
	_find_broken()
	_add_rubble()
	_task = WorkerThreadPool.add_task(_build_mesh.bind(terrain.skip_below, terrain.material), false, "MountainBreak")


func _exit_tree() -> void:
	_wait_for_mesh()


func is_open() -> bool:
	return _is_open


## Oyuğu açar. instant: tozsuz ve hemen (sahne atlandı ya da sonradan katılındı).
func break_open(instant: bool) -> void:
	if _is_open or _shape == null:
		return
	if instant or swap_delay <= 0.0:
		_swap()
	elif _swap_left < 0.0:
		_swap_left = swap_delay
		set_process(true)
		cover()


## Toz bulutu kopacak kenarı baştan başa kaplar. Sahnede patlamayla birlikte çağrılır.
func cover() -> void:
	if _is_open or _is_covered:
		return
	_is_covered = true
	RockfallDust.burst(self, to_global(Vector3(-0.8, back_height, front_depth * 0.8)), Vector3(half_width * 1.9, 9.0, 3.0))


func _process(delta: float) -> void:
	_swap_left -= delta
	if _swap_left <= 0.0:
		_swap()


func _swap() -> void:
	set_process(false)
	_is_open = true
	_wait_for_mesh()
	terrain.show_runtime_copy(_shape, _mesh)
	_rubble.visible = true
	_warm_body.queue_free()
	for part: Array in _broken:
		(part[0] as ScatterLayer).break_instance(part[1], part[2])


func _find_broken() -> void:
	if scatter_root == null:
		return
	for node: Node in scatter_root.find_children("*", "ScatterLayer", true, false):
		var layer := node as ScatterLayer
		var is_cliff: bool = cliff_rocks != null and cliff_rocks.is_ancestor_of(layer)
		# Dev kayalar geniştir: dibi oyuğun hemen dışında kalan da kırılır.
		var reach: float = 1.15 if is_cliff else 0.95
		for i: int in layer.get_instance_count():
			var at: Vector3 = to_local(layer.global_transform * layer.get_instance_transform(i).origin)
			if _rim_distance(at.x, at.z) < reach:
				_broken.append([layer, i, stump_height if is_cliff else 0.0])


func _wait_for_mesh() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _collision() -> CollisionShape3D:
	return terrain.get_node(^"CollisionShape3D") as CollisionShape3D


# --- Oyuğun şekli (bu düğüme göre) ---

## Kenarı düzensiz oval: ortada 0, kenarda 1.
func _rim_distance(x: float, z: float) -> float:
	var across: float = x / half_width
	var inward: float = z / (back_depth if z < 0.0 else front_depth)
	return Vector2(across, inward).length() + _rim_noise.get_noise_2d(x, z) * 0.45


## 0: dağ olduğu gibi, 1: oyuğun tabanı.
func _depth_at(x: float, z: float) -> float:
	return 1.0 - smoothstep(0.8, 1.0, _rim_distance(x, z))


## Taban basamak basamak yükselir.
func _floor_at(x: float, z: float) -> float:
	var inward: float = clampf(-z / back_depth, 0.0, 1.0)
	var height: float = lerpf(front_height, back_height, pow(inward, 1.3)) + _floor_noise.get_noise_2d(x, z) * 1.6
	return lerpf(height, snappedf(height, 1.5), 0.6)


func _carve(data: PackedFloat32Array, width: int, depth: int) -> void:
	for j: int in depth:
		for i: int in width:
			var at: Vector3 = _to_here * Vector3(i - (width - 1) * 0.5, data[j * width + i], j - (depth - 1) * 0.5)
			if absf(at.x) > half_width * 1.6 or at.z < -back_depth * 1.6 or at.z > front_depth * 1.6:
				continue
			var carved: float = _depth_at(at.x, at.z)
			if carved > 0.0:
				# Sadece alçalır. Yükseklik farkı iki uzayda aynıdır (dönüş ve ölçek yok).
				data[j * width + i] += minf(_floor_at(at.x, at.z) - at.y, 0.0) * carved


## Oyuklu dağın yüzeyindeki nokta (bu düğüme göre).
func _surface_point(x: float, z: float) -> Vector3:
	var to_map: Transform3D = _to_here.affine_inverse()
	var at: Vector3 = to_map * Vector3(x, 0.0, z)
	var u: float = clampf(at.x + (_shape.map_width - 1) * 0.5, 0.0, _shape.map_width - 1.001)
	var v: float = clampf(at.z + (_shape.map_depth - 1) * 0.5, 0.0, _shape.map_depth - 1.001)
	var index: int = int(v) * _shape.map_width + int(u)
	var near: float = lerpf(_heights[index], _heights[index + 1], fmod(u, 1.0))
	var far: float = lerpf(_heights[index + _shape.map_width], _heights[index + _shape.map_width + 1], fmod(u, 1.0))
	at.y = lerpf(near, far, fmod(v, 1.0))
	return _to_here * at


# --- Görüntü ---

## Arka planda çalışır. Oyuğun içi ayrı yüzeydir: köşeli ve koyu, taze kırılmış kaya gibi.
func _build_mesh(skip_below: float, material: Material) -> void:
	var whole: ArrayMesh = HeightmapTerrain.build_mesh(_shape, skip_below)
	var arrays: Array = whole.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var old := PackedInt32Array()
	var fresh := SurfaceTool.new()
	fresh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var random := RandomNumberGenerator.new()
	random.seed = SEED
	for i: int in range(0, index.size(), 3):
		var center: Vector3 = _to_here * ((points[index[i]] + points[index[i + 1]] + points[index[i + 2]]) / 3.0)
		if absf(center.x) > half_width * 1.6 or _depth_at(center.x, center.z) < CARVED:
			old.append_array(index.slice(i, i + 3))
			continue
		# Yatay katmanlar: taze kaya damar damar.
		var layer: float = 0.5 + 0.5 * sin(center.y * 3.1 + _floor_noise.get_noise_2d(center.x, center.z) * 5.0)
		var tint: Color = DARK_ROCK.lerp(FRESH_ROCK, clampf(layer * 0.8 + random.randf_range(-0.15, 0.25), 0.0, 1.0))
		_add_triangle(fresh, points[index[i]], points[index[i + 1]], points[index[i + 2]], tint)
	_add_cracks(fresh, _to_here.affine_inverse(), random)
	arrays[Mesh.ARRAY_INDEX] = old
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	fresh.commit(_mesh)
	for i: int in _mesh.get_surface_count():
		_mesh.surface_set_material(i, material)


func _add_triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	var normal: Vector3 = (c - a).cross(b - a).normalized()
	for point: Vector3 in [a, b, c]:
		tool.set_normal(normal)
		tool.set_color(tint)
		tool.add_vertex(point)


## Kenardan dışarı uzanan, ucu incelen kırık çizgiler. Yüzeyin hemen üstünde durur.
func _add_cracks(tool: SurfaceTool, to_map: Transform3D, random: RandomNumberGenerator) -> void:
	for i: int in CRACK_COUNT:
		var angle: float = lerpf(PI * 1.02, TAU * 0.99, (i + random.randf_range(0.1, 0.9)) / CRACK_COUNT)
		var heading := Vector2(cos(angle), sin(angle))
		var at: Vector2 = heading
		while _rim_distance(at.x, at.y) < 0.95 and at.length() < 14.0:
			at += heading * 0.25
		var steps: int = random.randi_range(5, 9)
		var width: float = random.randf_range(0.2, 0.38)
		for step: int in steps:
			heading = heading.rotated(random.randf_range(-0.6, 0.6))
			var next: Vector2 = at + heading * random.randf_range(0.4, 0.8)
			var side: Vector2 = heading.orthogonal()
			var from_width: Vector2 = side * width * (1.0 - float(step) / steps)
			var to_width: Vector2 = side * width * (1.0 - float(step + 1) / steps)
			var corners: Array[Vector3] = []
			for spot: Vector2 in [at - from_width, at + from_width, next + to_width, next - to_width]:
				corners.append(to_map * (_surface_point(spot.x, spot.y) + Vector3.UP * 0.07))
			for order: Array in [[0, 1, 2], [0, 2, 3]]:
				var a: Vector3 = corners[order[0]]
				var b: Vector3 = corners[order[1]]
				var c: Vector3 = corners[order[2]]
				# Ön yüz yukarı baksın.
				if (c - a).cross(b - a).y < 0.0:
					_add_triangle(tool, a, c, b, CRACK)
				else:
					_add_triangle(tool, a, b, c, CRACK)
			at = next


## Tabana ve kenarın dışına saçılan kırık kaya parçaları.
func _add_rubble() -> void:
	if rubble_models.is_empty():
		return
	var random := RandomNumberGenerator.new()
	random.seed = SEED
	var rock := StandardMaterial3D.new()
	rock.albedo_color = RUBBLE
	rock.roughness = 0.95
	var placed: Array[Array] = []
	for model: PackedScene in rubble_models:
		placed.append([])
	var tries: int = 0
	var count: int = 0
	while count < FLOOR_RUBBLE + RIM_RUBBLE and tries < 2000:
		tries += 1
		var on_floor: bool = count < FLOOR_RUBBLE
		var x: float = random.randf_range(-1.35, 1.35) * half_width
		var z: float = random.randf_range(-back_depth * 1.35, front_depth * 0.9)
		var rim: float = _rim_distance(x, z)
		if (on_floor and rim > 0.85) or (not on_floor and (rim < 1.03 or rim > 1.3 or z > 0.0)):
			continue
		var size: float = random.randf_range(0.7, 2.1) if on_floor else random.randf_range(0.4, 0.95)
		var turn := Basis.from_euler(Vector3(random.randf_range(-0.5, 0.5), random.randf_range(0.0, TAU), random.randf_range(-0.5, 0.5)))
		var spot := Transform3D(turn.scaled(Vector3.ONE * size), _surface_point(x, z) + Vector3.DOWN * size * 0.12)
		placed[count % rubble_models.size()].append(spot)
		count += 1
	for i: int in rubble_models.size():
		var model: Node = rubble_models[i].instantiate()
		var part := model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = part.mesh
		many.instance_count = placed[i].size()
		for k: int in placed[i].size():
			many.set_instance_transform(k, placed[i][k])
		model.free()
		var view := MultiMeshInstance3D.new()
		view.multimesh = many
		view.material_override = rock
		_rubble.add_child(view)
