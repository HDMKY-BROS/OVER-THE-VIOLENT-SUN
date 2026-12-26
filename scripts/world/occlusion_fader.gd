class_name OcclusionFader
extends Node
## Kamerayla kahraman arasına giren kaya, ağaç ve objeleri yumuşakça saydamlaştırır,
## kahraman çıkınca eski haline döndürür (issue #64). Saydamlık "delikli" (dither)
## malzemeyle yapılır, nedeni scenes/shaders/occlusion_dither.gdshader içinde.
##
## Player bunu kendine çocuk olarak ekler. Objeleri sadece bu bilgisayarın kendi
## kahramanı (is_multiplayer_authority) için soldurur. Kahramanın arkada kalıp kalmadığını
## ise her kahraman (co-op'taki diğer oyuncular da) için bulur ve mavi silüeti açıp kapar
## (Player.set_silhouette_active).
##
## İki tür engel:
## - ScatterLayer kopyaları (bridge_01'deki ağaç, kaya, çalı; MultiMesh ile çizilir):
##   katmanın kendi ızgarasıyla sadece yakındaki kopyalara bakılır, fizik ışını yok.
## - Diğer düz objeler (uçurum blokları, köprü molozu vb.): kameradan kahramana fizik
##   ışını atılır, çarpılan StaticBody3D'nin MeshInstance3D'lerine geçici olarak dither
##   malzemesi verilir; kahraman çıkınca eski malzeme geri konur.
##
## Ağ notu: sadece görüntü. Oyunun doğrusuna dokunmaz, ağdan bir şey göndermez;
## her bilgisayar kendi kamerasına göre yerelde çalıştırır. Tek oyunculuda da aynı.

## Kaç saniyede bir kontrol edilsin (her karede değil, performans için).
const CHECK_INTERVAL: float = 0.1
## Kahramanın hangi yüksekliklerine bakılır (ayak, göğüs, baş).
const TARGET_HEIGHTS: Array[float] = [0.35, 1.1, 1.9]
## Engel kutusunun ne kadar genişletileceği (kenarda kalan objeler de solsun).
const SEGMENT_MARGIN: float = 0.3
## Bir ışında en fazla kaç düz obje aranır.
const MAX_RAY_HITS: int = 5
## Bundan büyük meshler (zemin, nehir) hiç soldurulmaz.
const MAX_FADE_MESH_SIZE: float = 40.0
## Ne kadar silinsin (0 = opak, 1 = görünmez) ve geçiş süresi. ScatterLayer da bunları kullanır.
const FADE_AMOUNT: float = 0.75
const FADE_TIME: float = 0.25
const DITHER_SHADER: Shader = preload("res://scenes/shaders/occlusion_dither.gdshader")

## Kaynak malzeme -> dither malzemesi (aynı renk için tek malzeme).
static var _dither_cache: Dictionary = {}

## Sinematikte açılır: hiçbir şey soldurulmaz, silüet kapanır (issue #169). Normalde kapalı.
var is_suspended: bool = false:
	set(value):
		is_suspended = value
		_timer = 0.0
		if value:
			_clear_all()
			if _player != null and _player.has_method(&"set_silhouette_active"):
				_player.call(&"set_silhouette_active", false)

var _player: Node3D
var _timer: float = 0.0
## ScatterLayer -> { kopya_no: true } şu an soluk olanlar.
var _faded_layers: Dictionary = {}
## MeshInstance3D -> true şu an soluk olanlar.
var _faded_meshes: Dictionary = {}


func _ready() -> void:
	_player = get_parent() as Node3D


func _exit_tree() -> void:
	_clear_all()


func _process(delta: float) -> void:
	if _player == null or is_suspended:
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = CHECK_INTERVAL
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var local: bool = _player.is_multiplayer_authority() and not (_player is Player and (_player as Player).is_bot())
	if not local and (not _faded_layers.is_empty() or not _faded_meshes.is_empty()):
		_clear_all()
	var occluded: bool = _refresh(camera.global_position, local)
	if _player.has_method(&"set_silhouette_active"):
		_player.call(&"set_silhouette_active", occluded)


## Araya gireni bulur; fade = true ise soldurur. Arada bir şey varsa true döner.
func _refresh(eye: Vector3, fade: bool) -> bool:
	var base: Vector3 = _player.global_position
	var targets: Array[Vector3] = []
	for h: float in TARGET_HEIGHTS:
		targets.append(base + Vector3.UP * h)

	# 1) MultiMesh katmanları.
	var seen_layers: Dictionary = {}
	for node: Node in get_tree().get_nodes_in_group(ScatterLayer.GROUP):
		var layer := node as ScatterLayer
		if layer == null or not layer.is_visible_in_tree():
			continue
		var hits: Dictionary = {}
		for t: Vector3 in targets:
			layer.find_instances_on_segment(eye, t, SEGMENT_MARGIN, hits)
		if hits.is_empty():
			continue
		seen_layers[layer] = hits
		if not fade:
			continue
		var before: Dictionary = _faded_layers.get(layer, {})
		for idx: int in hits:
			# Yeni girdiyse (geri dönerken tekrar girse de) soldur.
			if not before.has(idx):
				layer.set_instance_faded(idx, true)
	var occluded: bool = not seen_layers.is_empty()
	if not fade:
		seen_layers.clear()
	for layer: Variant in _faded_layers.keys():
		if not is_instance_valid(layer):
			_faded_layers.erase(layer)
			continue
		var now: Dictionary = seen_layers.get(layer, {})
		for idx: int in (_faded_layers[layer] as Dictionary):
			if not now.has(idx):
				(layer as ScatterLayer).set_instance_faded(idx, false)
	_faded_layers = seen_layers

	# 2) Düz objeler (fizik ışını).
	var seen_meshes: Dictionary = {}
	var space: PhysicsDirectSpaceState3D = _player.get_world_3d().direct_space_state
	for t: Vector3 in targets:
		var exclude: Array[RID] = []
		if _player is CollisionObject3D:
			exclude.append((_player as CollisionObject3D).get_rid())
		for i: int in MAX_RAY_HITS:
			var query := PhysicsRayQueryParameters3D.create(eye, t)
			query.exclude = exclude
			var hit: Dictionary = space.intersect_ray(query)
			if hit.is_empty():
				break
			exclude.append(hit["rid"])
			var body := hit["collider"] as StaticBody3D
			# ScatterLayer çarpışmaları yukarıda kopya kopya işlendi.
			if body == null or body.get_parent() is ScatterLayer:
				continue
			for n: Node in body.find_children("*", "MeshInstance3D", true, false):
				var mi := n as MeshInstance3D
				if mi.visible and _can_fade_mesh(mi):
					seen_meshes[mi] = true
	occluded = occluded or not seen_meshes.is_empty()
	if not fade:
		return occluded
	for mi: Variant in seen_meshes:
		if not _faded_meshes.has(mi):
			_fade_mesh(mi as MeshInstance3D, true)
	for mi: Variant in _faded_meshes:
		if not seen_meshes.has(mi) and is_instance_valid(mi):
			_fade_mesh(mi as MeshInstance3D, false)
	_faded_meshes = seen_meshes
	return occluded


