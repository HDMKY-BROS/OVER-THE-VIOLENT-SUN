class_name SurvivalRun
extends Node
## Hayatta kalma denemesi (issue #146): mola > dalga > mola... Parti ölünce ya da F2'den durdurulunca biter.
## CombatTestMap ekler, F2 > Horde başlatır. Düşmanları HordeDirector doğurur.
##
## İki mod vardır (issue #147): "Eski eğri" (SurvivalCurve: düşman dalgayla güçlenir) ve "Tehdit bütçesi"
## (ThreatBudget: düşman hep aynı, sayısı ve karışımı büyür). İkisi de aynı akışı kullanır; mola, iyileşme ve
## takılan düşman süreleri ikisinde de SurvivalCurve'den gelir.
##
## Yapıyı saklama: deneme başlarken her kahramanın yapısı (Backup) bellekte kenara konur ve yerine boş bir
## yapı açılır. Eski StatBlock'lara deneme boyunca hiç dokunulmaz, bitince aynıları geri takılır.
## Dosyaya bir şey yazılmaz.
##
## Ölüm: XP / altın kaybı, ceset ve Hardcore ölümü yoktur (MissionState is_active'e bakar).
##
## Ağ notu: bütün kararlar sadece sunucuda verilir (multiplayer.is_server()). İstemciye hazır özet (view) ve
## sonuç kartı RPC ile gider; istemci sadece "Hazırım" der. Tek oyunculuda aynı kod çalışır.

enum Phase { OFF, BREAK, WAVE }
enum Mode { CURVE, BUDGET }

const GROUP: StringName = &"survival_run"
const MODE_NAMES: PackedStringArray = ["Eski eğri", "Tehdit bütçesi"]
## Test kaydındaki adlar.
const MODE_IDS: PackedStringArray = ["curve", "budget"]
const SEND_INTERVAL: float = 0.25
## Takılan düşmanın yeri bu aralıkla yeniden işaretlenir.
const MARK_INTERVAL: float = 2.0
const MARK_COLOR := Color(1.0, 0.35, 0.25)
const READY_ACTION: StringName = &"wave_start_now"


## Bir kahramanın deneme öncesi yapısı.
class Backup:
	extends RefCounted
	## Player. Oyundan çıkmış olabilir, kullanmadan önce is_instance_valid ile bak.
	var player: Variant
	var hero: ArpgHeroData
	## Kahraman -> StatBlock (stat, feat, ağaç, takılı yetenekler). Kopya değil, asılları.
	var stat_blocks: Dictionary
	var level: int
	var xp: int
	var xp_to_next: int
	var gold: int
	var potions: int
	var xp_multiplier: float


## Ekranda gösterilen özet. Sunucuda hesaplanır, istemcide sunucudan gelir. Boşsa deneme yok.
var view: Dictionary = {}
var card: SurvivalResultCard

# --- Sadece sunucuda dolar ---
var phase: Phase = Phase.OFF
## F2'de seçilen mod. Sıradaki denemede geçerlidir.
var selected_mode: Mode = Mode.CURVE
## Süren denemenin modu, deneme boyunca değişmez.
var mode: Mode = Mode.CURVE
## Süren dalga, moladaysa sıradaki. Deneme yoksa null.
var wave: SurvivalWave
var elapsed: float = 0.0
## Başlamış son dalganın numarası.
var reached_wave: int = 0
## Denemenin en iyi 5 listesindeki kimliği: her dalga sonunda aynı satır yenilenir.
var _run_id: String = ""

var _map: CombatTestMap
var _director: HordeDirector
var _curve: SurvivalCurve
var _budget: ThreatBudget
var _backups: Array[Backup] = []
var _break_left: float = 0.0
## Kimsenin hasar almadığı süre.
var _idle_time: float = 0.0
## "Hazırım" diyen oyuncuların peer id'leri.
var _ready_players: Array[int] = []
var _last_to_die: Player
var _send_timer: float = 0.0
## Yerelde: haritaya son işaret konalı geçen süre.
var _mark_timer: float = 0.0
## Yerelde: adı ekranda büyük yazılmış son dalga. -1: deneme yok.
var _shown_wave: int = -1


