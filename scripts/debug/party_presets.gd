class_name PartyPresets
extends RefCounted
## Hazır parti dizilişleri (issue #87, F2 > Parti). Gerçek oyuncular dizilişin üyesi olur, kalanı bot doldurur.
##
## Ağ notu: sadece sunucuda çalışır (multiplayer.is_server()).

## Yeni diziliş: listeye bir satır ekle. heroes: HeroCatalog kimlikleri.
const PRESETS: Array[Dictionary] = [
	{"name": "Barok + Veyra + Solarion", "heroes": ["barok", "veyra", "solarion"]},
	{"name": "Korgath + Aelira + Veyra", "heroes": ["korgath", "aelira", "veyra"]},
	{"name": "Tanksız (Veyra + Solarion)", "heroes": ["veyra", "solarion"]},
	{"name": "Barok + Barok + Veyra", "heroes": ["barok", "barok", "veyra"]},
	{"name": "Üç uzak menzilli", "heroes": ["veyra", "veyra", "solarion"]},
	{"name": "İki Solarion", "heroes": ["solarion", "solarion"]},
]


## Sunucuda çalışır: eski botları ve düşmanları siler, dalgayı ve ölçümü sıfırlar, dizilişi kurar.
## Botlar host'un seviyesinde gelir. Panelde gösterilecek yazıyı döner.
static func apply(map: CombatTestMap, preset: Dictionary) -> String:
	if not map.multiplayer.is_server():
		return "Dizilişi sadece host kurar."
	var players: Array[Player] = map.get_real_players()
	if players.any(func(p: Player) -> bool: return p.health.is_dead()):
		return "Ölü oyuncu varken diziliş kurulmaz. Önce görev bitsin (F2 > Düşme)."
	map.remove_all_bots()
	# Ölçüm önce sıfırlanır: yarım deneme kaydedilmesin.
	if map.metrics != null:
		map.metrics.reset()
	map.horde.end_run()
	map.clear_enemies()

	var open: Array = preset["heroes"].duplicate()
	var unmatched: Array[Player] = []
	for player: Player in players:
		if player.arpg_hero_data.id in open:
			open.erase(player.arpg_hero_data.id)
		else:
			unmatched.append(player)
	# Dizilişte olmayan kahraman, boş kalan ilk yere geçer.
	for player: Player in unmatched:
		for hero_id: String in open:
			if hero_id not in player.lost_hero_ids:
				player.apply_hero(HeroCatalog.get_by_id(hero_id), true)
				open.erase(hero_id)
				break
	for player: Player in players:
		player.health.heal(player.health.max_health - player.health.current_health)
		if player.downed != null:
			player.downed.reset_wounds()
		player.abilities.restore_mana(player.abilities.max_mana)
	for hero_id: String in open:
		map.add_ally_bot(hero_id, players[0].level, AllyBot.get_default_behavior(HeroCatalog.get_by_id(hero_id)))
	return "Diziliş: %s, seviye %d." % [preset["name"], players[0].level]