func _can_fade_mesh(mi: MeshInstance3D) -> bool:
	if mi.mesh == null:
		return false
	var size: Vector3 = mi.get_aabb().size * mi.global_transform.basis.get_scale().abs()
	return size.x < MAX_FADE_MESH_SIZE and size.z < MAX_FADE_MESH_SIZE


func _fade_mesh(mi: MeshInstance3D, on: bool) -> void:
	if on and not mi.has_meta(&"occlusion_orig"):
		# Eski malzemeyi sakla (null olabilir, o yüzden dizi içinde).
		mi.set_meta(&"occlusion_orig", [mi.material_override])
		var src: Material = mi.material_override
		if src == null and mi.mesh.get_surface_count() > 0:
			src = mi.get_active_material(0)
		mi.material_override = make_dither_material(src)
		mi.set_instance_shader_parameter(&"fade", 0.0)
	if not mi.has_meta(&"occlusion_orig"):
		return
	tween_fade(mi, [mi], FADE_AMOUNT if on else 0.0, Callable() if on else _restore_mesh.bind(mi))


func _restore_mesh(mi: MeshInstance3D) -> void:
	if not is_instance_valid(mi) or not mi.has_meta(&"occlusion_orig") or _faded_meshes.has(mi):
		return
	mi.material_override = (mi.get_meta(&"occlusion_orig") as Array)[0]
	mi.remove_meta(&"occlusion_orig")
	mi.set_instance_shader_parameter(&"fade", 0.0)


## Düz renkli (ya da dokulu) bir malzemenin dither'lı kopyası. Önbelleklenir.
static func make_dither_material(src: Material) -> ShaderMaterial:
	if _dither_cache.has(src):
		return _dither_cache[src]
	var mat := ShaderMaterial.new()
	mat.shader = DITHER_SHADER
	var base := src as BaseMaterial3D
	if base != null:
		mat.set_shader_parameter(&"albedo_color", base.albedo_color)
		mat.set_shader_parameter(&"roughness_value", base.roughness)
		if base.albedo_texture != null and not base.uv1_triplanar:
			mat.set_shader_parameter(&"albedo_texture", base.albedo_texture)
			mat.set_shader_parameter(&"use_texture", true)
	else:
		mat.set_shader_parameter(&"albedo_color", Color(0.5, 0.5, 0.5))
	_dither_cache[src] = mat
	return mat


## nodes içindeki her GeometryInstance3D'nin "fade" değerini target'a yumuşakça götürür.
## Önceki geçiş varsa durdurulur. owner_node tween'i ve meta'yı taşır.
static func tween_fade(owner_node: Node, nodes: Array, target: float, done: Callable) -> void:
	var old: Tween = owner_node.get_meta(&"occlusion_tween") if owner_node.has_meta(&"occlusion_tween") else null
	if old != null and old.is_valid():
		old.kill()
	var first := nodes[0] as GeometryInstance3D
	var from_value: Variant = first.get_instance_shader_parameter(&"fade") if first != null else null
	var from: float = float(from_value) if from_value != null else 0.0
	var tw: Tween = owner_node.create_tween()
	tw.tween_method(func(v: float) -> void:
		for n: Variant in nodes:
			if is_instance_valid(n):
				(n as GeometryInstance3D).set_instance_shader_parameter(&"fade", v),
		from, target, maxf(FADE_TIME * absf(target - from) / FADE_AMOUNT, 0.01))
	if done.is_valid():
		tw.tween_callback(done)
	owner_node.set_meta(&"occlusion_tween", tw)


## Her şeyi hemen eski haline döndürür (kahraman yerel değilse ya da silinirken).
func _clear_all() -> void:
	for layer: Variant in _faded_layers:
		if is_instance_valid(layer):
			for idx: int in (_faded_layers[layer] as Dictionary):
				(layer as ScatterLayer).set_instance_faded(idx, false)
	_faded_layers.clear()
	var meshes: Array = _faded_meshes.keys()
	_faded_meshes.clear()
	for mi: Variant in meshes:
		if is_instance_valid(mi):
			_restore_mesh(mi as MeshInstance3D)
