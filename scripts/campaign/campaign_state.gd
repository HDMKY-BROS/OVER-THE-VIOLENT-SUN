class_name CampaignState
extends RefCounted
## Bölüm I -> II -> III geçişinde kahraman, seviye, deneyim, altın, iksir,
## kuşanılan ekipmanlar, çanta ve demirci güçlendirmelerini taşır.

static var has_saved_hero: bool = false
static var hero_id: String = "barok"
static var level: int = 1
static var xp: int = 0
static var xp_to_next: int = 100
static var gold: int = 0
static var potions: int = 3
static var equipped_items: Dictionary = {}
static var backpack: Array[LootItem] = []
static var weapon_upgrade_level: int = 0
static var armor_upgrade_level: int = 0
static var skill_points: int = 0
static var talents: Dictionary = {"might": 0, "vitality": 0, "agility": 0, "wisdom": 0}
static var story_flags: Dictionary = {}
static var carried_kills: int = 0
static var carried_lore: int = 0


static func save_from_player(player: Player, total_kills: int = 0, lore_count: int = 0) -> void:
	if player == null or player.arpg_hero_data == null:
		return
	has_saved_hero = true
	hero_id = player.arpg_hero_data.id
	level = player.level
	xp = player.xp
	xp_to_next = player.xp_to_next
	gold = player.gold
	potions = player.potions
	equipped_items = player.equipped_items.duplicate()
	backpack = player.backpack.duplicate()
	weapon_upgrade_level = player.weapon_upgrade_level
	armor_upgrade_level = player.armor_upgrade_level
	skill_points = player.skill_points
	talents = player.talents.duplicate()
	carried_kills = total_kills
	carried_lore = lore_count


static func prepare_act2_starter(p_hero_id: String) -> void:
	has_saved_hero = true
	hero_id = p_hero_id
	level = 3
	xp = 0
	xp_to_next = 210
	gold = 220
	potions = 4
	weapon_upgrade_level = 0
	armor_upgrade_level = 0
	skill_points = 2
	talents = {"might": 0, "vitality": 0, "agility": 0, "wisdom": 0}
	carried_kills = 0
	carried_lore = 0
	equipped_items = {}
	backpack = []

	var w: LootItem = LootItem.roll_item(2, LootItem.Rarity.RARE)
	w.slot = LootItem.SlotType.WEAPON
	w.item_name = "Kül Sunağı Kılıcı"
	w.bonus_damage = maxi(w.bonus_damage, 12)
	equipped_items[LootItem.SlotType.WEAPON] = w

	var a: LootItem = LootItem.roll_item(2, LootItem.Rarity.MAGIC)
	a.slot = LootItem.SlotType.ARMOR
	a.item_name = "Gözcü Zırhı"
	a.bonus_health = maxi(a.bonus_health, 95)
	a.bonus_armor = maxf(a.bonus_armor, 3.0)
	equipped_items[LootItem.SlotType.ARMOR] = a


static func prepare_act3_starter(p_hero_id: String) -> void:
	has_saved_hero = true
	hero_id = p_hero_id
	level = 5
	xp = 0
	xp_to_next = 440
	gold = 360
	potions = 5
	weapon_upgrade_level = 1
	armor_upgrade_level = 1
	skill_points = 4
	talents = {"might": 0, "vitality": 0, "agility": 0, "wisdom": 0}
	carried_kills = 0
	carried_lore = 0
	equipped_items = {}
	backpack = []

	var w: LootItem = LootItem.roll_item(3, LootItem.Rarity.LEGENDARY)
	w.slot = LootItem.SlotType.WEAPON
	w.item_name = "Sisköy Ay Çeliği"
	w.bonus_damage = maxi(w.bonus_damage, 24)
	equipped_items[LootItem.SlotType.WEAPON] = w

	var a: LootItem = LootItem.roll_item(3, LootItem.Rarity.RARE)
	a.slot = LootItem.SlotType.ARMOR
	a.item_name = "Orman Muhafızı Zırhı"
	a.bonus_health = maxi(a.bonus_health, 180)
	a.bonus_armor = maxf(a.bonus_armor, 5.5)
	equipped_items[LootItem.SlotType.ARMOR] = a

	var r: LootItem = LootItem.roll_item(3, LootItem.Rarity.RARE)
	r.slot = LootItem.SlotType.RELIC
	r.item_name = "Sylvarok'un Ay Işığı Tılsımı"
	r.bonus_damage = maxi(r.bonus_damage, 12)
	r.bonus_health = maxi(r.bonus_health, 120)
	equipped_items[LootItem.SlotType.RELIC] = r


static func apply_to_player(player: Player) -> void:
	if not has_saved_hero or player == null:
		return
	player.level = level
	player.xp = xp
	player.xp_to_next = xp_to_next
	player.gold = gold
	player.potions = clampi(potions, 1, Player.MAX_POTIONS)
	player.equipped_items = equipped_items.duplicate()
	player.backpack = backpack.duplicate()
	player.weapon_upgrade_level = weapon_upgrade_level
	player.armor_upgrade_level = armor_upgrade_level
	player.skill_points = skill_points
	player.talents = talents.duplicate()
	player.apply_hero(HeroCatalog.get_by_id(hero_id), true)
	player.equipment_changed.emit(player.equipped_items)
	player.backpack_changed.emit(player.backpack)
	player.upgrades_changed.emit(player.weapon_upgrade_level, player.armor_upgrade_level)
	player.progression_changed.emit(player.level, player.xp, player.xp_to_next, player.gold)
	player.potions_changed.emit(player.potions, Player.MAX_POTIONS)


static func clear() -> void:
	has_saved_hero = false
	hero_id = "barok"
	level = 1
	xp = 0
	xp_to_next = 100
	gold = 0
	potions = 3
	equipped_items.clear()
	backpack.clear()
	weapon_upgrade_level = 0
	armor_upgrade_level = 0
	skill_points = 0
	talents = {"might": 0, "vitality": 0, "agility": 0, "wisdom": 0}
	story_flags.clear()
	carried_kills = 0
	carried_lore = 0
