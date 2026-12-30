class_name Player
extends CharacterBody3D
## Dota 2 tarzı tıkla-yürü ve yetenek kullanan oyuncu kahramanı.
##
## - Sağ tık zemine: yürür ve sarı tıklama halkası gösterir.
## - Sağ tık düşmana: saldırı menziline yürür ve otomatik saldırır (yakın veya menzilli).
## - S tuşu: hareketi ve saldırıyı hemen durdurur.
## - A + sol tık (attack-move): hedefe yürürken menzile giren en yakın düşmana saldırır.
## - Q / W / E / R: kahramanın yeteneklerini hedefleyip (veya anında) kullanır;
##   sağ tık / Esc hedeflemeyi iptal eder.
## - Alt + sol tık: o noktaya ping atar, bütün oyuncular görür (mini haritada da çalışır).
## - 1 / 2 / 3 / 4 / 5: test için kahramanlar arasında (Barok, Veyra, Solarion, Korgath, Aelira) anında geçiş.
##
## Ağ notu: istemci sadece emri (tıklanan nokta / hedef / dur / yetenek) sunucuya RPC
## ile gönderir; hareket, hedef seçimi, hasar ve yetenekler yalnızca sunucuda hesaplanır.
## Co-op'ta (karar kaydı 0005) sunucu kahramanın durumunu (konum, dönüş, kahraman, can,
## mana, ilerleme, bekleme süreleri) NetSync düğümüyle istemcilere gönderir; istemcide
## net_* özelliklerinin setter'ları bunu bileşenlere uygular ve arayüz sinyallerini yayar.

## Karakterin yürüme hızı.
@export_range(0.5, 20.0, 0.1, "suffix:m/s") var move_speed: float = 5.0

## Karakterin yeni yöne ne kadar çabuk döndüğü. Büyüdükçe daha keskin döner.
@export_range(1.0, 30.0, 0.5) var turn_speed: float = 12.0

## Saldırı-yürüyüş (A + sol tık) sırasında düşmanın otomatik hedefleneceği mesafe.
@export_range(0.5, 30.0, 0.5, "suffix:m") var attack_move_acquire_range: float = 6.5

## Can sıfıra inince bir kez yayılır (sunucuda). DeathScreen bunu dinler.
signal died
signal hero_changed(hero: ArpgHeroData)
signal targeting_skill_changed(skill_index: int)
signal progression_changed(level: int, xp: int, xp_to_next: int, gold: int)
signal potions_changed(current_potions: int, max_potions: int)
signal equipment_changed(equipped: Dictionary)
signal backpack_changed(backpack: Array[LootItem])
signal upgrades_changed(weapon_lvl: int, armor_lvl: int)
signal evade_changed(charges: int, max_charges: int, recharge_ratio: float)
signal shrine_buff_changed(buff_label: String, remaining: float, accent: Color)
signal massacre_changed(streak: int, time_left: float, max_time: float)
signal talents_changed(skill_points: int, talents: Dictionary)
signal legendary_picked_up
## Stat sistemi: puan, ırk, geçmiş, seviye ya da kahraman değişti (sunucuda, issue #81).
signal stats_refreshed
## Co-op'ta ölen kahraman canlandı (sunucuda ve istemcilerde yayılır).
signal revived

## Fare altındaki düşmana kaç saniyede bir bakılır (imleç için).
const ENEMY_HOVER_INTERVAL: float = 0.05
const CHASE_REPATH_DISTANCE: float = 0.25
const MAX_POTIONS: int = 5
const MAX_BACKPACK: int = 12
const MAX_EVADE_CHARGES: int = 2
const BASE_EVADE_COOLDOWN: float = 4.0
const EVADE_DISTANCE: float = 5.4
const MASSACRE_WINDOW: float = 5.0
## Av İşareti'nin süresi (issue #87).
const MARK_SECONDS: float = 5.0
const POTION_SHOP_COST: int = 40
const GAMBLE_SHOP_COST: int = 160
## Bir oyuncunun iki pingi arasındaki en az süre.
const PING_COOLDOWN_MSEC: int = 400
## Mini haritada tıklanan yerin yüksekliği, bu kadar yukarıdan ve aşağıdan navmesh'e bakılarak bulunur.
const GROUND_PROBE_HEIGHT: float = 100.0

@onready var _nav_agent: NavigationAgent3D = $NavigationAgent3D
@onready var _click_indicator: ClickIndicator3D = $ClickIndicator
@onready var _mesh: MeshInstance3D = $MeshInstance3D
@onready var _attack: MeleeAttack = $MeleeAttack
@onready var health: Health = $Health

var abilities: HeroAbilityController
var arpg_hero_data: ArpgHeroData
var level: int = 1
var xp: int = 0
var xp_to_next: int = 100
var gold: int = 0
var potions: int = 3
var equipped_items: Dictionary = {}
var backpack: Array[LootItem] = []
var weapon_upgrade_level: int = 0
var armor_upgrade_level: int = 0
var skill_points: int = 0
var talents: Dictionary = {"might": 0, "vitality": 0, "agility": 0, "wisdom": 0}
var evade_charges: int = MAX_EVADE_CHARGES
var evade_recharge_timer: float = 0.0
var frenzy_timer: float = 0.0
var protection_timer: float = 0.0
var greed_timer: float = 0.0
var massacre_streak: int = 0
var massacre_timer: float = 0.0
var controls_locked: bool = false
## Sinematik kilidi (issue #169): set_cinematic_lock ile değişir. controls_locked'dan ayrıdır, onu Arena
## ve sefer bölümleri kullanıyor. Ölüm ve canlanma bunu değiştirmez.
var is_cinematic_locked: bool = false
## Stat sistemi (issue #81). null: kapalı, kahraman eski değerleriyle oynanır.
## enable_stats() ile açılır. Şimdilik sadece combat_test_01 açıyor.
var stat_block: StatBlock
var _stats_enabled: bool = false
## Feat'lerin savaş etkileri (issue #83). Stat sistemi kapalıyken null.
var _feat_effects: FeatEffects
## Yere düşme durumu (issue #85). Stat sistemi kapalıysa null: can 0 olunca eskisi gibi ölür.
var downed: DownedState
## Zehir, sersemletme, yavaşlatma ve korku (issue #160). Stat sistemi kapalıysa null: etkiler işlemez.
var effects: HeroStatusEffects
## Hardcore'da ölen kahramanlar (sunucuda): 1-5 ile bunlara dönülemez.
var lost_hero_ids: Array[String] = []
## Test botunun numarası (issue #87, AllyBot): eksi sayı. 0: gerçek oyuncu. Gerçek peer id'leri hep artı
## olduğu için çakışmaz. rpc_id'de asla kullanma: botun yetkisi sunucudadır (1).
var bot_id: int = 0
## F2 panelinin XP çarpanı (issue #82). Normal oyunda hep 1.
var debug_xp_multiplier: float = 1.0
## Kahraman değişip geri gelince seçilen puanlar kaybolmasın: kahraman id -> StatBlock.
var _stat_blocks: Dictionary = {}

# --- Co-op eşitleme (karar kaydı 0005) ---
## Sunucudan istemcilere eşitlenen özellikler (NetSync düğümünün ayarı).
const NET_SYNC_PROPERTIES: PackedStringArray = [
	".:position", ".:rotation", ".:velocity", ".:net_hero_id", ".:net_vitals",
	".:net_mana", ".:net_progress", ".:net_cooldowns", ".:net_downed",
	".:net_aura", ".:net_passive", ".:net_evade", ".:net_siege", ".:net_effects",
	# En sonda: ekranlar yenilenirken can ve seviye de gelmiş olsun.
	".:net_build",
]
## Sunucu _update_net_state ile doldurur; istemcide setter'lar uygular. Boş / -1: henüz gelmedi.
var net_hero_id: String = "":
	set(value):
		net_hero_id = value
		_apply_net_hero()
## (can, en yüksek can, kalkan, ölüm sınırı). Can eksi olabilir; en yüksek can -1: henüz gelmedi.
var net_vitals: Vector4i = Vector4i(-1, -1, 0, 0):
	set(value):
		net_vitals = value
		_apply_net_vitals()
## (mana, en yüksek mana)
var net_mana: Vector2 = Vector2(-1.0, -1.0):
	set(value):
		net_mana = value
		_apply_net_mana()
## [seviye, xp, sonraki seviye xp, altın, iksir]
var net_progress: PackedInt32Array = PackedInt32Array():
	set(value):
		net_progress = value
		_apply_net_progress()
var net_cooldowns: PackedFloat32Array = PackedFloat32Array():
	set(value):
		net_cooldowns = value
		_apply_net_cooldowns()
## DownedState.to_net. Boş: yere düşme sistemi kapalı.
var net_downed: PackedFloat32Array = PackedFloat32Array():
	set(value):
		net_downed = value
		_apply_net_downed()
## Yaydığı auranın yarıçapı (PartyAura halkası). 0: aura yok.
var net_aura: float = 0.0:
	set(value):
		net_aura = value
		_apply_net_aura()
## Pasif yetenek yükü (HeroAbilityController.passive_counter).
var net_passive: int = -1:
	set(value):
		net_passive = value
		_apply_net_passive()
## (kaçınma yükü, sıradaki yükün kalan bekleme oranı 0-1; evade_changed ile aynı anlamda)
var net_evade: Vector2 = Vector2(-1.0, 0.0):
	set(value):
		net_evade = value
		_apply_net_evade()
## Kuşatma bonusu (issue #147): dibindeki düşmanların ona yakın dövüş bonusu. 0: kuşatılmadı.
## Sunucuda HordeDirector yazar, her bilgisayarda can barının yanında görünür.
var net_siege: int = 0:
	set(value):
		net_siege = value
		if is_node_ready():
			($HealthBar as HealthBar).siege_bonus = value
## HeroStatusEffects.to_net. Boş: etkiler kapalı.
var net_effects: PackedFloat32Array = PackedFloat32Array():
	set(value):
		net_effects = value
		_apply_net_effects()
## StatSync.pack: stat, feat ve yetenek ağacı (issue #94). Boş: stat sistemi kapalı.
var net_build: PackedByteArray = PackedByteArray():
	set(value):
		net_build = value
		_apply_net_build()
## Sunucuda: stat değişti, net_build yeniden paketlenecek.
var _is_build_dirty: bool = true
var _net_sync: MultiplayerSynchronizer

## Fare altındaki düşmana (imleç için) ne zaman tekrar bakılacak.
var _enemy_hover_timer: float = 0.0
var _awaiting_attack_move_click: bool = false
var _aiming_skill_index: int = -1
var _attack_target: Enemy
var _has_attack_target: bool = false
var _attack_move_active: bool = false
var _attack_move_destination: Vector3 = Vector3.ZERO
var _pending_interactable: InteractableProp = null
var _pending_breakable: BreakableProp = null
var _ranged_cooldown: float = 0.0

# Yakın dövüş vuruşu (sunucuda): savurma başlar, hasar _swing_timer bitince verilir.
## Savurma sürerken hedef bu kadar uzaklaşsa da vuruş sayılır (m).
const SWING_RANGE_TOLERANCE: float = 0.65
## Bu süre vurmayınca kombo başa döner (sn).
const COMBO_RESET_TIME: float = 1.5
## Kılıç izi isabetten bu kadar önce başlar (sn).
const SLASH_ARC_LEAD: float = 0.05
const SLASH_COLORS: Dictionary = {"barok": Color(1.0, 0.66, 0.2), "korgath": Color(0.95, 0.2, 0.1)}
var _swing_target: Enemy
var _is_swinging: bool = false
var _swing_timer: float = 0.0
var _has_swing_arc: bool = false
## Yürürken vurma (Vur-Kaç feat'i): yürüme emri bu savurmayı iptal etmez.
var _is_swing_mobile: bool = false
var _combo_step: int = 0
var _combo_timer: float = 0.0
## Yetenek hazırlanırken gelen yeni yetenek ya da takla emri, büyü çıkınca çalışır (sunucuda).
var _buffered_order: Callable
var _hold_move_timer: float = 0.0
## Sol tuşa dünyada mı basıldı? Menüde ya da açılır listede başlayan basış yürütmez.
var _hold_move_armed: bool = false
## Sunucuda: bu oyuncunun son pinginin zamanı.
var _last_ping_msec: int = -PING_COOLDOWN_MSEC

