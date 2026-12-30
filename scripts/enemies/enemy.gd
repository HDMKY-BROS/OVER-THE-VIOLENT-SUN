class_name Enemy
extends CharacterBody3D
## Horde düşmanı: yakın dövüş creep, hızlı yaratık, menzilli büyücü, golem veya arena bossu.
##
## En yakın hedefi bulur ve NavigationAgent3D ile ona doğru yürür,
## engellerin etrafından dolaşır. Hedef, düşmanın tarafına (faction, issue #77) göre seçilir:
## oyuncular her mesafeden, siviller ve rakip taraftaki düşmanlar sadece yakındaysa. Menzile girince yakın dövüş ya da menzilli
## saldırı yapar. Boss düşmanlar belirli aralıklarla uyarı halkalı alan darbesi vurur.
##
## Ağ notu: hareket, durum etkileri ve hasar yalnızca sunucuda hesaplanır
## (multiplayer.is_server()). Co-op'ta (karar kaydı 0005, adım 4) düşmanı
## ArenaMap'in EnemySpawner'ı istemcilere doğurur; konum, dönüş, hız, tür
## (net_archetype) ve can (net_vitals) NetSync ile sunucudan gelir.
##
## Davranış profili (issue #86): behavior doluysa hedefi, gidilecek noktayı ve durma kararını o verir
## (scripts/enemies/behaviors). Boşsa (combat_test_01 dışındaki her yer) düşman eskisi gibi davranır.

signal killed(enemy: Enemy, gold_reward: int, xp_reward: int)

## Sivilleri ve rakip taraftaki düşmanları sadece bu yakınlıktaysa hedef alır (issue #77).
## Oyuncuyu ise eskisi gibi her mesafeden kovalar. Böylece saklanan siviller oyuncu
## gelmeden ölmez, taraflar sadece karşılaşınca çarpışır.
const CIVILIAN_NOTICE_RANGE: float = 12.0
const RIVAL_NOTICE_RANGE: float = 14.0
signal boss_summon_requested(origin: Vector3)

## Hızlı elitin yürüme ve saldırı hızı çarpanı.
const HASTED_MULTIPLIER: float = 1.32
## Saklanan düşmanın saydamlığı (0 = görünür, 1 = hiç görünmez).
const HIDDEN_TRANSPARENCY: float = 0.82
## Fare düşmandan çekilince ad yazısı bu kadar sonra kaybolur. Player.ENEMY_HOVER_INTERVAL'dan uzun olmalı.
const NAME_TAG_SECONDS: float = 0.15

## Sinematikten sonra düşmanlar saldırıya en fazla bu kadar gecikmeyle başlar, hepsi aynı anda vurmaz.
const HOLD_RELEASE_SPREAD: float = 1.0

## Düşmanın yürüme hızı.
@export_range(0.5, 20.0, 0.1, "suffix:m/s") var move_speed: float = 3.5

## Düşmanın yeni yöne ne kadar çabuk döndüğü. Büyüdükçe daha keskin döner.
@export_range(1.0, 30.0, 0.5) var turn_speed: float = 10.0

## Hedef oyuncunun yeri ve en yakın oyuncu bu aralıkla yeniden belirlenir.
@export_range(0.05, 2.0, 0.05, "suffix:s") var repath_interval: float = 0.2

@onready var _nav_agent: NavigationAgent3D = $NavigationAgent3D
@onready var _attack: MeleeAttack = $MeleeAttack
@onready var _mesh: MeshInstance3D = $MeshInstance3D
@onready var _health_bar: HealthBar = get_node_or_null("HealthBar") as HealthBar
@onready var health: Health = $Health

var status: StatusEffectComponent
var archetype_id: String = "melee"
var display_name: String = "Kül Sürüngeni"
var is_ranged: bool = false
var is_boss: bool = false
var is_miniboss: bool = false
var is_elite: bool = false
var elite_affix: String = ""
var zone_tag: String = ""
var aggro_range: float = 0.0
var gold_reward: int = 12
var xp_reward: int = 20
## Karakter kâğıdındaki seviye. 0: kâğıdı yok (issue #168).
var sheet_level: int = 0
## Goblin Şefi (issue #147).
var is_chief: bool = false
## Kâğıdında "meydan okunabilir" açık (issue #147).
var is_tauntable: bool = false
## Uyarı veren düşmanın rengi (MinionSheet.effect_color). Saydam: sıradan düşman.
var effect_color: Color = Color.TRANSPARENT
var telegraph_pattern: Telegraph.Pattern = Telegraph.Pattern.NONE
## Taraf (issue #77). EnemyArchetype'tan gelir; bugünkü düşmanların hepsi güneş yaratığı.
var faction: Faction.Id = Faction.Id.SUN_CREATURES
## Sinematikte açılır (issue #169): yürümez, saldırmaz, hedef aramaz. Hedefini unutmaz, animasyonu,
## yanması ve geri itilmesi sürer. Normalde kapalı, sadece sunucuda anlamlı.
var is_held: bool = false:
	set(value):
		if is_held and not value:
			_attack_delay = randf_range(0.0, HOLD_RELEASE_SPREAD)
		is_held = value
var _attack_delay: float = 0.0
## Sadece sunucuda dolar, set_behavior ile değişir.
var behavior: EnemyBehavior

var _base_color: Color = Color(0.9, 0.15, 0.15)
var _accent_color: Color = Color(1.0, 0.45, 0.2)
var _rig: StylizedRig
var _target: Node3D
## Sadece goblinde vardır.
var _goblin_voice: GoblinVoice
var _repath_timer: float = 0.0
var _ranged_cooldown: float = 0.0
var _boss_slam_timer: float = 4.2
var _boss_phase2: bool = false
var _is_awake: bool = true
var _pending_archetype: EnemyArchetype = null
## Şef'in hızlandırması (issue #147). Sadece sunucuda dolar, temel hızlara yazılmaz (retune onları yeniden yazar).
var _haste_multiplier: float = 1.0
var _haste_time: float = 0.0
var _haste_ring: MeshInstance3D
var _leader_ring: MeshInstance3D
## Sadece Kalkanlı'da vardır.
var _shield_model: GoblinShieldModel
var _heal_beam: HealBeam

# --- Co-op eşitleme (karar kaydı 0005, adım 4) ---
const NET_SYNC_PROPERTIES: PackedStringArray = [
	".:position", ".:rotation", ".:velocity", ".:net_archetype", ".:net_vitals", ".:net_hidden",
	".:net_status", ".:net_boss",
]
## "tür|dalga" (ör. "golem|3"), elitse "tür|dalga|özellik" (ör. "golem|1|molten"). Sunucuda WaveManager doğurmadan önce yazar; istemcide
## setter aynı türü kurar (model, boy, can barı).
var net_archetype: String = "":
	set(value):
		net_archetype = value
		if is_node_ready() and not multiplayer.is_server():
			var a: EnemyArchetype = _archetype_from_net()
			if a != null:
				configure_archetype(a)
