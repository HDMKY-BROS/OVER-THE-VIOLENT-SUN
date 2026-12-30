class_name TestMetrics
extends Node
## Savaş testinin ölçümleri (issue #86): süre, DPS, alınan hasar, ıska, düşme, kaldırma, dalga süresi, FPS.
## CombatTestMap ekler (sadece debug build). Ekranda MetricsBox gösterir (F4), bitince TestRecord dosyaya yazar.
##
## Deneme ne zaman başlar: hayatta kalma modunda ilk dalgayla, yoksa ilk dalgada ya da bir düşmana ilk vuruşta.
## Ne zaman biter: parti ölünce, görev bitince, hayatta kalma modu durunca ya da düğmeyle.
## Bitince sayılar ekranda kalır. Eski düşmanlar temizlenmeden vuruşla yeni deneme başlamaz.
##
## Ağ notu: bütün ölçümler sadece sunucuda tutulur (multiplayer.is_server()). İstemcilere saniyede iki kez
## hazır özet (view) gider. FPS'i her bilgisayar kendisi için gösterir; kayda host'unki yazılır.

const GROUP: StringName = &"test_metrics"
const SEND_INTERVAL: float = 0.5
const SAMPLE_INTERVAL: float = 0.1
## "Son" DPS kaç saniyeye bakar.
const RECENT_SECONDS: int = 10


## Bir oyuncunun sayıları. #87 (roller, tehdit) da bunları kullanacak.
class PlayerStats:
	extends RefCounted
	## Player. Oyundan çıkmış olabilir, kullanmadan önce is_instance_valid ile bak.
	var player: Variant
	## Botta eksi sayı (Player.bot_id).
	var peer_id: int = 1
	var hero_name: String = ""
	var is_bot: bool = false
	var level: int = 1
	## AllyBot davranışının adı. Gerçek oyuncuda boş.
	var behavior: String = ""
	var damage_dealt: int = 0
	var damage_taken: int = 0
	var kills: int = 0
	## İsabet zarı atılan saldırılar. Yeteneklerde zar yoktur, sayılmaz.
	var attacks: int = 0
	var misses: int = 0
	var attacks_received: int = 0
	var attacks_dodged: int = 0
	var downs: int = 0
	var deaths: int = 0
	## Başkasını kaldırdığı sayı.
	var revives: int = 0
	var second_winds: int = 0
	## Üstüne çektiği düşman: 3 düşman 10 saniye kovaladıysa 30.
	var enemy_seconds: float = 0.0
	## Zehirli ve sersem geçen süre, zehrin götürdüğü can (damage_taken'ın içindedir) ve zehirden düşme (issue #160).
	var poison_seconds: float = 0.0
	var stun_seconds: float = 0.0
	var poison_damage: int = 0
	var poison_downs: int = 0
	## Kurduğu ve patlattığı kombolar. Aynı kişinin kendi kurduğunu patlatması sayılmaz.
	var combos_set: int = 0
	var combos_detonated: int = 0
	## Kuşatma altında geçen süre (issue #147).
	var siege_seconds: float = 0.0


## Ekranda gösterilen özet. Sunucuda hesaplanır, istemcide sunucudan gelir. Boşsa henüz ölçüm yok.
var view: Dictionary = {}
var lines: TargetLines
var box: MetricsBox

