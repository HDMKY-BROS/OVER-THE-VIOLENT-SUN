class_name ThreatBudget
extends Resource
## Hayatta kalmanın "Tehdit bütçesi" modu (issue #147). Her dalganın bir bütçesi vardır, düşmanlar karakter
## kâğıdındaki tehdit puanıyla satın alınır. Zorluk sadece sayıdan ve karışımdan gelir: düşmanın canı, hasarı ve
## seviyesi dalgayla da kişi sayısıyla da değişmez. Sayılar scripts/enemies/waves/data/threat_budget.tres'tedir.
##
## Şef ya da Gazi'li dalga koordineli gelir (takımlar), diğerleri kaotik (HordeWave.Style).
##
## Aynı dalga ve kişi sayısı hep aynı listeyi verir, sadece doğma sırası rastgeledir.
## Mola, iyileşme ve takılan düşman süreleri iki modda da SurvivalCurve'den gelir.
##
## Ağ notu: sadece sunucu okur, istemciye sonucu SurvivalRun gönderir.

const PATH: String = "res://scripts/enemies/waves/data/threat_budget.tres"


## Karışık sırayla doğan dalga. Şef'ler dalganın ilk üçte birinde gelmez (yeterince başka düşman varsa).
class MixedWave:
	extends HordeWave
	var late_ids: PackedStringArray = []

	## Sayılar satırlarda sabittir, count kullanılmaz.
	func build_list(_count: int) -> Array[HordeWaveEntry]:
		var result: Array[HordeWaveEntry] = []
		var late: Array[HordeWaveEntry] = []
		for entry: HordeWaveEntry in entries:
			for i: int in entry.fixed_count:
				(late if entry.archetype_id in late_ids else result).append(entry)
		result.shuffle()
		var first_index: int = ceili(float(result.size() + late.size()) / 3.0)
		for entry: HordeWaveEntry in late:
			result.insert(randi_range(mini(first_index, result.size()), result.size()), entry)
		return result


@export_group("Bütçe")
## 1. dalganın tek kahramanlık bütçesi.
@export_range(1, 500) var start_budget: float = 8.0
## Her dalgada bir öncekine göre artış (0.15 = %15).
@export_range(0.0, 1.0, 0.005) var growth: float = 0.15
## İlk oyuncudan sonraki her oyuncu ve bot için artış (1.0 = %100: 3 kişiye 3 kat bütçe).
@export_range(0.0, 3.0, 0.05) var per_player: float = 1.0
## Bütçenin en fazla bu kadarı tek bir düşmana gidebilir.
@export_range(0.05, 1.0, 0.01) var max_single_share: float = 0.6

@export_group("Dalga")
## Bir dalgadaki en fazla düşman. Dolunca kalan bütçeyle ucuz düşmanların yerine pahalıları gelir.
@export_range(1, 100) var max_enemies: int = 40
## Art arda doğan iki düşmanın arası.
@export_range(0.02, 5.0, 0.01, "suffix:s") var spawn_interval: float = 0.3
## Düşmanlar kaç yönden gelir.
@export_range(1, 4) var direction_count: int = 2
@export var entries: Array[ThreatBudgetEntry] = []

@export_group("Etki verenler (issue #160)")
## Zehirci gibi etki veren düşmanların (MinionSheet.gives_effects) hepsi birlikte bütçenin en fazla bu kadarı.
@export_range(0.0, 1.0, 0.01) var max_effect_share: float = 0.25
## Her bu kadar dalgada bir, etki veren hiç gelmez (3: 3., 6., 9... dalga). 0: ara yok.
@export_range(0, 20) var effect_rest_every: int = 3

@export_group("XP")
## Öldürme XP'sinin (StatRules.kill_xp) çarpanı. Sonuç ayrıca partinin bütçe çarpanına bölünür.
@export_range(0.1, 10.0, 0.1) var xp_multiplier: float = 2.5


## Kişi sayısının bütçeye çarpanı.
func get_party_multiplier(players: int) -> float:
	return 1.0 + per_player * float(maxi(players, 1) - 1)


func get_budget(number: int, players: int) -> int:
	return roundi(start_budget * pow(1.0 + growth, number - 1) * get_party_multiplier(players))


