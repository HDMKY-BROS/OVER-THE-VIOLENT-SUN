class_name HordeWave
extends Resource
## Hazır dalga (issue #86). Kod açmadan yeni dalga eklemek için scripts/enemies/waves/data/ altına yeni
## bir .tres koy: FileSystem'de var olan birine sağ tık > Duplicate, sonra Inspector'dan değiştir.
## F2 > Horde listesi klasörü kendisi okur, sıra dosya adına göredir.

## Goblinlerin birlikte davranışı (issue #147). NONE: herkes kendi kuralıyla, ek bir şey yok.
## CHAOTIC: herkes kendi başına, hedefini sık değiştirir. COORDINATED: Şef ve Gazi'lerin çevresinde takımlar
## (Squad), takıma giremeyen kaotiktir.
enum Style { NONE, CHAOTIC, COORDINATED }

const STYLE_NAMES: PackedStringArray = ["Yok", "Kaotik", "Koordineli"]
const FOLDER: String = "res://scripts/enemies/waves/data/"

@export var display_name: String = "Dalga"
@export_multiline var description: String = ""
## Dalganın bütün düşmanları bu süreye yayılarak doğar. Kısaysa hepsi tek kümede gelir ve alan
## yetenekleri dalgayı bir anda siler.
@export_range(0.5, 60.0, 0.5, "suffix:s") var spawn_seconds: float = 1.0
## Dalga tarzı. F2 > Horde'dan geçici olarak değiştirilebilir.
@export var style: Style = Style.NONE
@export var entries: Array[HordeWaveEntry] = []


static func load_all() -> Array[HordeWave]:
	var result: Array[HordeWave] = []
	for resource: Resource in StatRules.load_folder(FOLDER):
		if resource is HordeWave:
			result.append(resource as HordeWave)
	return result


## count düşmanlık karışık liste. Sabit sayılı satırlar sona eklenir (boss en son gelsin) ve sayıya dahildir;
## count onlardan küçükse yine hepsi gelir.
func build_list(count: int) -> Array[HordeWaveEntry]:
	var fixed: Array[HordeWaveEntry] = []
	var total_weight: float = 0.0
	for entry: HordeWaveEntry in entries:
		if entry.fixed_count > 0:
			for i: int in entry.fixed_count:
				fixed.append(entry)
		else:
			total_weight += entry.weight
	var result: Array[HordeWaveEntry] = []
	var open_slots: int = maxi(count - fixed.size(), 0)
	if total_weight > 0.0:
		# Toplam pay yuvarlanır, böylece satırların toplamı tam open_slots eder.
		var weight_so_far: float = 0.0
		for entry: HordeWaveEntry in entries:
			if entry.fixed_count > 0:
				continue
			weight_so_far += entry.weight
			while result.size() < roundi(float(open_slots) * weight_so_far / total_weight):
				result.append(entry)
	result.shuffle()
	result.append_array(fixed)
	return result
