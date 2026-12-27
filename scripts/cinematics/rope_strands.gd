class_name RopeStrands
extends MultiMeshInstance3D
## Kopmuş ip uçları: bir ucu bağlı, öbür ucu serbest sallanır, kütüğün üstüne ve yere serilir (issue #170).
## Birkaç saniye sonra durulur ve hesaplanmaz. Hepsi tek MultiMesh'tir, tek çizimdir.
##
## Ağ notu: sadece görüntüdür, her bilgisayarda yerelde çalışır.

const SEGMENTS: int = 5
const STEP: float = 1.0 / 60.0
const AWAKE_TIME: float = 7.0
const GRAVITY: float = 9.8
const DAMPING: float = 0.985
const RADIUS: float = 0.035

class Strand:
	var node: Node3D
	## Bağlı uç, node'un yerelinde.
	var tie: Vector3
	var length: float
	var points: PackedVector3Array
	var last: PackedVector3Array

## İplerin içine girmediği kütük (uzunluğu Z ekseninde), yarıçapı ve yarı boyu.
var log_body: Node3D
var log_radius: float = 0.42
var log_half_length: float = 1.75
var ground_height: float = 0.0

var _strands: Array[Strand] = []
var _awake_left: float = 0.0
var _pending: float = 0.0


func _init(material: Material, capacity: int) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = RADIUS
	mesh.bottom_radius = RADIUS
	mesh.height = 1.0
	mesh.radial_segments = 6
	mesh.rings = 1
	mesh.material = material
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = capacity * SEGMENTS
	multimesh.visible_instance_count = 0
	top_level = true


func is_empty() -> bool:
	return _strands.is_empty()


func clear() -> void:
	_strands.clear()
	multimesh.visible_instance_count = 0
	set_process(false)


## Kopan uç: toward yönünde gergin başlar, kick (m/s) serbest ucun ilk hızıdır.
func add(node: Node3D, tie: Vector3, length: float, toward: Vector3, kick: Vector3) -> void:
	var strand := Strand.new()
	strand.node = node
	strand.tie = tie
	strand.length = length
	var from: Vector3 = node.global_transform * tie
	for i: int in SEGMENTS + 1:
		var weight: float = float(i) / SEGMENTS
		strand.points.append(from + toward.normalized() * length * weight)
		strand.last.append(strand.points[i] - kick * weight * STEP)
	_strands.append(strand)
	_awake_left = AWAKE_TIME
	set_process(true)


## Sallanmayı atlar, bütün uçlar durulmuş görünür.
func rest() -> void:
	for i: int in int(AWAKE_TIME / STEP):
		_advance()
	_awake_left = 0.0
	_draw()


func _process(delta: float) -> void:
	if _strands.is_empty() or _awake_left <= 0.0:
		set_process(false)
		return
	_awake_left -= delta
	_pending = minf(_pending + delta, 0.1)
	while _pending >= STEP:
		_pending -= STEP
		_advance()
	_draw()


func _advance() -> void:
	var to_log := Transform3D.IDENTITY
	var from_log := Transform3D.IDENTITY
	if log_body != null:
		from_log = log_body.global_transform
		to_log = from_log.affine_inverse()
	for strand: Strand in _strands:
		var part: float = strand.length / SEGMENTS
		for i: int in range(1, SEGMENTS + 1):
			var at: Vector3 = strand.points[i]
			strand.points[i] = at + (at - strand.last[i]) * DAMPING + Vector3.DOWN * GRAVITY * STEP * STEP
			strand.last[i] = at
		for turn: int in 8:
			strand.points[0] = strand.node.global_transform * strand.tie
			for i: int in SEGMENTS:
				var gap: Vector3 = strand.points[i + 1] - strand.points[i]
				var fix: Vector3 = gap * (1.0 - part / maxf(gap.length(), 0.001))
				if i == 0:
					strand.points[1] -= fix
				else:
					strand.points[i] += fix * 0.5
					strand.points[i + 1] -= fix * 0.5
			for i: int in range(1, SEGMENTS + 1):
				strand.points[i] = _keep_outside(strand.points[i], to_log, from_log)


func _keep_outside(point: Vector3, to_log: Transform3D, from_log: Transform3D) -> Vector3:
	if log_body != null:
		var local: Vector3 = to_log * point
		var side := Vector2(local.x, local.y)
		if absf(local.z) < log_half_length and side.length() < log_radius:
			side = side.normalized() * log_radius if not side.is_zero_approx() else Vector2(0.0, log_radius)
			point = from_log * Vector3(side.x, side.y, local.z)
	point.y = maxf(point.y, ground_height + RADIUS)
	return point


func _draw() -> void:
	var index: int = 0
	for strand: Strand in _strands:
		for i: int in SEGMENTS:
			multimesh.set_instance_transform(index, get_segment(strand.points[i], strand.points[i + 1]))
			index += 1
	multimesh.visible_instance_count = index


## 1 metrelik silindiri iki nokta arasına oturtur.
static func get_segment(from: Vector3, to: Vector3) -> Transform3D:
	var along: Vector3 = to - from
	var side: Vector3 = along.cross(Vector3.UP if absf(along.normalized().y) < 0.95 else Vector3.RIGHT).normalized()
	return Transform3D(Basis(side, along, side.cross(along).normalized()), (from + to) * 0.5)