## (can, en yüksek can). -1: henüz gelmedi.
var net_vitals: Vector2i = Vector2i(-1, -1):
	set(value):
		net_vitals = value
		if is_node_ready() and not multiplayer.is_server() and value.x >= 0:
			health.max_health = maxi(value.y, 1)
			health.current_health = value.x
			health.health_changed.emit(health.current_health, health.max_health)
## Pusucu saklanıyor: model yarı saydam, can barı gizli. Her bilgisayarda görüntüyü günceller.
var net_hidden: bool = false:
	set(value):
		if net_hidden == value:
			return
		net_hidden = value
		if is_node_ready():
			_apply_hidden()
## Donma, yanma, işaret... (StatusEffectComponent.Flag toplamı). İstemci rengi ve işareti bundan çizer.
var net_status: int = 0
## Boss'un görünen durumu (BossVisual.show_state). ZERO: boss davranışı yok, görüntü de yok (issue #159).
var net_boss: Vector4 = Vector4.ZERO:
	set(value):
		if net_boss == value:
			return
		net_boss = value
		if is_node_ready():
			_apply_net_boss()
var _boss_visual: BossVisual
var _mark_ring: MeshInstance3D
var _name_tag: Label3D
var _name_tag_time: float = 0.0
var _net_sync: MultiplayerSynchronizer


func _ready() -> void:
	add_to_group("enemies")
	_ensure_status_component()
	_setup_net_sync()
	if not multiplayer.is_server() and _pending_archetype == null:
		# İstemci: tür doğuşla geldiyse varsayılan yerine onu kur.
		_pending_archetype = _archetype_from_net()

	# Başta hedef düşmanın kendi yeri olsun, yoksa (0,0,0)'a yürümeye kalkar.
	_nav_agent.target_position = global_position
	_nav_agent.velocity_computed.connect(_on_velocity_computed)
	health.died.connect(_on_died)
	health.damaged.connect(_on_damaged)

	if _pending_archetype != null:
		_apply_archetype_internal(_pending_archetype)
		_pending_archetype = null
	else:
		_rig = EnemyVisualBuilder.apply_enemy_visuals(self, _mesh, EnemyArchetype.create("melee", 1))
		_connect_rig_relay()

	if not multiplayer.is_server() and net_vitals.x >= 0:
		net_vitals = net_vitals

	_is_awake = (aggro_range <= 0.0)
	if is_elite:
		_assign_elite_affix()
		_add_elite_aura()
	if net_hidden:
		_apply_hidden()
	if net_boss != Vector4.ZERO:
		_apply_net_boss()


## Sunucuda çalışır: davranış profilini değiştirir. null: eski davranış.
func set_behavior(new_behavior: EnemyBehavior) -> void:
	if not multiplayer.is_server():
		return
	var squad: Squad = null
	if behavior != null:
		squad = behavior.squad
		behavior.removed()
	behavior = new_behavior
	if behavior != null:
		behavior.squad = squad
		behavior.setup(self)


## Sunucuda anlamlı: koordineli dalgada bir takımın lideri mi (issue #147)? İstemci net_status'e bakar.
func is_squad_leader() -> bool:
	return behavior != null and behavior.squad != null and behavior.squad.leader == self


## Sunucuda çalışır: yaşayan düşmanın sayılarını değiştirir (F2 kaydırıcıları). Model ve can oranı korunur.
func retune(a: EnemyArchetype) -> void:
	if not multiplayer.is_server() or health.is_dead():
		return
	faction = a.faction
	move_speed = a.move_speed
	gold_reward = a.gold_reward
	xp_reward = a.xp_reward
	_attack.damage = a.damage
	_attack.attack_speed = a.attack_speed
	health.configure(a.max_health, a.armor, true)
	CombatStats.get_or_create(self).apply_archetype(a)
	if behavior != null:
		behavior.retuned()


## Sunucuda çalışır: yürüme ve saldırı hızı seconds boyunca multiplier katı olur. Üst üste binmez, süre yenilenir.
func apply_haste(multiplier: float, seconds: float) -> void:
	if not multiplayer.is_server():
		return
	_haste_multiplier = multiplier
	_haste_time = seconds
	_attack.speed_multiplier = multiplier


func _tick_haste(delta: float) -> void:
	if _haste_time <= 0.0:
		return
	_haste_time -= delta
	if _haste_time <= 0.0:
		_haste_multiplier = 1.0
		_attack.speed_multiplier = 1.0


## Her bilgisayarda: boss'un yön halkası ve büyü çubuğu.
func _apply_net_boss() -> void:
	if _boss_visual == null:
		_boss_visual = BossVisual.new()
		add_child(_boss_visual)
	_boss_visual.show_state(net_boss)


func _apply_hidden() -> void:
	for node: Node in find_children("*", "GeometryInstance3D", true, false):
		(node as GeometryInstance3D).transparency = HIDDEN_TRANSPARENCY if net_hidden else 0.0
	if _health_bar != null:
		# Can barı her karede kendini görünür yapar, bu yüzden işlemesi de durur.
		_health_bar.set_process(not net_hidden)
		_health_bar.visible = not net_hidden


## Düşmanı uyandırır ve yakınındaki sürüyü de harekete geçirir.
func wake_up() -> void:
	if _is_awake:
		return
	_is_awake = true
	_repath_timer = 0.0
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var other := node as Enemy
		if other != null and other != self and not other._is_awake and is_instance_valid(other):
			if global_position.distance_to(other.global_position) <= 8.5:
				other._is_awake = true
				other._repath_timer = 0.0


## Düşmanı verilen arketipe göre yapılandırır (spawn öncesi veya sonrası çağrılabilir).
func configure_archetype(archetype: EnemyArchetype) -> void:
	if not is_node_ready():
		_pending_archetype = archetype
		return
	_apply_archetype_internal(archetype)


