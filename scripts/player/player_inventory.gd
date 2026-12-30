class_name PlayerInventory
extends RefCounted
## Oyuncunun ekipmanı, çantası, demirci yükseltmeleri, iksirleri ve gizemli eşya çekilişi.
## Değerler (equipped_items, backpack, potions, gold...) ve sinyaller Player'dadır: arayüz, kayıt ve
## co-op eşitlemesi oradan okur. Dışarıdan Player'daki aynı adlı metotlar çağrılır.
##
## Ağ notu: hepsi sadece sunucuda değişir (player.multiplayer.is_server()).

var player: Player


func _init(p_player: Player) -> void:
	player = p_player


## Sunucuda çalışır: yerden ekipman toplar; mevcut eşyadan güçlüyse otomatik kuşanır,
## eski eşyayı çantaya alır.
func pickup_equipment(item: LootItem) -> bool:
	if not player.multiplayer.is_server() or item == null:
		return false
	if item.rarity == LootItem.Rarity.LEGENDARY:
		player.legendary_picked_up.emit()
	var current: LootItem = player.equipped_items.get(item.slot, null) as LootItem
	if current != null and current.get_power_score() >= item.get_power_score():
		return false
	if current != null and player.backpack.size() < Player.MAX_BACKPACK:
		player.backpack.append(current)
	player.equipped_items[item.slot] = item
	player._recalculate_stats(false)
	player.equipment_changed.emit(player.equipped_items)
	player.backpack_changed.emit(player.backpack)
	player.progression_changed.emit(player.level, player.xp, player.xp_to_next, player.gold)
	return true


## Eşyayı çantaya ekler (doluysa false döner).
func add_to_backpack(item: LootItem) -> bool:
	if not player.multiplayer.is_server() or item == null or player.backpack.size() >= Player.MAX_BACKPACK:
		return false
	player.backpack.append(item)
	player.backpack_changed.emit(player.backpack)
	return true


## Çantadaki eşyayı kuşanır, varsa mevcut eşyayı çantaya geri koyar.
func equip_from_backpack(index: int) -> bool:
	if not player.multiplayer.is_server() or index < 0 or index >= player.backpack.size():
		return false
	var chosen: LootItem = player.backpack[index]
	var prev: LootItem = player.equipped_items.get(chosen.slot, null) as LootItem
	player.equipped_items[chosen.slot] = chosen
	if prev != null:
		player.backpack[index] = prev
	else:
		player.backpack.remove_at(index)
	AudioManager.play_sfx("ui_click", -5.0)
	player._recalculate_stats(false)
	player.equipment_changed.emit(player.equipped_items)
	player.backpack_changed.emit(player.backpack)
	player.progression_changed.emit(player.level, player.xp, player.xp_to_next, player.gold)
	return true


## Çantadaki tek bir eşyayı satar ve kazanılan altını döndürür.
func sell_backpack_item(index: int) -> int:
	if not player.multiplayer.is_server() or index < 0 or index >= player.backpack.size():
		return 0
	var it: LootItem = player.backpack[index]
	player.backpack.remove_at(index)
	var val: int = it.get_sell_value()
	player.gold += val
	AudioManager.play_sfx("ui_click", -6.0)
	player.backpack_changed.emit(player.backpack)
	player.progression_changed.emit(player.level, player.xp, player.xp_to_next, player.gold)
	return val


## Çantadaki tüm eşyaları satar.
func sell_all_backpack() -> int:
	if not player.multiplayer.is_server() or player.backpack.is_empty():
		return 0
	var total: int = 0
	for it: LootItem in player.backpack:
		total += it.get_sell_value()
	player.backpack.clear()
	player.gold += total
	AudioManager.play_sfx("ui_click", -4.0)
	player.backpack_changed.emit(player.backpack)
	player.progression_changed.emit(player.level, player.xp, player.xp_to_next, player.gold)
	return total


func get_weapon_upgrade_cost() -> int:
	return 100 + player.weapon_upgrade_level * 75


func get_armor_upgrade_cost() -> int:
	return 100 + player.armor_upgrade_level * 75


func buy_potion() -> bool:
	if not player.multiplayer.is_server() or player.gold < Player.POTION_SHOP_COST or player.potions >= Player.MAX_POTIONS:
		return false
	player.gold -= Player.POTION_SHOP_COST
	player.potions += 1
	AudioManager.play_sfx("ui_click", -4.0)
	player.potions_changed.emit(player.potions, Player.MAX_POTIONS)
	player.progression_changed.emit(player.level, player.xp, player.xp_to_next, player.gold)
	return true


func buy_weapon_upgrade() -> bool:
	var cost: int = get_weapon_upgrade_cost()
	if not player.multiplayer.is_server() or player.gold < cost:
		return false
	player.gold -= cost
	player.weapon_upgrade_level += 1
	AudioManager.play_sfx("victory_sting", -5.0)
	player._recalculate_stats(false)
	VfxHelper.spawn_ring(player.get_parent(), player.global_position, 2.0, Color(1.0, 0.72, 0.25), 0.45)
	VfxHelper.spawn_floating_text(player.get_parent(), player.global_position + Vector3.UP * 0.5, "SİLAH +%d (+6 HASAR)!" % player.weapon_upgrade_level, Color(1.0, 0.80, 0.28), true)
	player.upgrades_changed.emit(player.weapon_upgrade_level, player.armor_upgrade_level)
	player.progression_changed.emit(player.level, player.xp, player.xp_to_next, player.gold)
	return true


