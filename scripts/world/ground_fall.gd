class_name GroundFall
extends RefCounted
## Havada kalan karakteri altındaki zemine indirir. Kahraman ve düşman yatay yürür (yerçekimi yok);
## rampa kenarından taşan ya da boşluğun üstünde duran karakter aşağıdaki yol noktasına ulaşamıyordu.
## Sadece sunucuda çağrılır, konum istemcilere her zamanki yolla gider.

## Düşme hızı (m/sn).
const FALL_SPEED: float = 8.0
## Altında bu mesafe içinde zemin yoksa karakter düşmez, olduğu yükseklikte kalır (m).
## combat_test_01'in en yüksek yeri (4 m) ve hendeği (3 m) buna sığar; uçurumun dibi sığmaz.
const MAX_DROP: float = 4.5
## Yere basan karakter bu boşlukta düşmüş sayılmaz: eğimde ayak ucu zeminden biraz yukarıda durur (m).
const FLOOR_GAP: float = 0.5
const MIN_GAP: float = 0.05
const RAY_UP: float = 0.5
## Işın bu kadar karakterin içinden geçip altlarındaki zemine bakabilir.
const MAX_SKIPPED: int = 6


## Sunucuda, fizik adımında çalışır. Gövdeyi bir adım aşağı indirir; yatay hıza dokunmaz.
static func settle(body: CharacterBody3D, delta: float) -> void:
	var gap: float = get_gap(body)
	if gap <= MIN_GAP or (body.is_on_floor() and gap <= FLOOR_GAP):
		return
	var kept: Vector3 = body.velocity
	body.velocity = Vector3.DOWN * minf(FALL_SPEED, gap / delta)
	body.move_and_slide()
	body.velocity = kept


## Ayağın altındaki zemine uzaklık (m). Zemin bulunamazsa 0. Başka karakterler zemin sayılmaz.
static func get_gap(body: CharacterBody3D) -> float:
	var from: Vector3 = body.global_position
	var query := PhysicsRayQueryParameters3D.create(from + Vector3.UP * RAY_UP, from + Vector3.DOWN * MAX_DROP, body.collision_mask)
	var skipped: Array[RID] = [body.get_rid()]
	var space: PhysicsDirectSpaceState3D = body.get_world_3d().direct_space_state
	for i: int in MAX_SKIPPED:
		query.exclude = skipped
		var hit: Dictionary = space.intersect_ray(query)
		if hit.is_empty():
			return 0.0
		if not hit["collider"] is CharacterBody3D:
			return maxf(from.y - (hit["position"] as Vector3).y, 0.0)
		skipped.append(hit["rid"])
	return 0.0