var _hero_rig: StylizedRig
## Hedefleme halkaları, fener, silüet ve kalkan kubbesi (sadece görüntü).
var _visuals := PlayerVisuals.new(self)
## Ekipman, çanta, demirci ve iksir işlemleri.
var _inventory := PlayerInventory.new(self)


func _ready() -> void:
	_nav_agent.target_position = global_position
	_visuals.setup_aim_indicators()
	if not (self is Hero):
		_visuals.setup_lantern()

	abilities = HeroAbilityController.new()
	abilities.name = "HeroAbilityController"
	add_child(abilities)

	health.died.connect(_on_died)
	health.shield_changed.connect(_on_shield_changed)
	health.damaged.connect(_on_damaged)

	if arpg_hero_data == null and not (self is Hero):
		apply_hero(HeroCatalog.create_veyra(), true)
	potions_changed.emit(potions, MAX_POTIONS)

	_setup_net_sync()
	# Araya giren objeleri saydamlaştırır (sadece yerel kahraman için) ve kahraman arkada
	# kalınca mavi silüeti açar (her kahraman için). Sadece görüntü (issue #64).
	var fader := OcclusionFader.new()
	fader.name = "OcclusionFader"
	add_child(fader)
	_apply_silhouette.call_deferred()
	if not multiplayer.is_server():
		# Durum _ready'den önce geldiyse şimdi uygula.
		_apply_net_hero()
		_apply_net_vitals()
		_apply_net_mana()
		_apply_net_progress()
		_apply_net_cooldowns()
		_apply_net_downed()
		_apply_net_aura()
		_apply_net_passive()
		_apply_net_evade()
		net_siege = net_siege
		_apply_net_effects()
		_apply_net_build()


func _exit_tree() -> void:
	_cancel_all_targeting()
	CursorManager.set_enemy_hovered(false)


## Kahramanı uygular (statlar, ekipman bonusları, 3D model, yetenekler).
func apply_hero(new_hero: ArpgHeroData, reset_vitals: bool = true) -> void:
	if new_hero == null:
		return
	_cancel_swing()
	_combo_step = 0
	arpg_hero_data = new_hero
	_select_stat_block()
	_cancel_all_targeting()

	_recalculate_stats(reset_vitals)

	abilities.setup(self, new_hero, level, reset_vitals)
	_hero_rig = HeroVisualBuilder.apply_hero_visuals(self, _mesh, new_hero)
	if multiplayer.is_server():
		_hero_rig.action_triggered.connect(_relay_rig_action)
	_visuals.set_shield_dome(_hero_rig.shield_dome)
	_on_shield_changed(health.current_shield)
	# Silah modelleri meshlerini _ready'de kurabilir: bir sonraki karede uygula.
	_apply_silhouette.call_deferred()

	hero_changed.emit(new_hero)
	progression_changed.emit(level, xp, xp_to_next, gold)
	potions_changed.emit(potions, MAX_POTIONS)
	equipment_changed.emit(equipped_items)
	backpack_changed.emit(backpack)
	upgrades_changed.emit(weapon_upgrade_level, armor_upgrade_level)
	talents_changed.emit(skill_points, talents)
	evade_changed.emit(evade_charges, MAX_EVADE_CHARGES, 0.0)


## Sunucuda çalışır: stat sistemini bu kahraman için açar (issue #81).
## Ağ notu: doğrusu sunucudadır. Kahramanın sahibi net_build ile gösterim kopyası alır (StatSync).
func enable_stats() -> void:
	if not multiplayer.is_server():
		return
	_stats_enabled = true
	_select_stat_block()
	if stat_block != null:
		xp_to_next = StatRules.xp_to_next(level)
		downed = DownedState.get_or_create(self)
		effects = HeroStatusEffects.get_or_create(self)
		# Tehdit, aura ve can simidi (issue #87).
		Threat.get_or_create(self)
		PartyAura.get_or_create(self)
		Lifeline.get_or_create(self)
	refresh_stats(true)


## Sunucuda çalışır: stat_block değişince hasar, can, AC gibi değerleri yeniden hesaplar.
func refresh_stats(reset_vitals: bool = false) -> void:
	if not multiplayer.is_server():
		return
	if health.is_dead():
		# Can yeniden hesaplanırsa ölü kahraman canlanırdı. Canlanınca apply_hero uygular.
		_is_build_dirty = true
		stats_refreshed.emit()
		return
	_recalculate_stats(reset_vitals)
	progression_changed.emit(level, xp, xp_to_next, gold)


## Sunucuda çalışır: seviyeyi doğrudan ayarlar, can ve mana dolar (F2 paneli, issue #82).
## Stat sistemi kapalıysa ya da kahraman ölüyse false döner.
func set_level(new_level: int) -> bool:
	if not multiplayer.is_server() or stat_block == null or health.is_dead():
		return false
	var max_level: int = StatRules.get_rules().max_level
	level = clampi(new_level, 1, max_level)
	xp_to_next = StatRules.xp_to_next(level)
	# Tavanda XP çubuğu dolu görünür.
	xp = xp_to_next if level == max_level else 0
	apply_hero(arpg_hero_data, true)
	return true


## Sunucuda çalışır: kayıtlı bir yapıyı (kahraman, seviye, puanlar) yükler (BuildStorage, issue #82).
func apply_build(hero: ArpgHeroData, block: StatBlock) -> bool:
	if not multiplayer.is_server() or not _stats_enabled or health.is_dead():
		return false
	_stat_blocks[hero.get_net_id()] = block
	arpg_hero_data = hero
	stat_block = block
	return set_level(block.level)


## Kahramanın sahibinde çalışır: stat, feat ya da ağaç değişikliğini sunucudan ister (issue #94).
## Sonuç stats_refreshed ile gelir. id, a ve b'nin anlamı StatSync.Action'da.
func request_stat_change(action: StatSync.Action, id: StringName = &"", a: int = 0, b: int = 0) -> void:
	_request_stat_change.rpc_id(1, action, id, a, b)


## Sunucuda çalışır. Kahraman ölüyken de puan dağıtılabilir, bu yüzden _is_valid_order_sender kullanılmaz.
@rpc("any_peer", "call_local", "reliable")
func _request_stat_change(action: int, id: StringName, a: int, b: int) -> void:
	if not multiplayer.is_server() or stat_block == null:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id != 0 and sender_id != get_multiplayer_authority():
		return
	if StatSync.apply_change(stat_block, action as StatSync.Action, id, a, b):
		refresh_stats()


func _select_stat_block() -> void:
	if not multiplayer.is_server():
		# İstemci: kopya eski kahramanınsa bırak, yenisi net_build ile gelir.
		if StatSync.read(net_build, arpg_hero_data.get_net_id()).is_empty():
			stat_block = null
		return
	if not _stats_enabled:
		return
	if not _stat_blocks.has(arpg_hero_data.get_net_id()):
		_stat_blocks[arpg_hero_data.get_net_id()] = StatBlock.create_for(arpg_hero_data)
	stat_block = _stat_blocks[arpg_hero_data.get_net_id()]


## Kahramanın hasar, hız, can ve mana değerleri. block null ise stat sistemi kapalı sayılır.
## Hiçbir şey değiştirmez: V ve T ekranları "alırsan ne olur" sorusunu bir kopyayla buradan sorar
## (issue #145). İstemcide ekipman ve sunaklar bilinmez, sonuç gerçek değerle karşılaştırılmalıdır.
func compute_stats(block: StatBlock) -> Dictionary[StringName, float]:
	var t_might: int = int(talents.get("might", 0))
	var t_vit: int = int(talents.get("vitality", 0))
	var t_agi: int = int(talents.get("agility", 0))
	var t_wis: int = int(talents.get("wisdom", 0))

	var gear_dmg: int = weapon_upgrade_level * 6 + t_might * 5
	var gear_hp: int = armor_upgrade_level * 45 + t_vit * 60
	var gear_armor: float = float(armor_upgrade_level) * 1.5 + float(t_vit) * 1.5 + (10.0 if protection_timer > 0.0 else 0.0)
	var gear_speed: float = float(t_agi) * 0.35
	var equipment: Dictionary = _inventory.get_equipment_bonuses()
	gear_dmg += int(equipment["damage"])
	gear_hp += int(equipment["health"])
	gear_armor += float(equipment["armor"])
	gear_speed += float(equipment["speed"])

	var hp_scale: float = 1.0 + float(maxi(level - 1, 0)) * 0.1
	var dmg_scale: float = 1.0 + float(maxi(level - 1, 0)) * 0.12
	var frenzy_dmg_mult: float = 1.45 if frenzy_timer > 0.0 else 1.0
	var frenzy_spd_mult: float = 1.35 if frenzy_timer > 0.0 else 1.0

	# Stat sistemi kapalıysa çarpanlar 1, ek can 0: eski değerler aynen kalır (issue #81).
	var stat_dmg_mult: float = 1.0
	var stat_speed_mult: float = 1.0
	var stat_mana_mult: float = 1.0
	var stat_move_mult: float = 1.0
	var mana_scale: float = 1.0
	var stat_hp: int = 0
	if block != null:
		# Can artık yüzdeyle değil, can zarı ve CON ile büyür (issue #82).
		hp_scale = 1.0
		# abilities.setup ile aynı artış: puan değişince mana seviye 1 değerine düşmesin.
		mana_scale = 1.0 + float(maxi(level - 1, 0)) * 0.08
		var dex_mod: int = block.get_mod(StatRules.Stat.DEX)
		stat_dmg_mult = StatRules.attack_damage_multiplier(arpg_hero_data.is_ranged, block.get_mod(StatRules.Stat.STR), dex_mod)
		stat_speed_mult = StatRules.attack_speed_multiplier(dex_mod)
		stat_mana_mult = StatRules.mana_regen_multiplier(block.get_mod(StatRules.Stat.WIS))
		# Feat'lerin sürekli bonusları (issue #83).
		stat_dmg_mult *= 1.0 + block.sum_feats(&"attack_damage")
		stat_speed_mult *= 1.0 + block.sum_feats(&"attack_speed")
		if downed != null:
			stat_dmg_mult *= downed.get_survival_multiplier()
		# Yetenek ağacının pasifleri (issue #84).
		stat_dmg_mult *= block.get_tree_multiplier(SkillModifier.Effect.ATTACK_DAMAGE)
		stat_speed_mult *= block.get_tree_multiplier(SkillModifier.Effect.ATTACK_SPEED)
		stat_mana_mult *= block.get_tree_multiplier(SkillModifier.Effect.MANA_REGEN)
		mana_scale *= block.get_tree_multiplier(SkillModifier.Effect.MAX_MANA)
		stat_move_mult = block.get_tree_multiplier(SkillModifier.Effect.MOVE_SPEED)
		stat_hp = int(block.sum_feats(&"health")) + block.get_tree_bonus(SkillModifier.Effect.HEALTH) + StatRules.bonus_health(block.get_mod(StatRules.Stat.CON), level) + StatRules.level_health(block.class_data.hit_die, level)

	var total_hp: int = roundi(float(arpg_hero_data.max_health) * hp_scale) + gear_hp + stat_hp
	if downed != null:
		total_hp = roundi(float(total_hp) * downed.get_max_health_multiplier() * downed.get_survival_multiplier())
	return {
		&"move_speed": (arpg_hero_data.move_speed + gear_speed) * frenzy_spd_mult * stat_move_mult,
		&"damage": roundf(float(roundi(float(arpg_hero_data.attack_damage) * dmg_scale) + gear_dmg) * frenzy_dmg_mult * stat_dmg_mult),
		&"attack_speed": arpg_hero_data.attack_speed * (1.25 if frenzy_timer > 0.0 else 1.0) * stat_speed_mult,
		&"max_mana": arpg_hero_data.max_mana * mana_scale + float(t_wis) * 35.0,
		&"mana_regen": arpg_hero_data.mana_regen + float(t_wis) * 1.5,
		&"mana_regen_multiplier": stat_mana_mult,
		&"max_health": float(total_hp),
		&"armor": arpg_hero_data.armor + gear_armor,
	}


