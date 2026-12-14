class_name CombatQuery
## Yetenekler ve mermiler için küçük arama yardımcıları.


## Merkeze yatay uzaklığı yarıçap içinde olan canlı düşmanları döndürür.
static func enemies_in_radius(tree: SceneTree, center: Vector3, radius: float) -> Array[Enemy]:
	var result: Array[Enemy] = []
	if tree == null:
		return result
	for node: Node in tree.root.find_children("*", "CharacterBody3D", true, false):
		var enemy := node as Enemy
		if enemy == null or enemy.health.is_dead() or enemy.is_queued_for_deletion():
			continue
		var offset: Vector3 = enemy.global_position - center
		offset.y = 0.0
		if offset.length() <= radius:
			result.append(enemy)
	return result


## Y'si sıfırlanmış ve normalize edilmiş yön. Boşsa yedek yönü döndürür.
static func flat_direction(from: Vector3, to: Vector3, fallback: Vector3 = Vector3.FORWARD) -> Vector3:
	var direction: Vector3 = to - from
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		return fallback
	return direction.normalized()
