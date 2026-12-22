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
## - 1 / 2 / 3: test için kahramanlar arasında (Barok, Veyra, Solarion) anında geçiş.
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

## Tıklama işaretinin ekranda kalma süresi.
@export_range(0.1, 3.0, 0.05, "suffix:s") var click_marker_duration: float = 0.5

## Saldırı-yürüyüş (A + sol tık) sırasında düşmanın otomatik hedefleneceği mesafe.
@export_range(0.5, 30.0, 0.5, "suffix:m") var attack_move_acquire_range: float = 6.5

## Normal yürüme tıklama halkasının rengi.
@export var move_marker_color: Color = Color(1.0, 0.85, 0.2, 1.0)

## Saldırı-yürüyüş (A + sol tık) tıklama halkasının rengi.
@export var attack_move_marker_color: Color = Color(0.95, 0.25, 0.2, 1.0)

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

const RAY_LENGTH: float = 1000.0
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
const SPELL_ZONE_SHADER: Shader = preload("res://scenes/shaders/spell_zone.gdshader")
## Objenin arkasında kalınca görünen mavi silüet (issue #64).
const HERO_SILHOUETTE_SHADER: Shader = preload("res://scenes/shaders/hero_silhouette.gdshader")
## Sağ tık bir engele denk gelirse ışın en fazla kaç engelin içinden geçirilir (issue #64).
const WALK_THROUGH_MAX_STEPS: int = 4
## Navmesh yolu tıklanan noktaya bu kadar yaklaşamıyorsa oraya yürünemez (kaya/uçurum tepesi).
const WALK_THROUGH_REACH: float = 1.0

@onready var _nav_agent: NavigationAgent3D = $NavigationAgent3D
@onready var _click_marker: Node3D = $ClickMarker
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
## Stat sistemi (issue #81). null: kapalı, kahraman eski değerleriyle oynanır.
## enable_stats() ile açılır. Şimdilik sadece combat_test_01 açıyor.
var stat_block: StatBlock
var _stats_enabled: bool = false
## Feat'lerin savaş etkileri (issue #83). Stat sistemi kapalıyken null.
var _feat_effects: FeatEffects
## Yere düşme durumu (issue #85). Stat sistemi kapalıysa null: can 0 olunca eskisi gibi ölür.
var downed: DownedState
## Hardcore'da ölen kahramanlar (sunucuda): 1/2/3 ile bunlara dönülemez.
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
	".:net_aura",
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
## StatSync.pack: stat, feat ve yetenek ağacı (issue #94). Boş: stat sistemi kapalı.
var net_build: PackedByteArray = PackedByteArray():
	set(value):
		net_build = value
		_apply_net_build()
## Sunucuda: stat değişti, net_build yeniden paketlenecek.
var _is_build_dirty: bool = true
var _net_sync: MultiplayerSynchronizer

var _marker_tween: Tween
var _click_marker_material: StandardMaterial3D
var _awaiting_attack_move_click: bool = false
var _aiming_skill_index: int = -1
var _attack_target: Enemy
var _has_attack_target: bool = false
var _attack_move_active: bool = false
var _attack_move_destination: Vector3 = Vector3.ZERO
var _pending_interactable: InteractableProp = null
var _pending_breakable: BreakableProp = null
var _ranged_cooldown: float = 0.0
var _hold_move_timer: float = 0.0
## Sol tuşa dünyada mı basıldı? Menüde ya da açılır listede başlayan basış yürütmez.
var _hold_move_armed: bool = false
var _lantern_light: OmniLight3D
var _lantern_time: float = 0.0

var _hero_rig: StylizedRig
## Mavi silüet malzemesi ve şu an açık mı (issue #64, sadece görüntü).
var _silhouette_mat: ShaderMaterial
var _silhouette_active: bool = false
var _silhouette_tween: Tween
var _shield_dome: MeshInstance3D
var _aim_range_ring: MeshInstance3D
var _aim_target_ring: MeshInstance3D
var _aim_line_mesh: MeshInstance3D
var _aim_range_mat: ShaderMaterial
var _aim_target_mat: ShaderMaterial
var _aim_line_mat: StandardMaterial3D


func _ready() -> void:
	_nav_agent.target_position = global_position
	_click_marker.visible = false
	_setup_click_marker_material()
	_setup_aim_indicators()
	if not (self is Hero):
		_setup_diablo_lantern()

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
	_apply_hero_silhouette.call_deferred()
	if not multiplayer.is_server():
		# Durum _ready'den önce geldiyse şimdi uygula.
		_apply_net_hero()
		_apply_net_vitals()
		_apply_net_mana()
		_apply_net_progress()
		_apply_net_cooldowns()
		_apply_net_downed()
		_apply_net_aura()
		_apply_net_build()


func _exit_tree() -> void:
	_cancel_all_targeting()


