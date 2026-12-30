class_name CombatTestMap
extends CoopMap
## Savaş test haritalarının kök scripti (combat_test_01, issue #75).
##
## Harita scripts/tools/combat_test_builder.gd ile kurulur ve navmesh orada bake
## edilip sahneye kaydedilir. Navmesh boş kalmışsa (ör. biri sahneyi elle değiştirip
## bake etmeyi unuttuysa) burada, oyun açılırken bir kez bake edilir.
##
## Stat sistemi (issue #81) şimdilik sadece bu haritada açılır: kahraman, HUD ve
## C (karakter), V (feat) ve T (yetenek ağacı) ekranları burada bağlanır.
## Yere düşme (issue #85) de stat sistemiyle açılır, arayüzü DownedHud'dur. Ölüm bedeli, ceset ve
## görev sonu MissionState'tedir.
##
## Esc burada durdurma menüsünü (PauseMenu) açar. V, T ve C ekranları oyun durmuşken de çalışır.
##
## Co-op: ana menüdeki "HOST (savaş testi)" ile açılır (sadece debug build), ortak kod CoopMap'te.
##
## Ağ notu: navmesh her bilgisayarda aynı geometriden çıkar, oyunun doğrusunu
## değiştirmez. Bu yüzden is_server() kontrolü yoktur. Tek oyunculu modda da aynı.

const CHARACTER_SHEET_SCENE: PackedScene = preload("res://scenes/ui/character_sheet.tscn")
const FEAT_PICKER_SCENE: PackedScene = preload("res://scenes/ui/feat_picker.tscn")
const SKILL_TREE_SCENE: PackedScene = preload("res://scenes/ui/skill_tree_screen.tscn")
const PAUSE_MENU_SCENE: PackedScene = preload("res://scenes/ui/pause_menu.tscn")
## Vaelor'un boss ayarları (issue #159). Sadece bu harita ister; Bölüm I ve II'deki "miniboss" eskisi gibi kalır.
const VAELOR_PROFILE: BossProfile = preload("res://scripts/enemies/bosses/data/vaelor.tres")
## Goblinin üç kademesi (issue #168), Zehirci (issue #160) ve üç Goblin Şefi (issue #147). Sadece bu harita yükler.
const MINION_SHEETS: Array[MinionSheet] = [
	preload("res://scripts/enemies/sheets/data/goblin_raider.tres"),
	preload("res://scripts/enemies/sheets/data/goblin_warrior.tres"),
	preload("res://scripts/enemies/sheets/data/goblin_veteran.tres"),
	preload("res://scripts/enemies/sheets/data/goblin_poisoner.tres"),
	preload("res://scripts/enemies/sheets/data/goblin_shieldbearer.tres"),
	preload("res://scripts/enemies/sheets/data/goblin_healer.tres"),
	preload("res://scripts/enemies/sheets/data/goblin_charger.tres"),
	preload("res://scripts/enemies/sheets/data/goblin_area_mage.tres"),
	preload("res://scripts/enemies/sheets/data/goblin_chief_1.tres"),
	preload("res://scripts/enemies/sheets/data/goblin_chief_2.tres"),
	preload("res://scripts/enemies/sheets/data/goblin_chief_3.tres"),
]

## Gerçek oyuncular ve botlar birlikte.
const MAX_PARTY: int = HordeDirector.MAX_VIRTUAL_PLAYERS

@export var navigation_region: NavigationRegion3D

var mission: MissionState
var horde: HordeDirector
## Hayatta kalma denemesi (issue #146, F2 > Horde).
var survival: SurvivalRun
## Yerel HUD. İstemcide kahraman doğana kadar null.
var hud: ArenaHud
## Ölçümler (issue #86). Sadece debug build'de vardır, yoksa null.
var metrics: TestMetrics