func _recalculate_stats(reset_vitals: bool) -> void:
	if arpg_hero_data == null:
		return
	# İstemcideki kopya hesap yapmaz: sonuçlar net_vitals, net_mana ve net_build ile gelir.
	var server_block: StatBlock = stat_block if multiplayer.is_server() else null
	if server_block != null:
		server_block.set_level(level)
		_feat_effects = FeatEffects.get_or_create(self)
		CombatStats.get_or_create(self).apply_block(server_block, arpg_hero_data.is_ranged)
	var stats: Dictionary[StringName, float] = compute_stats(server_block)

	move_speed = stats[&"move_speed"]
	_attack.damage = int(stats[&"damage"])
	_attack.attack_speed = stats[&"attack_speed"]
	_attack.attack_range = arpg_hero_data.attack_range

	if abilities != null:
		abilities.max_mana = stats[&"max_mana"]
		abilities.mana_regen = stats[&"mana_regen"]
		abilities.mana_regen_multiplier = stats[&"mana_regen_multiplier"]
		if reset_vitals:
			abilities.current_mana = abilities.max_mana
		elif stat_block != null:
			# Ağaç puanı geri verilince mana tavanı düşebilir.
			abilities.current_mana = minf(abilities.current_mana, abilities.max_mana)
		abilities.mana_changed.emit(abilities.current_mana, abilities.max_mana)

	if multiplayer.is_server():
		health.configure(int(stats[&"max_health"]), stats[&"armor"], not reset_vitals)
		_is_build_dirty = true
	elif stat_block != null:
		_apply_net_attack()
	if stat_block != null:
		if abilities != null and abilities.hero == arpg_hero_data:
			# Kahraman yeni değiştiyse bunu abilities.setup yapar.
			abilities.refresh_tree()
		stats_refreshed.emit()


## Diablo IV / PoE2 tarzı i-frame'li Kaçınma Taklası (Shift tuşu).
func trigger_evade(target_point: Vector3 = Vector3.INF) -> bool:
	if not multiplayer.is_server() or is_input_locked() or health.is_dead() or is_down() or is_stunned() or abilities.is_casting():
		return false
	if evade_charges <= 0:
		return false
	evade_charges -= 1
	if evade_recharge_timer <= 0.0:
		evade_recharge_timer = get_evade_cooldown()
	if stat_block != null and stat_block.get_tree_multiplier(SkillModifier.Effect.EVADE_COOLDOWN) < 1.0:
		CombatLog.report_event("%s, Tetikte: kaçınma %.1f sn" % [CombatLog.get_actor_name(self), get_evade_cooldown()])

	var dir: Vector3
	if target_point.is_finite():
		dir = target_point - global_position
		dir.y = 0.0
	if dir.length_squared() < 0.01:
		dir = -global_transform.basis.z
		dir.y = 0.0
	dir = dir.normalized()

	var dest: Vector3 = global_position + dir * EVADE_DISTANCE
	var w3d: World3D = get_world_3d()
	if w3d != null and w3d.navigation_map.is_valid():
		var safe: Vector3 = NavigationServer3D.map_get_closest_point(w3d.navigation_map, dest)
		dest = Vector3(safe.x, 0.0, safe.z)

	_cancel_swing()
	var start_pos: Vector3 = global_position
	health.set_invulnerable(0.38)
	_play_roll_sound()
	if _hero_rig != null:
		_hero_rig.trigger_roll_anim()
	_turn_towards(dir, 1.0)
	VfxHelper.spawn_ring(get_parent(), start_pos, 1.4, Color(0.75, 0.92, 1.0), 0.35)
	VfxHelper.spawn_sparks(get_parent(), start_pos + Vector3.UP * 0.5, Color(0.85, 0.94, 1.0), 8, 2.5)

	global_position = dest
	sync_navigation_after_dash(dest)
	_pending_interactable = null
	_pending_breakable = null

	# Diablo IV detayı: takla atarken yol üstündeki varil/sandıkları parçala!
	for node: Node in get_tree().get_nodes_in_group("breakables"):
		var bp := node as BreakableProp
		if bp == null or not is_instance_valid(bp):
			continue
		if bp.global_position.distance_to(start_pos) <= 2.4 or bp.global_position.distance_to(dest) <= 2.4 or bp.global_position.distance_to(start_pos.lerp(dest, 0.5)) <= 2.2:
			bp.shatter(self)

	evade_changed.emit(evade_charges, MAX_EVADE_CHARGES, evade_recharge_timer / get_evade_cooldown())
	return true


## block: önizlemede puan basılmış kopya, normalde kahramanın kendisininki.
func get_evade_cooldown(block: StatBlock = stat_block) -> float:
	var t_agi: int = int(talents.get("agility", 0))
	var cooldown: float = maxf(BASE_EVADE_COOLDOWN - float(t_agi) * 0.35, 1.8)
	# Tetikte düğümü (issue #87).
	return cooldown * block.get_tree_multiplier(SkillModifier.Effect.EVADE_COOLDOWN) if block != null else cooldown


## Diablo Dünya Sunaklarından geçici güçlendirme uygular (Öfke / Koruma / Servet).
func apply_shrine_buff(buff_type: String, duration: float) -> void:
	if not multiplayer.is_server() or health.is_dead():
		return
	match buff_type:
		"frenzy":
			frenzy_timer = maxf(frenzy_timer, duration)
			_recalculate_stats(false)
			VfxHelper.spawn_floating_text(get_parent(), global_position + Vector3.UP * 0.6, "⚡ ÖFKE SUNAĞI (+%45 HASAR / +%35 HIZ)!", Color(1.0, 0.72, 0.16), true)
		"protection":
			protection_timer = maxf(protection_timer, duration)
			_recalculate_stats(false)
			health.apply_shield(320, duration)
			health.heal(roundi(float(health.max_health) * 0.40))
			VfxHelper.spawn_floating_text(get_parent(), global_position + Vector3.UP * 0.6, "🛡 KORUMA SUNAĞI (+320 KALKAN / +10 ZIRH)!", Color(0.38, 0.86, 1.0), true)
		"greed":
			greed_timer = maxf(greed_timer, duration)
			VfxHelper.spawn_floating_text(get_parent(), global_position + Vector3.UP * 0.6, "💰 SERVET SUNAĞI (ALTIN YAĞMURU)!", Color(1.0, 0.90, 0.26), true)
	progression_changed.emit(level, xp, xp_to_next, gold)


## Diablo Katliam (Massacre) öldürme serisi + Servet Sunağı ekstra altını.
func register_kill(victim_pos: Vector3) -> void:
	if not multiplayer.is_server() or health.is_dead():
		return
	massacre_streak += 1
	massacre_timer = MASSACRE_WINDOW
	massacre_changed.emit(massacre_streak, massacre_timer, MASSACRE_WINDOW)
	if greed_timer > 0.0 and get_parent() != null:
		LootDrop.spawn_gold(get_parent(), victim_pos, randi_range(18, 34))


## Seviye atlamadan gelen Yetenek Puanını kalıcı ustalık dalına harcar.
func spend_talent_point(talent_id: String) -> bool:
	if not multiplayer.is_server() or skill_points <= 0 or not talents.has(talent_id):
		return false
	skill_points -= 1
	talents[talent_id] = int(talents[talent_id]) + 1
	AudioManager.play_sfx("victory_sting", -6.0)
	_recalculate_stats(false)
	talents_changed.emit(skill_points, talents)
	progression_changed.emit(level, xp, xp_to_next, gold)
	return true


## Sunucuda çalışır: yerden ekipman toplar; mevcut eşyadan güçlüyse otomatik kuşanır,
## eski eşyayı çantaya alır.
func pickup_equipment(item: LootItem) -> bool:
	return _inventory.pickup_equipment(item)


## Eşyayı çantaya ekler (doluysa false döner).
func add_to_backpack(item: LootItem) -> bool:
	return _inventory.add_to_backpack(item)


## Çantadaki eşyayı kuşanır, varsa mevcut eşyayı çantaya geri koyar.
func equip_from_backpack(index: int) -> bool:
	return _inventory.equip_from_backpack(index)


## Çantadaki tek bir eşyayı satar ve kazanılan altını döndürür.
func sell_backpack_item(index: int) -> int:
	return _inventory.sell_backpack_item(index)


## Çantadaki tüm eşyaları satar.
func sell_all_backpack() -> int:
	return _inventory.sell_all_backpack()


func get_weapon_upgrade_cost() -> int:
	return _inventory.get_weapon_upgrade_cost()


func get_armor_upgrade_cost() -> int:
	return _inventory.get_armor_upgrade_cost()


func buy_potion() -> bool:
	return _inventory.buy_potion()


func buy_weapon_upgrade() -> bool:
	return _inventory.buy_weapon_upgrade()


func buy_armor_upgrade() -> bool:
	return _inventory.buy_armor_upgrade()


func gamble_mystery_item(tier: int = 3) -> LootItem:
	return _inventory.gamble_mystery_item(tier)


## Sunucuda çalışır: kan iksiri (F tuşu) içer ve %45 can yeniler. Yerdeyken içilemez.
func use_potion() -> bool:
	return _inventory.use_potion()


func add_potion(count: int = 1) -> bool:
	return _inventory.add_potion(count)


func refill_potions() -> void:
	_inventory.refill_potions()


## Sunucuda çalışır: öldürme veya dalga temizleme ödülü ekler ve gerekirse seviye atlatır.
func add_rewards(gold_gain: int, xp_gain: int) -> void:
	if not multiplayer.is_server() or health.is_dead():
		return
	gold += maxi(gold_gain, 0)
	xp += roundi(float(maxi(xp_gain, 0)) * debug_xp_multiplier)

	# Stat sistemi açıksa 3.5 XP eğrisi ve seviye tavanı, kapalıysa eski eğri (issue #82).
	var max_level: int = StatRules.get_rules().max_level
	while xp >= xp_to_next and (stat_block == null or level < max_level):
		xp -= xp_to_next
		level += 1
		xp_to_next = roundi(float(xp_to_next) * 1.45) if stat_block == null else StatRules.xp_to_next(level)
		_on_level_up()
	if stat_block != null and level >= max_level:
		xp = xp_to_next

	progression_changed.emit(level, xp, xp_to_next, gold)


## Dalga arası yenilenme (can ve mana doldurur).
func apply_wave_clear_recovery() -> void:
	if not multiplayer.is_server() or health.is_dead():
		return
	var heal_amt: int = roundi(float(health.max_health) * 0.35)
	health.heal(heal_amt)
	abilities.restore_mana(abilities.max_mana * 0.5)
	VfxHelper.spawn_ring(get_parent(), global_position, 2.4, Color(0.35, 0.95, 0.5), 0.5)


func is_bot() -> bool:
	return bot_id != 0


## Bu bilgisayarın klavyesi ve faresiyle mi oynanıyor? Botun yetkisi host'ta olduğu için
## is_multiplayer_authority tek başına yetmez.
func is_locally_controlled() -> bool:
	return is_multiplayer_authority() and not is_bot()


