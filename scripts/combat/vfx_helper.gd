class_name VfxHelper
extends RefCounted
## LoL tarzı katmanlı 3D efektler (toplamalı enerji halkası, kıvılcım parçacıkları,
## güneş sütunu, keskin ışın izi ve okunaklı yüzen hasar/durum yazıları).
##
## Ağ notu (co-op, karar kaydı 0005 adım 5): efektler sadece görüntüdür. Sunucuda oluşan
## efekt, mermi (SpellProjectile) ve alan (AoeZone), RELAY_GROUP'taki ArenaMap üzerinden
## haritayı yüklemiş istemcilere de gönderilir. Tek oyunculuda ve istemcide bir şey gönderilmez.

const RELAY_GROUP: StringName = &"coop_vfx_relay"
## Ping kaç saniye görünür (yerde ve mini haritada).
const PING_DURATION: float = 2.5


## Sunucuda: bu ağa bağlı ArenaMap (iletici). Tek oyunculuda, istemcide veya yoksa null.
static func _relay_hub(node: Node) -> Node:
	if node == null or not node.is_inside_tree():
		return null
	var api: MultiplayerAPI = node.multiplayer
	if not api.is_server() or api.multiplayer_peer is OfflineMultiplayerPeer:
		return null
	for hub: Node in node.get_tree().get_nodes_in_group(RELAY_GROUP):
		if hub.multiplayer == api:
			return hub
	return null


static func _relay(parent: Node, method: StringName, args: Array) -> void:
	var hub: Node = _relay_hub(parent)
	if hub != null:
		hub.relay_effect(method, args)


## İstemcide: sunucudan gelen efekti oluşturur (sadece izinli adlar).
static func play_relayed(parent: Node, method: StringName, args: Array) -> void:
	match method:
		&"spawn_ring":
			spawn_ring.callv([parent] + args)
		&"spawn_burst":
			spawn_burst.callv([parent] + args)
		&"spawn_sparks":
			spawn_sparks.callv([parent] + args)
		&"spawn_pillar":
			spawn_pillar.callv([parent] + args)
		&"spawn_beam":
			spawn_beam.callv([parent] + args)
		&"spawn_slash_arc":
			spawn_slash_arc.callv([parent] + args)
		&"spawn_floating_text":
			spawn_floating_text.callv([parent] + args)