# --- Sadece sunucuda dolar ---
var is_active: bool = false
## Deneme süresi. Parti tamamen ölüyken durur.
var elapsed: float = 0.0
## Haritada düşman varken geçen süre. DPS buna bölünür ki dalga arası beklemek DPS'i düşürmesin.
var fight_time: float = 0.0
var max_enemies: int = 0
## Dalgalar: {"number", "name", "enemies", "level", "clear_seconds", "damage_taken", "damage_percent",
## "player_level"}. Temizlenmediyse clear_seconds -1. damage_taken, sıradaki dalga gelene kadar bütün partinin
## aldığıdır; damage_percent gerçek oyuncu başına, azami canın yüzdesidir (issue #146).
## Dalganın ölen düşmanları için: "enemy_life_seconds" doğumdan ölüme, "enemy_fight_seconds" ilk aldığı hasardan
## ölüme ortalama süre, "enemies_hit_percent" ölmeden önce en az bir kez can azaltanların yüzdesi.
## Tehdit bütçesinde ayrıca "budget", "budget_spent" ve "types" (tip -> sayı) vardır (issue #147).
var waves: Array[Dictionary] = []
var fps_min: int = 0
## Son yazılan kayıt ya da hata yazısı (F2 gösterir).
var last_record: String = ""
## Süren denemenin dosya adı. Daha yazılmadıysa boş (TestRecord doldurur).
var record_file: String = ""

var _map: CoopMap
var _director: HordeDirector
var _stats: Dictionary[int, PlayerStats] = {}
## Yaşayan dalga düşmanları: instance id -> {"wave", "born", "hurt", "has_hit"}. Süreler elapsed, hurt yoksa -1.
var _enemy_lives: Dictionary[int, Dictionary] = {}
## Tip -> {"count", "killed", "life_seconds" (ölenlerin toplamı), "damage_dealt"} (issue #147). F2'den tek tek
## çağrılanlar da sayılır. Deneme başlamadan doğanın yaşam süresi denemeyle başlar.
var _types: Dictionary[String, Dictionary] = {}
## Yaşayan düşmanlar: instance id -> görüldüğü an (elapsed).
var _type_born: Dictionary[int, float] = {}
## Son saniyelerin parti hasarı, saniye başına bir kutu.
var _recent: PackedInt32Array = []
var _fps_total: int = 0
var _fps_samples: int = 0
var _alive: int = 0
var _can_auto_start: bool = true
var _sample_timer: float = 0.0
var _send_timer: float = 0.0


## add_child'dan önce çağrılır.
func setup(map: CoopMap, director: HordeDirector, mission: MissionState) -> void:
	_map = map
	_director = director
	director.wave_started.connect(_on_wave_started)
	director.wave_cleared.connect(_on_wave_cleared)
	director.enemy_spawned.connect(_on_enemy_spawned)
	mission.mission_ended.connect(_on_mission_ended)


func _ready() -> void:
	add_to_group(GROUP)
	box = MetricsBox.new()
	box.name = "MetricsBox"
	box.metrics = self
	add_child(box)
	lines = TargetLines.new()
	lines.name = "TargetLines"
	add_child(lines)
	if not multiplayer.is_server():
		return
	CombatLog.on_damage = _on_damage
	CombatLog.on_roll = _on_roll
	CombatLog.on_combo = _on_combo
	# Host'un kahramanı bu düğümden önce katıldı.
	for player: Player in _map.get_all_players():
		on_player_joined(player)


func _exit_tree() -> void:
	CombatLog.on_damage = Callable()
	CombatLog.on_roll = Callable()
	CombatLog.on_combo = Callable()


# --- Deneme (sunucu) ---

## Sunucuda çalışır: sayaçları sıfırlar ve yeni denemeyi başlatır. Süren deneme kaydedilmez.
func start() -> void:
	if not multiplayer.is_server():
		return
	is_active = true
	record_file = ""
	elapsed = 0.0
	fight_time = 0.0
	max_enemies = 0
	_enemy_lives.clear()
	_types.clear()
	_type_born.clear()
	waves.clear()
	fps_min = 0
	_fps_total = 0
	_fps_samples = 0
	_recent.resize(RECENT_SECONDS)
	_recent.fill(0)
	_stats.clear()
	for player: Player in _map.get_all_players():
		_get_stats(player)
	for enemy: Enemy in _director._get_enemies():
		_track_type(enemy)