func _apply_archetype_internal(a: EnemyArchetype) -> void:
	archetype_id = a.id
	faction = a.faction
	display_name = a.display_name
	sheet_level = a.sheet_level
	is_chief = a.is_chief
	is_tauntable = a.is_tauntable
	effect_color = a.effect_color
	telegraph_pattern = a.telegraph_pattern
	# Davranıştan bağımsız: F2'den davranış değişince ya da retune'da direnç kalır. Vaelor kendininkini sonra yazar.
	status.max_control_seconds = a.max_control_seconds
	status.control_resist_seconds = a.control_resist_seconds
	move_speed = a.move_speed
	is_ranged = a.is_ranged
	is_boss = a.is_boss
	is_miniboss = a.is_miniboss
	gold_reward = a.gold_reward
	xp_reward = a.xp_reward
	_base_color = a.base_color
	_accent_color = a.accent_color

	scale = Vector3.ONE * a.body_scale
	_attack.damage = a.damage
	_attack.attack_speed = a.attack_speed
	_attack.attack_range = a.attack_range
	health.configure(a.max_health, a.armor, false)
	CombatStats.get_or_create(self).apply_archetype(a)

	_rig = EnemyVisualBuilder.apply_enemy_visuals(self, _mesh, a)
	_connect_rig_relay()
	_shield_model = _rig.get_node_or_null("GoblinShieldModel") as GoblinShieldModel
	if GoblinVoice.is_goblin(archetype_id):
		if _goblin_voice == null:
			_goblin_voice = GoblinVoice.new()
			_goblin_voice.setup(self, _rig)
			add_child(_goblin_voice)
		else:
			_goblin_voice.setup(self, _rig)
	if is_elite and _rig != null:
		_rig.scale = Vector3.ONE * 1.18

	if _health_bar != null:
		_health_bar.effect_color = effect_color
		_health_bar.is_healer = a.is_healer
		match archetype_id:
			"boss":
				_health_bar.height = 5.8
				_health_bar.size = Vector2(118.0, 12.0)
				_health_bar.fill_color = Color(1.0, 0.36, 0.12)
			"sun_god_boss":
				_health_bar.height = 6.6
				_health_bar.size = Vector2(132.0, 13.0)
				_health_bar.fill_color = Color(1.0, 0.74, 0.16)
			"forest_boss":
				_health_bar.height = 5.1
				_health_bar.size = Vector2(118.0, 12.0)
				_health_bar.fill_color = Color(0.24, 0.96, 0.70)
			"miniboss", "miniboss_witch", "miniboss_flame":
				_health_bar.height = 4.0
				_health_bar.size = Vector2(96.0, 10.0)
				_health_bar.fill_color = Color(0.76, 0.30, 1.0) if archetype_id == "miniboss_witch" else (Color(1.0, 0.56, 0.14) if archetype_id == "miniboss_flame" else Color(0.95, 0.22, 0.38))
			"golem":
				_health_bar.height = 3.35
				_health_bar.size = Vector2(78.0, 9.0)
			"runner", "spider":
				_health_bar.height = 1.65
			"goblin", "goblin_archer", "goblin_raider":
				_health_bar.height = 1.9
			"goblin_warrior":
				_health_bar.height = 2.3
			"goblin_poisoner":
				_health_bar.height = 2.25
			"goblin_healer", "goblin_area_mage":
				_health_bar.height = 2.35
			"goblin_charger":
				_health_bar.height = 2.3
			"goblin_shieldbearer":
				_health_bar.height = 2.4
			"goblin_veteran":
				_health_bar.height = 2.75
			"goblin_chief_1":
				_health_bar.height = 2.95
				_health_bar.size = Vector2(72.0, 9.0)
			"goblin_chief_2":
				_health_bar.height = 3.1
				_health_bar.size = Vector2(78.0, 9.0)
			"goblin_chief_3":
				_health_bar.height = 3.25
				_health_bar.size = Vector2(84.0, 9.0)
			_:
				_health_bar.height = 2.35


