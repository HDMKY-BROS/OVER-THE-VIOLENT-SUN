class_name PlayerRaycast
extends RefCounted
## Farenin altındaki nesneyi ve yürünebilir zemini bulan yardımcılar. Durum tutmaz.
##
## Ağ notu: yerel girdidir, her oyuncunun kendi bilgisayarında çalışır. Sonucu sunucu yine kendisi doğrular.

const RAY_LENGTH: float = 1000.0
## Sağ tık bir engele denk gelirse ışın en fazla kaç engelin içinden geçirilir (issue #64).
const WALK_THROUGH_MAX_STEPS: int = 4
## Navmesh yolu tıklanan noktaya bu kadar yaklaşamıyorsa oraya yürünemez (kaya/uçurum tepesi).
const WALK_THROUGH_REACH: float = 1.0


## Farenin altındaki ilk nesne. Bulduğunun düşman olup olmadığını imlece de haber verir.
static func get_click_hit(player: Player, screen_position: Vector2) -> Dictionary:
	var camera: Camera3D = player.get_viewport().get_camera_3d()
	if camera == null:
		return {}

	var from: Vector3 = camera.project_ray_origin(screen_position)
	var to: Vector3 = from + camera.project_ray_normal(screen_position) * RAY_LENGTH
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [player.get_rid()]

	var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(query)
	var enemy := hit.get("collider") as Enemy
	CursorManager.set_enemy_hovered(enemy != null and not enemy.health.is_dead())
	if enemy != null:
		enemy.show_name_tag()  # Karakter kâğıdı olmayan düşmanda bir şey yapmaz (issue #168).
	return hit


## Yerelde çalışır (sadece girdi, sonucu sunucu yine kendisi doğrular). Tıklama bir kaya,
## ağaç ya da uçurumun yüzüne/tepesine denk geldiyse ışını o engelin içinden devam ettirip
## arkasındaki yürünebilir zemini bulur (issue #64). Bulamazsa ilk noktayı aynen döndürür.
static func resolve_walkable_hit(player: Player, hit: Dictionary, screen_position: Vector2) -> Dictionary:
	if is_walkable_hit(player, hit):
		return hit
	var camera: Camera3D = player.get_viewport().get_camera_3d()
	if camera == null:
		return hit
	var from: Vector3 = camera.project_ray_origin(screen_position)
	var to: Vector3 = from + camera.project_ray_normal(screen_position) * RAY_LENGTH
	var exclude: Array[RID] = [player.get_rid(), hit["rid"]]
	for i: int in WALK_THROUGH_MAX_STEPS:
		var query := PhysicsRayQueryParameters3D.create(from, to)
		query.exclude = exclude
		var next: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(query)
		if next.is_empty():
			break
		if is_walkable_hit(player, next):
			return next
		exclude.append(next["rid"])
	return hit


## Zemine benzer mi: yukarı bakan, bir ScatterLayer (ağaç/kaya) çarpışması olmayan ve
## kahramanın navmesh üzerinden yürüyerek varabildiği yüzey.
static func is_walkable_hit(player: Player, hit: Dictionary) -> bool:
	var body := hit["collider"] as Node
	if body is CharacterBody3D or (body != null and body.get_parent() is ScatterLayer):
		return false
	if (hit["normal"] as Vector3).y < 0.7:
		return false
	var pos: Vector3 = hit["position"]
	var w3d: World3D = player.get_world_3d()
	if w3d == null or not w3d.navigation_map.is_valid() or NavigationServer3D.map_get_iteration_id(w3d.navigation_map) == 0:
		return true
	var path: PackedVector3Array = NavigationServer3D.map_get_path(w3d.navigation_map, player.global_position, pos, true)
	if path.is_empty():
		return true
	return path[path.size() - 1].distance_to(pos) <= WALK_THROUGH_REACH


static func get_mouse_ground_point(player: Player, screen_pos: Vector2 = Vector2(-1.0, -1.0)) -> Vector3:
	var viewport: Viewport = player.get_viewport()
	if viewport == null:
		return player.global_position + Vector3.FORWARD * 4.0
	var camera: Camera3D = viewport.get_camera_3d()
	if camera == null:
		return player.global_position + Vector3.FORWARD * 4.0
	var pos: Vector2 = viewport.get_mouse_position() if screen_pos.x < 0.0 else screen_pos
	var from: Vector3 = camera.project_ray_origin(pos)
	var dir: Vector3 = camera.project_ray_normal(pos)
	var plane := Plane(Vector3.UP, player.global_position.y)
	var hit: Variant = plane.intersects_ray(from, dir)
	if hit != null:
		return hit as Vector3
	return player.global_position + Vector3.FORWARD * 4.0