## Sunucuda: mermi / alan düğümünün görüntü kopyası istemcilerde de oluşsun.
## Basit değerli değişkenleri gönderilir; düğüm gösteren değişkenler harita içi yol olarak gider.
static func relay_node(node: Node3D, kind: StringName) -> void:
	var hub: Node = _relay_hub(node)
	if hub == null or not is_instance_valid(node):
		return
	var props: Dictionary = {}
	for info: Dictionary in node.get_property_list():
		if not (int(info["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var prop_name: String = info["name"]
		if prop_name.begins_with("_"):
			continue
		var value: Variant = node.get(prop_name)
		if value is Object:
			if value is Node and is_instance_valid(value) and hub.is_ancestor_of(value):
				props["@path:" + prop_name] = hub.get_path_to(value)
			continue
		props[prop_name] = value
	props["@transform"] = node.global_transform
	hub.relay_node_spawn(kind, props)


static func spawn_ring(parent: Node, pos: Vector3, radius: float, color: Color, duration: float = 0.45) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	_relay(parent, &"spawn_ring", [pos, radius, color, duration])
	var mesh_instance := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(radius * 0.84, 0.15)
	torus.outer_radius = maxf(radius, 0.25)
	var mat := _make_additive_material(color, 0.92)
	torus.material = mat
	mesh_instance.mesh = torus
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mesh_instance)
	mesh_instance.global_position = Vector3(pos.x, pos.y + 0.09, pos.z)
	mesh_instance.scale = Vector3(0.22, 1.0, 0.22)

	var tween: Tween = mesh_instance.create_tween().set_parallel(true)
	tween.tween_property(mesh_instance, "scale", Vector3(1.12, 1.0, 1.12), duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(mat, "albedo_color:a", 0.0, duration)
	tween.chain().tween_callback(mesh_instance.queue_free)


static func spawn_burst(parent: Node, pos: Vector3, radius: float, color: Color, duration: float = 0.35) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	_relay(parent, &"spawn_burst", [pos, radius, color, duration])
	var mesh_instance := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	var mat := _make_additive_material(color, 0.72)
	sphere.material = mat
	mesh_instance.mesh = sphere
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mesh_instance)
	mesh_instance.global_position = pos + Vector3.UP * 0.65
	mesh_instance.scale = Vector3.ONE * 0.18

	var tween: Tween = mesh_instance.create_tween().set_parallel(true)
	tween.tween_property(mesh_instance, "scale", Vector3.ONE, duration).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tween.tween_property(mat, "albedo_color:a", 0.0, duration)
	tween.chain().tween_callback(mesh_instance.queue_free)


## Patlama / vuruş anında etrafa saçılan parlak stilize kıvılcım veya buz parçacıkları.
static func spawn_sparks(parent: Node, pos: Vector3, color: Color, count: int = 7, spread: float = 2.0) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	_relay(parent, &"spawn_sparks", [pos, color, count, spread])
	for i: int in count:
		var shard := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.12, 0.12, 0.36)
		var mat := _make_additive_material(color.lerp(Color.WHITE, 0.35), 0.95)
		box.material = mat
		shard.mesh = box
		shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(shard)

		var ang: float = TAU * float(i) / float(maxi(count, 1)) + randf_range(-0.25, 0.25)
		var dir := Vector3(cos(ang), randf_range(0.35, 0.95), sin(ang)).normalized()
		shard.global_position = pos + Vector3.UP * 0.6
		shard.look_at(shard.global_position + dir, Vector3.UP)

		var target_pos: Vector3 = shard.global_position + dir * (spread * randf_range(0.7, 1.25))
		var dur: float = randf_range(0.24, 0.42)
		var tw: Tween = shard.create_tween().set_parallel(true)
		tw.tween_property(shard, "global_position", target_pos, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(shard, "scale", Vector3.ONE * 0.1, dur)
		tw.tween_property(mat, "albedo_color:a", 0.0, dur)
		tw.chain().tween_callback(shard.queue_free)


static func spawn_pillar(parent: Node, pos: Vector3, radius: float, color: Color, duration: float = 0.5) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	_relay(parent, &"spawn_pillar", [pos, radius, color, duration])
	var mesh_instance := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius * 0.82
	cyl.bottom_radius = radius
	cyl.height = 11.0
	var mat := _make_additive_material(color, 0.78)
	cyl.material = mat
	mesh_instance.mesh = cyl
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mesh_instance)
	mesh_instance.global_position = Vector3(pos.x, pos.y + 5.5, pos.z)
	mesh_instance.scale = Vector3(0.25, 1.0, 0.25)

	var tween: Tween = mesh_instance.create_tween().set_parallel(true)
	tween.tween_property(mesh_instance, "scale", Vector3(1.15, 1.0, 1.15), duration * 0.42).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tween.tween_property(mat, "albedo_color:a", 0.0, duration).set_delay(duration * 0.14)
	tween.chain().tween_callback(mesh_instance.queue_free)


static func spawn_beam(parent: Node, from_pos: Vector3, to_pos: Vector3, width: float, color: Color, duration: float = 0.28) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	_relay(parent, &"spawn_beam", [from_pos, to_pos, width, color, duration])
	var diff: Vector3 = to_pos - from_pos
	var length: float = diff.length()
	if length < 0.05:
		return
	var mesh_instance := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(width, width * 0.4, length)
	var mat := _make_additive_material(color, 0.85)
	box.material = mat
	mesh_instance.mesh = box
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mesh_instance)
	mesh_instance.global_position = (from_pos + to_pos) * 0.5 + Vector3.UP * 0.75
	mesh_instance.look_at(to_pos + Vector3.UP * 0.75, Vector3.UP)

	var tween: Tween = mesh_instance.create_tween().set_parallel(true)
	tween.tween_property(mesh_instance, "scale:x", 0.1, duration)
	tween.tween_property(mat, "albedo_color:a", 0.0, duration)
	tween.chain().tween_callback(mesh_instance.queue_free)


