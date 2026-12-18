class_name Faction
extends RefCounted
## Taraf (fraksiyon) sistemi (issue #77). Kaynak: docs/harita/bridge_01-buyuk-harita-eskizi.md bölüm 5.
##
## | Taraf                     | Kime saldırır                          |
## |---------------------------|----------------------------------------|
## | Oyuncular (+ siviller)    | Goblinler, güneş yaratıkları           |
## | Goblinler                 | Oyuncular, siviller, güneş yaratıkları |
## | Güneş yaratıkları         | Herkes (goblinler dahil)               |
##
## Oyuncular ("players" grubu) ve siviller ("civilians" grubu) her zaman PLAYERS tarafındadır.
## Düşmanın tarafı Enemy.faction'dadır (EnemyArchetype'tan gelir). Bugünkü bütün düşmanlar
## güneş yaratığıdır, böylece Arena'da düşmanlar eskisi gibi birbirine saldırmaz.
##
## Ağ notu: sadece kural tablosu, ağdan bir şey göndermez. Hedef seçimi sunucuda yapılır.

enum Id { PLAYERS, GOBLINS, SUN_CREATURES }

## Taraf -> düşman saydığı taraflar.
const HOSTILE_TO: Dictionary = {
	Id.PLAYERS: [Id.GOBLINS, Id.SUN_CREATURES],
	Id.GOBLINS: [Id.PLAYERS, Id.SUN_CREATURES],
	Id.SUN_CREATURES: [Id.PLAYERS, Id.GOBLINS],
}


## a tarafı b tarafına saldırır mı?
static func is_hostile(a: Id, b: Id) -> bool:
	var list: Array = HOSTILE_TO.get(a, [])
	return list.has(b)


## Düğümün tarafı. Taraf yoksa (ör. eğitim kuklası dışı bir obje) -1.
static func of(node: Node) -> int:
	if node == null:
		return -1
	if node.is_in_group("players") or node.is_in_group("civilians"):
		return Id.PLAYERS
	var value: Variant = node.get("faction")
	if value is int:
		return value
	return -1
