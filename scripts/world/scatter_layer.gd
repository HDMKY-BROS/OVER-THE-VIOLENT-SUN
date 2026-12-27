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
## Saydamlaştırma (issue #64): OcclusionFader bu gruptaki katmanları sorgular.
const GROUP: StringName = &"scatter_layer"
## Araya giren kopyaların arama ızgarası hücresi (metre).
const QUERY_CELL: float = 8.0

var _rebuild_queued: bool = false
## Oyun sırasında kırılan ya da kaldırılan kopyalar (break_instance).
var _broken: Dictionary[int, bool] = {}
## Bu script tarafından kurulan çocuklar (sahneye kaydedilmez).
var _built: Array[Node] = []

# --- Saydamlaştırma (issue #64) ---
# Sadece o an kamerayla kahraman arasında kalan birkaç kopya MultiMesh'ten gizlenir
# ve yerine dither malzemeli bir MeshInstance3D kopyası konur. Diğer kopyalara dokunulmaz.
var _meshes: Array[Dictionary] = []
## Kopya -> bulunduğu karenin MultiMesh'leri (her mesh parçası için bir tane).
var _inst_mms: Array = []
## Kopya -> karedeki sırası.
var _inst_slot: PackedInt32Array = PackedInt32Array()
## Kopya -> dünya uzayındaki AABB (modelin tamamı).
var _inst_aabb: Array[AABB] = []
## Vector2i hücre -> o hücreye taşan kopyalar.
var _query_grid: Dictionary = {}
## Kopya -> soluk yedek düğüm.
var _fade_proxies: Dictionary = {}
## Mesh parçası -> yüzey başına dither malzemeleri.
var _dither_mats: Array = []


func _ready() -> void:
	if not Engine.is_editor_hint():
		add_to_group(GROUP)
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
	_reset_fade_data(meshes, count)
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
				(_inst_mms[ids[j]] as Array).append(mm)
				_inst_slot[ids[j]] = j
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


## Oyun sırasında bir kopyayı kırar: keep kadar boyu kalır, 0 ise tamamen kalkar. Çarpışması da
## değişir. transforms verisine dokunmaz, harita yeniden açılınca kopya geri gelir.
func break_instance(idx: int, keep: float) -> void:
	if idx < 0 or idx >= _inst_mms.size() or _broken.has(idx):
		return
	_broken[idx] = true
	if _fade_proxies.has(idx):
		(_fade_proxies[idx] as Node).queue_free()
		_fade_proxies.erase(idx)
	var xf: Transform3D = get_instance_transform(idx)
	xf.basis.y *= keep
	if keep <= 0.0:
		xf.basis = Basis().scaled(Vector3.ZERO)
	var mms: Array = _inst_mms[idx]
	for i: int in mms.size():
		(mms[i] as MultiMesh).set_instance_transform(_inst_slot[idx], xf * (_meshes[i]["xform"] as Transform3D))
	var body: Node = null
	for built: Node in _built:
		if built is StaticBody3D:
			body = built
	if body == null:
		return
	@warning_ignore("integer_division")
	var per_copy: int = body.get_child_count() / get_instance_count()
	for i: int in per_copy:
		var part := body.get_child(idx * per_copy + i) as CollisionShape3D
		if keep <= 0.0:
			part.disabled = true
			continue
		part.shape = part.shape.duplicate()
		if part.shape is CylinderShape3D:
			(part.shape as CylinderShape3D).height *= keep
		else:
			(part.shape as BoxShape3D).size.y *= keep
		part.position.y = lerpf(xf.origin.y, part.position.y, keep)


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


# ---------------------------------------------------------------------------
# Saydamlaştırma (issue #64). Sadece görüntüdür: her bilgisayar kendi kamerasına
# göre yerelde yapar, ağdan bir şey gönderilmez. Çarpışma aynen kalır.
# ---------------------------------------------------------------------------

func _reset_fade_data(meshes: Array[Dictionary], count: int) -> void:
	for idx: int in _fade_proxies:
		var old: Node = _fade_proxies[idx]
		if is_instance_valid(old):
			old.queue_free()
	_fade_proxies.clear()
	_query_grid.clear()
	_meshes = meshes
	_dither_mats.clear()
	_inst_mms.clear()
	_inst_mms.resize(count)
	_inst_slot.resize(count)
	_inst_aabb.clear()
	_inst_aabb.resize(count)
	for idx: int in count:
		_inst_mms[idx] = []
	if Engine.is_editor_hint():
		return
	# Modelin birleşik AABB'si (model kökü uzayında).
	var model_box := AABB()
	for i: int in meshes.size():
		var part: AABB = (meshes[i]["xform"] as Transform3D) * (meshes[i]["mesh"] as Mesh).get_aabb()
		model_box = part if i == 0 else model_box.merge(part)
	for idx: int in count:
		var box: AABB = get_instance_transform(idx) * model_box
		_inst_aabb[idx] = box
		var c0 := Vector2i(floori(box.position.x / QUERY_CELL), floori(box.position.z / QUERY_CELL))
		var c1 := Vector2i(floori(box.end.x / QUERY_CELL), floori(box.end.z / QUERY_CELL))
		for cx: int in range(c0.x, c1.x + 1):
			for cz: int in range(c0.y, c1.y + 1):
				var key := Vector2i(cx, cz)
				if not _query_grid.has(key):
					_query_grid[key] = PackedInt32Array()
				var arr: PackedInt32Array = _query_grid[key]
				arr.append(idx)
				_query_grid[key] = arr


