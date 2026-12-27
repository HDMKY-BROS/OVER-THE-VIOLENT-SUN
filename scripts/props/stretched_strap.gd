class_name StretchedStrap
extends MeshInstance3D
## İki düğüm arasında gerili ince kayış ya da halat (issue #170). Uçlar oynadıkça uzar, kısalır.
## Uçlardan biri silinirse kendini de siler.
##
## Ağ notu: sadece görüntüdür, her bilgisayarda yerelde çalışır.

var from: Node3D
var to: Node3D
var radius: float = 0.015
var material: Material


func _ready() -> void:
	var tube := CylinderMesh.new()
	tube.top_radius = radius
	tube.bottom_radius = radius
	tube.height = 1.0
	tube.radial_segments = 5
	tube.rings = 1
	tube.material = material
	mesh = tube
	top_level = true


func _process(_delta: float) -> void:
	if not is_instance_valid(from) or not is_instance_valid(to):
		queue_free()
		return
	var along: Vector3 = to.global_position - from.global_position
	var side: Vector3 = along.cross(Vector3.UP if absf(along.normalized().y) < 0.95 else Vector3.RIGHT).normalized()
	global_transform = Transform3D(Basis(side, along, side.cross(along).normalized()), (from.global_position + to.global_position) * 0.5)