## Sunucuda çalışır: hedefi günceller, durum etkilerini ve saldırıları yürütür.
func _physics_process(delta: float) -> void:
	_update_visual_tint()
	_update_name_tag(delta)

	if not multiplayer.is_server():
		return
	net_vitals = Vector2i(health.current_health, health.max_health)

	if _ranged_cooldown > 0.0:
		_ranged_cooldown -= delta
	_tick_haste(delta)
	var chief := behavior as ChiefBehavior
	if chief != null:
		chief.tick_haste(delta)

	# Geri itme (knockback) varsa uygula.
	var kb: Vector3 = status.get_knockback_velocity()
	if kb.length_squared() > 0.05:
		velocity = kb
		move_and_slide()
		return

	# Donmuş veya sersemlemişse hareket ve saldırı durur.
	if status.is_immobilized():
		velocity = Vector3.ZERO
		if _nav_agent.avoidance_enabled:
			_nav_agent.velocity = Vector3.ZERO
		return

	if is_held:
		velocity = Vector3.ZERO
		if _nav_agent.avoidance_enabled:
			_nav_agent.velocity = Vector3.ZERO
		# Beklerken ölüp silinen hedef kalmasın.
		if not is_instance_valid(_target):
			_target = null
		return
	if _attack_delay > 0.0:
		_attack_delay -= delta

	_repath_timer -= delta
	if _repath_timer <= 0.0:
		_repath_timer = repath_interval
		var is_ordered: bool = behavior != null and behavior.is_ordered()
		var candidate: Node3D = behavior.update_target() if behavior != null else _find_nearest_target()
		if not _is_awake:
			if candidate != null and global_position.distance_to(candidate.global_position) <= aggro_range:
				wake_up()
				_target = candidate
		else:
			_target = candidate
		if _is_awake and _target != null:
			if is_ordered:
				_nav_agent.target_position = behavior.get_order_point()
			else:
				_nav_agent.target_position = behavior.get_move_point(_target) if behavior != null else _target.global_position

	if not _is_awake:
		velocity = Vector3.ZERO
		if _nav_agent.avoidance_enabled:
			_nav_agent.velocity = Vector3.ZERO
		return

	# Hedef öldüyse, kurtarıldıysa ya da silindiyse bırak.
	if _target != null and not _is_target_valid(_target):
		var hero := _target as Player if is_instance_valid(_target) else null
		if hero != null and hero.is_lying():
			_repath_timer = 0.0  # Düşeni bıraktı, yeni hedefi beklemeden arasın (issue #147).
		_target = null

	# Boss özel yeteneği: 1. faz tek darbe, %50 can altında 2. faz (çağırma + çoklu alan darbesi!)
	if is_boss and _is_awake:
		if not _boss_phase2 and health.current_health <= int(health.max_health * 0.5):
			_boss_phase2 = true
			var p2_col: Color = Color(0.24, 0.98, 0.72) if archetype_id == "forest_boss" else (Color(1.0, 0.76, 0.18) if archetype_id == "sun_god_boss" else Color(1.0, 0.25, 0.10))
			var p2_txt: String = "ORMANIN GAZABI!" if archetype_id == "forest_boss" else ("TUTULMA ATEŞİ!" if archetype_id == "sun_god_boss" else "GÜNEŞ SİZİ YAKACAK!")
			VfxHelper.spawn_ring(get_parent(), global_position, 8.0, p2_col, 0.65)
			VfxHelper.spawn_floating_text(get_parent(), global_position + Vector3.UP * 1.8, p2_txt, p2_col, true)
			boss_summon_requested.emit(global_position)
		if _target != null:
			_boss_slam_timer -= delta
			if _boss_slam_timer <= 0.0 and global_position.distance_to(_target.global_position) <= 13.0:
				_boss_slam_timer = 3.8 if _boss_phase2 else 5.2
				_spawn_boss_slam(_target.global_position)
				if _boss_phase2:
					_spawn_boss_slam(_target.global_position + Vector3(3.8, 0.0, 2.2))
					_spawn_boss_slam(_target.global_position + Vector3(-3.8, 0.0, -2.2))

	# Ara Boss (Vaelor / Vespera) özel yeteneği: alan darbesi + %50 altında öfke fazı!
	if is_miniboss and _is_awake and (behavior == null or not behavior.replaces_specials()):
		if not _boss_phase2 and health.current_health <= int(health.max_health * 0.5):
			_boss_phase2 = true
			var mb_col: Color = Color(0.76, 0.30, 1.0) if archetype_id == "miniboss_witch" else (Color(1.0, 0.56, 0.14) if archetype_id == "miniboss_flame" else Color(0.92, 0.18, 0.34))
			var mb_txt: String = "SİSİN LANETİ!" if archetype_id == "miniboss_witch" else ("KÖZ FIRTINASI!" if archetype_id == "miniboss_flame" else "KARANLIK YEMİN!")
			VfxHelper.spawn_ring(get_parent(), global_position, 6.5, mb_col, 0.6)
			VfxHelper.spawn_floating_text(get_parent(), global_position + Vector3.UP * 1.6, mb_txt, mb_col, true)
		if _target != null:
			_boss_slam_timer -= delta
			if _boss_slam_timer <= 0.0 and global_position.distance_to(_target.global_position) <= 11.5:
				_boss_slam_timer = 3.4 if _boss_phase2 else 4.6
				_spawn_miniboss_slam(_target.global_position)
				if _boss_phase2:
					var offset_dir: Vector3 = (_target.global_position - global_position).normalized()
					_spawn_miniboss_slam(_target.global_position + offset_dir * 3.0)

	# Toplanan ya da dağılan takım (Squad) saldırmaz, gösterilen yere yürür.
	var obeys_squad: bool = behavior != null and behavior.is_ordered()
	if obeys_squad:
		behavior.tick_order(delta)
	elif behavior != null:
		behavior.tick(delta)
	var desired_velocity: Vector3 = Vector3.ZERO
	var in_range: bool = not obeys_squad and _target != null and _attack.is_in_range(self, _target)
	var stands: bool = in_range and (behavior == null or behavior.holds_position(_target))
	if in_range and _attack_delay <= 0.0 and (behavior == null or behavior.can_attack(_target)):
		_face(_target.global_position - global_position, delta)
		if is_ranged:
			_try_ranged_attack(_target)
		else:
			var previous_enemy: Array = CombatLog.swap_enemy([archetype_id, get_instance_id()])
			var has_attacked: bool = _attack.try_attack_node(_target)
			CombatLog.swap_enemy(previous_enemy)
			if has_attacked:
				if _rig != null:
					_rig.trigger_attack_anim()
				if not _attack.last_attack_hit:
					pass  # Iska: can emme ve buz yazısı yok (issue #81).
				elif is_elite and elite_affix == "vampiric":
					var leech: int = maxi(roundi(float(_attack.damage) * 0.40), 5)
					health.heal(leech)
					VfxHelper.spawn_floating_text(get_parent(), global_position + Vector3.UP * 0.4, "+%d CAN EMME" % leech, Color(0.95, 0.22, 0.36))
				elif is_elite and elite_affix == "frost":
					VfxHelper.spawn_floating_text(get_parent(), _target.global_position + Vector3.UP * 0.4, "BUZLU DARBE!", Color(0.45, 0.88, 1.0))
					# Yavaşlatma sadece etkileri açık kahramana işler (issue #160).
					var combat_stats: CombatStats = CombatStats.find(self)
					HeroStatusEffects.try_apply(_target, HeroStatusEffects.Kind.SLOW, false,
						combat_stats.save_dc if combat_stats != null else 0, [archetype_id, get_instance_id()])
				if behavior != null:
					behavior.attacked()
				FeatEffects.on_enemy_attack(self, _target)
	if not stands and _target != null and not _nav_agent.is_navigation_finished():
		var direction: Vector3 = _nav_agent.get_next_path_position() - global_position
		direction.y = 0.0
		if direction.length_squared() > 0.0001:
			var current_speed: float = move_speed * status.get_speed_multiplier() * _haste_multiplier
			if behavior != null:
				current_speed *= behavior.get_speed_multiplier()
			desired_velocity = direction.normalized() * current_speed

	# Kaçınma açıksa güvenli hız velocity_computed sinyaliyle gelir.
	if _nav_agent.avoidance_enabled:
		_nav_agent.velocity = desired_velocity
	else:
		_on_velocity_computed(desired_velocity)


## Sunucuda çalışır: menzilli büyücü creep mermisi fırlatır.
func _try_ranged_attack(target_player: Node3D) -> void:
	if _ranged_cooldown > 0.0 or not _is_target_valid(target_player):
		return
	_ranged_cooldown = 1.0 / maxf(_attack.attack_speed * _attack.speed_multiplier, 0.1)
	if _rig != null:
		_rig.trigger_attack_anim()
	if behavior != null:
		behavior.attacked()
	FeatEffects.on_enemy_attack(self, target_player)
	var proj := SpellProjectile.new()
	proj.speed = 15.0
	proj.max_range = _attack.attack_range + 4.0
	proj.hit_radius = 0.75
	proj.damage = _attack.damage
	proj.attack_bonus = CombatStats.get_bonus_against(self, target_player)
	proj.target_group = _group_of(target_player)
	proj.homing_target = target_player
	proj.color = _accent_color
	proj.projectile_scale = 0.85
	var dir: Vector3 = target_player.global_position - global_position
	dir.y = 0.0
	proj.direction = dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
	var previous_enemy: Array = CombatLog.swap_enemy([archetype_id, get_instance_id()])
	get_parent().add_child(proj)
	CombatLog.swap_enemy(previous_enemy)
	proj.global_position = global_position + Vector3.UP * 1.1