## Bir deneme sürüyor mu? (Sunucuda anlamlıdır.)
static func is_active_in(tree: SceneTree) -> bool:
	var run := tree.get_first_node_in_group(GROUP) as SurvivalRun
	return run != null and run.is_active()


## add_child'dan önce çağrılır.
func setup(map: CombatTestMap, director: HordeDirector, mission: MissionState) -> void:
	_map = map
	_director = director
	mission.mission_ended.connect(_on_mission_ended)
	director.run_ended.connect(finish.bind("aborted"))


func _ready() -> void:
	add_to_group(GROUP)
	_curve = load(SurvivalCurve.PATH) as SurvivalCurve
	_budget = load(ThreatBudget.PATH) as ThreatBudget
	card = SurvivalResultCard.new()
	card.name = "SurvivalResultCard"
	card.debug_panel = _map.get_node_or_null("CombatDebugPanel/Panel") as Control
	add_child(card)
	if multiplayer.is_server():
		_map.get_node("Enemies").child_entered_tree.connect(_on_enemy_entered)


func is_active() -> bool:
	return phase != Phase.OFF


# --- Başlatma ve bitirme (sunucu) ---

## Sunucuda çalışır: denemeyi başlatır. Olmazsa nedeni döner.
func start() -> String:
	if not multiplayer.is_server():
		return "Denemeyi sadece host başlatır."
	if is_active():
		return "Deneme zaten sürüyor."
	if _map.get_real_players().any(func(p: Player) -> bool: return p.health.is_dead()):
		return "Ölü oyuncu varken deneme başlamaz. Önce görev bitsin (F2 > Düşme)."
	_director.reset_run()
	mode = selected_mode
	_director.is_survival = true
	_director.survival_siege = mode == Mode.BUDGET
	_map.clear_enemies()
	elapsed = 0.0
	reached_wave = 0
	_run_id = "%s_%d" % [Time.get_datetime_string_from_system(), Time.get_ticks_msec()]
	_last_to_die = null
	_backups.clear()
	for player: Player in _map.get_all_players():
		_begin_player(player, 1)
	if _map.metrics != null:
		_map.metrics.start()
	_start_break(1)
	return ""


## Sunucuda çalışır: denemeyi bitirir, sonucu yazar ve herkesin eski yapısını geri verir.
## reason: "party_died", "mission_finished", "survival_stopped" ya da "aborted" (sonuç yazılmaz).
func finish(reason: String) -> void:
	if not multiplayer.is_server() or not is_active():
		return
	var result: Dictionary = {}
	if reached_wave > 0 and reason != "aborted":
		# Yapılar geri gelmeden önce: kayıt denemenin yapısını göstersin.
		result = _build_result(reason)
		if _map.metrics != null:
			_map.metrics.finish(reason, result)
	elif _map.metrics != null:
		_map.metrics.reset()  # Hiç dalga gelmedi ya da yarıda kesildi: kaydedilmez.
	phase = Phase.OFF
	wave = null
	_director.reset_run()
	_map.clear_enemies()
	for backup: Backup in _backups:
		if is_instance_valid(backup.player):
			_restore(backup)
	_backups.clear()
	_publish_view()
	if result.is_empty():
		return
	var scores: Dictionary = SurvivalScores.add(result)
	_client_show_result.rpc_id(1, result, scores)
	for peer_id: int in _map.get_ready_peers():
		_client_show_result.rpc_id(peer_id, result, scores)


## Dalga bitti: o ana kadarki sonucu diske yazar. Oyun kapansa ya da menüye dönülse de bu kalır.
func _save_progress() -> void:
	if reached_wave <= 0:
		return
	var result: Dictionary = _build_result(TestRecord.IN_PROGRESS)
	if _map.metrics != null:
		_map.metrics.save_progress(result)
	SurvivalScores.add(result)


## MissionState'ten: parti öldü ya da görev F2'den bitirildi.
func _on_mission_ended() -> void:
	var is_wiped: bool = _map.get_real_players().all(func(p: Player) -> bool: return p.health.is_dead())
	finish("party_died" if is_wiped else "mission_finished")