## Sunucuda çalışır: süren denemeyi kaydetmeden siler. Yenisi ilk dalgada ya da vuruşta başlar.
func reset() -> void:
	if not multiplayer.is_server():
		return
	is_active = false
	_can_auto_start = true
	_stats.clear()
	waves.clear()
	view = {}
	for peer_id: int in _map.get_ready_peers():
		_client_set_view.rpc_id(peer_id, view)


## Sunucuda çalışır: denemeyi bitirir ve dosyaya yazar. reason kayda girer. Deneme yoksa false.
## survival: hayatta kalma denemesinin özeti (SurvivalRun), başka denemede boş.
func finish(reason: String, survival: Dictionary = {}) -> bool:
	if not multiplayer.is_server() or not is_active:
		return false
	is_active = false
	_can_auto_start = false
	_save(reason, survival)
	_publish_view()
	return true


## Sunucuda çalışır: denemeyi bitirmeden o ana kadarkini yazar (hayatta kalmada her dalga sonunda).
func save_progress(survival: Dictionary) -> void:
	if multiplayer.is_server() and is_active:
		_save(TestRecord.IN_PROGRESS, survival)


func _save(reason: String, survival: Dictionary) -> void:
	last_record = TestRecord.save(self, _director, _map.scene_file_path.get_file().get_basename(), reason, survival)


func get_all_stats() -> Array[PlayerStats]:
	var result: Array[PlayerStats] = []
	result.assign(_stats.values())
	return result


## Partinin aldığı hasarın yüzde kaçı bu oyuncuya geldi.
func get_taken_share(stats: PlayerStats) -> int:
	var total: int = 0
	for other: PlayerStats in get_all_stats():
		total += other.damage_taken
	return roundi(100.0 * float(stats.damage_taken) / float(maxi(total, 1)))


func get_dps(damage: int) -> float:
	return float(damage) / maxf(fight_time, 1.0)


func get_average_fps() -> int:
	return roundi(float(_fps_total) / float(maxi(_fps_samples, 1)))


## Temizlenen dalgaların ortalama süresi. Yoksa -1.
func get_average_clear_seconds() -> float:
	var cleared: Array[Dictionary] = _get_cleared_waves()
	if cleared.is_empty():
		return -1.0
	var total: float = 0.0
	for wave: Dictionary in cleared:
		total += wave["clear_seconds"]
	return total / float(cleared.size())


func _get_cleared_waves() -> Array[Dictionary]:
	return waves.filter(func(wave: Dictionary) -> bool: return wave["clear_seconds"] >= 0.0)


## Sunucuda çalışır: süreleri ve en fazla düşman sayısını tutar.
func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	_sample_timer -= delta
	if _sample_timer <= 0.0:
		_sample_timer = SAMPLE_INTERVAL
		_alive = _director.get_alive_count()
		if _alive == 0:
			_can_auto_start = true
		if is_active:
			_count_targets()
	if not is_active or _map.get_real_players().all(func(p: Player) -> bool: return p.health.is_dead()):
		return
	var old_second: int = int(elapsed)
	elapsed += delta
	if _alive > 0:
		fight_time += delta
		max_enemies = maxi(max_enemies, _alive)
	if int(elapsed) != old_second:
		_recent[int(elapsed) % RECENT_SECONDS] = 0


## Sunucuda çalışır: her düşman, o an kovaladığı oyuncunun hanesine yazılır. Kuşatılan oyuncunun süresi de artar.
func _count_targets() -> void:
	for player: Player in _map.get_all_players():
		if player.net_siege > 0:
			_get_stats(player).siege_seconds += SAMPLE_INTERVAL
		if player.effects != null:
			if player.effects.is_active(HeroStatusEffects.Kind.POISON):
				_get_stats(player).poison_seconds += SAMPLE_INTERVAL
			if player.effects.is_active(HeroStatusEffects.Kind.STUN):
				_get_stats(player).stun_seconds += SAMPLE_INTERVAL
	for enemy: Enemy in _director._get_enemies():
		_track_type(enemy)
		if is_instance_valid(enemy._target) and enemy._target is Player:
			_get_stats(enemy._target as Player).enemy_seconds += SAMPLE_INTERVAL