## Sunucuda çalışır: boss için 1.0 sn uyarı halkalı kaçınılabilir alan darbesi oluşturur.
func _spawn_boss_slam(target_pos: Vector3) -> void:
	if _rig != null:
		_rig.trigger_cast_anim()
	var zone := AoeZone.new()
	zone.radius = 4.2
	zone.delay_before_hit = 1.05
	zone.burst_damage = roundi(float(_attack.damage) * 1.8)
	zone.save_dc = _get_save_dc()
	zone.ignore_armor = false
	zone.target_group = "players"
	var is_forest: bool = (archetype_id == "forest_boss")
	var is_sungod: bool = (archetype_id == "sun_god_boss")
	zone.color = Color(0.20, 0.96, 0.65) if is_forest else (Color(1.0, 0.68, 0.12) if is_sungod else Color(1.0, 0.22, 0.12))
	zone.is_skill = false
	zone.spawn_pillar_on_burst = true
	var previous_enemy: Array = CombatLog.swap_enemy([archetype_id, get_instance_id()])
	get_parent().add_child(zone)
	CombatLog.swap_enemy(previous_enemy)
	zone.global_position = Vector3(target_pos.x, 0.0, target_pos.z)
	var b_txt: String = "ZEHİRLİ KÖK DARBESİ!" if is_forest else ("GÜNEŞ PATLAMASI!" if is_sungod else "GÜNEŞ DARBESİ!")
	var b_col: Color = Color(0.32, 0.98, 0.70) if is_forest else (Color(1.0, 0.80, 0.22) if is_sungod else Color(1.0, 0.55, 0.15))
	VfxHelper.spawn_floating_text(get_parent(), global_position + Vector3.UP * 1.5, b_txt, b_col, true)


## Sunucuda çalışır: ara boss (Vaelor / Vespera / Ignis) için alan darbesi oluşturur.
func _spawn_miniboss_slam(target_pos: Vector3) -> void:
	if _rig != null:
		_rig.trigger_cast_anim()
	var is_witch: bool = (archetype_id == "miniboss_witch")
	var is_flame: bool = (archetype_id == "miniboss_flame")
	var zone := AoeZone.new()
	zone.radius = 3.5 if is_flame else 3.4
	zone.delay_before_hit = 0.95
	zone.burst_damage = roundi(float(_attack.damage) * 1.65)
	zone.save_dc = _get_save_dc()
	zone.ignore_armor = false
	zone.target_group = "players"
	zone.color = Color(0.76, 0.26, 1.0) if is_witch else (Color(1.0, 0.52, 0.12) if is_flame else Color(0.92, 0.16, 0.34))
	zone.is_skill = false
	zone.spawn_pillar_on_burst = true
	var previous_enemy: Array = CombatLog.swap_enemy([archetype_id, get_instance_id()])
	get_parent().add_child(zone)
	CombatLog.swap_enemy(previous_enemy)
	zone.global_position = Vector3(target_pos.x, 0.0, target_pos.z)
	var m_txt: String = "SİS PATLAMASI!" if is_witch else ("ALEV HALKASI!" if is_flame else "KARA YARIK!")
	var m_col: Color = Color(0.82, 0.42, 1.0) if is_witch else (Color(1.0, 0.68, 0.18) if is_flame else Color(0.98, 0.30, 0.45))
	VfxHelper.spawn_floating_text(get_parent(), global_position + Vector3.UP * 1.4, m_txt, m_col, true)


## Sunucuda çalışır: yere saldırı işareti koyar (issue #159). İşareti bu düşmanı gören istemciler de görür.
## size dairede (çap, çap), çizgide (en, boy). health_fraction: dolunca götürdüğü azami can oranı.
func add_telegraph(shape: Telegraph.Shape, origin: Vector3, direction: Vector3, size: Vector2,
		fill_seconds: float, health_fraction: float) -> Telegraph:
	if not multiplayer.is_server() or health.is_dead():
		return null
	if _net_sync != null and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		for peer_id: int in multiplayer.get_peers():
			if _net_sync.get_visibility_for(peer_id):
				_show_telegraph.rpc_id(peer_id, shape, origin, direction, size, fill_seconds)
	var telegraph: Telegraph = _create_telegraph(shape, origin, direction, size, fill_seconds)
	telegraph.health_fraction = health_fraction
	telegraph.save_dc = _get_save_dc()
	telegraph.enemy_source = [archetype_id, get_instance_id()]
	return telegraph


## İstemcide çalışır, sadece sunucu çağırabilir: işaretin hasarsız görüntü kopyası.
@rpc("authority", "call_remote", "reliable")
func _show_telegraph(shape: Telegraph.Shape, origin: Vector3, direction: Vector3, size: Vector2, fill_seconds: float) -> void:
	_create_telegraph(shape, origin, direction, size, fill_seconds)


## Sunucuda çalışır: henüz vurmamış işaretleri her bilgisayarda siler, hasar verilmez.
func clear_telegraphs() -> void:
	if not multiplayer.is_server():
		return
	_remove_telegraphs()
	if _net_sync == null or multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		return
	for peer_id: int in multiplayer.get_peers():
		if _net_sync.get_visibility_for(peer_id):
			_remove_telegraphs.rpc_id(peer_id)


@rpc("authority", "call_remote", "reliable")
func _remove_telegraphs() -> void:
	for child: Node in get_children():
		if child is Telegraph and not (child as Telegraph).has_struck():
			child.queue_free()


## Sunucuda çalışır: düşman ölürken henüz vurmamış işaretlerini haritaya bırakır, her bilgisayarda dolmaya
## devam ederler (issue #189).
func release_telegraphs() -> void:
	if not multiplayer.is_server():
		return
	_move_telegraphs_to_map()
	if _net_sync == null or multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		return
	for peer_id: int in multiplayer.get_peers():
		if _net_sync.get_visibility_for(peer_id):
			_move_telegraphs_to_map.rpc_id(peer_id)


@rpc("authority", "call_remote", "reliable")
func _move_telegraphs_to_map() -> void:
	for child: Node in get_children():
		if child is Telegraph and not (child as Telegraph).has_struck():
			child.reparent(get_parent().get_parent())


func _create_telegraph(shape: Telegraph.Shape, origin: Vector3, direction: Vector3, size: Vector2, fill_seconds: float) -> Telegraph:
	var telegraph := (load(Telegraph.SCENE_PATH) as PackedScene).instantiate() as Telegraph
	telegraph.shape = shape
	telegraph.size = size
	telegraph.fill_seconds = fill_seconds
	telegraph.color = effect_color
	telegraph.pattern = telegraph_pattern
	add_child(telegraph)
	telegraph.place(origin, direction)
	return telegraph


## Sunucuda çalışır: bu düşmandan target'a iyileştirme ışını (issue #160). Düşmanı gören istemciler de görür.
func show_heal_beam(target: Enemy, seconds: float) -> void:
	if not multiplayer.is_server():
		return
	_create_heal_beam(target, seconds)
	if _net_sync == null or multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		return
	for peer_id: int in multiplayer.get_peers():
		if _net_sync.get_visibility_for(peer_id):
			_show_heal_beam.rpc_id(peer_id, get_path_to(target), seconds)