## Verilen dalga (1'den başlar), eski eğridekiyle aynı biçimde. players: botlar dahil parti.
## sheets: tip -> karakter kâğıdı (HordeDirector.minion_sheets). Kâğıdı olmayan satır atlanır.
func get_wave(number: int, players: int, sheets: Dictionary[String, MinionSheet]) -> SurvivalWave:
	var budget: int = get_budget(number, players)
	# Etki verenler önce ve ayrı alınır: artan bütçe onların sayısını artırmasın.
	var givers: Dictionary[String, int] = _buy_effect_givers(number, budget, sheets)
	var giver_cost: int = 0
	var giver_count: int = 0
	for archetype_id: String in givers:
		giver_cost += givers[archetype_id] * sheets[archetype_id].threat_points
		giver_count += givers[archetype_id]
	var separate: Array[ThreatBudgetEntry] = _get_separate_rows(number, budget, sheets)
	var counts: Dictionary[String, int] = {}
	while true:
		var separate_cost: int = 0
		var separate_count: int = 0
		for row: ThreatBudgetEntry in separate:
			separate_count += _get_separate_count(row, budget, sheets)
			separate_cost += _get_separate_count(row, budget, sheets) * sheets[row.archetype_id].threat_points
		counts = _buy(number, budget - giver_cost - separate_cost, max_enemies - giver_count - separate_count, sheets)
		for row: ThreatBudgetEntry in separate:
			counts[row.archetype_id] = _get_separate_count(row, budget, sheets)
		# Yanında olması gereken düşman alınamadıysa o tip çıkarılır, bütçesi diğerlerine kalır.
		var lonely: Array[ThreatBudgetEntry] = separate.filter(func(row: ThreatBudgetEntry) -> bool:
			return not row.needs_any.is_empty() and not Array(row.needs_any).any(func(id: String) -> bool: return counts.get(id, 0) > 0))
		if lonely.is_empty():
			break
		separate = separate.filter(func(row: ThreatBudgetEntry) -> bool: return row not in lonely)
	counts.merge(givers)
	var result := SurvivalWave.new()
	var wave := MixedWave.new()
	var spent: int = 0
	var total: int = 0
	wave.style = HordeWave.Style.CHAOTIC
	# Pahalıdan ucuza, sonda ayrı alınanlar ve etki verenler: ad, dalganın en güçlü düşmanından gelir.
	for archetype_id: String in counts:
		if counts[archetype_id] <= 0:
			continue
		var sheet: MinionSheet = sheets[archetype_id]
		var entry := HordeWaveEntry.new()
		entry.archetype_id = archetype_id
		entry.fixed_count = counts[archetype_id]
		wave.entries.append(entry)
		if sheet.is_chief:
			wave.late_ids.append(archetype_id)
		if sheet.can_lead:
			wave.style = HordeWave.Style.COORDINATED
		if total == 0:
			wave.display_name = sheet.display_name
		if not sheet.arrival_name.is_empty():
			result.arrival_names.append(sheet.arrival_name)
		spent += entry.fixed_count * sheet.threat_points
		total += entry.fixed_count
		result.enemy_level = maxi(result.enemy_level, sheet.level)
	wave.spawn_seconds = spawn_interval * float(total)
	result.wave = wave
	result.number = number
	result.enemy_count = maxi(total, 1)
	result.max_alive = max_enemies
	result.direction_count = direction_count
	result.budget = budget
	result.budget_spent = spent
	result.kill_xp_multiplier = xp_multiplier / get_party_multiplier(players)
	return result


## Etki verenler, tip -> sayı. Dalganın sırası gelmediyse ya da bütçe birine yetmiyorsa boş.
func _buy_effect_givers(number: int, budget: int, sheets: Dictionary[String, MinionSheet]) -> Dictionary[String, int]:
	var counts: Dictionary[String, int] = {}
	if effect_rest_every > 0 and number % effect_rest_every == 0:
		return counts
	var left: float = max_effect_share * float(budget)
	for row: ThreatBudgetEntry in _get_giver_rows(number, sheets):
		var cost: int = maxi(sheets[row.archetype_id].threat_points, 1)
		var count: int = mini(floori(minf(row.budget_share * float(budget), left) / float(cost)), _get_limit(row))
		if count > 0:
			counts[row.archetype_id] = count
			left -= float(count * cost)
	return counts


## Bu dalgada gelebilen etki verenler, satın alma sırasıyla. Ortak sınır hepsine yetmez, bu yüzden sıra her
## etkili dalgada bir kayar. Yeni açılan tip ilk dalgasında tek başına gelir, oyuncu onu tanısın.
func _get_giver_rows(number: int, sheets: Dictionary[String, MinionSheet]) -> Array[ThreatBudgetEntry]:
	var rows: Array[ThreatBudgetEntry] = entries.filter(func(row: ThreatBudgetEntry) -> bool:
		return _is_effect_giver(row, sheets) and number >= row.unlock_wave)
	var debuts: Array[ThreatBudgetEntry] = rows.filter(func(row: ThreatBudgetEntry) -> bool: return row.unlock_wave == number)
	if not debuts.is_empty():
		return debuts
	if rows.is_empty():
		return rows
	var rests: int = floori(float(number) / float(effect_rest_every)) if effect_rest_every > 0 else 0
	var first: int = (number - rests) % rows.size()
	return rows.slice(first) + rows.slice(0, first)


