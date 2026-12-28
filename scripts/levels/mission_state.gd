class_name MissionState
extends Node
## Görevin ölüm kuralları (issue #85): XP ve altın kaybı, cesetler, bütün partinin ölmesi, görev sonu
## ve yeni karakter seçimi. Normal / Hardcore ayarı GameRules.death_mode'dadır.
## Haritanın altına "MissionState" adıyla eklenir, setup() ile bağlanır (CombatTestMap).
##
## Test botları (issue #87) görev kurallarına girmez: ölünce bedel, ceset ve yeni karakter seçimi yoktur, görev
## bitince canlanırlar. Görev, bütün gerçek oyuncular ölünce başarısız olur. Botlar dahil ayakta kimse kalmadıysa
## yerdeki oyuncular beklemeden ölür (issue #147), yoksa Stabil olan sonsuza kadar yerde kalırdı.
##
## Hayatta kalma denemesinde (SurvivalRun, issue #146) ölümün bedeli ve ceset yoktur, Hardcore da geçmez.
##
## Ağ notu: bütün kararlar sadece sunucuda verilir (multiplayer.is_server()). İstemciye ölüm yazısı,
## ceset listesi ve seçim ekranı RPC ile gider; istemci sadece seçtiği kahramanı bildirir ve sunucu
## bunu kontrol eder. Tek oyunculuda bu bilgisayar istemcisi olmayan bir host'tur.

## Sunucuda: görev bitti (parti öldü ya da başarıyla), düşmanlar silinmek üzere (issue #86).
signal mission_ended

const GROUP: StringName = &"mission_state"
## Bütün parti öldükten kaç saniye sonra başlangıca dönülür (yazı okunsun).
const WIPE_DELAY: float = 3.0

## Haritada hayatta kalma modu yoksa null.
var survival: SurvivalRun

var _map: CoopMap
var _enemies: Node
var _death_screen: DeathScreen
var _hero_screen: NewHeroScreen
var _start_position: Vector3
var _wipe_timer: float = 0.0

# --- Sadece sunucuda dolar ---
## Hardcore'da ölenler (Player -> true). Ayar sonradan değişse de ölüm kalıcı kalır.
var _lost_players: Dictionary = {}
## Normal modda son ölümün kaybı (Player -> yazı), parti düşünce de gösterilir.
var _loss_texts: Dictionary = {}
## Yeni karakter seçmesi beklenenler: Player -> {"level": int, "options": Array}.
var _choosing: Dictionary = {}
## Cesetler: id -> {"owner": Player, "name": String, "position": Vector3, "xp": int, "gold": int}.
var _corpses: Dictionary = {}
var _next_corpse_id: int = 1

## Her bilgisayarda: cesetlerin görüntüsü (id -> HeroCorpse).
var _corpse_nodes: Dictionary = {}


func setup(map: CoopMap, enemies: Node, death_screen: DeathScreen, start_position: Vector3) -> void:
	_map = map
	_enemies = enemies
	_death_screen = death_screen
	_death_screen.auto_restart = false
	_start_position = start_position


func _ready() -> void:
	add_to_group(GROUP)
	_hero_screen = NewHeroScreen.new()
	_hero_screen.name = "NewHeroScreen"
	_hero_screen.hero_chosen.connect(func(hero_id: String) -> void: _request_new_hero.rpc_id(1, hero_id))
	add_child(_hero_screen)


# --- Sunucu ---

## Sunucuda çalışır: yeni oyuncu geldi, yerdeki cesetleri görsün.
func on_player_joined(player: Player) -> void:
	if not multiplayer.is_server():
		return
	if player.downed != null and not player.is_bot():
		player.downed.interact_pressed.connect(_try_take_corpse.bind(player))
	_sync_corpses()