## Kahramanı uygular (statlar, ekipman bonusları, 3D model, yetenekler).
func apply_hero(new_hero: ArpgHeroData, reset_vitals: bool = true) -> void:
	if new_hero == null:
		return
	arpg_hero_data = new_hero
	_select_stat_block()
	_cancel_all_targeting()

	_recalculate_stats(reset_vitals)

	abilities.setup(self, new_hero, level, reset_vitals)
	_hero_rig = HeroVisualBuilder.apply_hero_visuals(self, _mesh, new_hero)
	if multiplayer.is_server():
		_hero_rig.action_triggered.connect(_relay_rig_action)
	_shield_dome = _hero_rig.shield_dome
	_on_shield_changed(health.current_shield)
	# Silah modelleri meshlerini _ready'de kurabilir: bir sonraki karede uygula.
	_apply_hero_silhouette.call_deferred()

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


func _recalculate_stats(reset_vitals: bool) -> void:
	if arpg_hero_data == null:
		return
	var t_might: int = int(talents.get("might", 0))
	var t_vit: int = int(talents.get("vitality", 0))
	var t_agi: int = int(talents.get("agility", 0))
	var t_wis: int = int(talents.get("wisdom", 0))

	var gear_dmg: int = weapon_upgrade_level * 6 + t_might * 5
	var gear_hp: int = armor_upgrade_level * 45 + t_vit * 60
	var gear_armor: float = float(armor_upgrade_level) * 1.5 + float(t_vit) * 1.5 + (10.0 if protection_timer > 0.0 else 0.0)
	var gear_speed: float = float(t_agi) * 0.35
	for slot_key: Variant in equipped_items:
		var it: LootItem = equipped_items[slot_key] as LootItem
		if it != null:
			gear_dmg += it.bonus_damage
			gear_hp += it.bonus_health
			gear_armor += it.bonus_armor
			gear_speed += it.bonus_speed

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
	# İstemcideki kopya hesap yapmaz: sonuçlar net_vitals, net_mana ve net_build ile gelir.
	if stat_block != null and multiplayer.is_server():
		stat_block.set_level(level)
		# Can artık yüzdeyle değil, can zarı ve CON ile büyür (issue #82).
		hp_scale = 1.0
		# abilities.setup ile aynı artış: puan değişince mana seviye 1 değerine düşmesin.
		mana_scale = 1.0 + float(maxi(level - 1, 0)) * 0.08
		var dex_mod: int = stat_block.get_mod(StatRules.Stat.DEX)
		stat_dmg_mult = StatRules.attack_damage_multiplier(arpg_hero_data.is_ranged, stat_block.get_mod(StatRules.Stat.STR), dex_mod)
		stat_speed_mult = StatRules.attack_speed_multiplier(dex_mod)
		stat_mana_mult = StatRules.mana_regen_multiplier(stat_block.get_mod(StatRules.Stat.WIS))
		# Feat'lerin sürekli bonusları (issue #83).
		stat_dmg_mult *= 1.0 + stat_block.sum_feats(&"attack_damage")
		stat_speed_mult *= 1.0 + stat_block.sum_feats(&"attack_speed")
		_feat_effects = FeatEffects.get_or_create(self)
		if downed != null:
			stat_dmg_mult *= downed.get_survival_multiplier()
		# Yetenek ağacının pasifleri (issue #84).
		stat_dmg_mult *= stat_block.get_tree_multiplier(SkillModifier.Effect.ATTACK_DAMAGE)
		stat_speed_mult *= stat_block.get_tree_multiplier(SkillModifier.Effect.ATTACK_SPEED)
		stat_mana_mult *= stat_block.get_tree_multiplier(SkillModifier.Effect.MANA_REGEN)
		mana_scale *= stat_block.get_tree_multiplier(SkillModifier.Effect.MAX_MANA)
		stat_move_mult = stat_block.get_tree_multiplier(SkillModifier.Effect.MOVE_SPEED)
		stat_hp = int(stat_block.sum_feats(&"health")) + stat_block.get_tree_bonus(SkillModifier.Effect.HEALTH) + StatRules.bonus_health(stat_block.get_mod(StatRules.Stat.CON), level) + StatRules.level_health(stat_block.class_data.hit_die, level)
		CombatStats.get_or_create(self).apply_block(stat_block, arpg_hero_data.is_ranged)

	move_speed = (arpg_hero_data.move_speed + gear_speed) * frenzy_spd_mult * stat_move_mult
	_attack.damage = roundi(float(roundi(float(arpg_hero_data.attack_damage) * dmg_scale) + gear_dmg) * frenzy_dmg_mult * stat_dmg_mult)
	_attack.attack_speed = arpg_hero_data.attack_speed * (1.25 if frenzy_timer > 0.0 else 1.0) * stat_speed_mult
	_attack.attack_range = arpg_hero_data.attack_range

	if abilities != null:
		abilities.max_mana = arpg_hero_data.max_mana * mana_scale + float(t_wis) * 35.0
		abilities.mana_regen = arpg_hero_data.mana_regen + float(t_wis) * 1.5
		abilities.mana_regen_multiplier = stat_mana_mult
		if reset_vitals:
			abilities.current_mana = abilities.max_mana
		elif stat_block != null:
			# Ağaç puanı geri verilince mana tavanı düşebilir.
			abilities.current_mana = minf(abilities.current_mana, abilities.max_mana)
		abilities.mana_changed.emit(abilities.current_mana, abilities.max_mana)

	if multiplayer.is_server():
		var total_hp: int = roundi(float(arpg_hero_data.max_health) * hp_scale) + gear_hp + stat_hp
		if downed != null:
			total_hp = roundi(float(total_hp) * downed.get_max_health_multiplier() * downed.get_survival_multiplier())
		health.configure(total_hp, arpg_hero_data.armor + gear_armor, not reset_vitals)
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
	if not multiplayer.is_server() or controls_locked or health.is_dead() or is_down():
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

	var start_pos: Vector3 = global_position
	health.set_invulnerable(0.38)
	AudioManager.play_sfx("swing", -4.0)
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