## Sonuç kartında gösterilen ve test kaydına yazılan özet.
func _build_result(reason: String) -> Dictionary:
	var party: Array = []
	for player: Player in _map.get_all_players():
		var block: StatBlock = player.stat_block
		var stats: TestMetrics.PlayerStats = _map.metrics._get_stats(player) if _map.metrics != null else null
		var tree: Array = []
		for node_id: StringName in block.tree.tree_ranks if block.tree != null else {}:
			tree.append("%s %d" % [block.tree.data.find_node(node_id).display_name, block.tree.tree_ranks[node_id]])
		party.append({
			"peer_id": player.bot_id if player.is_bot() else player.get_multiplayer_authority(),
			"hero_id": player.arpg_hero_data.get_net_id(),
			"hero": player.arpg_hero_data.display_name,
			"is_bot": player.is_bot(),
			"level": player.level,
			"downs": stats.downs if stats != null else 0,
			"deaths": stats.deaths if stats != null else 0,
			"feats": block.feats.map(func(id: StringName) -> String: return FeatData.find(id).display_name),
			"tree": tree,
		})
	var killer: String = ""
	if reason == "party_died" and is_instance_valid(_last_to_die):
		killer = _last_to_die.get_meta(CombatLog.LAST_HIT_META, "")
	return {
		"run_id": _run_id,
		"mode": MODE_IDS[mode],
		"reason": reason,
		"wave": reached_wave,
		"seconds": snappedf(elapsed, 0.1),
		"killer_type": killer,
		"killer": _director.create_archetype(killer).display_name if not killer.is_empty() else "",
		"party": party,
	}


# --- Yapıyı saklama (sunucu) ---

## Yapıyı kenara koyar ve kahramanı boş yapıyla, verilen seviyede başlatır.
func _begin_player(player: Player, level: int) -> void:
	var backup := Backup.new()
	backup.player = player
	backup.hero = player.arpg_hero_data
	backup.stat_blocks = player._stat_blocks
	backup.level = player.level
	backup.xp = player.xp
	backup.xp_to_next = player.xp_to_next
	backup.gold = player.gold
	backup.potions = player.potions
	backup.xp_multiplier = player.debug_xp_multiplier
	_backups.append(backup)

	# Yeni sözlük: eski StatBlock'lar deneme boyunca değişmez. Yenisini apply_hero önerilen dağılımla açar.
	player._stat_blocks = {}
	player.level = level
	player.xp = 0
	player.xp_to_next = StatRules.xp_to_next(level)
	player.gold = 0
	player.refill_potions()
	player.remove_meta(CombatLog.LAST_HIT_META)
	if not player.is_bot():
		player.debug_xp_multiplier = 1.0
	_apply_fresh(player)
	if player.is_bot():
		AllyBot.setup_build(player, level)
	if not player.health.damaged.is_connected(_on_anyone_damaged):
		player.health.damaged.connect(_on_anyone_damaged)


func _restore(backup: Backup) -> void:
	var player := backup.player as Player
	player.arpg_hero_data = backup.hero
	player._stat_blocks = backup.stat_blocks
	player.level = backup.level
	player.xp = backup.xp
	player.xp_to_next = backup.xp_to_next
	player.gold = backup.gold
	player.potions = backup.potions
	player.debug_xp_multiplier = backup.xp_multiplier
	_apply_fresh(player)


## Kahramanı yeniden kurar: tam can ve mana, Yara ve hayatta kalma bonusu yok. Ölüyse canlanır.
func _apply_fresh(player: Player) -> void:
	player.halt()
	if player.health.is_dead():
		player.revive()
	else:
		player.apply_hero(player.arpg_hero_data, true)
	if player.effects != null:
		player.effects.clear()
	if player.downed != null:
		player.downed._update_state()
		player.downed.reset_wounds()
		player.downed._set_survival_steps(0)
		player.downed._survival_timer = 0.0


func _has_backup(player: Player) -> bool:
	return _backups.any(func(backup: Backup) -> bool: return is_same(backup.player, player))