## Sunucuda çalışır: özeti saniyede iki kez yeniler ve gönderir.
func _process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	_send_timer -= delta
	if _send_timer > 0.0:
		return
	_send_timer = SEND_INTERVAL
	# İlk saniyede FPS sayacı daha oturmamıştır.
	if is_active and elapsed > 1.0:
		var fps: int = roundi(Engine.get_frames_per_second())
		_fps_total += fps
		_fps_samples += 1
		fps_min = fps if fps_min == 0 else mini(fps_min, fps)
	if is_active or not view.is_empty():
		_publish_view()


func _publish_view() -> void:
	var cleared: Array[Dictionary] = _get_cleared_waves()
	var recent_total: int = 0
	for damage: int in _recent:
		recent_total += damage
	var players: Array = []
	for s: PlayerStats in get_all_stats():
		var row: Dictionary = {
			"name": s.hero_name + (" (bot %d)" % -s.peer_id if s.is_bot else ""), "dealt": s.damage_dealt, "taken": s.damage_taken, "kills": s.kills,
			"attacks": s.attacks, "misses": s.misses, "received": s.attacks_received, "dodged": s.attacks_dodged,
			"downs": s.downs, "deaths": s.deaths, "revives": s.revives, "second_winds": s.second_winds,
			"taken_share": get_taken_share(s), "enemy_seconds": roundi(s.enemy_seconds),
			"combos_set": s.combos_set, "combos_detonated": s.combos_detonated,
		}
		if is_instance_valid(s.player):
			_add_party_state(row, s.player)
		players.append(row)
	view = {
		"active": is_active,
		"elapsed": elapsed,
		"fight_time": fight_time,
		"recent_dps": float(recent_total) / clampf(elapsed, 1.0, float(RECENT_SECONDS)),
		"alive": _alive,
		"max_enemies": max_enemies,
		"player_count": _director.describe_player_count(),
		"wave_count": waves.size(),
		"last_clear": cleared.back()["clear_seconds"] if not cleared.is_empty() else -1.0,
		"average_clear": get_average_clear_seconds(),
		"players": players,
		"events": CombatLog.recent_events.duplicate(),
	}
	for peer_id: int in _map.get_ready_peers():
		_client_set_view.rpc_id(peer_id, view)


## Kahramanın anlık tehdidi, Meydan okuma süresi ve aldığı aura (issue #87).
func _add_party_state(row: Dictionary, player: Player) -> void:
	var threat: Threat = Threat.find(player)
	var aura: PartyAura = PartyAura.find(player)
	row["threat"] = roundi(threat.value) if threat != null else 0
	row["taunt"] = threat.taunt_time if threat != null else 0.0
	row["aura"] = aura.describe() if aura != null else ""


## İstemcide çalışır, sadece sunucu çağırabilir: ekrandaki özeti yeniler.
## reliable: kalabalık partinin özeti tek ağ paketine sığmaz, güvenilmez gönderimde sık kaybolurdu.
@rpc("authority", "call_remote", "reliable")
func _client_set_view(new_view: Dictionary) -> void:
	view = new_view


# --- Olaylar (sunucu) ---

## Sunucuda çalışır: yeni oyuncu geldi, stat sistemi açık.
func on_player_joined(player: Player) -> void:
	if not multiplayer.is_server() or player.downed == null:
		return
	# Tek elemanlı dizi: kahramanın bir önceki durumu.
	var memory: Array = [player.downed.state]
	player.downed.state_changed.connect(_on_downed_changed.bind(player, memory))
	player.downed.revived.connect(_on_revived.bind(player))


