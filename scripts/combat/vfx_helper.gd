class_name VfxHelper
extends RefCounted
## LoL tarzı katmanlı 3D efektler (toplamalı enerji halkası, kıvılcım parçacıkları,
## güneş sütunu, keskin ışın izi ve okunaklı yüzen hasar/durum yazıları).


static func spawn_ring(parent: Node, pos: Vector3, radius: float, color: Color, duration: float = 0.45) -> void:
	if parent == null or not is_instance_valid(parent):
		return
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


static func spawn_floating_text(parent: Node, pos: Vector3, text: String, color: Color, big: bool = false) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var label := Label3D.new()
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


static func _make_additive_material(color: Color, alpha: float = 0.85) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(color.r, color.g, color.b, alpha)
	return mat