## Yakın dövüş izi: hedefe doğru süpüren, beyaz çekirdekli hilal. pos ayak noktasıdır.
## combo_step: 0 sağdan sola eğik, 1 soldan sağa yatay, 2 yukarıdan aşağı ağır.
static func spawn_slash_arc(parent: Node, pos: Vector3, direction: Vector3, combo_step: int, color: Color, radius: float = 1.9, duration: float = 0.18) -> void:
	direction.y = 0.0
	if parent == null or not is_instance_valid(parent) or direction.length_squared() < 0.0001:
		return
	_relay(parent, &"spawn_slash_arc", [pos, direction, combo_step, color, radius, duration])
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = pos + Vector3.UP * 1.15
	root.look_at(root.global_position + direction, Vector3.UP)
	# Eğim: +Z çevresinde dönünce sağ taraf yükselir.
	root.rotate_object_local(Vector3.BACK, deg_to_rad([14.0, -10.0, 78.0][clampi(combo_step, 0, 2)]))

	var arc := MeshInstance3D.new()
	arc.mesh = _make_crescent_mesh(radius, color, 0.62 if combo_step == 2 else 0.46)
	var glow := _make_additive_material(Color.WHITE, 0.55)
	glow.vertex_color_use_as_albedo = true
	# Altta renkli katman: sadece ışık ekleyen iz açık zeminde (kum) beyaza karışıp kaybolur.
	var body := _make_additive_material(color, 1.0)
	body.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	body.vertex_color_use_as_albedo = true
	body.next_pass = glow
	arc.material_override = body
	arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(arc)
	# Hilal sağdan sola çizilir, ikinci adımda aynalanır.
	var side: float = -1.0 if combo_step == 1 else 1.0
	arc.scale = Vector3(side, 1.0, 1.0) * 0.82
	arc.rotation.y = -side * deg_to_rad(70.0)

	var tween: Tween = root.create_tween().set_parallel(true)
	tween.tween_property(arc, "rotation:y", side * deg_to_rad(20.0), duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(arc, "scale", Vector3(side, 1.0, 1.0) * 1.05, duration).set_ease(Tween.EASE_OUT)
	for mat: StandardMaterial3D in [body, glow]:
		tween.tween_property(mat, "albedo_color:a", 0.0, duration * 0.55).set_delay(duration * 0.45)
	tween.chain().tween_callback(root.queue_free)


## Yatay düzlemde -Z'ye bakan hilal: uçları ince, önü (+açı) parlak, kuyruğu saydam.
## İç kenarı biraz yukarıdadır, kamera yandan bakınca çizgiye dönüşmesin.
static func _make_crescent_mesh(radius: float, color: Color, thickness: float) -> ArrayMesh:
	const SEGMENTS: int = 20
	const ARC: float = deg_to_rad(125.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var core: Color = color.lerp(Color.WHITE, 0.8)
	# Şerit sınırları (0 iç, 1 dış) ve renkleri: içte sönük, dış kenara yakın beyaz çekirdek.
	var bands: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.72, 1.0), Vector2(1.0, 0.35)]
	for i: int in SEGMENTS:
		for band: int in 2:
			var corners: Array[Array] = []
			for offset: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var t: float = float(i + offset.x) / float(SEGMENTS)
				var edge: Vector2 = bands[band + offset.y]
				var width: float = thickness * sin(PI * pow(t, 0.7))
				var angle: float = (t - 0.5) * ARC
				var distance: float = radius - width * (1.0 - edge.x)
				var tint: Color = color.lerp(core, edge.y)
				tint.a = edge.y * smoothstep(0.0, 0.6, t)
				var point: Vector3 = Vector3(-sin(angle), 0.0, -cos(angle)) * distance
				point.y = width * (1.0 - edge.x) * 0.6
				corners.append([point, tint])
			for index: int in [0, 1, 2, 0, 2, 3]:
				st.set_color(corners[index][1])
				st.add_vertex(corners[index][0])
	return st.commit()