## Yetenek (HUD tıklaması veya kısayol) ile hedefleme/kullanım başlatır.
func trigger_skill_slot(slot_index: int) -> void:
	if is_input_locked() or health.is_dead() or is_lying() or not is_locally_controlled():
		return
	var skill: ArpgSkillData = abilities.get_skill(slot_index)
	if skill == null or skill.target_type == ArpgSkillData.TargetType.PASSIVE:
		return
	if not abilities.can_cast(slot_index):
		if abilities.current_mana < skill.mana_cost:
			VfxHelper.spawn_floating_text(get_parent(), global_position, "YETERSİZ MANA", Color(0.45, 0.78, 1.0))
		return

	# Kendine anında uygulanan yetenek (Barok W, R) doğrudan çalışır.
	if skill.target_type == ArpgSkillData.TargetType.SELF_INSTANT:
		_cancel_all_targeting()
		_send_cast_skill_order(slot_index, global_position)
		return

	# Aynı yetenek tuşuna ikinci kez basılırsa imleç konumuna hızlı kullanım (quick-cast)!
	if _aiming_skill_index == slot_index:
		var quick_point: Vector3 = PlayerRaycast.get_mouse_ground_point(self)
		_cancel_all_targeting()
		_send_cast_skill_order(slot_index, quick_point)
		return

	_cancel_attack_move_targeting()
	_aiming_skill_index = slot_index
	CursorManager.set_skill_target_mode(true)
	targeting_skill_changed.emit(slot_index)
	_update_aim_indicators()


## Atılma/ışınlanma sonrası navigasyon hedefini karakterin yeni konumuna eşitler.
func sync_navigation_after_dash(new_pos: Vector3) -> void:
	_nav_agent.target_position = new_pos
	velocity = Vector3.ZERO
	abilities.interrupt_dash()


## Girdi her bilgisayarda yerelde okunur. Sadece yetkili oyuncu sunucuya emir gönderir.
func _unhandled_input(event: InputEvent) -> void:
	if is_input_locked() or not is_locally_controlled():
		return

	# Test için 1-5 ile kahraman geçişi
	if event.is_action_pressed("hero_slot_1"):
		get_viewport().set_input_as_handled()
		_send_switch_hero_order("barok")
		return
	if event.is_action_pressed("hero_slot_2"):
		get_viewport().set_input_as_handled()
		_send_switch_hero_order("veyra")
		return
	if event.is_action_pressed("hero_slot_3"):
		get_viewport().set_input_as_handled()
		_send_switch_hero_order("solarion")
		return
	if event.is_action_pressed("hero_slot_4"):
		get_viewport().set_input_as_handled()
		_send_switch_hero_order("korgath")
		return
	if event.is_action_pressed("hero_slot_5"):
		get_viewport().set_input_as_handled()
		_send_switch_hero_order("aelira")
		return

	# Yetenek kısayolları Q / W / E / R
	if event.is_action_pressed("skill_q"):
		get_viewport().set_input_as_handled()
		trigger_skill_slot(1)
		return
	if event.is_action_pressed("skill_w"):
		get_viewport().set_input_as_handled()
		trigger_skill_slot(2)
		return
	if event.is_action_pressed("skill_e"):
		get_viewport().set_input_as_handled()
		trigger_skill_slot(3)
		return
	if event.is_action_pressed("skill_r"):
		get_viewport().set_input_as_handled()
		trigger_skill_slot(4)
		return

	# Can iksiri (F tuşu)
	if event.is_action_pressed("use_potion"):
		get_viewport().set_input_as_handled()
		_send_use_potion_order()
		return

	# Kaçınma Taklası (Shift tuşu — i-frame!)
	if event.is_action_pressed("evade_dash"):
		get_viewport().set_input_as_handled()
		var evade_pt: Vector3 = PlayerRaycast.get_mouse_ground_point(self)
		_request_evade.rpc_id(1, evade_pt)
		return

	if event.is_action_pressed("player_stop"):
		get_viewport().set_input_as_handled()
		_cancel_all_targeting()
		_send_stop_order()
		return

	if event.is_action_pressed("player_attack_move"):
		get_viewport().set_input_as_handled()
		_cancel_skill_targeting()
		_enter_attack_move_targeting()
		return

	if (_awaiting_attack_move_click or _aiming_skill_index != -1) and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_cancel_all_targeting()
		return

	var mouse_event := event as InputEventMouseButton
	if mouse_event == null or not mouse_event.pressed:
		return

	# Alt + sol tık sadece ping atar: yürütmez, saldırmaz, hedeflemeyi bozmaz.
	if mouse_event.button_index == MOUSE_BUTTON_LEFT and mouse_event.alt_pressed:
		get_viewport().set_input_as_handled()
		send_ping(_get_ping_point(mouse_event.position))
		return

	# Yetenek hedefleme modunda sol tık = kullan, sağ tık = iptal!
	if _aiming_skill_index != -1:
		if mouse_event.button_index == MOUSE_BUTTON_LEFT:
			var cast_slot: int = _aiming_skill_index
			var cast_point: Vector3 = PlayerRaycast.get_mouse_ground_point(self, mouse_event.position)
			_cancel_skill_targeting()
			get_viewport().set_input_as_handled()
			_send_cast_skill_order(cast_slot, cast_point)
			return
		if mouse_event.button_index == MOUSE_BUTTON_RIGHT:
			_cancel_skill_targeting()
			get_viewport().set_input_as_handled()
			return

	if _awaiting_attack_move_click and mouse_event.button_index == MOUSE_BUTTON_LEFT:
		_cancel_attack_move_targeting()
		var attack_hit: Dictionary = _get_click_hit(mouse_event.position)
		if attack_hit.is_empty():
			return
		get_viewport().set_input_as_handled()
		var clicked_enemy := attack_hit["collider"] as Enemy
		if clicked_enemy != null:
			_click_indicator.show_target(clicked_enemy)
			_send_attack_order(clicked_enemy)
			return
		attack_hit = PlayerRaycast.resolve_walkable_hit(self, attack_hit, mouse_event.position)
		_click_indicator.show_attack_move(attack_hit["position"], attack_hit["normal"])
		_send_attack_move_order(attack_hit["position"])
		return

	if mouse_event.button_index != MOUSE_BUTTON_RIGHT and mouse_event.button_index != MOUSE_BUTTON_LEFT:
		return

	_cancel_all_targeting()
	_hold_move_armed = mouse_event.button_index == MOUSE_BUTTON_LEFT
	var hit: Dictionary = _get_click_hit(mouse_event.position)
	if hit.is_empty():
		return

	get_viewport().set_input_as_handled()
	var prop := hit["collider"] as InteractableProp
	if prop != null:
		_send_interact_order(prop)
		return
	var breakable := hit["collider"] as BreakableProp
	if breakable != null:
		_request_break_prop.rpc_id(1, breakable.get_path())
		return
	var enemy := hit["collider"] as Enemy
	if enemy != null:
		_click_indicator.show_target(enemy)
		_send_attack_order(enemy)
		return
	hit = PlayerRaycast.resolve_walkable_hit(self, hit, mouse_event.position)
	_click_indicator.show_move(hit["position"], hit["normal"])
	_send_move_order(hit["position"])


# --- İstemci / Yerel Emir Göndericiler ---

func _send_move_order(world_position: Vector3) -> void:
	_request_move.rpc_id(1, world_position)


func _send_attack_order(enemy: Enemy) -> void:
	_request_attack_path.rpc_id(1, enemy.get_path())


func _send_stop_order() -> void:
	_request_stop.rpc_id(1)


func _send_attack_move_order(world_position: Vector3) -> void:
	_request_attack_move.rpc_id(1, world_position)


func _send_cast_skill_order(slot_index: int, target_point: Vector3) -> void:
	_request_cast_skill.rpc_id(1, slot_index, target_point)


func _send_switch_hero_order(hero_id: String) -> void:
	_request_switch_hero.rpc_id(1, hero_id)


func _send_use_potion_order() -> void:
	_request_use_potion.rpc_id(1)


func _send_interact_order(prop: InteractableProp) -> void:
	_request_interact.rpc_id(1, prop.get_path())


## Yerelde çalışır: mini haritaya sağ tık. En yakın yürünebilir noktaya normal yürüme emri gönderir.
func order_move_from_minimap(world_pos: Vector3) -> void:
	if is_input_locked() or health.is_dead() or not is_locally_controlled():
		return
	var destination: Vector3 = get_ground_point(world_pos)
	var nav_map: RID = get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(nav_map) != 0:
		destination = NavigationServer3D.map_get_closest_point(nav_map, destination)
	_cancel_all_targeting()
	_click_indicator.show_move(destination)
	_send_move_order(destination)


## Yerelde çalışır: ping isteğini sunucuya gönderir (Alt + sol tık, zeminde ya da mini haritada).
func send_ping(world_pos: Vector3) -> void:
	if is_input_locked() or health.is_dead() or not is_locally_controlled():
		return
	_request_ping.rpc_id(1, world_pos)


## Verilen X, Z'deki zeminin yüksekliği. Navmesh henüz hazır değilse kahramanın yüksekliği kullanılır.
func get_ground_point(world_pos: Vector3) -> Vector3:
	var nav_map: RID = get_world_3d().navigation_map
	var height: float = global_position.y
	if NavigationServer3D.map_get_iteration_id(nav_map) != 0:
		var probe: Vector3 = Vector3.UP * GROUND_PROBE_HEIGHT
		height = NavigationServer3D.map_get_closest_point_to_segment(nav_map, world_pos + probe, world_pos - probe).y
	return Vector3(world_pos.x, height, world_pos.z)


## Farenin altındaki ping noktası. Bir karaktere tıklandıysa onun ayağının dibi.
func _get_ping_point(screen_position: Vector2) -> Vector3:
	var hit: Dictionary = _get_click_hit(screen_position)
	if hit.is_empty():
		return PlayerRaycast.get_mouse_ground_point(self, screen_position)
	var body := hit["collider"] as CharacterBody3D
	return body.global_position if body != null else hit["position"]


# --- Sunucu Yetkili RPC İşleyicileri ---

func _is_valid_order_sender() -> bool:
	if not multiplayer.is_server() or is_cinematic_locked or health.is_dead():
		return false
	var sender_id: int = multiplayer.get_remote_sender_id()
	return sender_id == 0 or sender_id == get_multiplayer_authority()


@rpc("any_peer", "call_local", "reliable")
func _request_move(world_position: Vector3) -> void:
	if not _is_valid_order_sender():
		return
	_pending_interactable = null
	_attack_target = null
	_has_attack_target = false
	_attack_move_active = false
	_nav_agent.target_position = world_position


## Alt sınıf Hero ile uyumluluk: düşman düğümüyle doğrudan saldırı emri.
func _request_attack(enemy: Enemy) -> void:
	if enemy == null:
		return
	_send_attack_order(enemy)


@rpc("any_peer", "call_local", "reliable")
func _request_attack_path(enemy_path: NodePath) -> void:
	if not _is_valid_order_sender() or is_lying():
		return
	var enemy := get_node_or_null(enemy_path) as Enemy
	if enemy == null or enemy.health.is_dead():
		return
	_pending_interactable = null
	_attack_move_active = false
	_attack_target = enemy
	_has_attack_target = true
	_nav_agent.target_position = enemy.global_position


@rpc("any_peer", "call_local", "reliable")
func _request_stop() -> void:
	if not _is_valid_order_sender():
		return
	_pending_interactable = null
	_attack_target = null
	_has_attack_target = false
	_attack_move_active = false
	_buffered_order = Callable()
	_nav_agent.target_position = global_position
	velocity = Vector3.ZERO