## from -> to doğru parçasına (margin kadar genişletilmiş) değen kopyaları out'a ekler.
## Konumlar dünya uzayında. Katmanın kendisi taşınmış/döndürülmüşse yerel uzaya çevrilir.
func find_instances_on_segment(from: Vector3, to: Vector3, margin: float, out: Dictionary) -> void:
	if _query_grid.is_empty():
		return
	var inv: Transform3D = global_transform.affine_inverse()
	var a: Vector3 = inv * from
	var b: Vector3 = inv * to
	var c0 := Vector2i(floori((minf(a.x, b.x) - margin) / QUERY_CELL), floori((minf(a.z, b.z) - margin) / QUERY_CELL))
	var c1 := Vector2i(floori((maxf(a.x, b.x) + margin) / QUERY_CELL), floori((maxf(a.z, b.z) + margin) / QUERY_CELL))
	for cx: int in range(c0.x, c1.x + 1):
		for cz: int in range(c0.y, c1.y + 1):
			var key := Vector2i(cx, cz)
			if not _query_grid.has(key):
				continue
			for idx: int in _query_grid[key]:
				if out.has(idx):
					continue
				if _inst_aabb[idx].grow(margin).intersects_segment(a, b) != null:
					out[idx] = true


func is_instance_faded(idx: int) -> bool:
	return _fade_proxies.has(idx)


## Kopyayı yumuşakça soldurur (faded = true) ya da eski haline döndürür.
func set_instance_faded(idx: int, faded: bool) -> void:
	if idx < 0 or idx >= _inst_mms.size() or _inst_mms[idx] == null or _broken.has(idx):
		return
	if faded:
		if _fade_proxies.has(idx):
			var cur: Node3D = _fade_proxies[idx]
			cur.set_meta(&"fading_out", false)
			OcclusionFader.tween_fade(cur, cur.get_children(), OcclusionFader.FADE_AMOUNT, Callable())
			return
		if _dither_mats.is_empty():
			for m: Dictionary in _meshes:
				var mats: Array[Material] = []
				var mesh: Mesh = m["mesh"]
				for s: int in mesh.get_surface_count():
					mats.append(OcclusionFader.make_dither_material(mesh.surface_get_material(s)))
				_dither_mats.append(mats)
		var proxy := Node3D.new()
		proxy.name = "Faded_%d" % idx
		add_child(proxy, false, Node.INTERNAL_MODE_BACK)
		proxy.transform = get_instance_transform(idx)
		for i: int in _meshes.size():
			var m: Dictionary = _meshes[i]
			var mi := MeshInstance3D.new()
			mi.mesh = m["mesh"]
			mi.transform = m["xform"]
			var mats: Array[Material] = _dither_mats[i]
			for s: int in mats.size():
				mi.set_surface_override_material(s, mats[s])
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			proxy.add_child(mi)
		_fade_proxies[idx] = proxy
		_set_mm_visible(idx, false)
		OcclusionFader.tween_fade(proxy, proxy.get_children(), OcclusionFader.FADE_AMOUNT, Callable())
	else:
		if not _fade_proxies.has(idx):
			return
		var proxy: Node3D = _fade_proxies[idx]
		proxy.set_meta(&"fading_out", true)
		OcclusionFader.tween_fade(proxy, proxy.get_children(), 0.0, _finish_unfade.bind(idx, proxy))


func _finish_unfade(idx: int, proxy: Node3D) -> void:
	# Bu arada yeniden soldurulduysa bırak.
	if not proxy.get_meta(&"fading_out", false) or _fade_proxies.get(idx) != proxy:
		return
	_fade_proxies.erase(idx)
	_set_mm_visible(idx, true)
	proxy.queue_free()


## Kopyayı MultiMesh'te gizler (ölçek sıfır) ya da geri getirir.
func _set_mm_visible(idx: int, show: bool) -> void:
	var xf: Transform3D = get_instance_transform(idx)
	var mms: Array = _inst_mms[idx]
	for i: int in mms.size():
		var mm: MultiMesh = mms[i]
		var local: Transform3D = _meshes[i]["xform"] if i < _meshes.size() else Transform3D.IDENTITY
		var t: Transform3D = xf * local
		if not show:
			t = Transform3D(Basis().scaled(Vector3.ZERO), t.origin)
		mm.set_instance_transform(_inst_slot[idx], t)