## Sunucuda çalışır: ışını her bilgisayarda kapatır.
func clear_heal_beam() -> void:
	if not multiplayer.is_server():
		return
	_remove_heal_beam()
	if _net_sync == null or multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		return
	for peer_id: int in multiplayer.get_peers():
		if _net_sync.get_visibility_for(peer_id):
			_remove_heal_beam.rpc_id(peer_id)


## İstemcide çalışır, sadece sunucu çağırabilir. Hedef bu istemcide yoksa ışın çizilmez.
@rpc("authority", "call_remote", "reliable")
func _show_heal_beam(target_path: NodePath, seconds: float) -> void:
	var target := get_node_or_null(target_path) as Enemy
	if target != null:
		_create_heal_beam(target, seconds)


@rpc("authority", "call_remote", "reliable")
func _remove_heal_beam() -> void:
	if is_instance_valid(_heal_beam):
		_heal_beam.queue_free()
	_heal_beam = null


func _create_heal_beam(target: Enemy, seconds: float) -> void:
	_remove_heal_beam()
	_heal_beam = HealBeam.new()
	_heal_beam.target = target
	_heal_beam.seconds = seconds
	add_child(_heal_beam)


## Alan darbesinin Ref kurtarma zorluğu (issue #81). Değer yoksa 0: kurtarma yok.
func _get_save_dc() -> int:
	var stats: CombatStats = CombatStats.find(self)
	return stats.save_dc if stats != null else 0


## Sunucuda çalışır: kaçınmadan gelen güvenli hızla düşmanı yürütür.
func _on_velocity_computed(safe_velocity: Vector3) -> void:
	if not multiplayer.is_server() or is_held:
		return
	if status != null and (status.is_immobilized() or status.get_knockback_velocity().length_squared() > 0.05):
		return

	GroundFall.settle(self, get_physics_process_delta_time())
	safe_velocity.y = 0.0
	velocity = safe_velocity
	move_and_slide()

	if safe_velocity.length_squared() < 0.01:
		return
	_face(safe_velocity, get_physics_process_delta_time())


## Düşmanı verilen yöne yumuşakça çevirir. Kapsülün önü -Z yönüdür.
func _face(direction: Vector3, delta: float) -> void:
	direction.y = 0.0
	if direction.length_squared() < 0.0001 or (behavior != null and behavior.controls_facing()):
		return
	var target_yaw: float = atan2(-direction.x, -direction.z)
	var turn_weight: float = 1.0 - exp(-turn_speed * delta)
	rotation.y = lerp_angle(rotation.y, target_yaw, turn_weight)


## Sunucuda çalışır: canı biten düşman ödül sinyali yayar ve sahneden silinir.
func _on_died() -> void:
	remove_from_group("enemies")
	if behavior != null:
		behavior.died()
	# Diablo IV [ATEŞLİ] Elit özelliği: ölünce 1.1 sn gecikmeli lav patlaması bırakır!
	if is_elite and elite_affix == "molten" and get_parent() != null:
		var blast := AoeZone.new()
		blast.radius = 3.4
		blast.delay_before_hit = 1.15
		blast.burst_damage = roundi(float(_attack.damage) * 2.0)
		blast.save_dc = _get_save_dc()
		blast.target_group = "players"
		blast.color = Color(1.0, 0.36, 0.10)
		blast.is_skill = false
		blast.spawn_pillar_on_burst = true
		var previous_enemy: Array = CombatLog.swap_enemy([archetype_id, get_instance_id()])
		get_parent().add_child(blast)
		CombatLog.swap_enemy(previous_enemy)
		blast.global_position = Vector3(global_position.x, 0.0, global_position.z)
		VfxHelper.spawn_floating_text(get_parent(), global_position + Vector3.UP * 1.1, "ATEŞLİ PATLAMA!", Color(1.0, 0.46, 0.14), true)
	if is_boss or is_miniboss:
		TopDownCamera.shake_active(0.55 if is_boss else 0.38)
	var burst_r: float = 2.8 if is_boss else (2.1 if is_miniboss else 0.9)
	var burst_d: float = 0.45 if (is_boss or is_miniboss) else 0.3
	VfxHelper.spawn_burst(get_parent(), global_position, burst_r, _accent_color, burst_d)
	killed.emit(self, gold_reward, xp_reward)
	queue_free()


func _on_damaged(amount: int, is_critical: bool) -> void:
	wake_up()
	if behavior != null:
		behavior.damaged()
	var previous_sound: HitSound.Kind = HitSound.kind
	if behavior != null and behavior.consume_block() and previous_sound != HitSound.Kind.TICK:
		HitSound.swap(HitSound.Kind.BLOCKED)
	_play_hit_sound(HitSound.get_code(health.is_dead()))
	if _rig != null:
		_rig.trigger_hit_flash()
	HitSound.swap(previous_sound)
	var color: Color = Color(1.0, 0.85, 0.25) if is_critical else Color(1.0, 0.96, 0.9)
	var text: String = "-%d!" % amount if is_critical else "-%d" % amount
	VfxHelper.spawn_floating_text(get_parent(), global_position, text, color, is_critical)


## Her bilgisayarda çalışır: bir isabet tek vuruş sesi (HitSound). Goblin ayrıca inler ya da ölür.
func _play_hit_sound(code: int) -> void:
	HitSound.play(code, global_position, multiplayer.get_unique_id())
	if _goblin_voice == null:
		return
	if HitSound.is_fatal(code):
		_goblin_voice.die()
	elif HitSound.get_kind(code) != HitSound.Kind.TICK:
		_goblin_voice.hurt()


func _assign_elite_affix() -> void:
	if not elite_affix.is_empty():
		return
	var pool: Array[String] = ["molten", "frost", "vampiric", "hasted"]
	elite_affix = pool[randi() % pool.size()]
	if elite_affix == "hasted":
		move_speed *= HASTED_MULTIPLIER
		_attack.attack_speed *= HASTED_MULTIPLIER


func _get_affix_label() -> String:
	match elite_affix:
		"molten":
			return "ATEŞLİ"
		"frost":
			return "BUZLU"
		"vampiric":
			return "VAMPİRİK"
		"hasted":
			return "HIZLI"
		_:
			return "ELİT"


func _get_affix_color() -> Color:
	match elite_affix:
		"molten":
			return Color(1.0, 0.45, 0.12)
		"frost":
			return Color(0.42, 0.88, 1.0)
		"vampiric":
			return Color(0.96, 0.18, 0.36)
		"hasted":
			return Color(1.0, 0.86, 0.24)
		_:
			return Color(1.0, 0.72, 0.18)


