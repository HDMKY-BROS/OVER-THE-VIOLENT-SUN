@tool
class_name ScatterLayer
extends Node3D
## Aynı modelin çok sayıda kopyasını (ağaç, çalı, kaya) tek tek düğüm açmadan çizer.
##
## Sahnede sadece kopyaların dönüşümleri (transforms) saklanır. Oyun ya da editör
## açılınca model (source) içindeki her mesh için MultiMeshInstance3D kurulur.
## Kopyalar harita üzerinde chunk_size büyüklüğünde karelere bölünür, böylece
## kameranın görmediği kareler çizilmez (frustum culling).
##
## İsteğe bağlı çarpışma: collider_radius > 0 ise her kopyaya gövde silindiri,
## collider_box sıfırdan büyükse kutu eklenir. Çarpışmalar tek bir StaticBody3D
## altında toplanır; navmesh bake edilirken engel olarak okunur.
##
## Veriyi scripts/tools/bridge_scatter.gd üretir; elle düzenlemek gerekmez.
## Ağ notu: sadece görüntü ve statik çarpışmadır, her bilgisayarda aynı veriden kurulur.

## Kopyalanacak model (.glb sahnesi).
@export var source: PackedScene:
	set(value):
		source = value
		_queue_rebuild()
## Her kopya için 12 sayı: basis x, y, z sütunları ve konum (Transform3D sırası).
@export var transforms: PackedFloat32Array = PackedFloat32Array():
	set(value):
		transforms = value
		_queue_rebuild()
## Gölge düşürsün mü (küçük çalılarda kapatmak performans kazandırır).
@export var cast_shadows: bool = true
## 0'dan büyükse bu mesafeden uzaktaki kareler çizilmez.
@export_range(0.0, 500.0, 1.0, "suffix:m") var visibility_end: float = 0.0
## Culling karelerinin kenar uzunluğu.
@export_range(4.0, 256.0, 1.0, "suffix:m") var chunk_size: float = 32.0

@export_group("Çarpışma")
## Gövde silindiri yarıçapı (modelin 1.0 ölçeğinde). 0 ise silindir yok.
@export_range(0.0, 5.0, 0.01, "suffix:m") var collider_radius: float = 0.0
## Gövde silindiri yüksekliği (modelin 1.0 ölçeğinde).
@export_range(0.0, 20.0, 0.1, "suffix:m") var collider_height: float = 3.0
## Kutu çarpışma boyutu (modelin 1.0 ölçeğinde). Sıfırsa kutu yok.
@export var collider_box: Vector3 = Vector3.ZERO
## Kutunun model merkezine göre kayması (modelin 1.0 ölçeğinde).
@export var collider_box_offset: Vector3 = Vector3.ZERO

const FLOATS_PER_INSTANCE: int = 12

var _rebuild_queued: bool = false
## Bu script tarafından kurulan çocuklar (sahneye kaydedilmez).
var _built: Array[Node] = []


func _ready() -> void:
	_rebuild()


func get_instance_count() -> int:
	return transforms.size() / FLOATS_PER_INSTANCE


func get_instance_transform(index: int) -> Transform3D:
	var i: int = index * FLOATS_PER_INSTANCE
	var t: PackedFloat32Array = transforms
	return Transform3D(
		Vector3(t[i], t[i + 1], t[i + 2]),
		Vector3(t[i + 3], t[i + 4], t[i + 5]),
		Vector3(t[i + 6], t[i + 7], t[i + 8]),
		Vector3(t[i + 9], t[i + 10], t[i + 11]))


static func pack_transforms(list: Array[Transform3D]) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(list.size() * FLOATS_PER_INSTANCE)
	var i: int = 0
	for xf: Transform3D in list:
		for v: Vector3 in [xf.basis.x, xf.basis.y, xf.basis.z, xf.origin]:
			out[i] = v.x
			out[i + 1] = v.y
			out[i + 2] = v.z
			i += 3
	return out


func _queue_rebuild() -> void:
	if not is_inside_tree() or _rebuild_queued:
		return
	_rebuild_queued = true
	_rebuild.call_deferred()


func _rebuild() -> void:
	_rebuild_queued = false
	for n: Node in _built:
		if is_instance_valid(n):
			n.queue_free()
	_built.clear()
	if source == null or get_instance_count() == 0:
		return

	var meshes: Array[Dictionary] = _collect_meshes()
	var count: int = get_instance_count()
	# Kopyaları karelere ayır.
	var chunks: Dictionary = {}
	for idx: int in count:
		var o: Vector3 = get_instance_transform(idx).origin
		var key := Vector2i(floori(o.x / chunk_size), floori(o.z / chunk_size))
		if not chunks.has(key):
			chunks[key] = PackedInt32Array()
		var arr: PackedInt32Array = chunks[key]
		arr.append(idx)
		chunks[key] = arr

	for key: Vector2i in chunks:
		var ids: PackedInt32Array = chunks[key]
		for m: Dictionary in meshes:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = m["mesh"]
			mm.instance_count = ids.size()
			var local: Transform3D = m["xform"]
			for j: int in ids.size():
				mm.set_instance_transform(j, get_instance_transform(ids[j]) * local)
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "MM_%d_%d_%s" % [key.x, key.y, str(m["name"])]
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if visibility_end > 0.0:
				mmi.visibility_range_end = visibility_end
				mmi.visibility_range_end_margin = 4.0
			_add_built(mmi)

	if collider_radius > 0.0 or collider_box != Vector3.ZERO:
		_build_colliders(count)


func _build_colliders(count: int) -> void:
	var body := StaticBody3D.new()
	body.name = "Colliders"
	_add_built(body)
	var cyl_cache: Dictionary = {}
	for idx: int in count:
		var xf: Transform3D = get_instance_transform(idx)
		var sc: Vector3 = xf.basis.get_scale()
		var rot := Basis(xf.basis.get_rotation_quaternion())
		if collider_radius > 0.0:
			var r: float = snappedf(collider_radius * (sc.x + sc.z) * 0.5, 0.05)
			var h: float = snappedf(collider_height * sc.y, 0.1)
			var ckey := Vector2(r, h)
			if not cyl_cache.has(ckey):
				var cyl := CylinderShape3D.new()
				cyl.radius = r
				cyl.height = h
				cyl_cache[ckey] = cyl
			var cs := CollisionShape3D.new()
			cs.shape = cyl_cache[ckey]
			# Gövde dik dursun; ağacın hafif eğimi çarpışmaya yansımaz.
			cs.position = xf.origin + Vector3(0.0, h * 0.5, 0.0)
			body.add_child(cs)
		if collider_box != Vector3.ZERO:
			var box := BoxShape3D.new()
			box.size = (collider_box * sc).abs()
			var bs := CollisionShape3D.new()
			bs.shape = box
			bs.transform = Transform3D(rot, xf * collider_box_offset)
			body.add_child(bs)


func _add_built(n: Node) -> void:
	add_child(n, false, Node.INTERNAL_MODE_BACK)
	_built.append(n)


## Modeldeki her mesh'i ve model köküne göre dönüşümünü toplar.
func _collect_meshes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var inst: Node3D = source.instantiate() as Node3D
	if inst == null:
		return out
	for mi: Node in inst.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var xf: Transform3D = Transform3D.IDENTITY
		var n: Node = m
		while n != inst and n is Node3D:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		out.append({"mesh": m.mesh, "xform": xf, "name": m.name})
	inst.free()
	return out