## Sunucuda çalışır: deneme sürerken bağlanan oyuncu, partinin ortalama seviyesinde katılır. Puanları
## dağıtılmamıştır. Sonradan eklenen bot ilk molada katılır (_update_bots).
func on_player_joined(player: Player) -> void:
	if not multiplayer.is_server() or not is_active() or player.is_bot():
		return
	_begin_player(player, _get_average_level(player))


## Gerçek oyuncuların ortalama seviyesi. ignored sayılmaz.
func _get_average_level(ignored: Player = null) -> int:
	var total: int = 0
	var count: int = 0
	for player: Player in _map.get_real_players():
		if player != ignored:
			total += player.level
			count += 1
	return maxi(roundi(float(total) / float(maxi(count, 1))), 1)


# --- Akış (sunucu) ---

func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or not is_active():
		return
	# Parti ölüyken bekler, denemeyi MissionState bitirir.
	if not _map.get_real_players().any(func(p: Player) -> bool: return not p.health.is_dead()):
		return
	elapsed += delta
	if phase == Phase.BREAK:
		_break_left -= delta
		if _break_left <= 0.0 or _is_everyone_ready():
			_start_wave()
		return
	_idle_time += delta
	if _director.get_wave_remaining(wave.number) <= 0:
		_start_break(wave.number + 1)
	elif _idle_time >= _curve.stuck_skip_seconds:
		# Takılan düşman oyunu kilitlemesin. Yaşamaya devam eder ama artık beklenmez.
		_director.abandon_wave(wave.number)
		_start_break(wave.number + 1)


func _start_break(next_number: int) -> void:
	phase = Phase.BREAK
	if mode == Mode.BUDGET:
		wave = _get_budget_wave(next_number)
		_break_left = _curve.first_break_seconds if next_number <= 1 else _curve.break_seconds
	else:
		wave = _curve.get_wave(next_number)
		_break_left = _curve.get_break_seconds(next_number)
	_ready_players.clear()
	_save_progress()
	if next_number > 1:
		# Önce iyileşme: ölüp dönenler return_health ile kalsın.
		for player: Player in _map.get_all_players():
			if not player.is_down() and not player.health.is_dead():
				player.health.heal(roundi(float(player.health.max_health) * _curve.break_heal))
		_return_dead_players()
		_update_bots()
	_publish_view()


func _start_wave() -> void:
	# Parti molada değişmiş olabilir. Dalga geldikten sonra katılan, yaşayan düşmanı güçlendirmez.
	if mode == Mode.BUDGET:
		wave = _get_budget_wave(wave.number)
	else:
		wave = _curve.get_wave(wave.number, _director.get_player_count())
	phase = Phase.WAVE
	reached_wave = wave.number
	_idle_time = 0.0
	_director.send_survival_wave(wave)
	_publish_view()


func _get_budget_wave(number: int) -> SurvivalWave:
	return _budget.get_wave(number, _director.get_player_count(), _director.minion_sheets)


## Tamamen ölen oyuncu ve bot, parti dayandıysa molada yaşayan bir oyuncunun yanına döner.
func _return_dead_players() -> void:
	if _curve.return_health <= 0.0:
		return
	var alive: Array[Player] = _map.get_real_players().filter(func(p: Player) -> bool: return not p.health.is_dead())
	if alive.is_empty():
		return
	var nav_map: RID = _map.get_world_3d().navigation_map
	for player: Player in _map.get_all_players():
		if not player.health.is_dead():
			continue
		player.revive()
		player.global_position = HordeSpawner.get_ground_point(nav_map, alive[0].global_position + Vector3(1.5, 0.0, 0.0))
		player.halt()
		player.health.set_health(roundi(float(player.health.max_health) * _curve.return_health))


## Botlar XP almaz: her molada gerçek oyuncuların ortalama seviyesine gelir. Yerdeki bot sonraki molayı bekler.
func _update_bots() -> void:
	var level: int = _get_average_level()
	for bot: Player in _map.get_all_players():
		if not bot.is_bot() or bot.is_down() or bot.health.is_dead():
			continue
		if not _has_backup(bot):
			_begin_player(bot, level)
		elif bot.level != level:
			var ratio: float = float(bot.health.current_health) / float(bot.health.max_health)
			AllyBot.setup_build(bot, level)
			# Seviye atlamak canı doldurmasın.
			bot.health.set_health(roundi(float(bot.health.max_health) * ratio))