func _add_elite_aura() -> void:
	var aff_col: Color = _get_affix_color()
	var aura := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.82
	torus.outer_radius = 0.98
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(aff_col.r, aff_col.g, aff_col.b, 0.88)
	torus.material = mat
	aura.mesh = torus
	aura.position = Vector3(0.0, 0.08, 0.0)
	aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(aura)

	var elite_lbl := Label3D.new()
	elite_lbl.text = "★ [%s] %s ★" % [_get_affix_label(), display_name]
	elite_lbl.modulate = aff_col
	elite_lbl.outline_modulate = Color(0.04, 0.02, 0.05, 0.95)
	elite_lbl.outline_size = 9
	elite_lbl.font_size = 28
	elite_lbl.pixel_size = 0.0085
	elite_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	elite_lbl.no_depth_test = true
	elite_lbl.position = Vector3(0.0, 2.55, 0.0)
	add_child(elite_lbl)


## Sunucuda çalışır: donmuş düşman parçalanınca çevredeki düşmanlara buz patlaması vurur.
func _on_shattered(origin: Vector3, radius: float, shatter_damage: int) -> void:
	if not multiplayer.is_server():
		return
	AudioManager.play_combat("stagger_shatter", origin, -5.0)
	VfxHelper.spawn_burst(get_parent(), origin, radius, Color(0.5, 0.92, 1.0), 0.35)
	VfxHelper.spawn_ring(get_parent(), origin, radius, Color(0.65, 0.96, 1.0), 0.45)
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var other := node as Enemy
		if other == null or other == self or not is_instance_valid(other) or other.health.is_dead():
			continue
		var offset: Vector3 = other.global_position - origin
		offset.y = 0.0
		if offset.length() <= radius:
			var previous_origin: Variant = CombatLog.swap_origin(origin)
			other.health.take_damage(shatter_damage, true, true)
			CombatLog.swap_origin(previous_origin)
			if other.status != null:
				var previous: Node = CombatLog.swap_source(status.get_freeze_source())
				other.status.apply_chill(1)
				CombatLog.swap_source(previous)


## Sunucuda çalışır: yanan düşman ağır darbeyle patladı, kendisi ve çevresi hasar alır (issue #87).
func _on_burn_blasted(origin: Vector3, radius: float, blast_damage: int) -> void:
	AudioManager.play_combat("slam", origin, -6.0)
	VfxHelper.spawn_burst(get_parent(), origin, radius, Color(1.0, 0.45, 0.12), 0.35)
	VfxHelper.spawn_ring(get_parent(), origin, radius, Color(1.0, 0.62, 0.2), 0.45)
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var other := node as Enemy
		if other == null or other.health.is_dead():
			continue
		var offset: Vector3 = other.global_position - origin
		offset.y = 0.0
		if offset.length() <= radius:
			var previous_origin: Variant = CombatLog.swap_origin(origin)
			other.health.take_damage(blast_damage, true, true)
			CombatLog.swap_origin(previous_origin)


func _on_status_popup(text: String, color: Color) -> void:
	VfxHelper.spawn_floating_text(get_parent(), global_position + Vector3.UP * 0.4, text, color, true)


## Sunucuda çalışır: tarafına göre en yakın hedefi döndürür, yoksa null (issue #77).
## Oyuncular her mesafeden, siviller CIVILIAN_NOTICE_RANGE, rakip taraftaki düşmanlar
## RIVAL_NOTICE_RANGE içindeyse aday olur. Yere düşmüş oyuncu hiç seçilmez (_is_target_valid).
func _find_nearest_target() -> Node3D:
	var nearest: Node3D = null
	var nearest_distance: float = INF
	var tree: SceneTree = get_tree()
	if Faction.is_hostile(faction, Faction.Id.PLAYERS):
		for node: Node in tree.get_nodes_in_group("players"):
			var player := node as Node3D
			if player == null or not _is_target_valid(player):
				continue
			var distance: float = global_position.distance_squared_to(player.global_position)
			if distance < nearest_distance:
				nearest_distance = distance
				nearest = player
		var civ_range_sq: float = CIVILIAN_NOTICE_RANGE * CIVILIAN_NOTICE_RANGE
		for node: Node in tree.get_nodes_in_group("civilians"):
			var civ := node as Node3D
			if civ == null:
				continue
			var distance: float = global_position.distance_squared_to(civ.global_position)
			if distance < nearest_distance and distance <= civ_range_sq and _is_target_valid(civ):
				nearest_distance = distance
				nearest = civ
	var rival_range_sq: float = RIVAL_NOTICE_RANGE * RIVAL_NOTICE_RANGE
	for node: Node in tree.get_nodes_in_group("enemies"):
		var other := node as Enemy
		if other == null or other == self or not Faction.is_hostile(faction, other.faction):
			continue
		var distance: float = global_position.distance_squared_to(other.global_position)
		if distance < nearest_distance and distance <= rival_range_sq and _is_target_valid(other):
			nearest_distance = distance
			nearest = other
	return nearest


## Sunucuda çalışır: hedef hâlâ saldırılabilir mi? Sivil sadece saklanırken ya da
## takip ederken saldırılabilir (kurtarılan sivil güvende). Yere düşmüş kahraman saldırılamaz (issue #147).
func _is_target_valid(target: Node3D) -> bool:
	if target == null or not is_instance_valid(target) or target.is_queued_for_deletion():
		return false
	var civ := target as Civilian
	if civ != null:
		var state: Civilian.State = civ.get_state()
		return state == Civilian.State.HIDING or state == Civilian.State.FOLLOWING
	var target_health := target.get_node_or_null("Health") as Health
	return target_health != null and target_health.can_be_hit()


## Merminin arayacağı grup: hedef hangi gruptaysa.
static func _group_of(target: Node3D) -> String:
	if target.is_in_group("civilians"):
		return "civilians"
	if target.is_in_group("enemies"):
		return "enemies"
	return "players"


## NetSync: kimseye görünmez başlar; ArenaMap haritayı yükleyen oyunculara açar.
## Görünür olduğu oyuncuya düşman da doğar (EnemySpawner).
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


## Sunucuda çalışır: bu düşman peer_id'ye doğsun ve durumu gitsin mi.
func set_net_visible_for(peer_id: int, net_visible: bool) -> void:
	if multiplayer.is_server() and _net_sync != null:
		_net_sync.set_visibility_for(peer_id, net_visible)


## Sunucuda: modelin animasyon tetiklemesi (saldırı, büyü, vurulma) istemcilere gider.
func _connect_rig_relay() -> void:
	if _rig != null and multiplayer.is_server():
		_rig.action_triggered.connect(_relay_rig_action)