func _get_stats(player: Player) -> PlayerStats:
	var id: int = player.get_instance_id()
	if not _stats.has(id):
		var stats := PlayerStats.new()
		stats.player = player
		stats.is_bot = player.is_bot()
		stats.peer_id = player.bot_id if stats.is_bot else player.get_multiplayer_authority()
		_stats[id] = stats
	if player.arpg_hero_data != null:
		_stats[id].hero_name = player.arpg_hero_data.display_name
	_stats[id].level = player.level
	var bot: AllyBot = AllyBot.find(player)
	if bot != null:
		_stats[id].behavior = AllyBot.BEHAVIOR_NAMES[bot.behavior]
	return _stats[id]


func _on_damage(target: Node, lost_health: int) -> void:
	if target is Player:
		if is_active:
			_get_stats(target as Player).damage_taken += lost_health
			if CombatLog.is_effect:
				_get_stats(target as Player).poison_damage += lost_health
			_add_wave_damage(target as Player, lost_health)
			if not CombatLog.enemy_source.is_empty() and _enemy_lives.has(CombatLog.enemy_source[1]):
				_enemy_lives[CombatLog.enemy_source[1]]["has_hit"] = true
			if not CombatLog.enemy_source.is_empty():
				_get_type(CombatLog.enemy_source[0])["damage_dealt"] += lost_health
		return
	if _enemy_lives.has(target.get_instance_id()):
		_update_enemy_life(target as Enemy)
	if is_active:
		_update_type_life(target)
	var attacker := CombatLog.source as Player
	# Kuklaya vurmak ölçülmez, kuklanın kendi DPS yazısı var.
	if attacker == null or not (target is Enemy) or target is TrainingDummy:
		return
	if not is_active:
		if not _can_auto_start:
			return
		start()
		_update_type_life(target)
	var stats: PlayerStats = _get_stats(attacker)
	stats.damage_dealt += lost_health
	_recent[int(elapsed) % RECENT_SECONDS] += lost_health
	if (target as Enemy).health.is_dead():
		stats.kills += 1


func _on_enemy_spawned(enemy: Enemy, wave_number: int) -> void:
	if is_active:
		_enemy_lives[enemy.get_instance_id()] = {"wave": wave_number, "born": elapsed, "hurt": -1.0, "has_hit": false}


## Düşman hasar aldı: ilk hasarın anını tutar, öldüyse dalgasının ortalamalarına ekler.
func _update_enemy_life(enemy: Enemy) -> void:
	var life: Dictionary = _enemy_lives[enemy.get_instance_id()]
	if life["hurt"] < 0.0:
		life["hurt"] = elapsed
	if not enemy.health.is_dead():
		return
	_enemy_lives.erase(enemy.get_instance_id())
	for wave: Dictionary in waves:
		if wave["number"] != life["wave"]:
			continue
		var count: float = float(wave["enemies_killed"])
		wave["enemies_killed"] += 1
		for pair: Array in [["enemy_life_seconds", elapsed - life["born"]], ["enemy_fight_seconds", elapsed - life["hurt"]],
				["enemies_hit_percent", 100.0 if life["has_hit"] else 0.0]]:
			wave[pair[0]] = snappedf((wave[pair[0]] * count + pair[1]) / (count + 1.0), 0.01)


func _get_type(archetype_id: String) -> Dictionary:
	if not _types.has(archetype_id):
		_types[archetype_id] = {"count": 0, "killed": 0, "life_seconds": 0.0, "damage_dealt": 0}
	return _types[archetype_id]


func _track_type(enemy: Enemy) -> void:
	if enemy is TrainingDummy or _type_born.has(enemy.get_instance_id()):
		return
	_type_born[enemy.get_instance_id()] = elapsed
	_get_type(enemy.archetype_id)["count"] += 1


## Düşman hasar aldı: öldüyse yaşam süresini tipine ekler.
func _update_type_life(target: Node) -> void:
	var enemy := target as Enemy
	if enemy == null or enemy is TrainingDummy:
		return
	_track_type(enemy)
	if not enemy.health.is_dead():
		return
	var type: Dictionary = _get_type(enemy.archetype_id)
	type["killed"] += 1
	type["life_seconds"] += elapsed - _type_born[enemy.get_instance_id()]