func get_evade_cooldown() -> float:
	var t_agi: int = int(talents.get("agility", 0))
	var cooldown: float = maxf(BASE_EVADE_COOLDOWN - float(t_agi) * 0.35, 1.8)
	# Tetikte düğümü (issue #87).
	return cooldown * stat_block.get_tree_multiplier(SkillModifier.Effect.EVADE_COOLDOWN) if stat_block != null else cooldown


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
	if not multiplayer.is_server() or item == null:
		return false
	if item.rarity == LootItem.Rarity.LEGENDARY:
		legendary_picked_up.emit()
	var current: LootItem = equipped_items.get(item.slot, null) as LootItem
	if current != null and current.get_power_score() >= item.get_power_score():
		return false
	if current != null and backpack.size() < MAX_BACKPACK:
		backpack.append(current)
	equipped_items[item.slot] = item
	_recalculate_stats(false)
	equipment_changed.emit(equipped_items)
	backpack_changed.emit(backpack)
	progression_changed.emit(level, xp, xp_to_next, gold)
	return true


## Eşyayı çantaya ekler (doluysa false döner).
func add_to_backpack(item: LootItem) -> bool:
	if not multiplayer.is_server() or item == null or backpack.size() >= MAX_BACKPACK:
		return false
	backpack.append(item)
	backpack_changed.emit(backpack)
	return true


## Çantadaki eşyayı kuşanır, varsa mevcut eşyayı çantaya geri koyar.
func equip_from_backpack(index: int) -> bool:
	if not multiplayer.is_server() or index < 0 or index >= backpack.size():
		return false
	var chosen: LootItem = backpack[index]
	var prev: LootItem = equipped_items.get(chosen.slot, null) as LootItem
	equipped_items[chosen.slot] = chosen
	if prev != null:
		backpack[index] = prev
	else:
		backpack.remove_at(index)
	AudioManager.play_sfx("ui_click", -5.0)
	_recalculate_stats(false)
	equipment_changed.emit(equipped_items)
	backpack_changed.emit(backpack)
	progression_changed.emit(level, xp, xp_to_next, gold)
	return true


## Çantadaki tek bir eşyayı satar ve kazanılan altını döndürür.
func sell_backpack_item(index: int) -> int:
	if not multiplayer.is_server() or index < 0 or index >= backpack.size():
		return 0
	var it: LootItem = backpack[index]
	backpack.remove_at(index)
	var val: int = it.get_sell_value()
	gold += val
	AudioManager.play_sfx("ui_click", -6.0)
	backpack_changed.emit(backpack)
	progression_changed.emit(level, xp, xp_to_next, gold)
	return val


## Çantadaki tüm eşyaları satar.
func sell_all_backpack() -> int:
	if not multiplayer.is_server() or backpack.is_empty():
		return 0
	var total: int = 0
	for it: LootItem in backpack:
		total += it.get_sell_value()
	backpack.clear()
	gold += total
	AudioManager.play_sfx("ui_click", -4.0)
	backpack_changed.emit(backpack)
	progression_changed.emit(level, xp, xp_to_next, gold)
	return total


func get_weapon_upgrade_cost() -> int:
	return 100 + weapon_upgrade_level * 75


func get_armor_upgrade_cost() -> int:
	return 100 + armor_upgrade_level * 75


func buy_potion() -> bool:
	if not multiplayer.is_server() or gold < POTION_SHOP_COST or potions >= MAX_POTIONS:
		return false
	gold -= POTION_SHOP_COST
	potions += 1
	AudioManager.play_sfx("ui_click", -4.0)
	potions_changed.emit(potions, MAX_POTIONS)
	progression_changed.emit(level, xp, xp_to_next, gold)
	return true