@rpc("any_peer", "call_local", "reliable")
func _request_attack_move(world_position: Vector3) -> void:
	if not _is_valid_order_sender() or is_lying():
		return
	_pending_interactable = null
	_attack_target = null
	_has_attack_target = false
	_attack_move_active = true
	_attack_move_destination = world_position
	_nav_agent.target_position = world_position


@rpc("any_peer", "call_local", "reliable")
func _request_use_potion() -> void:
	if not _is_valid_order_sender():
		return
	use_potion()


@rpc("any_peer", "call_local", "reliable")
func _request_evade(target_point: Vector3) -> void:
	if not _is_valid_order_sender():
		return
	if abilities.is_casting():
		_buffered_order = trigger_evade.bind(target_point)
		return
	trigger_evade(target_point)


@rpc("any_peer", "call_local", "reliable")
func _request_break_prop(prop_path: NodePath) -> void:
	if not _is_valid_order_sender() or is_lying():
		return
	var bp := get_node_or_null(prop_path) as BreakableProp
	if bp == null or bp.is_broken:
		return
	_pending_interactable = null
	_attack_target = null
	_has_attack_target = false
	_attack_move_active = false
	_pending_breakable = bp
	_nav_agent.target_position = bp.global_position


@rpc("any_peer", "call_local", "reliable")
func _request_interact(prop_path: NodePath) -> void:
	if not _is_valid_order_sender() or is_lying():
		return
	var prop := get_node_or_null(prop_path) as InteractableProp
	if prop == null:
		return
	_attack_target = null
	_has_attack_target = false
	_attack_move_active = false
	_pending_interactable = prop
	_nav_agent.target_position = prop.global_position


## Sunucuda çalışır: göndereni ve bekleme süresini doğrular, pingi oyunculara yayınlar.
## Kimlik, ad ve renk istemciden alınmaz, sunucudaki kahramandan okunur.
@rpc("any_peer", "call_local", "reliable")
func _request_ping(world_pos: Vector3) -> void:
	if not _is_valid_order_sender() or arpg_hero_data == null or not world_pos.is_finite():
		return
	var now: int = Time.get_ticks_msec()
	if now - _last_ping_msec < PING_COOLDOWN_MSEC:
		return
	_last_ping_msec = now
	# .rpc() yerine tek tek: haritayı henüz yüklememiş istemcide bu düğüm yoktur, orada hata verirdi.
	var receivers: Array[int] = [1]
	for peer_id: int in multiplayer.get_peers():
		if _net_sync.get_visibility_for(peer_id):
			receivers.append(peer_id)
	for peer_id: int in receivers:
		_show_ping.rpc_id(peer_id, arpg_hero_data.get_net_id(), arpg_hero_data.display_name, arpg_hero_data.accent_color, world_pos)


## Her bilgisayarda çalışır (tek oyunculuda ve host'ta call_local ile), sadece sunucu çağırabilir.
@rpc("any_peer", "call_local", "reliable")
func _show_ping(hero_id: String, hero_name: String, color: Color, world_pos: Vector3) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	VfxHelper.spawn_ping(get_parent(), world_pos, color, hero_name)
	AudioManager.play_sfx("ui_click", -4.0, 1.7)
	get_tree().call_group(MobaMinimap.GROUP, &"add_ping", hero_id, color, world_pos)


## Yetenek hasarının seviye, ana stat ve hayatta kalma çarpanı. Kombo hasarı da bununla büyür.
func get_skill_scale() -> float:
	var result: float = 1.0 + float(maxi(level - 1, 0)) * 0.12
	if stat_block != null:
		result *= StatRules.skill_damage_multiplier(stat_block.get_mod(stat_block.class_data.main_stat))
	if downed != null:
		result *= downed.get_survival_multiplier()
	return result


@rpc("any_peer", "call_local", "reliable")
func _request_cast_skill(slot_index: int, target_point: Vector3) -> void:
	if not _is_valid_order_sender() or is_lying():
		return
	if abilities.is_casting():
		_buffered_order = _begin_cast.bind(slot_index, target_point)
		return
	_begin_cast(slot_index, target_point)


# --- Yetenek kullanımı ---

## Sunucuda çalışır: yeteneği ve animasyonunu başlatır. Büyü _update_cast'te çıkar.
func _begin_cast(slot_index: int, target_point: Vector3) -> void:
	if is_lying() or is_stunned():
		return
	var previous: Node = CombatLog.swap_source(self)
	var did_begin: bool = abilities.begin_cast(slot_index, target_point, get_skill_scale())
	CombatLog.swap_source(previous)
	if not did_begin:
		return
	_cancel_swing()
	_buffered_order = Callable()
	if _hero_rig != null:
		_hero_rig.trigger_cast_anim(slot_index, abilities.get_skill(slot_index).id)


## Sunucuda çalışır: hazırlık ve atılma boyunca kahraman yürümez; bu sırada verilen yürüme ve
## saldırı emirleri yeteneği kesmez, bitince devreye girer.
func _update_cast(delta: float) -> void:
	velocity = Vector3.ZERO
	var skill_id: String = abilities.get_casting_id()
	var previous: Node = CombatLog.swap_source(self)
	var is_done: bool = abilities.advance_cast(delta)
	CombatLog.swap_source(previous)
	if not is_done:
		return
	_play_cast_feedback(skill_id)
	if _hero_rig != null:
		_relay_rig_action(&"cast_impact", _hero_rig.get_cast_number(skill_id))
	if downed != null:
		downed.on_strenuous_action()
	var order: Callable = _buffered_order
	_buffered_order = Callable()
	if order.is_valid():
		order.call()


## Sunucuda çalışır: ölen, düşen ya da değişen kahramanın yarım kalan yeteneği bırakılır.
func _cancel_cast() -> void:
	_buffered_order = Callable()
	if abilities != null and abilities.is_casting():
		abilities.cancel_cast()


## Yetenek tuşuna basıldıktan kaç saniye sonra büyü çıkar? Atılmada yolculuğun süresi.
func get_cast_windup(skill_id: String) -> float:
	return _hero_rig.get_cast_windup(skill_id) if _hero_rig != null else StylizedRig.DEFAULT_CAST_WINDUP


## Her bilgisayarda, büyü çıktığı anda çalışır: ses, kahramanın sahibinde ayrıca kamera sarsıntısı.
## Korgath tok, Aelira yumuşak ve tiz, diğerleri ortak ses.
func _play_cast_feedback(skill_id: String) -> void:
	match arpg_hero_data.id:
		"korgath":
			if skill_id == "korgath_w":
				AudioManager.play_combat("stagger_shatter", global_position, -5.0, 0.72, is_locally_controlled())
			else:
				AudioManager.play_combat("slam", global_position, -5.0, 0.78, is_locally_controlled())
		"aelira":
			AudioManager.play_combat("swing", global_position, -9.0, 1.32, is_locally_controlled())
		_:
			AudioManager.play_combat("slam" if skill_id.ends_with("_r") else "swing", global_position, -5.0, 1.0, is_locally_controlled())
	var shake: float = _hero_rig.get_cast_shake(skill_id) if _hero_rig != null else 0.0
	if shake > 0.0 and is_locally_controlled():
		TopDownCamera.shake_active(shake)


@rpc("any_peer", "call_local", "reliable")
func _request_switch_hero(hero_id: String) -> void:
	# Kahraman değişince can dolar: yere düşen (Aciz dahil) böyle kalkamasın.
	if not _is_valid_order_sender() or is_down() or hero_id in lost_hero_ids:
		return
	# Hayatta kalma denemesinde de aynı nedenle kapalı. Deneme bitince kendiliğinden açılır.
	if SurvivalRun.is_active_in(get_tree()):
		VfxHelper.spawn_floating_text(get_parent(), global_position, "Deneme sürerken kahraman değişmez", Color(1.0, 0.82, 0.3))
		return
	apply_hero(HeroCatalog.get_by_id(hero_id), true)
	VfxHelper.spawn_ring(get_parent(), global_position, 2.2, arpg_hero_data.accent_color, 0.45)
	VfxHelper.spawn_floating_text(get_parent(), global_position + Vector3.UP * 0.5, arpg_hero_data.display_name.to_upper(), arpg_hero_data.accent_color, true)


func _process(delta: float) -> void:
	if multiplayer.is_server():
		_update_net_state()
	_visuals.update_lantern(delta)
	if _aiming_skill_index != -1:
		_update_aim_indicators()

	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_hold_move_armed = false
	# Diablo tarzı sol tık basılı tutarak akıcı yürüme (UI üstünde veya hedeflemede değilken)
	if not is_input_locked() and is_locally_controlled() and not health.is_dead():
		if _aiming_skill_index == -1 and not _awaiting_attack_move_click and _pending_interactable == null and not _has_attack_target:
			if _hold_move_armed:
				var vp: Viewport = get_viewport()
				if vp != null and vp.gui_get_hovered_control() == null:
					_hold_move_timer -= delta
					if _hold_move_timer <= 0.0:
						_hold_move_timer = 0.08
						var hit: Dictionary = _get_click_hit(vp.get_mouse_position())
						if not hit.is_empty() and not (hit["collider"] is Enemy) and not (hit["collider"] is InteractableProp):
							_send_move_order(hit["position"])
			else:
				_hold_move_timer = 0.0
	_update_enemy_hover(delta)


## Yerelde çalışır: fare bir düşmanın üstünde mi (imleç için)? Tıklamayla aynı ışını kullanır.
## Sol tık basılı yürürken ışını zaten yürüme atar, ikinci kez atılmaz.
func _update_enemy_hover(delta: float) -> void:
	if not is_locally_controlled():
		return
	if health.is_dead() or is_cinematic_locked:
		CursorManager.set_enemy_hovered(false)
		return
	_enemy_hover_timer -= delta
	if _enemy_hover_timer > 0.0 or _hold_move_armed or not CursorManager.needs_enemy_check():
		return
	_enemy_hover_timer = ENEMY_HOVER_INTERVAL
	_get_click_hit(get_viewport().get_mouse_position())