func _ready() -> void:
	# İstemci kendi kahramanı doğana kadar host'un ölüm ekranını görmesin.
	if not multiplayer.is_server():
		_bind_local_nodes(null)
	var pause_menu: Node = PAUSE_MENU_SCENE.instantiate()
	add_child(pause_menu)
	# İlk çocuk: Esc'i açık ekranlar ve yetenek hedefleme önce görsün.
	move_child(pause_menu, 0)
	if multiplayer.is_server():
		get_tree().process_frame.connect(_sync_while_paused)

	mission = MissionState.new()
	mission.name = "MissionState"
	mission.setup(self, $Enemies, $DeathScreen as DeathScreen, ($Player as Player).position)
	add_child(mission)
	setup_coop($Player as Player, $Enemies)
	horde = HordeDirector.new()
	horde.name = "HordeDirector"
	horde.setup(self, $Enemies as Node3D)
	horde.boss_profiles[VAELOR_PROFILE.archetype_id] = VAELOR_PROFILE
	# İstemcide de: haritanın hazır olduğunu host'a bundan sonra bildirir, düşmanlar ondan sonra gelir (CoopMap).
	for sheet: MinionSheet in MINION_SHEETS:
		horde.minion_sheets[sheet.archetype_id] = sheet
	add_child(horde)
	# Ölçümden ve horde'dan önce bağlanır: sonuç, sayaçlar sıfırlanmadan ve yapılar geri gelmeden alınsın.
	survival = SurvivalRun.new()
	survival.name = "SurvivalRun"
	survival.setup(self, horde, mission)
	add_child(survival)
	mission.survival = survival
	if OS.is_debug_build():
		metrics = TestMetrics.new()
		metrics.name = "TestMetrics"
		metrics.setup(self, horde, mission)
		add_child(metrics)
		survival.card.metrics_panel = metrics.box.get_child(0) as Control
	# Ölçümden sonra bağlanır: kayıt, dalga sayaçları sıfırlanmadan alınsın.
	mission.mission_ended.connect(horde.end_run)
	($Enemies as Node).child_entered_tree.connect(_on_enemy_added)
	if navigation_region == null or navigation_region.navigation_mesh == null:
		return
	if navigation_region.navigation_mesh.get_polygon_count() > 0:
		return
	push_warning("CombatTestMap: navmesh boş, oyun açılırken bake ediliyor. Editörde 'Bake NavigationMesh' yapıp kaydedin.")
	# false: aynı karede bake et, böylece kahraman ve düşmanlar ilk karede yol bulur.
	navigation_region.bake_navigation_mesh(false)


## Sunucuda çalışır: oyun durunca kahramanların _process'i de durur. Durmuşken verilen puan ve
## seçilen feat istemcide hemen görünsün diye eşitlenen değerler buradan yenilenir.
func _sync_while_paused() -> void:
	if not multiplayer.is_server() or not get_tree().paused:
		return
	for player: Player in get_all_players():
		player._update_net_state()


## Sunucuda çalışır: her kahramanın stat ve yere düşme sistemini açar.
func _on_player_joined(player: Player) -> void:
	player.enable_stats()
	mission.on_player_joined(player)
	if metrics != null:
		metrics.on_player_joined(player)
	# Host'un kahramanı deneme düğümünden önce katılır.
	if survival != null:
		survival.on_player_joined(player)


## Sunucuda çalışır.
func _on_player_died(player: Player) -> void:
	survival.on_player_died(player)
	mission.on_player_died(player)


# --- Test botları (issue #87, F2 > Parti) ---

## Sunucuda çalışır: partiye bot ekler. Parti doluysa null.
func add_ally_bot(hero_id: String, level: int, behavior: AllyBot.Behavior) -> Player:
	if not multiplayer.is_server() or get_all_players().size() >= MAX_PARTY:
		return null
	var bot: Player = spawn_bot()
	bot.debug_xp_multiplier = 0.0  # Seviyesi test boyunca sabit kalsın.
	bot.apply_hero(HeroCatalog.get_by_id(hero_id), true)
	AllyBot.setup_build(bot, level)
	bot.global_position = HordeSpawner.get_ground_point(get_world_3d().navigation_map, bot.global_position)
	bot.halt()
	AllyBot.attach(bot, self, behavior)
	horde.apply_settings()  # Parti büyüdü: yaşayan düşmanlar da güçlensin.
	return bot


## Sunucuda çalışır.
func remove_bot(bot: Player) -> void:
	if multiplayer.is_server() and bot.is_bot():
		bot.queue_free()
		horde.apply_settings()