func buy_weapon_upgrade() -> bool:
	var cost: int = get_weapon_upgrade_cost()
	if not multiplayer.is_server() or gold < cost:
		return false
	gold -= cost
	weapon_upgrade_level += 1
	AudioManager.play_sfx("victory_sting", -5.0)
	_recalculate_stats(false)
	VfxHelper.spawn_ring(get_parent(), global_position, 2.0, Color(1.0, 0.72, 0.25), 0.45)
	VfxHelper.spawn_floating_text(get_parent(), global_position + Vector3.UP * 0.5, "SİLAH +%d (+6 HASAR)!" % weapon_upgrade_level, Color(1.0, 0.80, 0.28), true)
	upgrades_changed.emit(weapon_upgrade_level, armor_upgrade_level)
	progression_changed.emit(level, xp, xp_to_next, gold)
	return true


func buy_armor_upgrade() -> bool:
	var cost: int = get_armor_upgrade_cost()
	if not multiplayer.is_server() or gold < cost:
		return false
	gold -= cost
	armor_upgrade_level += 1
	AudioManager.play_sfx("victory_sting", -5.0)
	_recalculate_stats(false)
	VfxHelper.spawn_ring(get_parent(), global_position, 2.0, Color(0.45, 0.86, 1.0), 0.45)
	VfxHelper.spawn_floating_text(get_parent(), global_position + Vector3.UP * 0.5, "ZIRH +%d (+45 CAN / +1.5 ZIRH)!" % armor_upgrade_level, Color(0.55, 0.88, 1.0), true)
	upgrades_changed.emit(weapon_upgrade_level, armor_upgrade_level)
	progression_changed.emit(level, xp, xp_to_next, gold)
	return true


func gamble_mystery_item(tier: int = 3) -> LootItem:
	if not multiplayer.is_server() or gold < GAMBLE_SHOP_COST:
		return null
	gold -= GAMBLE_SHOP_COST
	var rarity: int = LootItem.Rarity.LEGENDARY if randf() < 0.28 else LootItem.Rarity.RARE
	var rolled: LootItem = LootItem.roll_item(tier, rarity)
	AudioManager.play_sfx("victory_sting" if rarity == LootItem.Rarity.LEGENDARY else "ui_click", -4.0)
	if not pickup_equipment(rolled):
		if not add_to_backpack(rolled):
			gold += rolled.get_sell_value()
	VfxHelper.spawn_ring(get_parent(), global_position, 2.2, rolled.get_rarity_color(), 0.5)
	VfxHelper.spawn_floating_text(get_parent(), global_position + Vector3.UP * 0.6, "[%s] %s" % [rolled.get_rarity_label().to_upper(), rolled.item_name], rolled.get_rarity_color(), true)
	progression_changed.emit(level, xp, xp_to_next, gold)
	return rolled


## Sunucuda çalışır: kan iksiri (F tuşu) içer ve %45 can yeniler. Yerdeyken içilemez.
func use_potion() -> bool:
	if not multiplayer.is_server() or health.is_dead() or is_lying():
		return false
	if potions <= 0 or health.current_health >= health.max_health:
		return false
	potions -= 1
	var heal_amount: int = roundi(float(health.max_health) * 0.45)
	var gained: int = health.heal(heal_amount)
	potions_changed.emit(potions, MAX_POTIONS)
	VfxHelper.spawn_ring(get_parent(), global_position, 1.8, Color(0.95, 0.18, 0.24), 0.4)
	VfxHelper.spawn_floating_text(get_parent(), global_position + Vector3.UP * 0.4, "+%d CAN" % gained, Color(1.0, 0.38, 0.42), true)
	return true


func add_potion(count: int = 1) -> bool:
	if not multiplayer.is_server() or potions >= MAX_POTIONS:
		return false
	potions = mini(potions + count, MAX_POTIONS)
	potions_changed.emit(potions, MAX_POTIONS)
	return true


func refill_potions() -> void:
	if not multiplayer.is_server():
		return
	potions = MAX_POTIONS
	potions_changed.emit(potions, MAX_POTIONS)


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
	if controls_locked or health.is_dead() or is_lying() or not is_locally_controlled():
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
		var quick_point: Vector3 = _get_mouse_ground_point()
		_cancel_all_targeting()
		_send_cast_skill_order(slot_index, quick_point)
		return

	_cancel_attack_move_targeting()
	_aiming_skill_index = slot_index
	Input.set_default_cursor_shape(Input.CURSOR_CROSS)
	targeting_skill_changed.emit(slot_index)
	_update_aim_indicators()


## Atılma/ışınlanma sonrası navigasyon hedefini karakterin yeni konumuna eşitler.
func sync_navigation_after_dash(new_pos: Vector3) -> void:
	_nav_agent.target_position = new_pos
	velocity = Vector3.ZERO