func buy_armor_upgrade() -> bool:
	var cost: int = get_armor_upgrade_cost()
	if not player.multiplayer.is_server() or player.gold < cost:
		return false
	player.gold -= cost
	player.armor_upgrade_level += 1
	AudioManager.play_sfx("victory_sting", -5.0)
	player._recalculate_stats(false)
	VfxHelper.spawn_ring(player.get_parent(), player.global_position, 2.0, Color(0.45, 0.86, 1.0), 0.45)
	VfxHelper.spawn_floating_text(player.get_parent(), player.global_position + Vector3.UP * 0.5, "ZIRH +%d (+45 CAN / +1.5 ZIRH)!" % player.armor_upgrade_level, Color(0.55, 0.88, 1.0), true)
	player.upgrades_changed.emit(player.weapon_upgrade_level, player.armor_upgrade_level)
	player.progression_changed.emit(player.level, player.xp, player.xp_to_next, player.gold)
	return true


func gamble_mystery_item(tier: int = 3) -> LootItem:
	if not player.multiplayer.is_server() or player.gold < Player.GAMBLE_SHOP_COST:
		return null
	player.gold -= Player.GAMBLE_SHOP_COST
	var rarity: int = LootItem.Rarity.LEGENDARY if randf() < 0.28 else LootItem.Rarity.RARE
	var rolled: LootItem = LootItem.roll_item(tier, rarity)
	AudioManager.play_sfx("victory_sting" if rarity == LootItem.Rarity.LEGENDARY else "ui_click", -4.0)
	if not pickup_equipment(rolled):
		if not add_to_backpack(rolled):
			player.gold += rolled.get_sell_value()
	VfxHelper.spawn_ring(player.get_parent(), player.global_position, 2.2, rolled.get_rarity_color(), 0.5)
	VfxHelper.spawn_floating_text(player.get_parent(), player.global_position + Vector3.UP * 0.6, "[%s] %s" % [rolled.get_rarity_label().to_upper(), rolled.item_name], rolled.get_rarity_color(), true)
	player.progression_changed.emit(player.level, player.xp, player.xp_to_next, player.gold)
	return rolled


## Sunucuda çalışır: kan iksiri (F tuşu) içer, %45 can yeniler ve zehri azaltır. Yerdeyken ve sersemken içilemez.
func use_potion() -> bool:
	if not player.multiplayer.is_server() or player.health.is_dead() or player.is_lying() or player.is_stunned():
		return false
	var is_poisoned: bool = player.effects != null and player.effects.is_active(HeroStatusEffects.Kind.POISON)
	# Canı dolu kahraman zehirliyse yine içebilir.
	if player.potions <= 0 or (player.health.current_health >= player.health.max_health and not is_poisoned):
		return false
	player.potions -= 1
	var heal_amount: int = roundi(float(player.health.max_health) * 0.45)
	var gained: int = player.health.heal(heal_amount)
	if is_poisoned:
		player.effects.cleanse(HeroStatusEffects.Kind.POISON, HeroStatusTuning.get_tuning().potion_cleanse)
	player.potions_changed.emit(player.potions, Player.MAX_POTIONS)
	VfxHelper.spawn_ring(player.get_parent(), player.global_position, 1.8, Color(0.95, 0.18, 0.24), 0.4)
	VfxHelper.spawn_floating_text(player.get_parent(), player.global_position + Vector3.UP * 0.4, "+%d CAN" % gained, Color(1.0, 0.38, 0.42), true)
	return true


func add_potion(count: int = 1) -> bool:
	if not player.multiplayer.is_server() or player.potions >= Player.MAX_POTIONS:
		return false
	player.potions = mini(player.potions + count, Player.MAX_POTIONS)
	player.potions_changed.emit(player.potions, Player.MAX_POTIONS)
	return true


func refill_potions() -> void:
	if not player.multiplayer.is_server():
		return
	player.potions = Player.MAX_POTIONS
	player.potions_changed.emit(player.potions, Player.MAX_POTIONS)


## Kuşanılan eşyaların bonuslarının toplamı: damage, health (int), armor, speed (float).
func get_equipment_bonuses() -> Dictionary:
	var damage: int = 0
	var health: int = 0
	var armor: float = 0.0
	var speed: float = 0.0
	for slot_key: Variant in player.equipped_items:
		var it: LootItem = player.equipped_items[slot_key] as LootItem
		if it != null:
			damage += it.bonus_damage
			health += it.bonus_health
			armor += it.bonus_armor
			speed += it.bonus_speed
	return {"damage": damage, "health": health, "armor": armor, "speed": speed}