func remove_all_bots() -> void:
	for player: Player in get_all_players():
		remove_bot(player)


## Sunucuda çalışır: doğmuş bütün düşmanları ve yerdeki birikintileri siler.
func clear_enemies() -> void:
	if multiplayer.is_server():
		PoisonPuddle.clear_all(get_tree())
		for telegraph: Node in get_tree().get_nodes_in_group(Telegraph.GROUP):
			if not telegraph.get_parent() is Enemy:
				telegraph.queue_free()  # Sahibi ölmüş işaret.
	for node: Node in $Enemies.get_children():
		if node is Enemy and multiplayer.is_server():
			node.queue_free()


## Yerelde çalışır: ölen oyuncu, yaşayan bir müttefiki izler. Canlanınca kamera kendine döner.
func _process(_delta: float) -> void:
	if not is_instance_valid(local_player):
		return
	var watched: Player = local_player
	if local_player.health.is_dead():
		for player: Player in get_all_players():
			if not player.health.is_dead():
				watched = player
	($MobaCamera as MobaCamera).target = watched


## Ölüm ekranını ve kamerayı yerel kahramana bağlar.
func _bind_local_nodes(player: Player) -> void:
	($DeathScreen as DeathScreen).bind_player(player)
	($MobaCamera as MobaCamera).target = player


## Her bilgisayarda: HUD ve karakter ekranlarını kendi kahramanına bağlar.
func _on_local_player_ready(player: Player) -> void:
	if not multiplayer.is_server():
		_bind_local_nodes(player)
	hud = ArenaHud.new()
	hud.name = "ArenaHud"
	add_child(hud)
	hud.bind(player, null)
	# Arena'nın kahraman seçme ekranı burada gerekmez: kahraman F2 ya da 1/2/3 ile değişir.
	hud._hero_select_overlay.hide()
	hud._wave_label.text = "SAVAŞ TESTİ"
	hud._enemies_label.hide()
	hud._kills_label.hide()
	# Sadece hayatta kalma molasında görünür.
	hud._skip_wave_button.pressed.connect(func() -> void: survival.press_ready())

	var downed_hud := DownedHud.new()
	downed_hud.name = "DownedHud"
	add_child(downed_hud)
	downed_hud.bind(player)

	var status_hud := StatusHud.new()
	status_hud.name = "StatusHud"
	add_child(status_hud)
	status_hud.bind(player)

	var sheet := CHARACTER_SHEET_SCENE.instantiate() as CharacterSheet
	sheet.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(sheet)
	sheet.bind(player)

	var picker := FEAT_PICKER_SCENE.instantiate() as FeatPicker
	picker.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(picker)
	picker.bind(player)

	var tree_screen := SKILL_TREE_SCENE.instantiate() as SkillTreeScreen
	tree_screen.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(tree_screen)
	tree_screen.bind(player)

	var card := LevelUpCard.new()
	card.name = "LevelUpCard"
	card.process_mode = Node.PROCESS_MODE_ALWAYS
	card.debug_panel = get_node_or_null("CombatDebugPanel/Panel") as Control
	add_child(card)
	card.bind(player)


## F2 panelinden doğan düşmanlar ölünce kahramanlar XP ve altın alsın.
func _on_enemy_added(node: Node) -> void:
	var enemy := node as Enemy
	if enemy != null and multiplayer.is_server():
		enemy.killed.connect(_on_enemy_killed)


## Sunucuda çalışır.
## XP, tipteki sabit sayı yerine düşmanın gücüne ve her kahramanın seviyesine göredir (issue #82).
func _on_enemy_killed(enemy: Enemy, gold_reward: int, xp_reward: int) -> void:
	if not multiplayer.is_server():
		return
	var stats: CombatStats = CombatStats.find(enemy)
	for player: Player in get_all_players():
		var xp: int = xp_reward
		var survival_xp: int = survival.get_kill_xp(enemy, player)
		if survival_xp >= 0:
			xp = survival_xp
		elif stats != null and player.stat_block != null:
			xp = roundi(float(StatRules.kill_xp(stats.challenge_rating, player.level)) * stats.xp_multiplier)
		player.add_rewards(gold_reward, xp)