## Ayrı satın alınan ve bu dalgada en az bir tane gelebilen satırlar.
func _get_separate_rows(number: int, budget: int, sheets: Dictionary[String, MinionSheet]) -> Array[ThreatBudgetEntry]:
	return entries.filter(func(row: ThreatBudgetEntry) -> bool:
		return row.is_separate and sheets.has(row.archetype_id) and number >= row.unlock_wave \
				and _get_separate_count(row, budget, sheets) > 0)


func _get_separate_count(row: ThreatBudgetEntry, budget: int, sheets: Dictionary[String, MinionSheet]) -> int:
	return mini(floori(row.budget_share * float(budget) / float(maxi(sheets[row.archetype_id].threat_points, 1))), _get_limit(row))


func _is_effect_giver(row: ThreatBudgetEntry, sheets: Dictionary[String, MinionSheet]) -> bool:
	return sheets.has(row.archetype_id) and sheets[row.archetype_id].gives_effects


## Etki verenler ve ayrı alınanlar dışındakiler, tip -> sayı, pahalıdan ucuza sıralı.
func _buy(number: int, budget: int, enemy_limit: int, sheets: Dictionary[String, MinionSheet]) -> Dictionary[String, int]:
	var rows: Array[ThreatBudgetEntry] = []
	for entry: ThreatBudgetEntry in entries:
		if not sheets.has(entry.archetype_id):
			push_warning("ThreatBudget: '%s' için karakter kâğıdı yok, atlandı." % entry.archetype_id)
		elif number >= entry.unlock_wave and not entry.is_separate and not _is_effect_giver(entry, sheets):
			rows.append(entry)
	var get_cost := func(row: ThreatBudgetEntry) -> int: return maxi(sheets[row.archetype_id].threat_points, 1)
	rows.sort_custom(func(a: ThreatBudgetEntry, b: ThreatBudgetEntry) -> bool: return get_cost.call(a) > get_cost.call(b))
	var counts: Dictionary[String, int] = {}
	if rows.is_empty():
		return counts
	var cheapest: ThreatBudgetEntry = rows.back()
	rows = rows.filter(func(row: ThreatBudgetEntry) -> bool:
		return row == cheapest or float(get_cost.call(row)) <= max_single_share * float(budget))

	# 1. Pahalıdan ucuza herkes payı kadar. En pahalısından, payı yetmese de, en az bir tane.
	var left: int = budget
	var reserved: int = floori(cheapest.budget_share * float(budget))
	var total: int = 0
	for row: ThreatBudgetEntry in rows:
		var cost: int = get_cost.call(row)
		var count: int = floori(float(left) / float(cost))
		if row != cheapest:
			var wanted: int = maxi(floori(row.budget_share * float(budget) / float(cost)), 1 if row == rows[0] else 0)
			count = mini(wanted, floori(float(maxi(left - reserved, 0)) / float(cost)))
		count = mini(count, _get_limit(row))
		counts[row.archetype_id] = count
		left -= count * cost
		total += count

	# 2. Sınır aşıldıysa en ucuzlardan çıkar.
	for i: int in range(rows.size() - 1, -1, -1):
		var removed: int = mini(maxi(total - enemy_limit, 0), counts[rows[i].archetype_id])
		counts[rows[i].archetype_id] -= removed
		left += removed * int(get_cost.call(rows[i]))
		total -= removed

	# 3. Kalan bütçe: ucuz düşmanın yerine bir üst tipler, bütçe ya da yer bitene kadar.
	while _upgrade_one(rows, counts, left, get_cost):
		left = budget
		for row: ThreatBudgetEntry in rows:
			left -= counts[row.archetype_id] * int(get_cost.call(row))
	return counts


## En ucuz düşmanlardan birini, yeri ve parası olan en yakın üst tiple değiştirir. Değişecek yoksa false.
func _upgrade_one(rows: Array[ThreatBudgetEntry], counts: Dictionary[String, int], left: int, get_cost: Callable) -> bool:
	for low: int in range(rows.size() - 1, 0, -1):
		if counts[rows[low].archetype_id] <= 0:
			continue
		for high: int in range(low - 1, -1, -1):
			var extra: int = get_cost.call(rows[high]) - get_cost.call(rows[low])
			if extra > 0 and extra <= left and counts[rows[high].archetype_id] < _get_limit(rows[high]):
				counts[rows[low].archetype_id] -= 1
				counts[rows[high].archetype_id] += 1
				return true
	return false


func _get_limit(row: ThreatBudgetEntry) -> int:
	return row.max_count if row.max_count > 0 else max_enemies