## Girdi her bilgisayarda yerelde okunur. Sadece yetkili oyuncu sunucuya emir gönderir.
func _unhandled_input(event: InputEvent) -> void:
	if controls_locked or not is_locally_controlled():
		return

	# Test için 1 / 2 / 3 ile kahraman geçişi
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
		var evade_pt: Vector3 = _get_mouse_ground_point()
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

	# Yetenek hedefleme modunda sol tık = kullan, sağ tık = iptal!
	if _aiming_skill_index != -1:
		if mouse_event.button_index == MOUSE_BUTTON_LEFT:
			var cast_slot: int = _aiming_skill_index
			var cast_point: Vector3 = _get_mouse_ground_point(mouse_event.position)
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
			_send_attack_order(clicked_enemy)
			return
		attack_hit = _resolve_walkable_hit(attack_hit, mouse_event.position)
		_show_click_marker(attack_hit["position"], attack_move_marker_color)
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
		_send_attack_order(enemy)
		return
	hit = _resolve_walkable_hit(hit, mouse_event.position)
	_show_click_marker(hit["position"], move_marker_color)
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


# --- Sunucu Yetkili RPC İşleyicileri ---

func _is_valid_order_sender() -> bool:
	if not multiplayer.is_server() or health.is_dead():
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
	var previous: Node = CombatLog.swap_source(self)
	var did_cast: bool = abilities.execute_skill(slot_index, target_point, get_skill_scale())
	CombatLog.swap_source(previous)
	if did_cast:
		AudioManager.play_sfx("slam" if slot_index == 4 else "swing", -5.0)
		if _hero_rig != null:
			_hero_rig.trigger_cast_anim(slot_index)
		if downed != null:
			downed.on_strenuous_action()


@rpc("any_peer", "call_local", "reliable")
func _request_switch_hero(hero_id: String) -> void:
	# Kahraman değişince can dolar: yere düşen (Aciz dahil) böyle kalkamasın.
	if not _is_valid_order_sender() or is_down() or hero_id in lost_hero_ids:
		return
	apply_hero(HeroCatalog.get_by_id(hero_id), true)
	VfxHelper.spawn_ring(get_parent(), global_position, 2.2, arpg_hero_data.accent_color, 0.45)
	VfxHelper.spawn_floating_text(get_parent(), global_position + Vector3.UP * 0.5, arpg_hero_data.display_name.to_upper(), arpg_hero_data.accent_color, true)


func _process(delta: float) -> void:
	if multiplayer.is_server():
		_update_net_state()
	_lantern_time += delta
	if _lantern_light != null:
		_lantern_light.light_energy = 2.7 + sin(_lantern_time * 8.0) * 0.22 + sin(_lantern_time * 15.0) * 0.1
	if _aiming_skill_index != -1:
		_update_aim_indicators()

	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_hold_move_armed = false
	# Diablo tarzı sol tık basılı tutarak akıcı yürüme (UI üstünde veya hedeflemede değilken)
	if not controls_locked and is_locally_controlled() and not health.is_dead():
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


## Sunucuda çalışır: karakteri yol boyunca yürütür, etkileşim ve saldırıları işler.
func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return

	if _ranged_cooldown > 0.0:
		_ranged_cooldown -= delta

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
				if _hero_rig != null:
					_hero_rig.trigger_attack_anim()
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
	move_and_slide()
	_turn_towards(direction, delta)
	_attack_while_moving()


## Sunucuda çalışır: Vur-Kaç feat'i varsa yürürken menzildeki en yakın düşmana vurur (issue #83).
func _attack_while_moving() -> void:
	if _feat_effects == null or is_down() or not _feat_effects.can_attack_while_moving():
		return
	var enemy: Enemy = _find_nearest_enemy(_attack.attack_range)
	if enemy != null:
		_perform_auto_attack(enemy)


## Sunucuda çalışır: kahraman menzilliyse ok/ateş topu fırlatır, yakınsa MeleeAttack kullanır.
func _perform_auto_attack(target_enemy: Enemy) -> void:
	var previous: Node = CombatLog.swap_source(self)
	if arpg_hero_data != null and arpg_hero_data.is_ranged:
		if _ranged_cooldown > 0.0 or target_enemy.health.is_dead():
			CombatLog.swap_source(previous)
			return
		_ranged_cooldown = 1.0 / maxf(_attack.attack_speed, 0.1)
		if _hero_rig != null:
			_hero_rig.trigger_attack_anim()
		_fire_auto_attack_projectile(target_enemy)
		if _feat_effects != null:
			# Çoklu Ok: ek oklar yana açılarak çıkar ki ayrı ayrı görünsün (issue #83).
			var side: float = 1.0
			for extra_target: Enemy in _feat_effects.get_extra_shot_targets(target_enemy):
				_fire_auto_attack_projectile(extra_target, _feat_effects.get_extra_shot_multiplier(), side * 0.6)
				side = -side if side > 0.0 else 1.0 - side
		if downed != null:
			downed.on_strenuous_action()
	else:
		if _attack.try_attack(target_enemy.health):
			var was_killed: bool = target_enemy.health.is_dead()
			if _hero_rig != null:
				_hero_rig.trigger_attack_anim()
			if _attack.last_attack_hit:
				abilities.on_auto_attack_hit(target_enemy)
			if was_killed and _feat_effects != null:
				_feat_effects.on_melee_kill(target_enemy)
			if downed != null:
				downed.on_strenuous_action()
	CombatLog.swap_source(previous)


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
		proj.chill_stacks = 1
	if stat_block != null:
		proj.mark_bonus = stat_block.get_tree_multiplier(SkillModifier.Effect.MARK) - 1.0
		proj.mark_duration = MARK_SECONDS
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
	if _shield_dome != null:
		_shield_dome.visible = current_shield > 0