## Sunucuda çalışır: karakteri yol boyunca yürütür, etkileşim ve saldırıları işler.
func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return

	if _ranged_cooldown > 0.0:
		_ranged_cooldown -= delta
	if _combo_timer > 0.0:
		_combo_timer -= delta
		if _combo_timer <= 0.0:
			_combo_step = 0

	# Kaçınma Taklası (Evade) yük yenilemesi
	if evade_charges < MAX_EVADE_CHARGES:
		var cd_max: float = get_evade_cooldown()
		evade_recharge_timer -= delta
		if evade_recharge_timer <= 0.0:
			evade_charges += 1
			evade_recharge_timer = cd_max if evade_charges < MAX_EVADE_CHARGES else 0.0
		evade_changed.emit(evade_charges, MAX_EVADE_CHARGES, evade_recharge_timer / cd_max if evade_charges < MAX_EVADE_CHARGES else 0.0)

	# Dünya Sunağı güçlendirme sayaçları
	var recalc_needed: bool = false
	if frenzy_timer > 0.0:
		frenzy_timer = maxf(frenzy_timer - delta, 0.0)
		if frenzy_timer <= 0.0:
			recalc_needed = true
	if protection_timer > 0.0:
		protection_timer = maxf(protection_timer - delta, 0.0)
		if protection_timer <= 0.0:
			recalc_needed = true
	if greed_timer > 0.0:
		greed_timer = maxf(greed_timer - delta, 0.0)
	if recalc_needed:
		_recalculate_stats(false)
	_emit_active_shrine_status()

	# Katliam (Massacre) öldürme kombosu penceresi
	if massacre_streak > 0:
		massacre_timer -= delta
		if massacre_timer <= 0.0:
			if massacre_streak >= 3:
				var bonus_xp: int = massacre_streak * 8
				var bonus_gold: int = massacre_streak * 5
				add_rewards(bonus_gold, bonus_xp)
				VfxHelper.spawn_floating_text(get_parent(), global_position + Vector3.UP * 0.9, "🔥 KATLİAM x%d! (+%d XP, +%d Altın)" % [massacre_streak, bonus_xp, bonus_gold], Color(1.0, 0.62, 0.16), true)
			massacre_streak = 0
			massacre_timer = 0.0
		massacre_changed.emit(massacre_streak, massacre_timer, MASSACRE_WINDOW)

	if abilities.is_casting():
		_update_cast(delta)
		return
	# Atılma yukarıda biter; sinematikte yüksekliği sahne belirler.
	if not is_cinematic_locked and not health.is_dead():
		GroundFall.settle(self, delta)
	# Sersemken durur. Verilen yürüme ve saldırı emirleri saklanır, geçince devreye girer.
	if is_stunned():
		velocity = Vector3.ZERO
		return

	# Bekleyen kırılabilir varil/sandık hedefi
	if _pending_breakable != null:
		if not is_instance_valid(_pending_breakable) or _pending_breakable.is_broken:
			_pending_breakable = null
		else:
			var b_off: Vector3 = _pending_breakable.global_position - global_position
			b_off.y = 0.0
			var break_reach: float = maxf(_attack.attack_range, 2.5)
			if b_off.length() <= break_reach:
				var b_target: BreakableProp = _pending_breakable
				_pending_breakable = null
				_nav_agent.target_position = global_position
				velocity = Vector3.ZERO
				_turn_towards(b_off, delta)
				_play_attack_anim(0)
				_play_swing_sfx(0)
				b_target.shatter(self)
				return

	# Bekleyen NPC / Sandık / Sunak / Şifa Çeşmesi etkileşimi
	if _pending_interactable != null:
		if not is_instance_valid(_pending_interactable):
			_pending_interactable = null
		else:
			var offset: Vector3 = _pending_interactable.global_position - global_position
			offset.y = 0.0
			if offset.length() <= _pending_interactable.interact_range:
				var target_prop: InteractableProp = _pending_interactable
				_pending_interactable = null
				_nav_agent.target_position = global_position
				velocity = Vector3.ZERO
				_turn_towards(offset, delta)
				target_prop.interact(self)
				return

	# Hedef öldüyse ya da silindiyse saldırıyı bırak.
	if _has_attack_target and (not is_instance_valid(_attack_target) or _attack_target.health.is_dead()):
		_attack_target = null
		_has_attack_target = false
		if _attack_move_active:
			_nav_agent.target_position = _attack_move_destination
		else:
			_nav_agent.target_position = global_position

	if _is_swinging:
		_update_swing(delta)
		if _is_swinging and not _is_swing_mobile:
			velocity = Vector3.ZERO
			_turn_towards(_swing_target.global_position - global_position, delta)
			return

	# Attack-move aktifse menzile giren en yakın düşmanı hedef al.
	if _attack_move_active:
		var effective_range: float = maxf(_attack.attack_range, attack_move_acquire_range)
		var already_in_attack_range: bool = _has_attack_target and is_instance_valid(_attack_target) and _attack.is_in_range(self, _attack_target)
		if not already_in_attack_range:
			var nearest_enemy: Enemy = _find_nearest_enemy(effective_range)
			if nearest_enemy != null:
				if _attack_target != nearest_enemy:
					_attack_target = nearest_enemy
					_has_attack_target = true
					_nav_agent.target_position = nearest_enemy.global_position
			elif _has_attack_target:
				_attack_target = null
				_has_attack_target = false
				_nav_agent.target_position = _attack_move_destination

	if _attack_target != null and is_instance_valid(_attack_target):
		if _attack.is_in_range(self, _attack_target):
			velocity = Vector3.ZERO
			_turn_towards(_attack_target.global_position - global_position, delta)
			_perform_auto_attack(_attack_target)
			return
		# Menzilde değil: düşmana doğru yürü. Düşman yer değiştirdikçe yolu güncelle.
		if _nav_agent.target_position.distance_to(_attack_target.global_position) > CHASE_REPATH_DISTANCE:
			_nav_agent.target_position = _attack_target.global_position

	if _nav_agent.is_navigation_finished():
		if _attack_move_active and not _has_attack_target:
			_attack_move_active = false
		velocity = Vector3.ZERO
		return

	var next_point: Vector3 = _nav_agent.get_next_path_position()
	var direction: Vector3 = next_point - global_position
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		velocity = Vector3.ZERO
		return
	direction = direction.normalized()

	velocity = direction * move_speed * (downed.get_speed_multiplier() if downed != null else 1.0)
	if effects != null:
		velocity *= effects.get_speed_multiplier()
	move_and_slide()
	_turn_towards(direction, delta)
	_attack_while_moving()


## Sunucuda çalışır: Vur-Kaç feat'i varsa yürürken menzildeki en yakın düşmana vurur (issue #83).
func _attack_while_moving() -> void:
	if _feat_effects == null or is_down() or not _feat_effects.can_attack_while_moving():
		return
	var enemy: Enemy = _find_nearest_enemy(_attack.attack_range)
	if enemy != null:
		_perform_auto_attack(enemy, true)


## Sunucuda çalışır: kahraman menzilliyse ok/ateş topu fırlatır, yakınsa savurmaya başlar.
func _perform_auto_attack(target_enemy: Enemy, is_mobile: bool = false) -> void:
	if arpg_hero_data == null or not arpg_hero_data.is_ranged:
		_start_swing(target_enemy, is_mobile)
		return
	var previous: Node = CombatLog.swap_source(self)
	if _ranged_cooldown > 0.0 or target_enemy.health.is_dead():
		CombatLog.swap_source(previous)
		return
	_ranged_cooldown = 1.0 / maxf(_attack.attack_speed, 0.1)
	_play_attack_anim(0)
	_play_shot_sound()
	_fire_auto_attack_projectile(target_enemy)
	if _feat_effects != null:
		# Çoklu Ok: ek oklar yana açılarak çıkar ki ayrı ayrı görünsün (issue #83).
		var side: float = 1.0
		for extra_target: Enemy in _feat_effects.get_extra_shot_targets(target_enemy):
			_fire_auto_attack_projectile(extra_target, _feat_effects.get_extra_shot_multiplier(), side * 0.6)
			side = -side if side > 0.0 else 1.0 - side
	if downed != null:
		downed.on_strenuous_action()
	CombatLog.swap_source(previous)


# --- Yakın dövüş vuruşu ---

## Vuruş animasyonunu bu anki saldırı hızıyla oynatır (rig istemcilere de iletir).
func _play_attack_anim(combo_step: int) -> void:
	if _hero_rig != null:
		_hero_rig.attack_speed = _attack.attack_speed
		_hero_rig.trigger_attack_anim(combo_step)


## Sunucuda çalışır: savurmayı başlatır. Hasar burada değil, _finish_swing'de verilir.
## Bekleme süresi hazırlık kadar kalınca başlar, yoksa hazırlık saldırı hızını düşürürdü.
func _start_swing(target_enemy: Enemy, is_mobile: bool) -> void:
	if _is_swinging or _hero_rig == null or target_enemy.health.is_dead():
		return
	_hero_rig.attack_speed = _attack.attack_speed
	var windup: float = _hero_rig.get_windup_time()
	var cooldown: float = _attack.get_cooldown()
	if cooldown > windup:
		return
	_is_swinging = true
	_is_swing_mobile = is_mobile
	_has_swing_arc = false
	_swing_target = target_enemy
	# Sayaç ilk kez sonraki karede azalır; o kare düşülmezse her vuruşta bir kare gecikirdi.
	_swing_timer = maxf(cooldown, windup - get_physics_process_delta_time())
	_play_attack_anim(_combo_step)
	_play_swing_sfx(_combo_step)


## Sunucuda çalışır: savurmayı ilerletir. Emir değişirse (yürü, dur, başka hedef) hasar vermeden bırakır.
func _update_swing(delta: float) -> void:
	var is_target_alive: bool = is_instance_valid(_swing_target) and not _swing_target.health.is_dead()
	if not is_target_alive or (not _is_swing_mobile and _attack_target != _swing_target):
		_cancel_swing()
		return
	_swing_timer -= delta
	if _swing_timer <= SLASH_ARC_LEAD and not _has_swing_arc:
		_has_swing_arc = true
		var color: Color = SLASH_COLORS.get(arpg_hero_data.id, arpg_hero_data.accent_color)
		VfxHelper.spawn_slash_arc(get_parent(), global_position, _swing_target.global_position - global_position, _combo_step, color)
	if _swing_timer <= 0.0 and _attack.get_cooldown() <= 0.0:
		_finish_swing()


## Sunucuda çalışır: isabet anı. Hedef kaçtıysa savurma boşa gider.
func _finish_swing() -> void:
	var target_enemy: Enemy = _swing_target
	var step: int = _combo_step
	_is_swinging = false
	_swing_target = null
	if not _attack.is_in_range(self, target_enemy, SWING_RANGE_TOLERANCE):
		return
	var hit_position: Vector3 = target_enemy.global_position
	var previous: Node = CombatLog.swap_source(self)
	var previous_sound: HitSound.Kind = HitSound.swap(HitSound.Kind.SWING)
	var has_attacked: bool = _attack.try_attack(target_enemy.health)
	HitSound.swap(previous_sound)
	if has_attacked:
		_combo_step = (step + 1) % _hero_rig.get_combo_size()
		# Yavaş saldırıda kombo iki vuruş arasında sıfırlanmasın.
		_combo_timer = maxf(COMBO_RESET_TIME, 1.0 / maxf(_attack.attack_speed, 0.1) + 0.5)
		if _attack.last_attack_hit:
			# Düşmanın parlaması Enemy._on_damaged'da.
			VfxHelper.spawn_sparks(get_parent(), hit_position + Vector3.UP * 0.4, arpg_hero_data.accent_color, 5, 1.3)
			_play_impact_feedback(step)
			_relay_rig_action(&"impact", step)
			abilities.on_auto_attack_hit(target_enemy)
		if target_enemy.health.is_dead() and _feat_effects != null:
			_feat_effects.on_melee_kill(target_enemy)
		if downed != null:
			downed.on_strenuous_action()
	CombatLog.swap_source(previous)


## Sunucuda çalışır: isabetten önceki savurmayı bırakır. Bekleme süresi harcanmaz.
func _cancel_swing() -> void:
	if not _is_swinging:
		return
	_is_swinging = false
	_swing_target = null
	if _hero_rig != null:
		_hero_rig.cancel_attack_anim()


## İsabet sesinin türü: Korgath ağır, diğer yakın dövüşçüler kılıç.
func get_melee_hit_kind() -> HitSound.Kind:
	return HitSound.Kind.HEAVY if arpg_hero_data.id == "korgath" else HitSound.Kind.SWORD


## Her bilgisayarda çalışır: takla, kısık savurma sesi.
func _play_roll_sound() -> void:
	var is_own: bool = is_locally_controlled()
	AudioManager.play_combat("sword_swing", global_position, SfxLibrary.ROLL_DB + (0.0 if is_own else SfxLibrary.OTHERS_DB), 1.0, is_own)


## Her bilgisayarda çalışır: yaydan çıkan ok. Diğer menzilli kahramanların atışı sessizdir.
func _play_shot_sound() -> void:
	if arpg_hero_data == null or arpg_hero_data.id != "veyra":
		return
	var is_own: bool = is_locally_controlled()
	AudioManager.play_combat("arrow_fly", global_position, 0.0 if is_own else SfxLibrary.OTHERS_DB, 1.0, is_own)