func _relay_rig_action(kind: StringName, slot_index: int) -> void:
	if _net_sync == null or multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		return
	if kind == &"hit":
		slot_index = HitSound.get_code(health.is_dead())  # Vurulmada kullanılmıyor, istemci sesi buna göre çalar.
	for peer_id: int in multiplayer.get_peers():
		if _net_sync.get_visibility_for(peer_id):
			_show_rig_action.rpc_id(peer_id, kind, slot_index)


## İstemcide çalışır, sadece sunucu çağırabilir: animasyonu oynatır.
@rpc("any_peer", "call_remote", "unreliable_ordered")
func _show_rig_action(kind: StringName, slot_index: int) -> void:
	if multiplayer.is_server() or multiplayer.get_remote_sender_id() != 1 or _rig == null:
		return
	if kind == &"hit":
		_play_hit_sound(slot_index)
	_rig.play_action(kind, slot_index)


func _archetype_from_net() -> EnemyArchetype:
	var parts: PackedStringArray = net_archetype.split("|")
	if parts.size() < 2 or parts[0].is_empty():
		return null
	if parts.size() > 2:
		is_elite = true
		elite_affix = parts[2]
	# Kâğıtlı düşman (issue #168): ad, seviye ve görünüş haritanın kâğıdından gelir.
	var director: HordeDirector = HordeDirector.find_for(self)
	if director != null and director.minion_sheets.has(parts[0]):
		return EnemyArchetype.create_from_sheet(director.minion_sheets[parts[0]])
	return EnemyArchetype.create(parts[0], parts[1].to_int())


## Yerelde çalışır (PlayerRaycast): fare bu düşmanın üstünde. Sadece karakter kâğıtlı düşmanda ad ve seviye yazar.
func show_name_tag() -> void:
	if sheet_level <= 0 or net_hidden or health.is_dead():
		return
	if _name_tag == null:
		_name_tag = Label3D.new()
		_name_tag.outline_modulate = Color(0.04, 0.02, 0.05, 0.95)
		_name_tag.outline_size = 9
		_name_tag.font_size = 32
		# Kamera uzaklaşsa da ekranda aynı boyda kalsın.
		_name_tag.fixed_size = true
		_name_tag.pixel_size = 0.0007
		_name_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_name_tag.no_depth_test = true
		_name_tag.position.y = _health_bar.height if _health_bar != null else 2.35
		_name_tag.offset.y = 44.0  # Can barının ve durum simgelerinin üstünde kalsın.
		add_child(_name_tag)
	var is_leader: bool = net_status & StatusEffectComponent.Flag.LEADER != 0
	_name_tag.text = "%s, Sv %d%s" % [display_name, sheet_level, ", lider" if is_leader else ""]
	_name_tag_time = NAME_TAG_SECONDS
	_name_tag.show()


func _update_name_tag(delta: float) -> void:
	if _name_tag_time <= 0.0:
		return
	_name_tag_time -= delta
	if _name_tag_time <= 0.0:
		_name_tag.hide()


func _ensure_status_component() -> void:
	status = get_node_or_null("StatusEffects") as StatusEffectComponent
	if status == null:
		status = StatusEffectComponent.new()
		status.name = "StatusEffects"
		add_child(status)
	status.shattered.connect(_on_shattered)
	status.burn_blasted.connect(_on_burn_blasted)
	status.status_popup.connect(_on_status_popup)


func _update_visual_tint() -> void:
	if _rig == null or status == null:
		return
	if multiplayer.is_server():
		net_status = status.get_flags()
		if _haste_time > 0.0:
			net_status |= StatusEffectComponent.Flag.HASTED
		var chief := behavior as ChiefBehavior
		if chief != null and chief.has_haste_aura():
			net_status |= StatusEffectComponent.Flag.HASTE_AURA
		if is_squad_leader():
			net_status |= StatusEffectComponent.Flag.LEADER
		var shieldbearer := behavior as ShieldbearerBehavior
		if shieldbearer != null and shieldbearer.is_open():
			net_status |= StatusEffectComponent.Flag.SHIELD_OPEN
	if _shield_model != null:
		_shield_model.set_open(net_status & StatusEffectComponent.Flag.SHIELD_OPEN != 0)
	_rig.set_status_tint(StatusEffectComponent.get_tint(net_status))
	_update_mark_ring(net_status & StatusEffectComponent.Flag.MARKED != 0)
	_update_haste_ring(net_status & StatusEffectComponent.Flag.HASTE_AURA != 0)
	_update_leader_ring(net_status & StatusEffectComponent.Flag.LEADER != 0)
	if _health_bar != null:
		_health_bar.set_status_flags(0 if net_hidden or health.is_dead() else net_status)


## Her bilgisayarda: Av İşareti'nin kırmızı halkası.
func _update_mark_ring(is_marked: bool) -> void:
	if _mark_ring == null:
		if not is_marked:
			return
		var torus := TorusMesh.new()
		torus.inner_radius = 0.6
		torus.outer_radius = 0.72
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color(1.0, 0.12, 0.1)
		torus.material = material
		_mark_ring = MeshInstance3D.new()
		_mark_ring.mesh = torus
		_mark_ring.position.y = 0.1
		_mark_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_mark_ring)
	_mark_ring.visible = is_marked


## Her bilgisayarda: Şef'in hızlandırma alanı, yerde soluk halka. Şef donunca ya da sersemleyince kaybolur.
func _update_haste_ring(is_active: bool) -> void:
	if _haste_ring == null:
		if not is_active:
			return
		var torus := TorusMesh.new()
		torus.outer_radius = ChiefTuning.get_tuning().haste_radius
		torus.inner_radius = torus.outer_radius - 0.1
		torus.rings = 96
		torus.ring_segments = 4
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color = Color(1.0, 0.72, 0.2, 0.45)
		torus.material = material
		_haste_ring = MeshInstance3D.new()
		_haste_ring.mesh = torus
		_haste_ring.position.y = 0.08
		_haste_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_haste_ring)
	_haste_ring.visible = is_active


## Her bilgisayarda: takım liderinin ayağındaki halka. Tacı can barı çizer (HealthBar).
func _update_leader_ring(is_leader: bool) -> void:
	if _leader_ring == null:
		if not is_leader:
			return
		var torus := TorusMesh.new()
		torus.inner_radius = 0.82
		torus.outer_radius = 0.98
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Squad.COLOR
		torus.material = material
		_leader_ring = MeshInstance3D.new()
		_leader_ring.mesh = torus
		_leader_ring.position.y = 0.1
		_leader_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_leader_ring)
	_leader_ring.visible = is_leader