func _on_damaged(amount: int, _is_critical: bool) -> void:
	if not is_bot():
		AudioManager.play_sfx("player_hurt", -7.0)
		TopDownCamera.shake_active(0.26)
	if _hero_rig != null:
		_hero_rig.trigger_hit_flash()
	VfxHelper.spawn_floating_text(get_parent(), global_position, "-%d" % amount, Color(1.0, 0.35, 0.32), false)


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


## DownedState çağırır (sunucuda ve istemcide): modeli yatırır ya da kaldırır.
func set_lying(lying: bool) -> void:
	if lying:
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
	var aura: PartyAura = PartyAura.find(self)
	if aura != null:
		net_aura = aura.radius
	if abilities != null:
		net_mana = Vector2(abilities.current_mana, abilities.max_mana)
		net_cooldowns = PackedFloat32Array(abilities.cooldowns)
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


## İstemcide çalışır: auranın yerdeki halkası.
func _apply_net_aura() -> void:
	if _is_net_client() and (net_aura > 0.0 or PartyAura.find(self) != null):
		PartyAura.get_or_create(self).set_radius(net_aura)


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
	if not _is_net_client() or abilities == null or net_cooldowns.size() != abilities.cooldowns.size():
		return
	for i: int in net_cooldowns.size():
		abilities.cooldowns[i] = net_cooldowns[i]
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
	Input.set_default_cursor_shape(Input.CURSOR_CROSS)


func _cancel_attack_move_targeting() -> void:
	if not _awaiting_attack_move_click:
		return
	_awaiting_attack_move_click = false
	if _aiming_skill_index == -1:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _cancel_skill_targeting() -> void:
	if _aiming_skill_index == -1:
		return
	_aiming_skill_index = -1
	if _aim_range_ring != null:
		_aim_range_ring.visible = false
	if _aim_target_ring != null:
		_aim_target_ring.visible = false
	if _aim_line_mesh != null:
		_aim_line_mesh.visible = false
	if not _awaiting_attack_move_click:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	targeting_skill_changed.emit(-1)


func _cancel_all_targeting() -> void:
	_cancel_skill_targeting()
	_cancel_attack_move_targeting()


func _setup_aim_indicators() -> void:
	_aim_range_ring = MeshInstance3D.new()
	_aim_range_ring.top_level = true
	_aim_range_ring.visible = false
	_aim_range_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var range_plane := PlaneMesh.new()
	range_plane.size = Vector2(2.0, 2.0)
	_aim_range_mat = ShaderMaterial.new()
	_aim_range_mat.shader = SPELL_ZONE_SHADER
	_aim_range_mat.set_shader_parameter("fill_progress", 0.0)
	_aim_range_mat.set_shader_parameter("opacity", 0.52)
	_aim_range_mat.set_shader_parameter("spin_speed", 0.7)
	_aim_range_ring.mesh = range_plane
	_aim_range_ring.material_override = _aim_range_mat
	add_child(_aim_range_ring)

	_aim_target_ring = MeshInstance3D.new()
	_aim_target_ring.top_level = true
	_aim_target_ring.visible = false
	_aim_target_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var target_plane := PlaneMesh.new()
	target_plane.size = Vector2(2.0, 2.0)
	_aim_target_mat = ShaderMaterial.new()
	_aim_target_mat.shader = SPELL_ZONE_SHADER
	_aim_target_mat.set_shader_parameter("fill_progress", 0.85)
	_aim_target_mat.set_shader_parameter("opacity", 0.88)
	_aim_target_mat.set_shader_parameter("spin_speed", -1.8)
	_aim_target_ring.mesh = target_plane
	_aim_target_ring.material_override = _aim_target_mat
	add_child(_aim_target_ring)

	_aim_line_mesh = MeshInstance3D.new()
	_aim_line_mesh.top_level = true
	_aim_line_mesh.visible = false
	_aim_line_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var line_box := BoxMesh.new()
	line_box.size = Vector3(1.0, 0.03, 1.0)
	_aim_line_mat = StandardMaterial3D.new()
	_aim_line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_aim_line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_aim_line_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_aim_line_mat.albedo_color = Color(0.5, 0.9, 1.0, 0.55)
	line_box.material = _aim_line_mat
	_aim_line_mesh.mesh = line_box
	add_child(_aim_line_mesh)