## Her bilgisayarda çalışır: savurma sesi. Korgath ağır, diğerleri kılıç. Son kombo vuruşu daha güçlü.
## Başkasının savurması kısık duyulur, uzaktaysa hiç duyulmaz.
func _play_swing_sfx(combo_step: int) -> void:
	var is_own: bool = is_locally_controlled()
	var volume: float = (0.0 if is_own else SfxLibrary.OTHERS_DB) + (SfxLibrary.FINISHER_DB if combo_step == 2 else 0.0)
	var sfx_id: String = "heavy_swing" if get_melee_hit_kind() == HitSound.Kind.HEAVY else "sword_swing"
	AudioManager.play_combat(sfx_id, global_position, volume, [1.0, 1.04, 0.94][clampi(combo_step, 0, 2)], is_own)


## Her bilgisayarda çalışır: isabetin tek sesi. Başkasınınki kısıktır. Sahibinde ayrıca çok hafif kamera darbesi.
func _play_impact_feedback(combo_step: int) -> void:
	if arpg_hero_data == null:
		return
	var is_own: bool = is_locally_controlled()
	var is_finisher: bool = combo_step == 2
	var volume: float = (0.0 if is_own else SfxLibrary.OTHERS_DB) + (SfxLibrary.FINISHER_DB if is_finisher else 0.0)
	var sfx_id: String = "heavy_hit" if get_melee_hit_kind() == HitSound.Kind.HEAVY else "sword_hit"
	AudioManager.play_combat(sfx_id, global_position, volume, 0.94 if is_finisher else 1.0, is_own)
	if not is_own:
		return
	TopDownCamera.shake_active(0.2 if is_finisher else 0.12)


## Sunucuda çalışır: normal saldırının tek mermisi. damage_mult ve side_offset Çoklu Ok içindir.
func _fire_auto_attack_projectile(target_enemy: Enemy, damage_mult: float = 1.0, side_offset: float = 0.0) -> void:
	var proj := SpellProjectile.new()
	proj.speed = 26.0
	proj.max_range = _attack.attack_range + 4.0
	proj.hit_radius = 0.75
	var crit_chance: float = 0.10 + float(int(talents.get("might", 0))) * 0.04
	var is_crit: bool = randf() < crit_chance
	if is_crit:
		damage_mult *= 1.65
		if not is_bot():
			TopDownCamera.shake_active(0.16)
	proj.attack_bonus = CombatStats.get_bonus_against(self, target_enemy)
	if _feat_effects != null:
		damage_mult *= _feat_effects.get_shot_damage_multiplier(target_enemy)
		if proj.attack_bonus != CombatStats.NO_ROLL:
			proj.attack_bonus += _feat_effects.get_shot_attack_bonus(target_enemy)
	proj.damage = roundi(float(_attack.damage) * damage_mult)
	proj.target_group = "enemies"
	proj.homing_target = target_enemy
	proj.color = arpg_hero_data.projectile_color
	proj.projectile_scale = 0.75
	if arpg_hero_data.id == "veyra":
		proj.is_arrow = true
		proj.chill_stacks = 1
	if stat_block != null:
		proj.mark_bonus = stat_block.get_tree_multiplier(SkillModifier.Effect.MARK) - 1.0
		proj.mark_duration = MARK_SECONDS
	# Aelira'nın pasifi: iyileştirme ya da kalkandan sonraki ilk mermi (issue #111).
	if abilities.take_mark_shot():
		proj.mark_bonus += HeroAbilityController.AELIRA_MARK_BONUS
		proj.mark_duration = maxf(proj.mark_duration, HeroAbilityController.AELIRA_MARK_SECONDS)
	var dir: Vector3 = target_enemy.global_position - global_position
	dir.y = 0.0
	proj.direction = dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
	get_parent().add_child(proj)
	proj.global_position = global_position + Vector3.UP * 1.05 + proj.direction.cross(Vector3.UP) * side_offset


func _on_level_up() -> void:
	# Ustalık puanı kampanyanındır. Stat sisteminde puanlar StatBlock'tadır (issue #82).
	if stat_block == null:
		skill_points += 1
	if arpg_hero_data != null:
		apply_hero(arpg_hero_data, false)
	if not is_down():
		health.heal(100)
	abilities.restore_mana(60.0)
	TopDownCamera.shake_active(0.22)
	var level_text: String = ("SEVİYE %d! (+1 Yetenek Puanı)" if stat_block == null else "SEVİYE %d! Puan dağıt (C, T)") % level
	VfxHelper.spawn_pillar(get_parent(), global_position, 1.8, Color(1.0, 0.85, 0.25), 0.65)
	VfxHelper.spawn_floating_text(get_parent(), global_position + Vector3.UP * 0.7, level_text, Color(1.0, 0.88, 0.28), true)
	talents_changed.emit(skill_points, talents)


func _emit_active_shrine_status() -> void:
	if frenzy_timer > 0.0:
		shrine_buff_changed.emit("⚡ Öfke (+%45 Hasar)", frenzy_timer, Color(1.0, 0.72, 0.16))
	elif protection_timer > 0.0:
		shrine_buff_changed.emit("🛡 Koruma (+10 Zırh)", protection_timer, Color(0.36, 0.86, 1.0))
	elif greed_timer > 0.0:
		shrine_buff_changed.emit("💰 Servet (Altın Yağmuru)", greed_timer, Color(1.0, 0.90, 0.26))
	else:
		shrine_buff_changed.emit("", 0.0, Color.WHITE)


func _on_shield_changed(current_shield: int) -> void:
	_visuals.set_shield_visible(current_shield > 0)


func _on_damaged(amount: int, _is_critical: bool) -> void:
	if not is_bot():
		_play_hurt_sound()
		TopDownCamera.shake_active(0.26)
	if _hero_rig != null:
		_hero_rig.trigger_hit_flash()
	VfxHelper.spawn_floating_text(get_parent(), global_position, "-%d" % amount, Color(1.0, 0.35, 0.32), false)


## Her bilgisayarda çalışır: bu kahraman hasar aldı. Başkasınınki kısıktır.
func _play_hurt_sound() -> void:
	AudioManager.play_combat("player_hurt", global_position, -7.0 if is_locally_controlled() else -15.0)


## Karakteri verilen yöne yumuşakça çevirir. Kapsülün önü -Z yönüdür.
func _turn_towards(direction: Vector3, delta: float) -> void:
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		return
	var target_yaw: float = atan2(-direction.x, -direction.z)
	var turn_weight: float = 1.0 - exp(-turn_speed * delta)
	rotation.y = lerp_angle(rotation.y, target_yaw, turn_weight)


## Sunucuda çalışır: "enemies" grubundaki, verilen yatay menzil içindeki en yakın canlı düşmanı döndürür.
func _find_nearest_enemy(max_range: float) -> Enemy:
	var nearest: Enemy = null
	var nearest_dist_sq: float = max_range * max_range
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy == null or not is_instance_valid(enemy) or enemy.health.is_dead():
			continue
		var offset: Vector3 = enemy.global_position - global_position
		offset.y = 0.0
		var dist_sq: float = offset.length_squared()
		if dist_sq <= nearest_dist_sq:
			nearest_dist_sq = dist_sq
			nearest = enemy
	return nearest


# --- Yere düşme (issue #85) ---

## Yerde mi (can çekişiyor ya da stabil)? Stat sistemi kapalıysa hep false.
func is_lying() -> bool:
	return downed != null and downed.is_lying()


## Canı 0 puan ya da altında mı (Aciz dahil)? Stat sistemi kapalıysa hep false.
func is_down() -> bool:
	return downed != null and downed.is_down()


## Sersemlemiş mi (issue #160)? Stat sistemi kapalıysa hep false.
func is_stunned() -> bool:
	return effects != null and effects.is_active(HeroStatusEffects.Kind.STUN)


## Sunucuda çalışır (HeroStatusEffects): başlamış vuruş ve hazırlanan büyü kesilir. Büyünün manası ve bekleme
## süresi geri gelmez. Havadaki atılma kesilmez: kahraman varır, kalan süre kadar orada sersem kalır.
func on_stunned() -> void:
	_cancel_swing()
	if not abilities.is_dashing():
		_cancel_cast()


## Duruyor ve saldırmıyor mu? Kaldırma için gerekir.
func is_idle() -> bool:
	return velocity.length_squared() < 0.01 and not _has_attack_target and not health.is_dead()


## Sunucuda çalışır: bütün emirleri bırakır ve durur.
func halt() -> void:
	_pending_interactable = null
	_pending_breakable = null
	_attack_target = null
	_has_attack_target = false
	_attack_move_active = false
	_nav_agent.target_position = global_position
	velocity = Vector3.ZERO


func is_input_locked() -> bool:
	return controls_locked or is_cinematic_locked


## Her bilgisayarda çalışır (CinematicDirector). Açılınca bütün emirler, hedefleme ve yarım kalan
## yetenek iptal olur; harcanan mana ve bekleme süresi geri gelmez.
func set_cinematic_lock(value: bool) -> void:
	is_cinematic_locked = value
	var fader := get_node_or_null(^"OcclusionFader") as OcclusionFader
	if fader != null:
		fader.is_suspended = value
	if not value:
		return
	_cancel_all_targeting()
	_hold_move_armed = false
	_cancel_swing()
	_cancel_cast()
	halt()


## DownedState çağırır (sunucuda ve istemcide): modeli yatırır ya da kaldırır.
func set_lying(lying: bool) -> void:
	if lying:
		_cancel_swing()
		_cancel_cast()
		_cancel_all_targeting()
	if _hero_rig != null:
		_hero_rig.set_lying(lying)


# --- Ölüm bedeli ve yeni karakter (issue #85, MissionState çağırır) ---

## Sunucuda çalışır: Normal modun ölüm bedelini alır. Seviye düşmez. Sonuç: (XP, altın).
func take_death_penalty() -> Vector2i:
	if not multiplayer.is_server():
		return Vector2i.ZERO
	var rules := StatRules.get_rules()
	# Seviye tavanında XP çubuğu sadece dolu görünür, kaybedilecek XP yoktur.
	var xp_loss: int = 0 if level >= rules.max_level else mini(roundi(float(xp_to_next) * rules.death_xp_loss), xp)
	var gold_loss: int = roundi(float(gold) * rules.death_gold_loss)
	xp -= xp_loss
	gold -= gold_loss
	progression_changed.emit(level, xp, xp_to_next, gold)
	return Vector2i(xp_loss, gold_loss)


## Sunucuda çalışır: ceset alındı. Sahibi hâlâ ölüyse seviye atlama bir sonraki ödülü bekler.
func restore_death_penalty(xp_amount: int, gold_amount: int) -> void:
	if not multiplayer.is_server():
		return
	gold += gold_amount
	if stat_block == null or level < StatRules.get_rules().max_level:
		xp += xp_amount
	progression_changed.emit(level, xp, xp_to_next, gold)
	add_rewards(0, 0)


## Sunucuda çalışır: şu anki kahraman Hardcore'da kalıcı öldü. Paralı askerin yerine yenisi bulunur.
func lose_current_hero() -> void:
	if multiplayer.is_server() and not arpg_hero_data.is_mercenary:
		lost_hero_ids.append(arpg_hero_data.id)


## Sunucuda çalışır: ölen karakterin yerine yenisi. Eşya, altın ve puanlar eskisiyle gider.
func start_new_character(hero: ArpgHeroData, new_level: int) -> void:
	if not multiplayer.is_server() or not health.is_dead():
		return
	equipped_items.clear()
	backpack.clear()
	weapon_upgrade_level = 0
	armor_upgrade_level = 0
	potions = 3
	gold = 0
	xp = 0
	level = new_level
	xp_to_next = StatRules.xp_to_next(level)
	_stat_blocks[hero.get_net_id()] = StatBlock.create_for(hero)
	apply_hero(hero, true)
	_on_revived()


## Sunucuda çalışır: can bitince karakter durur, girdi ve hareket kapanır.
func _on_died() -> void:
	_cancel_all_targeting()
	_cancel_swing()
	_cancel_cast()
	_attack_target = null
	_has_attack_target = false
	_attack_move_active = false
	velocity = Vector3.ZERO
	remove_from_group("players")
	set_physics_process(false)
	set_process_unhandled_input(false)
	if _hero_rig != null:
		_hero_rig.trigger_death_anim()
	died.emit()


