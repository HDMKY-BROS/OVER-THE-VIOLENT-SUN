class_name ChargePath
extends RefCounted
## Düz hücumun gidebileceği yol. Vaelor (issue #159) ve Goblin Hücumcu (issue #160) kullanır.
##
## Ağ notu: sadece sunucuda çağrılır.

## Yol bu aralıkla yoklanır; yürünebilir yerden bu kadar sapınca orada biter.
const STEP: float = 0.5
const TOLERANCE: float = 0.3


## Duvara, boşluğa ya da harita kenarına gelmeden varılan en uzak nokta.
static func find_end(nav_map: RID, origin: Vector3, direction: Vector3, length: float) -> Vector3:
	var end: Vector3 = origin
	for i: int in range(1, floori(length / STEP) + 1):
		var wanted: Vector3 = origin + direction * STEP * float(i)
		wanted.y = end.y
		var point: Vector3 = HordeSpawner.get_ground_point(nav_map, wanted)
		if Vector3(wanted.x - point.x, 0.0, wanted.z - point.z).length() > TOLERANCE:
			break
		end = Vector3(wanted.x, point.y, wanted.z)
	return end