## Yüzen yazıların grubu (sinematik başlarken ekrandakiler gizlenir).
const FLOATING_TEXT_GROUP: StringName = &"floating_texts"
## Sinematikte yeni yüzen yazı (hasar, altın, XP) çıkmaz (CinematicDirector). Normalde kapalı.
static var is_text_suppressed: bool = false


## sfx_id doluysa yazıyla aynı anda o ses de çalar (ör. ıska), yazı görünen her bilgisayarda.
static func spawn_floating_text(parent: Node, pos: Vector3, text: String, color: Color, big: bool = false, sfx_id: String = "") -> void:
	if parent == null or not is_instance_valid(parent):
		return
	_relay(parent, &"spawn_floating_text", [pos, text, color, big, sfx_id])
	if is_text_suppressed:
		return
	if not sfx_id.is_empty():
		AudioManager.play_combat(sfx_id, pos, 0.0)
	var label := Label3D.new()
	label.add_to_group(FLOATING_TEXT_GROUP)
	label.text = text
	label.modulate = color
	label.outline_modulate = Color(0.04, 0.04, 0.07, 0.96)
	label.outline_size = 11
	label.font_size = 44 if big else 30
	label.pixel_size = 0.0115 if big else 0.009
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	parent.add_child(label)
	var jitter := Vector3(randf_range(-0.35, 0.35), 2.15, randf_range(-0.35, 0.35))
	label.global_position = pos + jitter

	var duration: float = 0.85 if big else 0.65
	var tween: Tween = label.create_tween().set_parallel(true)
	tween.tween_property(label, "global_position:y", label.global_position.y + (1.35 if big else 0.95), duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, duration * 0.55).set_delay(duration * 0.45)
	tween.chain().tween_callback(label.queue_free)


## Ping (Alt + sol tık): yerde genişleyen iki halka, dikey ışık ve atanın adı.
## Ağ notu: _relay ile gönderilmez, Player._show_ping zaten her bilgisayarda çalışır.
static func spawn_ping(parent: Node, pos: Vector3, color: Color, hero_name: String) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = pos + Vector3.UP * 0.12
	var tween: Tween = root.create_tween().set_parallel(true)

	var ring_time: float = PING_DURATION * 0.65
	for i: int in 2:
		var torus := TorusMesh.new()
		torus.inner_radius = 1.5
		torus.outer_radius = 1.75
		var delay: float = float(i) * (PING_DURATION - ring_time)
		var ring: MeshInstance3D = _add_ping_mesh(root, torus, color)
		ring.scale = Vector3.ONE * 0.01
		tween.tween_property(ring, "scale", Vector3.ONE, ring_time).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(torus.material, "albedo_color:a", 0.0, ring_time).set_delay(delay)

	var pillar := CylinderMesh.new()
	pillar.top_radius = 0.05
	pillar.bottom_radius = 0.16
	pillar.height = 2.6
	_add_ping_mesh(root, pillar, color).position.y = pillar.height * 0.5
	tween.tween_property(pillar.material, "albedo_color:a", 0.0, PING_DURATION).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)

	var label := Label3D.new()
	label.text = "! %s" % hero_name
	label.modulate = color.lerp(Color.WHITE, 0.25)
	label.outline_modulate = Color(0.04, 0.04, 0.07, 0.96)
	label.outline_size = 12
	label.font_size = 48
	label.pixel_size = 0.0115
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position.y = 3.0
	root.add_child(label)
	for property: String in ["modulate:a", "outline_modulate:a"]:
		tween.tween_property(label, property, 0.0, PING_DURATION * 0.3).set_delay(PING_DURATION * 0.7)
	tween.chain().tween_callback(root.queue_free)


## Pingin parçası: engebeli zeminin altında kalsa da görünür.
static func _add_ping_mesh(root: Node3D, mesh: PrimitiveMesh, color: Color) -> MeshInstance3D:
	var material := _make_additive_material(color, 0.95)
	material.no_depth_test = true
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(instance)
	return instance


static func _make_additive_material(color: Color, alpha: float = 0.85) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(color.r, color.g, color.b, alpha)
	return mat
