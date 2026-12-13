class_name LootItem
extends RefCounted
## Diablo tarzı nadirlik ve stat sistemine sahip ekipman eşyası.

enum Rarity {
	COMMON,
	MAGIC,
	RARE,
	LEGENDARY,
}

enum SlotType {
	WEAPON,
	ARMOR,
	RELIC,
}

var item_name: String = ""
var rarity: Rarity = Rarity.COMMON
var slot: SlotType = SlotType.WEAPON
var bonus_damage: int = 0
var bonus_health: int = 0
var bonus_armor: float = 0.0
var bonus_speed: float = 0.0


func get_power_score() -> float:
	return float(bonus_damage) * 2.5 + float(bonus_health) * 0.3 + bonus_armor * 4.0 + bonus_speed * 25.0


func get_sell_value() -> int:
	var base: int = 20
	match rarity:
		Rarity.MAGIC:
			base = 45
		Rarity.RARE:
			base = 95
		Rarity.LEGENDARY:
			base = 220
	return base + roundi(get_power_score() * 0.25)


func get_rarity_color() -> Color:
	match rarity:
		Rarity.MAGIC:
			return Color(0.42, 0.72, 1.0)
		Rarity.RARE:
			return Color(1.0, 0.85, 0.25)
		Rarity.LEGENDARY:
			return Color(1.0, 0.48, 0.12)
	return Color(0.88, 0.88, 0.90)


func get_rarity_label() -> String:
	match rarity:
		Rarity.MAGIC:
			return "Büyülü"
		Rarity.RARE:
			return "Nadir"
		Rarity.LEGENDARY:
			return "Efsanevi"
	return "Sıradan"


func get_slot_label() -> String:
	match slot:
		SlotType.WEAPON:
			return "Silah"
		SlotType.ARMOR:
			return "Zırh"
		SlotType.RELIC:
			return "Tılsım"
	return "Eşya"


func get_stats_summary() -> String:
	var parts: Array[String] = []
	if bonus_damage > 0:
		parts.append("+%d Hasar" % bonus_damage)
	if bonus_health > 0:
		parts.append("+%d Can" % bonus_health)
	if bonus_armor > 0.0:
		parts.append("+%.0f Zırh" % bonus_armor)
	if bonus_speed > 0.0:
		parts.append("+%.1f Hız" % bonus_speed)
	return ", ".join(parts)


static func roll_item(tier: int = 1, forced_rarity: int = -1) -> LootItem:
	var item := LootItem.new()
	var r: Rarity
	if forced_rarity >= 0:
		r = forced_rarity as Rarity
	else:
		var roll: float = randf()
		if roll < 0.08:
			r = Rarity.LEGENDARY
		elif roll < 0.34:
			r = Rarity.RARE
		elif roll < 0.72:
			r = Rarity.MAGIC
		else:
			r = Rarity.COMMON

	item.rarity = r
	var slot_roll: int = randi() % 3
	item.slot = slot_roll as SlotType

	var mult: float = 1.0 + float(maxi(tier - 1, 0)) * 0.28
	match r:
		Rarity.COMMON:
			mult *= 1.0
		Rarity.MAGIC:
			mult *= 1.5
		Rarity.RARE:
			mult *= 2.15
		Rarity.LEGENDARY:
			mult *= 3.1

	match item.slot:
		SlotType.WEAPON:
			item.bonus_damage = roundi(7.0 * mult)
			if r >= Rarity.RARE:
				item.bonus_health = roundi(35.0 * mult)
			if r == Rarity.LEGENDARY:
				item.bonus_speed = 0.4
		SlotType.ARMOR:
			item.bonus_health = roundi(55.0 * mult)
			item.bonus_armor = snappedf(2.5 * mult, 1.0)
			if r == Rarity.LEGENDARY:
				item.bonus_damage = roundi(6.0 * mult)
		SlotType.RELIC:
			item.bonus_damage = roundi(4.0 * mult)
			item.bonus_health = roundi(40.0 * mult)
			item.bonus_speed = 0.25 if r >= Rarity.MAGIC else 0.1
			if r >= Rarity.RARE:
				item.bonus_armor = snappedf(1.5 * mult, 1.0)

	item.item_name = _pick_name(item.slot, item.rarity)
	return item


static func _pick_name(p_slot: SlotType, p_rarity: Rarity) -> String:
	if p_rarity == Rarity.LEGENDARY:
		match p_slot:
			SlotType.WEAPON:
				return ["Güneş Kıran", "Kül Lordunun Kılıcı", "Kara Kırağı Mızrağı"][randi() % 3]
			SlotType.ARMOR:
				return ["Şiddetli Güneşin Zırhı", "Katedral Muhafızı Zırhı", "Karanlık Aegis"][randi() % 3]
			SlotType.RELIC:
				return ["Malakor'un Kalbi", "Kara Ayaz Yüzüğü", "Sönmeyen Köz Tılsımı"][randi() % 3]

	var prefixes: Array[String]
	match p_rarity:
		Rarity.COMMON:
			prefixes = ["Paslı", "Yıpranmış", "Eski", "Küllü"]
		Rarity.MAGIC:
			prefixes = ["Ayazlı", "Alevli", "Karanlık", "Rünlü"]
		_:
			prefixes = ["Lanetli", "Kanlı", "Güneş Dövmesi", "Katedral"]

	var bases: Array[String]
	match p_slot:
		SlotType.WEAPON:
			bases = ["Kılıç", "Bıçak", "Asa", "Yay"]
		SlotType.ARMOR:
			bases = ["Zırh", "Pelerin", "Kalkan", "Cübbe"]
		_:
			bases = ["Yüzük", "Tılsım", "Mühür", "Muska"]

	return "%s %s" % [prefixes[randi() % prefixes.size()], bases[randi() % bases.size()]]