## Kayıt için: tip başına sayı, ölen, ortalama yaşam süresi (ölen yoksa -1) ve kahramanlara verdiği toplam hasar.
func get_enemy_types() -> Dictionary:
	var result: Dictionary = {}
	for archetype_id: String in _types:
		var type: Dictionary = _types[archetype_id]
		result[archetype_id] = {
			"count": type["count"],
			"killed": type["killed"],
			"average_life_seconds": snappedf(type["life_seconds"] / float(type["killed"]), 0.01) if type["killed"] > 0 else -1.0,
			"damage_dealt": type["damage_dealt"],
		}
	return result


func _add_wave_damage(player: Player, lost_health: int) -> void:
	if waves.is_empty():
		return
	var wave: Dictionary = waves.back()
	wave["damage_taken"] += lost_health
	if not player.is_bot():
		var share: float = 100.0 / float(player.health.max_health * _map.get_real_players().size())
		wave["damage_percent"] = snappedf(wave["damage_percent"] + float(lost_health) * share, 0.1)


func _on_roll(target: Node, is_hit: bool) -> void:
	if not is_active:
		return
	var missed: int = 0 if is_hit else 1
	if target is Player:
		var defender: PlayerStats = _get_stats(target as Player)
		defender.attacks_received += 1
		defender.attacks_dodged += missed
	elif CombatLog.source is Player:
		var attacker: PlayerStats = _get_stats(CombatLog.source as Player)
		attacker.attacks += 1
		attacker.misses += missed


func _on_combo(setter: Player, detonator: Player) -> void:
	if is_active:
		_get_stats(setter).combos_set += 1
		_get_stats(detonator).combos_detonated += 1


func _on_downed_changed(state: DownedState.State, player: Player, memory: Array) -> void:
	var was_standing: bool = memory[0] in [DownedState.State.UP, DownedState.State.DISABLED]
	memory[0] = state
	if not is_active:
		return
	var stats: PlayerStats = _get_stats(player)
	if was_standing and state not in [DownedState.State.UP, DownedState.State.DISABLED]:
		stats.downs += 1
		if CombatLog.is_effect:
			stats.poison_downs += 1
	if state == DownedState.State.DEAD:
		stats.deaths += 1


func _on_revived(helper: Player, player: Player) -> void:
	if not is_active:
		return
	if helper == player:
		_get_stats(player).second_winds += 1
	else:
		_get_stats(helper).revives += 1


func _on_wave_started(number: int, wave_name: String, enemy_count: int) -> void:
	if not is_active or (_director.is_survival and number == 1):
		start()
	var total_level: int = 0
	for player: Player in _map.get_real_players():
		total_level += player.level
	waves.append({"number": number, "name": wave_name, "enemies": enemy_count, "level": _director.get_wave_enemy_level(),
		"clear_seconds": -1.0, "damage_taken": 0, "damage_percent": 0.0,
		"enemies_killed": 0, "enemy_life_seconds": 0.0, "enemy_fight_seconds": 0.0, "enemies_hit_percent": 0.0,
		"player_level": snappedf(float(total_level) / float(_map.get_real_players().size()), 0.1)})
	var survival: SurvivalWave = _director.survival_wave
	if survival != null and survival.is_budgeted():
		waves.back().merge({"budget": survival.budget, "budget_spent": survival.budget_spent, "types": survival.get_type_counts()})


func _on_wave_cleared(number: int, seconds: float) -> void:
	for wave: Dictionary in waves:
		if wave["number"] == number:
			wave["clear_seconds"] = snappedf(seconds, 0.1)


func _on_mission_ended() -> void:
	var is_wiped: bool = _map.get_real_players().all(func(p: Player) -> bool: return p.health.is_dead())
	finish("party_died" if is_wiped else "mission_finished")