func _update_aim_indicators() -> void:
	var skill: ArpgSkillData = abilities.get_skill(_aiming_skill_index)
	if skill == null:
		return
	var c: Color = skill.accent_color
	_aim_range_mat.set_shader_parameter("zone_color", c)
	_aim_target_mat.set_shader_parameter("zone_color", c)
	_aim_line_mat.albedo_color = Color(c.r, c.g, c.b, 0.45)

	var r: float = maxf(skill.cast_range, 2.0)
	_aim_range_ring.global_position = Vector3(global_position.x, 0.06, global_position.z)
	_aim_range_ring.scale = Vector3(r, 1.0, r)
	_aim_range_ring.visible = true

	var mouse_world: Vector3 = _get_mouse_ground_point()
	var offset: Vector3 = mouse_world - global_position
	offset.y = 0.0
	var dir: Vector3 = offset.normalized() if offset.length_squared() > 0.001 else -global_transform.basis.z
	if offset.length() > r:
		offset = dir * r
	var clamped_pos := Vector3(global_position.x + offset.x, 0.08, global_position.z + offset.z)

	if skill.target_type == ArpgSkillData.TargetType.DIRECTION or skill.target_type == ArpgSkillData.TargetType.DASH:
		var line_len: float = r if skill.target_type == ArpgSkillData.TargetType.DIRECTION else maxf(offset.length(), 1.2)
		var line_width: float = clampf(skill.radius * 0.55, 0.85, 2.6)
		var mid: Vector3 = global_position + dir * (line_len * 0.5)
		_aim_line_mesh.global_position = Vector3(mid.x, 0.07, mid.z)
		_aim_line_mesh.scale = Vector3(line_width, 1.0, line_len)
		_aim_line_mesh.rotation = Vector3(0.0, atan2(-dir.x, -dir.z), 0.0)
		_aim_line_mesh.visible = true
		var end_pos: Vector3 = global_position + dir * line_len
		_aim_target_ring.global_position = Vector3(end_pos.x, 0.09, end_pos.z)
		var end_r: float = maxf(skill.radius * 0.5, 1.0)
		_aim_target_ring.scale = Vector3(end_r, 1.0, end_r)
		_aim_target_ring.visible = true
	else:
		_aim_line_mesh.visible = false
		var target_r: float = maxf(skill.radius, 1.2)
		_aim_target_ring.global_position = clamped_pos
		_aim_target_ring.scale = Vector3(target_r, 1.0, target_r)
		_aim_target_ring.visible = true


func _setup_diablo_lantern() -> void:
	# Klasik Diablo Light Radius: karanlık zindanda kahramanın etrafını sıcak fener ışığı aydınlatır!
	_lantern_light = OmniLight3D.new()
	_lantern_light.name = "DiabloLightRadius"
	_lantern_light.light_color = Color(1.0, 0.72, 0.42)
	_lantern_light.light_energy = 2.7
	_lantern_light.omni_range = 16.5
	_lantern_light.omni_attenuation = 1.35
	_lantern_light.position = Vector3(0.0, 2.35, 0.0)
	add_child(_lantern_light)


func _setup_click_marker_material() -> void:
	var marker_mesh := _click_marker as MeshInstance3D
	if marker_mesh == null or marker_mesh.mesh == null:
		return
	var base_material := marker_mesh.mesh.surface_get_material(0) as StandardMaterial3D
	if base_material == null:
		return
	_click_marker_material = base_material.duplicate() as StandardMaterial3D
	marker_mesh.material_override = _click_marker_material


func _get_click_hit(screen_position: Vector2) -> Dictionary:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return {}

	var from: Vector3 = camera.project_ray_origin(screen_position)
	var to: Vector3 = from + camera.project_ray_normal(screen_position) * RAY_LENGTH
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [get_rid()]

	return get_world_3d().direct_space_state.intersect_ray(query)


## Yerelde çalışır (sadece girdi, sonucu sunucu yine kendisi doğrular). Tıklama bir kaya,
## ağaç ya da uçurumun yüzüne/tepesine denk geldiyse ışını o engelin içinden devam ettirip
## arkasındaki yürünebilir zemini bulur (issue #64). Bulamazsa ilk noktayı aynen döndürür.
func _resolve_walkable_hit(hit: Dictionary, screen_position: Vector2) -> Dictionary:
	if _is_walkable_hit(hit):
		return hit
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return hit
	var from: Vector3 = camera.project_ray_origin(screen_position)
	var to: Vector3 = from + camera.project_ray_normal(screen_position) * RAY_LENGTH
	var exclude: Array[RID] = [get_rid(), hit["rid"]]
	for i: int in WALK_THROUGH_MAX_STEPS:
		var query := PhysicsRayQueryParameters3D.create(from, to)
		query.exclude = exclude
		var next: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
		if next.is_empty():
			break
		if _is_walkable_hit(next):
			return next
		exclude.append(next["rid"])
	return hit


