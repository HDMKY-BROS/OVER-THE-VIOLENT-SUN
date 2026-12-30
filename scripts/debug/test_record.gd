class_name TestRecord
extends RefCounted
## Biten denemeyi JSON dosyasına yazar (issue #86): tarih, harita, horde ayarları, sonuçlar ve her oyuncunun
## yapısı (seviye, statlar, feat'ler, ağaç), parti dizilişi (issue #87: rol, seviye, bot mu). Dosyalar user://test_records/ altındadır.
## Kişisel bilgi yazılmaz: oyuncu sadece kahraman adı ve peer id'siyle geçer.
##
## Ağ notu: ölçümler sunucuda olduğu için dosyayı sadece host yazar.

const FOLDER: String = "user://test_records/"
const VERSION: int = 1
const IN_PROGRESS: String = "in_progress"


## Kaydeder. Ekranda gösterilecek yazıyı döner (dosya adı ya da hata).
## survival: hayatta kalma denemesinin özeti (issue #146), başka denemede boş ve dosyaya yazılmaz.
## Hayatta kalma her dalga sonunda yazar (reason IN_PROGRESS), aynı denemede dosya adı metrics.record_file'dır.
## Oyun kapanırsa dosya "in_progress": true ile kalır.
static func save(metrics: TestMetrics, director: HordeDirector, map_name: String, reason: String, survival: Dictionary = {}) -> String:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	var date: String = Time.get_datetime_string_from_system()
	var base: String = "%s_%s" % [date.replace(":", "-").replace("T", "_"), map_name]
	var file_name: String = metrics.record_file
	if file_name.is_empty():
		file_name = base + ".json"
		var copy: int = 2
		while FileAccess.file_exists(FOLDER + file_name):
			file_name = "%s_%d.json" % [base, copy]
			copy += 1
		metrics.record_file = file_name
	var players: Array = []
	var party: Array = []
	for stats: TestMetrics.PlayerStats in metrics.get_all_stats():
		players.append(_get_player(stats, metrics))
		party.append({"hero": stats.hero_name, "level": stats.level, "is_bot": stats.is_bot, "behavior": stats.behavior})
	var data: Dictionary = {
		"version": VERSION,
		"date": date,
		"map": map_name,
		"end_reason": reason,
		"settings": _get_settings(director),
		"results": _get_results(metrics),
		"party": party,
		"players": players,
	}
	if not survival.is_empty():
		data["in_progress"] = reason == IN_PROGRESS
		data["survival"] = survival
	var error: Error = write_file(FOLDER + file_name, JSON.stringify(data, "\t", false))
	return "Kaydedildi: %s" % file_name if error == OK else "Kayıt yazılamadı: %s" % error_string(error)


## Önce yanına yazar, sonra adını değiştirir: oyun yazarken kapanırsa eski dosya bozulmaz.
static func write_file(path: String, text: String) -> Error:
	var temporary: String = path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(text)
	file.close()
	return DirAccess.rename_absolute(temporary, path)


## Yerelde çalışır: kayıt klasörünü dosya gezgininde açar.
static func open_folder() -> void:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	OS.shell_open(ProjectSettings.globalize_path(FOLDER))


