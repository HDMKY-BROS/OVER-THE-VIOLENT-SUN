@tool
class_name HeightmapTerrain
extends StaticBody3D
## Yükseklik haritasından (HeightMapShape3D) dağ zemini çizer (issue #66).
##
## Sahnede sadece çarpışma şekli saklanır: CollisionShape3D çocuğundaki
## HeightMapShape3D (1 m aralıklı yükseklikler). Oyun ya da editör açılınca bu
## veriden görünen mesh kurulur, böylece sahne dosyası küçük kalır.
## Renk eğime göre verilir: yürünebilir düzlükler toprak/yosun, dik yerler kaya.
##
## Veriyi scripts/tools/bridge_scatter.gd üretir; elle düzenlemek gerekmez.
## Ağ notu: sadece görüntü ve statik çarpışmadır, her bilgisayarda aynı veriden kurulur.

## Mesh'in malzemesi (köşe renklerini kullanmalı: vertex_color_use_as_albedo).
@export var material: Material:
	set(value):
		material = value
		_queue_rebuild()
## Dört köşesi de bu yüksekliğin altında kalan kareler çizilmez (düz zeminin altı).
@export var skip_below: float = -0.05

const COLOR_GROUND := Color(0.56, 0.55, 0.43)
const COLOR_ROCK := Color(0.42, 0.40, 0.38)
const COLOR_HIGH_ROCK := Color(0.52, 0.50, 0.48)

var _rebuild_queued: bool = false
var _built: MeshInstance3D


func _ready() -> void:
	_queue_rebuild()


func _queue_rebuild() -> void:
	if not is_inside_tree() or _rebuild_queued:
		return
	_rebuild_queued = true
	_rebuild.call_deferred()


func _rebuild() -> void:
	_rebuild_queued = false
	if _built != null and is_instance_valid(_built):
		_built.queue_free()
	_built = null
	var cs := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if cs == null or not (cs.shape is HeightMapShape3D):
		return
	var hm := cs.shape as HeightMapShape3D
	var mesh: ArrayMesh = build_mesh(hm, skip_below)
	if mesh == null:
		return
	if material != null:
		mesh.surface_set_material(0, material)
	_built = MeshInstance3D.new()
	_built.name = "TerrainMesh"
	_built.mesh = mesh
	_built.transform = cs.transform
	add_child(_built, false, Node.INTERNAL_MODE_BACK)


## Oyun sırasında görüntüyü ve çarpışmayı birlikte değiştirir (MountainBreak). Sahnedeki veri
## değişmez, harita yeniden açılınca ilk hâli gelir. Her bilgisayarda yerel çalışır.
func show_runtime_copy(shape: HeightMapShape3D, mesh: ArrayMesh) -> void:
	if Engine.is_editor_hint() or _built == null:
		return
	(get_node(^"CollisionShape3D") as CollisionShape3D).shape = shape
	_built.mesh = mesh


## Yükseklik haritasından köşe renkli bir ArrayMesh üretir.
static func build_mesh(hm: HeightMapShape3D, below: float) -> ArrayMesh:
	var w: int = hm.map_width
	var d: int = hm.map_depth
	var data: PackedFloat32Array = hm.map_data
	if w < 2 or d < 2 or data.size() != w * d:
		return null
	var ox: float = -float(w - 1) * 0.5
	var oz: float = -float(d - 1) * 0.5
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var index := PackedInt32Array()
	# Kullanılan köşeler: bir köşe ancak çizilen bir kareye aitse eklenir.
	var remap := PackedInt32Array()
	remap.resize(w * d)
	remap.fill(-1)
	for j: int in d - 1:
		for i: int in w - 1:
			var a: int = j * w + i
			if data[a] < below and data[a + 1] < below and data[a + w] < below and data[a + w + 1] < below:
				continue
			for k: int in [a, a + 1, a + w, a + w + 1]:
				if remap[k] >= 0:
					continue
				remap[k] = verts.size()
				var ki: int = k % w
				@warning_ignore("integer_division")
				var kj: int = k / w
				var h: float = data[k]
				verts.append(Vector3(ox + ki, h, oz + kj))
				var hl: float = data[k - 1] if ki > 0 else h
				var hr: float = data[k + 1] if ki < w - 1 else h
				var hu: float = data[k - w] if kj > 0 else h
				var hd: float = data[k + w] if kj < d - 1 else h
				normals.append(Vector3(hl - hr, 2.0, hu - hd).normalized())
				var slope: float = maxf(maxf(absf(h - hl), absf(h - hr)), maxf(absf(h - hu), absf(h - hd)))
				var rock: Color = COLOR_ROCK.lerp(COLOR_HIGH_ROCK, clampf(h / 24.0, 0.0, 1.0))
				colors.append(COLOR_GROUND.lerp(rock, smoothstep(0.45, 1.0, slope)))
			# İki üçgen; yukarıdan bakınca saat yönünde (Godot'da ön yüz).
			index.append_array(PackedInt32Array([remap[a], remap[a + 1], remap[a + w], remap[a + 1], remap[a + w + 1], remap[a + w]]))
	if index.is_empty():
		return null
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