## Zemine benzer mi: yukarı bakan, bir ScatterLayer (ağaç/kaya) çarpışması olmayan ve
## kahramanın navmesh üzerinden yürüyerek varabildiği yüzey.
func _is_walkable_hit(hit: Dictionary) -> bool:
	var body := hit["collider"] as Node
	if body is CharacterBody3D or (body != null and body.get_parent() is ScatterLayer):
		return false
	if (hit["normal"] as Vector3).y < 0.7:
		return false
	var pos: Vector3 = hit["position"]
	var w3d: World3D = get_world_3d()
	if w3d == null or not w3d.navigation_map.is_valid() or NavigationServer3D.map_get_iteration_id(w3d.navigation_map) == 0:
		return true
	var path: PackedVector3Array = NavigationServer3D.map_get_path(w3d.navigation_map, global_position, pos, true)
	if path.is_empty():
		return true
	return path[path.size() - 1].distance_to(pos) <= WALK_THROUGH_REACH


## Kahramanın modeline (ve silahına) mavi silüet katmanı verir. Sadece görüntü.
## Zemin halkası, hale ve kalkan küresi hariç: ModelHolder (HeroVisualBuilder) ve
## HeroModel (Hero sahneleri, ör. veyra.tscn) altındaki meshler ile yedek kapsül.
func _apply_hero_silhouette() -> void:
	if not is_inside_tree():
		return
	var mat := ShaderMaterial.new()
	mat.shader = HERO_SILHOUETTE_SHADER
	mat.set_shader_parameter(&"strength", 1.0 if _silhouette_active else 0.0)
	_silhouette_mat = mat
	var holders: Array[Node] = find_children("ModelHolder", "", true, false)
	holders.append_array(find_children("HeroModel", "", false, false))
	for holder: Node in holders:
		for n: Node in holder.find_children("*", "MeshInstance3D", true, false):
			(n as MeshInstance3D).material_overlay = mat
	if _mesh != null:
		_mesh.material_overlay = mat


## OcclusionFader çağırır (her bilgisayarda yerelde): kahraman bir objenin arkasındaysa
## silüeti yumuşakça açar, çıkınca kapatır. Açık alanda kapalı kalır; yoksa kahramanın
## başı kendi gövdesini örttüğü yerler de mavi görünürdü. Sadece görüntü.
func set_silhouette_active(active: bool) -> void:
	if _silhouette_mat == null or _silhouette_active == active:
		return
	_silhouette_active = active
	if _silhouette_tween != null and _silhouette_tween.is_valid():
		_silhouette_tween.kill()
	_silhouette_tween = create_tween()
	_silhouette_tween.tween_property(_silhouette_mat, "shader_parameter/strength", 1.0 if active else 0.0, 0.2)


func _get_mouse_ground_point(screen_pos: Vector2 = Vector2(-1.0, -1.0)) -> Vector3:
	var viewport: Viewport = get_viewport()
	if viewport == null:
		return global_position + Vector3.FORWARD * 4.0
	var camera: Camera3D = viewport.get_camera_3d()
	if camera == null:
		return global_position + Vector3.FORWARD * 4.0
	var pos: Vector2 = viewport.get_mouse_position() if screen_pos.x < 0.0 else screen_pos
	var from: Vector3 = camera.project_ray_origin(pos)
	var dir: Vector3 = camera.project_ray_normal(pos)
	var plane := Plane(Vector3.UP, global_position.y)
	var hit: Variant = plane.intersects_ray(from, dir)
	if hit != null:
		return hit as Vector3
	return global_position + Vector3.FORWARD * 4.0


func _show_click_marker(world_position: Vector3, marker_color: Color = Color(-1.0, 0.0, 0.0, 0.0)) -> void:
	if _marker_tween != null and _marker_tween.is_valid():
		_marker_tween.kill()

	var resolved_color: Color = move_marker_color if marker_color.r < 0.0 else marker_color
	if _click_marker_material != null:
		_click_marker_material.albedo_color = resolved_color

	_click_marker.global_position = world_position + Vector3.UP * 0.02
	_click_marker.scale = Vector3.ONE
	_click_marker.visible = true

	_marker_tween = create_tween()
	_marker_tween.tween_property(_click_marker, "scale", Vector3.ONE * 0.3, click_marker_duration)
	_marker_tween.tween_callback(_click_marker.hide)