## Ayarlar deneme bittiği andaki halidir. Hayatta kalmada F2 ayarları kullanılmadığı için yazılmaz.
static func _get_settings(director: HordeDirector) -> Dictionary:
	if director.is_survival:
		var wave: SurvivalWave = director.survival_wave
		var is_budgeted: bool = wave != null and wave.is_budgeted()
		return {
			"survival_mode": true,
			"mode": SurvivalRun.MODE_IDS[1 if is_budgeted else 0],
			"siege": director.is_siege_active(),
			"style": HordeWave.STYLE_NAMES[wave.wave.style] if wave != null else "",
			"wave": "Hayatta kalma (%s)" % SurvivalRun.MODE_NAMES[1] if is_budgeted else "Hayatta kalma",
			"enemy_level": wave.enemy_level if wave != null else 1,
			"enemy_health": snappedf(wave.health_multiplier, 0.01) if wave != null else 0.0,
			"enemy_damage": snappedf(wave.damage_multiplier, 0.01) if wave != null else 0.0,
			"virtual_players": director.virtual_players,
			"scaled_player_count": director.get_player_count(),
		}
	var behaviors: Dictionary = {}
	for archetype_id: String in director.behavior_overrides:
		behaviors[archetype_id] = String(director.behavior_overrides[archetype_id])
	return {
		"survival_mode": false,
		"wave": director.selected_wave.display_name if director.selected_wave != null else "",
		"wave_style": HordeWave.STYLE_NAMES[director.style_override] if director.style_override >= 0 else "",
		"wave_size": director.wave_size,
		"wave_interval": director.wave_interval,
		"max_alive": director.max_alive,
		"direction_count": director.direction_count,
		"enemy_speed": director.speed_multiplier,
		"enemy_health": director.health_multiplier,
		"enemy_damage": director.damage_multiplier,
		"level_mode": str(HordeDirector.LevelMode.find_key(director.level_mode)).to_lower(),
		"enemy_level": director.get_enemy_level(),
		"virtual_players": director.virtual_players,
		"scaled_player_count": director.get_player_count(),
		"faction_war": director.faction_war,
		"siege": director.siege_enabled,
		"behavior_overrides": behaviors,
		"death_mode": str(GameRules.DeathMode.find_key(GameRules.death_mode)).to_lower(),
	}


static func _get_results(metrics: TestMetrics) -> Dictionary:
	var dealt: int = 0
	var taken: int = 0
	for stats: TestMetrics.PlayerStats in metrics.get_all_stats():
		dealt += stats.damage_dealt
		taken += stats.damage_taken
	return {
		"seconds": snappedf(metrics.elapsed, 0.1),
		"fight_seconds": snappedf(metrics.fight_time, 0.1),
		"party_dps": snappedf(metrics.get_dps(dealt), 0.1),
		"damage_dealt": dealt,
		"damage_taken": taken,
		"max_enemies": metrics.max_enemies,
		"average_clear_seconds": snappedf(metrics.get_average_clear_seconds(), 0.1),
		"waves": metrics.waves.duplicate(true),
		"enemy_types": metrics.get_enemy_types(),
		"fps_average": metrics.get_average_fps(),
		"fps_min": metrics.fps_min,
	}


static func _get_player(stats: TestMetrics.PlayerStats, metrics: TestMetrics) -> Dictionary:
	var result: Dictionary = {
		"peer_id": stats.peer_id,
		"hero_name": stats.hero_name,
		"is_bot": stats.is_bot,
		"level": stats.level,
		"dps": snappedf(metrics.get_dps(stats.damage_dealt), 0.1),
		"damage_dealt": stats.damage_dealt,
		"damage_taken": stats.damage_taken,
		"taken_share": metrics.get_taken_share(stats),
		"enemy_seconds": snappedf(stats.enemy_seconds, 0.1),
		"siege_seconds": snappedf(stats.siege_seconds, 0.1),
		"poison_seconds": snappedf(stats.poison_seconds, 0.1),
		"stun_seconds": snappedf(stats.stun_seconds, 0.1),
		"poison_damage": stats.poison_damage,
		"poison_downs": stats.poison_downs,
		"combos_set": stats.combos_set,
		"combos_detonated": stats.combos_detonated,
		"kills": stats.kills,
		"attacks": stats.attacks,
		"misses": stats.misses,
		"attacks_received": stats.attacks_received,
		"attacks_dodged": stats.attacks_dodged,
		"downs": stats.downs,
		"deaths": stats.deaths,
		"revives": stats.revives,
		"second_winds": stats.second_winds,
	}
	if not is_instance_valid(stats.player):
		result["left_game"] = true
		return result
	var player := stats.player as Player
	var block: StatBlock = player.stat_block
	if block == null:
		return result
	var values: Dictionary = {}
	for stat_name: String in StatRules.Stat:
		values[stat_name.to_lower()] = block.get_stat(StatRules.Stat[stat_name])
	result["stats"] = values
	result["combat"] = {
		"max_health": player.health.max_health,
		"attack_damage": player._attack.damage,
		"attack_speed": snappedf(player._attack.attack_speed, 0.01),
		"attack_bonus": block.get_attack_bonus(block.is_ranged),
		"armor_class": block.get_armor_class(),
		"fort": block.get_fort(),
		"ref": block.get_ref(),
		"will": block.get_will(),
	}
	result["build"] = BuildStorage.to_dictionary(player.arpg_hero_data.id, block)
	return result