## Sunucuda çalışır: bu düşman denemenin dalgasındansa kahramana vereceği XP, değilse -1.
## Eski eğride dalganın payı, tehdit bütçesinde düşmanın gücüne göre (zayıf goblin ileride az XP verir).
func get_kill_xp(enemy: Enemy, player: Player) -> int:
	if not is_active() or not enemy.has_meta(HordeDirector.SURVIVAL_META):
		return -1
	var from_wave: SurvivalWave = enemy.get_meta(HordeDirector.SURVIVAL_META)
	if from_wave.is_budgeted():
		var xp: int = StatRules.kill_xp(enemy.sheet_level, player.level)
		return maxi(roundi(float(xp) * from_wave.kill_xp_multiplier), 1)
	return ceili(from_wave.get_levels_per_enemy() * float(player.xp_to_next))


## Sunucuda çalışır (CombatTestMap): son ölen, sonuç kartındaki son vuruş için.
func on_player_died(player: Player) -> void:
	if is_active() and not player.is_bot():
		_last_to_die = player


func _on_enemy_entered(node: Node) -> void:
	var enemy := node as Enemy
	if enemy != null:
		enemy.ready.connect(func() -> void: enemy.health.damaged.connect(_on_anyone_damaged), CONNECT_ONE_SHOT)


func _on_anyone_damaged(_amount: int, _is_critical: bool) -> void:
	_idle_time = 0.0


# --- Hazırım ---

## Yerelde çalışır: molada G tuşu.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(READY_ACTION) and view.get("phase", Phase.OFF) == Phase.BREAK:
		get_viewport().set_input_as_handled()
		press_ready()


## Yerelde çalışır: G ya da üst çubuktaki düğme.
func press_ready() -> void:
	_request_ready.rpc_id(1)


## Sunucuda çalışır: her oyuncu sadece kendisi için hazır diyebilir.
@rpc("any_peer", "call_local", "reliable")
func _request_ready() -> void:
	if not multiplayer.is_server() or phase != Phase.BREAK:
		return
	var sender_id: int = maxi(multiplayer.get_remote_sender_id(), 1)
	if sender_id not in _ready_players:
		_ready_players.append(sender_id)
		_publish_view()


## Mola, yaşayan bütün gerçek oyuncular hazırsa kısalır.
func _get_waited_players() -> Array[Player]:
	return _map.get_real_players().filter(func(p: Player) -> bool: return not p.health.is_dead())


func _is_everyone_ready() -> bool:
	return _get_waited_players().all(func(p: Player) -> bool: return p.get_multiplayer_authority() in _ready_players)


# --- Ekran ---

func _process(delta: float) -> void:
	if multiplayer.is_server() and is_active():
		_send_timer -= delta
		if _send_timer <= 0.0:
			_publish_view()
	_mark_stuck_enemies(delta)


func _publish_view() -> void:
	_send_timer = SEND_INTERVAL
	view = {}
	if is_active():
		var old_enemies: int = 0
		var stuck: PackedVector3Array = []
		var is_stuck: bool = phase == Phase.WAVE and _idle_time >= _curve.stuck_show_seconds
		for enemy: Enemy in _director.get_survival_enemies():
			if phase == Phase.BREAK or enemy.get_meta(HordeDirector.SURVIVAL_META).number != wave.number:
				old_enemies += 1
			elif is_stuck:
				stuck.append(enemy.global_position)
		var waited: Array[Player] = _get_waited_players()
		view = {
			"phase": phase,
			"number": wave.number,
			"name": wave.wave.display_name,
			"is_boss": wave.is_boss_wave(),
			"arrivals": wave.arrival_names,
			"elapsed": elapsed,
			"break_left": _break_left,
			"remaining": _director.get_wave_remaining(wave.number),
			"old_enemies": old_enemies,
			"stuck": stuck,
			"ready": waited.filter(func(p: Player) -> bool: return p.get_multiplayer_authority() in _ready_players).size(),
			"waited": waited.size(),
			"ready_peers": _ready_players.duplicate(),
		}
	_update_hud()
	for peer_id: int in _map.get_ready_peers():
		_client_set_view.rpc_id(peer_id, view)