# --- Co-op eşitleme ve canlanma (karar kaydı 0005) ---

## NetSync: durumu sunucudan istemcilere gönderen düğüm. Kahramanın yetkisi sahibinde
## (girdi), NetSync'in yetkisi her zaman sunucuda (peer 1). Kimseye görünmez başlar;
## ArenaMap haritayı yükleyen oyunculara set_net_visible_for ile açar.
func _setup_net_sync() -> void:
	var config := SceneReplicationConfig.new()
	for prop: String in NET_SYNC_PROPERTIES:
		var path := NodePath(prop)
		config.add_property(path)
		config.property_set_replication_mode(path, SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	_net_sync = MultiplayerSynchronizer.new()
	_net_sync.name = "NetSync"
	_net_sync.public_visibility = false
	_net_sync.replication_config = config
	add_child(_net_sync)
	_net_sync.set_multiplayer_authority(1)


## Sunucuda çalışır: bu kahramanın durumu (ve ilk doğuşu) peer_id'ye gönderilsin mi.
func set_net_visible_for(peer_id: int, net_visible: bool) -> void:
	if multiplayer.is_server() and _net_sync != null:
		_net_sync.set_visibility_for(peer_id, net_visible)


## Sunucuda çalışır: eşitlenen özellikleri günceller (NetSync değişeni gönderir).
func _update_net_state() -> void:
	if arpg_hero_data != null:
		net_hero_id = arpg_hero_data.get_net_id()
	net_vitals = Vector4i(health.current_health, health.max_health, health.current_shield, health.death_threshold)
	if downed != null:
		net_downed = downed.to_net()
	if effects != null:
		net_effects = effects.to_net()
	var aura: PartyAura = PartyAura.find(self)
	if aura != null:
		net_aura = aura.radius
	if abilities != null:
		net_mana = Vector2(abilities.current_mana, abilities.max_mana)
		var values := PackedFloat32Array(abilities.cooldowns)
		values.append(ceilf(abilities.cleanse_left))  # Tam saniye: gereksiz ağ trafiği olmasın.
		net_cooldowns = values
		net_passive = abilities.passive_counter
	# Oran 0.05 adımla gider: her karede ağ trafiği olmasın.
	var evade_ratio: float = evade_recharge_timer / maxf(get_evade_cooldown(), 0.01) if evade_charges < MAX_EVADE_CHARGES else 0.0
	net_evade = Vector2(float(evade_charges), snappedf(evade_ratio, 0.05))
	net_progress = PackedInt32Array([level, xp, xp_to_next, gold, potions])
	if _is_build_dirty and arpg_hero_data != null:
		_is_build_dirty = false
		net_build = StatSync.pack(net_hero_id, stat_block, _attack.damage, _attack.attack_speed)


## Sunucuda: modelin animasyon tetiklemesini bu kahramanı gören istemcilere iletir.
func _relay_rig_action(kind: StringName, slot_index: int) -> void:
	if _net_sync == null or multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		return
	for peer_id: int in multiplayer.get_peers():
		if _net_sync.get_visibility_for(peer_id):
			_show_rig_action.rpc_id(peer_id, kind, slot_index)


## İstemcide çalışır, sadece sunucu çağırabilir: animasyonu oynatır.
@rpc("any_peer", "call_remote", "unreliable_ordered")
func _show_rig_action(kind: StringName, slot_index: int) -> void:
	if multiplayer.is_server() or multiplayer.get_remote_sender_id() != 1 or _hero_rig == null:
		return
	if kind == &"impact":
		_play_impact_feedback(slot_index)
		return
	if kind == &"cast_impact":
		_play_cast_feedback(_hero_rig.get_cast_id(slot_index))
		return
	if kind == &"hit" and not is_bot():
		_play_hurt_sound()
	if kind == &"roll":
		_play_roll_sound()
	if kind == &"attack":
		_hero_rig.attack_speed = _attack.attack_speed
		if arpg_hero_data != null and arpg_hero_data.is_ranged:
			_play_shot_sound()
		elif arpg_hero_data != null:
			_play_swing_sfx(slot_index)
	_hero_rig.play_action(kind, slot_index)


func _is_net_client() -> bool:
	return is_node_ready() and not multiplayer.is_server()


## İstemcide çalışır: sunucunun seçtiği kahramanı uygular (model ve yetenekler).
func _apply_net_hero() -> void:
	if not _is_net_client() or net_hero_id.is_empty():
		return
	if arpg_hero_data != null and arpg_hero_data.get_net_id() == net_hero_id:
		return
	apply_hero(HeroCatalog.get_by_net_id(net_hero_id), false)
	# Aura paketi kahramandan önce geldiyse halka eski kahramanın renginde kalmasın.
	var aura: PartyAura = PartyAura.find(self)
	if aura != null:
		aura.refresh_color()
	# Paket kahramandan önce geldiyse şimdi uygulanır.
	_apply_net_build()


## İstemcide çalışır: can ve kalkanı uygular. Can ölüm sınırına inerse ölüm, geri gelirse canlanma.
func _apply_net_vitals() -> void:
	if not _is_net_client() or net_vitals.y < 0:
		return
	var was_dead: bool = health.is_dead()
	health.death_threshold = net_vitals.w
	health.max_health = maxi(net_vitals.y, 1)
	health.current_health = net_vitals.x
	health.current_shield = net_vitals.z
	health.health_changed.emit(health.current_health, health.max_health)
	health.shield_changed.emit(health.current_shield)
	if not was_dead and health.is_dead():
		_on_died()
	elif was_dead and not health.is_dead():
		apply_hero(arpg_hero_data, false)
		_on_revived()


## İstemcide çalışır: yere düşme durumu. İlk gelişte DownedState'i de kurar.
func _apply_net_downed() -> void:
	if not _is_net_client() or net_downed.is_empty():
		return
	if downed == null:
		downed = DownedState.get_or_create(self)
	downed.apply_net(net_downed)


## İstemcide çalışır: durum etkileri. İlk gelişte HeroStatusEffects'i de kurar.
func _apply_net_effects() -> void:
	if not _is_net_client() or net_effects.is_empty():
		return
	if effects == null:
		effects = HeroStatusEffects.get_or_create(self)
	effects.apply_net(net_effects)


## İstemcide çalışır: auranın yerdeki halkası.
func _apply_net_aura() -> void:
	if _is_net_client() and (net_aura > 0.0 or PartyAura.find(self) != null):
		PartyAura.get_or_create(self).set_radius(net_aura)


## İstemcide çalışır: pasif yetenek yükü.
func _apply_net_passive() -> void:
	if not _is_net_client() or net_passive < 0 or abilities == null:
		return
	abilities.passive_counter = net_passive
	abilities.emit_passive_stacks()


## İstemcide çalışır: kaçınma taklası yükleri (HUD).
func _apply_net_evade() -> void:
	if not _is_net_client() or net_evade.x < 0.0:
		return
	evade_charges = int(net_evade.x)
	evade_changed.emit(evade_charges, MAX_EVADE_CHARGES, net_evade.y)


## İstemcide, sadece kahramanın sahibinde çalışır: stat, feat ve ağacın kopyasını kurar.
## C, V, T ekranları ve yetenek çubuğu bununla dolar.
func _apply_net_build() -> void:
	if not _is_net_client() or not is_multiplayer_authority() or arpg_hero_data == null:
		return
	var data: Dictionary = StatSync.read(net_build, arpg_hero_data.get_net_id())
	stat_block = StatSync.unpack(data, arpg_hero_data, stat_block) if not data.is_empty() else null
	if stat_block != null:
		_apply_net_attack()
	abilities.refresh_tree()
	# refresh_tree beklemeleri istemcinin eski bilgisinden kurar; doğrusu sunucununki.
	_apply_net_cooldowns()
	stats_refreshed.emit()


## İstemcide çalışır: sunucunun hesapladığı hasar ve saldırı hızı (karakter ekranında görünür).
func _apply_net_attack() -> void:
	var data: Dictionary = StatSync.read(net_build, arpg_hero_data.get_net_id())
	if not data.is_empty():
		_attack.damage = data["damage"]
		_attack.attack_speed = data["attack_speed"]


func _apply_net_mana() -> void:
	if not _is_net_client() or net_mana.x < 0.0 or abilities == null:
		return
	abilities.current_mana = net_mana.x
	abilities.max_mana = net_mana.y
	abilities.mana_changed.emit(abilities.current_mana, abilities.max_mana)


func _apply_net_progress() -> void:
	if not _is_net_client() or net_progress.size() < 5:
		return
	level = net_progress[0]
	xp = net_progress[1]
	xp_to_next = net_progress[2]
	gold = net_progress[3]
	potions = net_progress[4]
	progression_changed.emit(level, xp, xp_to_next, gold)
	potions_changed.emit(potions, MAX_POTIONS)


func _apply_net_cooldowns() -> void:
	if not _is_net_client() or abilities == null or net_cooldowns.size() != abilities.cooldowns.size() + 1:
		return
	for i: int in abilities.cooldowns.size():
		abilities.cooldowns[i] = net_cooldowns[i]
	abilities.cleanse_left = net_cooldowns[-1]
	abilities.cooldowns_changed.emit(abilities.cooldowns.duplicate(), abilities.max_cooldowns.duplicate())


## Sunucuda çalışır: co-op'ta ölen kahramanı olduğu yerde canlandırır (ArenaMap çağırır).
## Can ve mana dolar, model yeniden kurulur. İstemciler bunu net_vitals'tan anlar.
func revive() -> void:
	if not multiplayer.is_server() or not health.is_dead() or arpg_hero_data == null:
		return
	apply_hero(arpg_hero_data, true)
	_on_revived()


func _on_revived() -> void:
	if not is_in_group("players"):
		add_to_group("players")
	set_physics_process(true)
	set_process_unhandled_input(true)
	velocity = Vector3.ZERO
	_nav_agent.target_position = global_position
	revived.emit()


# --- Hedefleme & Görsel Göstergeler ---

func _enter_attack_move_targeting() -> void:
	_awaiting_attack_move_click = true
	CursorManager.set_attack_move_mode(true)


func _cancel_attack_move_targeting() -> void:
	if not _awaiting_attack_move_click:
		return
	_awaiting_attack_move_click = false
	CursorManager.set_attack_move_mode(false)


func _cancel_skill_targeting() -> void:
	if _aiming_skill_index == -1:
		return
	_aiming_skill_index = -1
	_visuals.hide_aim_indicators()
	CursorManager.set_skill_target_mode(false)
	targeting_skill_changed.emit(-1)


func _cancel_all_targeting() -> void:
	_cancel_skill_targeting()
	_cancel_attack_move_targeting()


func _update_aim_indicators() -> void:
	var skill: ArpgSkillData = abilities.get_skill(_aiming_skill_index)
	if skill != null:
		_visuals.update_aim_indicators(skill, PlayerRaycast.get_mouse_ground_point(self))


func _apply_silhouette() -> void:
	_visuals.apply_silhouette(_mesh)


## Farenin altındaki ilk nesne (PlayerRaycast). Hero da kullanır.
func _get_click_hit(screen_position: Vector2) -> Dictionary:
	return PlayerRaycast.get_click_hit(self, screen_position)


## OcclusionFader çağırır (her bilgisayarda yerelde): kahraman bir objenin arkasındaysa
## silüeti yumuşakça açar, çıkınca kapatır. Açık alanda kapalı kalır; yoksa kahramanın
## başı kendi gövdesini örttüğü yerler de mavi görünürdü. Sadece görüntü.
func set_silhouette_active(active: bool) -> void:
	_visuals.set_silhouette_active(active)
