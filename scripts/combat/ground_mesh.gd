class_name GroundMesh
extends RefCounted
## Zemini izleyen düz yüzey (rampa, basamak): yerdeki işaretler (Telegraph) ve zehirli birikinti (PoisonPuddle)
## kullanır. Her bilgisayarda aynı haritadan çıkar, sadece görüntüdür.

## Yüzeyin köşe aralığı (m): rampada ve basamakta zemini bu sıklıkla izler.
const GRID_STEP: float = 0.5
## Zemin, yürünebilir yüzeyin bu kadar üstünden ve altından aranır.
const GROUND_SEARCH: float = 0.9


## surface: yüzeyin takılacağı düğüm, yeri ve yönü ayarlanmış olmalı. size: metre. base_height: sahibinin yüksekliği.
static func build(surface: Node3D, size: Vector2, base_height: float) -> ArrayMesh:
	var cells := Vector2i(ceili(size.x / GRID_STEP), ceili(size.y / GRID_STEP))
	var space: PhysicsDirectSpaceState3D = surface.get_world_3d().direct_space_state
	var nav_map: RID = surface.get_world_3d().navigation_map
	var bodies: Array[RID] = []
	for group: StringName in [&"players", &"enemies", &"civilians"]:
		for node: Node in surface.get_tree().get_nodes_in_group(group):
			if node is CollisionObject3D:
				bodies.append((node as CollisionObject3D).get_rid())
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	for row: int in cells.y + 1:
		for column: int in cells.x + 1:
			var local := Vector3(size.x * (float(column) / float(cells.x) - 0.5), 0.0, size.y * (float(row) / float(cells.y) - 0.5))
			var point: Vector3 = surface.global_transform * local
			local.y = _get_ground_height(point, space, nav_map, bodies) - base_height
			vertices.append(local)
			if row < cells.y and column < cells.x:
				var i: int = vertices.size() - 1
				var below: int = i + cells.x + 1
				indices.append_array([i, i + 1, below, i + 1, below + 1, below])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Navmesh yaklaşık yüksekliği verir (duvarın içinde en yakın yürünebilir yeri), ışın tam zemini bulur.
static func _get_ground_height(point: Vector3, space: PhysicsDirectSpaceState3D, nav_map: RID, bodies: Array[RID]) -> float:
	var ground: Vector3 = HordeSpawner.get_ground_point(nav_map, point)
	var from := Vector3(point.x, ground.y + GROUND_SEARCH, point.z)
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * GROUND_SEARCH * 2.0)
	query.exclude = bodies
	var hit: Dictionary = space.intersect_ray(query)
	return (hit["position"] as Vector3).y if not hit.is_empty() else ground.y