## Sunucuda çalışır: Normal'de bedeli alır ve ceset bırakır, Hardcore'da karakteri kalıcı öldürür.
func on_player_died(player: Player) -> void:
	if not multiplayer.is_server() or player.is_bot():
		return
	if _is_survival():
		_show_death(player, "Öldün", "Bu denemede kaybın yok. Partin dayanırsa sıradaki molada dönersin.")
		return
	if GameRules.death_mode == GameRules.DeathMode.HARDCORE:
		_lost_players[player] = true
		_show_death(player, "Öldün", "Karakterin kalıcı olarak öldü. Görev bitince yeni bir karakter seçeceksin.")
		return
	var loss: Vector2i = player.take_death_penalty()
	if loss != Vector2i.ZERO:
		_corpses[_next_corpse_id] = {
			"owner": player, "name": player.arpg_hero_data.display_name,
			"position": player.global_position, "xp": loss.x, "gold": loss.y,
		}
		_next_corpse_id += 1
		_sync_corpses()
	_loss_texts[player] = "Kaybın: %d XP, %d altın. Cesedin alınırsa %%%d'i geri gelir." % [
		loss.x, loss.y, roundi(StatRules.get_rules().corpse_recovery * 100.0)]
	_show_death(player, "Öldün", "%s\nGörev bitince geri döneceksin." % _loss_texts[player])


## Sunucuda çalışır: oynayan herkes öldüyse kısa süre sonra görevi bitirir.
func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	var playing: Array[Player] = _map.get_real_players().filter(func(p: Player) -> bool: return not _choosing.has(p))
	_end_hopeless_fight()
	if playing.is_empty() or playing.any(func(p: Player) -> bool: return not p.health.is_dead()):
		_wipe_timer = 0.0
		return
	if _wipe_timer == 0.0:
		for p: Player in playing:
			if _is_survival():
				_show_death(p, "Deneme bitti", "Bütün parti öldü. Eski yapın geri geliyor.")
			elif _lost_players.has(p):
				_show_death(p, "Görev başarısız", "Bütün parti öldü. Yeni bir karakter seçeceksin.")
			else:
				_show_death(p, "Parti düştü", "%s\nSon kayda dönülüyor, cesedin yerinde duruyor." % _loss_texts.get(p, ""))
	_wipe_timer += delta
	if _wipe_timer >= WIPE_DELAY:
		_wipe_timer = 0.0
		_end_mission()


## Sunucuda çalışır: herkes yerdeyse ve hiçbir oyuncu İkinci Nefes kullanamıyorsa yerdeki oyuncular ölür.
## Aciz ve İnatçı ayakta sayılır. Botlar İkinci Nefes kullanmaz, ama ayaktaki bot oyuncuyu kaldırabilir.
func _end_hopeless_fight() -> void:
	if _map.get_all_players().any(func(p: Player) -> bool: return p.health.can_be_hit()):
		return
	var lying: Array[Player] = _map.get_real_players().filter(func(p: Player) -> bool: return p.is_lying())
	if lying.any(func(p: Player) -> bool: return p.downed.has_second_wind):
		return
	for player: Player in lying:
		player.health.set_health(player.health.death_threshold)


func _is_survival() -> bool:
	return survival != null and survival.is_active()


## Sunucuda çalışır: görev başarıyla bitti (F2 paneli, ileride görev sistemi). Alınmayan cesetler kaybolur.
func finish_mission() -> void:
	if not multiplayer.is_server():
		return
	_corpses.clear()
	_sync_corpses()
	_end_mission()


## Yeni bölüm başlar: Hardcore'da ölenler yeni karakter seçer, diğerleri tam canla başlangıca döner.
func _end_mission() -> void:
	mission_ended.emit()
	for node: Node in _enemies.get_children():
		if node is Enemy:
			node.queue_free()
	var new_level: int = _get_new_character_level()
	for player: Player in _map.get_all_players():
		if _choosing.has(player):
			continue
		if _lost_players.has(player):
			_lost_players.erase(player)
			_ask_new_hero(player, new_level)
		else:
			_return_to_start(player)


## Yeni karakter, partinin ortalama seviyesinin 1 altından başlar.
func _get_new_character_level() -> int:
	var players: Array[Player] = _map.get_real_players()
	var total: int = 0
	for player: Player in players:
		total += player.level
	return maxi(floori(float(total) / float(players.size())) - 1, 1)


func _return_to_start(player: Player) -> void:
	player.revive()  # Ölü değilse bir şey yapmaz.
	if player.downed != null:
		player.downed.reset_wounds()
	player.health.heal(player.health.max_health - player.health.current_health)
	player.abilities.restore_mana(player.abilities.max_mana)
	var index: int = _map.get_all_players().find(player)
	player.global_position = _start_position + Vector3(1.5 * float(index), 0.0, 0.0)
	player.halt()