## İstemcide çalışır, sadece sunucu çağırabilir.
@rpc("authority", "call_remote", "reliable")
func _client_set_view(new_view: Dictionary) -> void:
	view = new_view
	_update_hud()


## Her bilgisayarda, sadece sunucu çağırabilir.
@rpc("authority", "call_local", "reliable")
func _client_show_result(result: Dictionary, scores: Dictionary) -> void:
	card.show_result(result, scores)


## Yerelde çalışır: deneme yazıları için ayrı kutu yoktur, üst ortadaki çubuk kullanılır.
func _update_hud() -> void:
	var hud: ArenaHud = _map.hud
	if hud == null:
		return
	var is_running: bool = not view.is_empty()
	hud._enemies_label.visible = is_running
	hud._kills_label.visible = is_running
	hud._gold_top_label.visible = not is_running
	hud._skip_wave_button.visible = is_running and view["phase"] == Phase.BREAK
	if not is_running:
		hud._wave_label.text = "SAVAŞ TESTİ"
		_shown_wave = -1
		return
	if _shown_wave < 0:
		_shown_wave = 0
		card.hide()  # Yeni deneme başladı, eskisinin sonucu kapansın.
	var old_text: String = "  (+%d eski)" % view["old_enemies"] if view["old_enemies"] > 0 else ""
	hud._kills_label.text = HordeDirector.format_time(view["elapsed"])
	if view["phase"] == Phase.BREAK:
		hud._wave_label.text = "Sıradaki dalga: %d - %s" % [view["number"], view["name"]]
		hud._enemies_label.text = "%d sn%s" % [ceili(maxf(view["break_left"], 0.0)), old_text]
		var is_ready: bool = multiplayer.get_unique_id() in view["ready_peers"]
		hud._skip_wave_button.disabled = is_ready
		hud._skip_wave_button.text = "Hazırım (G)" if view["waited"] <= 1 else "%s %d/%d" % [
			"Bekleniyor" if is_ready else "Hazırım (G)", view["ready"], view["waited"]]
		return
	hud._wave_label.text = "Dalga %d - %s" % [view["number"], view["name"]]
	hud._enemies_label.text = "Kalan: %d%s%s" % [view["remaining"], old_text, _get_stuck_text()]
	if view["number"] != _shown_wave:
		_shown_wave = view["number"]
		var lines: PackedStringArray = ["DALGA %d: %s" % [view["number"], view["name"]]]
		if not view["arrivals"].is_empty():
			lines.append("%s geliyor!" % " + ".join(view["arrivals"]))
		hud._show_banner(hud._to_upper_tr("\n".join(lines)),
			Color(1.0, 0.28, 0.18) if view["is_boss"] else ArenaHud.COLOR_ACCENT)


## Takılan en yakın düşmanın uzaklığı, ör. ", en yakını 34 m". Takılan yoksa boş.
func _get_stuck_text() -> String:
	var nearest: float = INF
	if is_instance_valid(_map.local_player):
		for point: Vector3 in view["stuck"]:
			nearest = minf(nearest, _map.local_player.global_position.distance_to(point))
	return ", en yakını %d m" % roundi(nearest) if nearest < INF else ""


## Yerelde çalışır: takılan düşmanların yeri haritada ve yerde işaretlenir.
func _mark_stuck_enemies(delta: float) -> void:
	_mark_timer -= delta
	if _mark_timer > 0.0 or view.get("stuck", PackedVector3Array()).is_empty() or not is_instance_valid(_map.local_player):
		return
	_mark_timer = MARK_INTERVAL
	for point: Vector3 in view["stuck"]:
		get_tree().call_group(MobaMinimap.GROUP, &"add_ping", _map.local_player.arpg_hero_data.get_net_id(), MARK_COLOR, point)