func _ask_new_hero(player: Player, new_level: int) -> void:
	player.lose_current_hero()
	var options: Array = []
	for hero: ArpgHeroData in HeroCatalog.get_all_heroes():
		if hero.id not in player.lost_hero_ids:
			options.append(hero.id)
	options.append(HeroCatalog.create_mercenary().get_net_id())
	_choosing[player] = {"level": new_level, "options": options}
	_client_choose_hero.rpc_id(player.get_multiplayer_authority(), options, new_level)


## Sunucuda çalışır: sadece seçim bekleyen oyuncudan, sadece ona sunulan seçenek kabul edilir.
@rpc("any_peer", "call_local", "reliable")
func _request_new_hero(hero_id: String) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = maxi(multiplayer.get_remote_sender_id(), 1)
	for player: Player in _map.get_real_players():
		if player.get_multiplayer_authority() != sender_id or not _choosing.has(player):
			continue
		var choice: Dictionary = _choosing[player]
		if hero_id not in choice["options"]:
			return
		_choosing.erase(player)
		player.start_new_character(HeroCatalog.get_by_net_id(hero_id), choice["level"])
		_return_to_start(player)
		_client_hero_ready.rpc_id(sender_id)
		return


## Sunucuda çalışır: en yakındaki cesedi alır, kaybın bir kısmını sahibine geri verir.
func _try_take_corpse(taker: Player) -> void:
	if _is_survival():
		return  # Geri gelen XP ve altın, deneme bitince silinirdi.
	var nearest_id: int = 0
	var nearest_distance: float = StatRules.get_rules().revive_range
	for id: int in _corpses:
		var offset: Vector3 = _corpses[id]["position"] - taker.global_position
		offset.y = 0.0
		if offset.length() <= nearest_distance:
			nearest_distance = offset.length()
			nearest_id = id
	if nearest_id == 0:
		return
	var corpse: Dictionary = _corpses[nearest_id]
	_corpses.erase(nearest_id)
	_sync_corpses()
	if not is_instance_valid(corpse["owner"]):
		return  # Sahibi oyundan çıkmış.
	var ratio: float = StatRules.get_rules().corpse_recovery
	var xp: int = roundi(float(corpse["xp"]) * ratio)
	var gold: int = roundi(float(corpse["gold"]) * ratio)
	(corpse["owner"] as Player).restore_death_penalty(xp, gold)
	VfxHelper.spawn_floating_text(taker.get_parent(), corpse["position"] + Vector3.UP, "+%d XP, +%d altın (%s)" % [xp, gold, corpse["name"]], HeroCorpse.COLOR, true)


func _show_death(player: Player, title: String, detail: String) -> void:
	_client_show_death.rpc_id(player.get_multiplayer_authority(), title, detail)


func _sync_corpses() -> void:
	var list: Array = []
	for id: int in _corpses:
		list.append([id, _corpses[id]["name"], _corpses[id]["position"]])
	_client_set_corpses(list)
	for peer_id: int in _map.get_ready_peers():
		_client_set_corpses.rpc_id(peer_id, list)


# --- Her bilgisayarda (sadece sunucu çağırabilir) ---

@rpc("authority", "call_local", "reliable")
func _client_show_death(title: String, detail: String) -> void:
	_death_screen.show_message(title, detail)


## list: [id, kahraman adı, konum] üçlüleri. Listede olmayan ceset silinir.
@rpc("authority", "call_remote", "reliable")
func _client_set_corpses(list: Array) -> void:
	var alive_ids: Array = list.map(func(entry: Array) -> int: return entry[0])
	for id: int in _corpse_nodes.keys():
		if id not in alive_ids:
			_corpse_nodes[id].queue_free()
			_corpse_nodes.erase(id)
	for entry: Array in list:
		if _corpse_nodes.has(entry[0]):
			continue
		var corpse := HeroCorpse.new()
		corpse.hero_name = entry[1]
		corpse.position = entry[2]
		_map.add_child(corpse)
		_corpse_nodes[entry[0]] = corpse


@rpc("authority", "call_local", "reliable")
func _client_choose_hero(hero_ids: Array, new_level: int) -> void:
	_hero_screen.open(hero_ids, new_level)


## Seçim kabul edildi. Puanlar henüz istemciye eşitlenmediği için (#94) karakter ekranı sadece host'ta açılır.
@rpc("authority", "call_local", "reliable")
func _client_hero_ready() -> void:
	_hero_screen.hide()
	if multiplayer.is_server():
		get_tree().call_group(CharacterSheet.GROUP, &"open")
