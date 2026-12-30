class_name DownedState
extends Node
## Kahramanın yere düşme durumu (issue #85, D&D 3.5): Aciz, Can çekişiyor, Stabil, Öldü; kaldırma,
## Yara ve İkinci Nefes. Sadece stat sistemi açık kahramanlarda vardır (Player.enable_stats ekler);
## düşmanlar, siviller ve diğer haritalar eskisi gibi can 0 olunca ölür.
##
## Can 0'ın altına iner (Health.death_threshold). 1 puan = StatRules.health_per_downed_point can.
##
## Düşüren vuruşun fazlası sayılmaz (StatRules.fall_points). Yerdeyken hiçbir hasar işlemez ve düşmanlar kahramanı
## bırakır (Health.can_be_hit, issue #147): kalan süreyi sadece kanama belirler. İnatçı ayakta sayılır, hasar alır.
##
## Ağ notu: geçişler, tur zarı, kaldırma ve Yara sadece sunucuda hesaplanır (multiplayer.is_server()).
## İstemci kaldırma tuşunun basılı olduğunu bildirir (_request_hold); durum, Yara ve ilerleme
## Player.net_downed ile geri gelir. Tek oyunculuda bu bilgisayar istemcisi olmayan bir host'tur.

## Durum değişince yayılır (sunucuda ve istemcilerde).
signal state_changed(state: State)
## Sunucuda: ayaktaki kahraman X'e bastı ve yanında kaldıracak kimse yok (MissionState ceset alır).
signal interact_pressed
## Sunucuda: bu kahraman kaldırıldı. helper kendisiyse İkinci Nefes'tir (issue #86).
signal revived(helper: Player)

enum State {
	UP, ## Ayakta
	DISABLED, ## Aciz: ayakta, yavaş, saldırırsa düşer
	DYING, ## Can çekişiyor: yerde, her tur can kaybeder
	STABLE, ## Stabil: yerde, can kaybı durdu
	DIEHARD, ## İnatçı feat'i: canı eksi ama ayakta, Aciz gibi davranır
	DEAD, ## Öldü
}

## İkinci Nefes ne zaman kullanılabilir. AUTO: haritada tek oyuncu varsa.
enum SecondWindMode { AUTO, ON, OFF }

const NODE_NAME: String = "DownedState"
const GROUP: StringName = &"downed_states"
const REVIVE_ACTION: StringName = &"revive"
const STATE_NAMES: PackedStringArray = ["", "Aciz", "Can çekişiyor", "Stabil", "İnatçı", "Öldü"]

## Test haritasında F2'den değişir (sunucudaki değer geçerlidir).
static var second_wind_mode: SecondWindMode = SecondWindMode.AUTO

var state: State = State.UP
var wounds: int = 0
## Hayatta kalma bonusu: ölmeden ve düşmeden geçen dakika sayısı (en fazla StatRules.survival_max_steps).
var survival_steps: int = 0
## Bu kahramanın kaldırılması ne kadar ilerledi (0-1). Yerdeki kahramanda tutulur.
var revive_progress: float = 0.0
## İkinci Nefes şu an kullanılabilir mi?
var has_second_wind: bool = true

var _player: Player
var _turn_timer: float = 0.0
var _hurt_timer: float = 0.0
var _haste_timer: float = 0.0
var _haste_bonus: float = 0.0
var _survival_timer: float = 0.0
var _second_wind_used: bool = false
## Sunucuda: bu oyuncu kaldırma tuşunu basılı tutuyor.
var _is_holding: bool = false
## Yerelde: sunucuya en son bildirilen tuş durumu.
var _sent_holding: bool = false


static func find(target: Node) -> DownedState:
	return target.get_node_or_null(NODE_NAME) as DownedState if target != null else null


static func get_or_create(player: Player) -> DownedState:
	var downed: DownedState = find(player)
	if downed == null:
		downed = DownedState.new()
		downed.name = NODE_NAME
		downed._player = player
		player.add_child(downed)
	return downed


func _ready() -> void:
	add_to_group(GROUP)
	GameInput.ensure_actions()
	_player.hero_changed.connect(_on_hero_changed)
	_player.health.downed = self
	if multiplayer.is_server():
		_player.health.damaged.connect(_on_damaged)
		_player.health.death_threshold = -StatRules.get_rules().death_points * StatRules.get_rules().health_per_downed_point


# --- Sorular (sunucuda ve istemcide) ---

## Yerde mi? Yerdeyken saldıramaz, yetenek ve iksir kullanamaz, sadece sürünür.
func is_lying() -> bool:
	return state == State.DYING or state == State.STABLE


## Canı 0 puan ya da altında mı (Aciz dahil), ama ölmemiş?
func is_down() -> bool:
	return state != State.UP and state != State.DEAD


func get_player() -> Player:
	return _player


## 0 ile -10 arası puan. Canı 0'ın üstündeyse 0.
func get_points() -> int:
	return StatRules.downed_points(_player.health.current_health)


## Sunucuda, Health sorar: tek vuruş canı en fazla buraya indirir.
func get_lowest_health_after_hit() -> int:
	var rules := StatRules.get_rules()
	var fall_health: int = -rules.fall_points * rules.health_per_downed_point
	# Zaten bunun altındaysa (İnatçı) vuruş tam işler.
	return fall_health if _player.health.current_health > fall_health else _player.health.death_threshold


func get_speed_multiplier() -> float:
	var rules := StatRules.get_rules()
	if is_lying():
		return rules.crawl_speed
	if is_down():
		return rules.disabled_speed
	return 1.0 + _haste_bonus if _haste_timer > 0.0 else 1.0


func get_max_health_multiplier() -> float:
	return 1.0 - StatRules.get_rules().max_health_per_wound * float(wounds)


## Hayatta kalma bonusunun hasar ve azami can çarpanı.
func get_survival_multiplier() -> float:
	return 1.0 + StatRules.get_rules().survival_bonus_per_step * float(survival_steps)


## Bu kahramanın kaldırabileceği, menzildeki en yakın düşmüş müttefik. Yoksa null.
func find_ally_to_revive() -> DownedState:
	if state != State.UP:
		return null
	var nearest: DownedState = null
	var nearest_distance: float = StatRules.get_rules().revive_range
	for node: Node in get_tree().get_nodes_in_group(GROUP):
		var other := node as DownedState
		if other == self or not other.is_down():
			continue
		var offset: Vector3 = other._player.global_position - _player.global_position
		offset.y = 0.0
		if offset.length() <= nearest_distance:
			nearest_distance = offset.length()
			nearest = other
	return nearest


# --- Sunucu ---

## Yerelde: kaldırma tuşunu okur, değişince sunucuya bildirir.
func _process(_delta: float) -> void:
	if not _player.is_locally_controlled():
		return
	var holding: bool = Input.is_action_pressed(REVIVE_ACTION) and not _player.controls_locked \
			and not PauseMenu.is_open(get_tree())
	if holding != _sent_holding:
		_sent_holding = holding
		_request_hold.rpc_id(1, holding)


## Sunucuda çalışır: sadece kahramanın sahibi kendi tuşunu bildirebilir.
@rpc("any_peer", "call_local", "reliable")
func _request_hold(holding: bool) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id == 0 or sender_id == _player.get_multiplayer_authority():
		set_holding(holding)


## Sunucuda çalışır: kaldırmaya başlar ya da bırakır. Başlayınca kahraman durur.
func set_holding(holding: bool) -> void:
	if not multiplayer.is_server() or holding == _is_holding:
		return
	_is_holding = holding
	if not holding:
		return
	if find_ally_to_revive() != null or (has_second_wind and is_down()):
		_player.halt()
	elif state == State.UP:
		interact_pressed.emit()


## Sunucuda çalışır: durumu candan çıkarır, turu ve kaldırmayı yürütür.
func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	_hurt_timer = maxf(_hurt_timer - delta, 0.0)
	_haste_timer = maxf(_haste_timer - delta, 0.0)
	has_second_wind = _can_use_second_wind()
	_update_state()
	_update_bleeding(delta)
	_update_revive(delta)
	_update_survival(delta)


## Kanama. Can çekişenin canını azaltan tek yer. Zehirliyken düşen daha hızlı kanar (issue #160).
func _update_bleeding(delta: float) -> void:
	if state != State.DYING:
		return
	_turn_timer += delta * (_player.effects.get_bleeding_multiplier() if _player.effects != null else 1.0)
	# Oyun hızı artınca da tur atlanmasın.
	while _turn_timer >= StatRules.get_rules().downed_turn_seconds and state == State.DYING:
		_turn_timer -= StatRules.get_rules().downed_turn_seconds
		_take_turn()


## Ayaktayken her dakika bonus bir basamak artar. Aciz'ken sayaç durur.
func _update_survival(delta: float) -> void:
	var rules := StatRules.get_rules()
	if state != State.UP or survival_steps >= rules.survival_max_steps:
		return
	_survival_timer += delta
	if _survival_timer >= rules.survival_seconds:
		add_survival_step()


## Sunucuda çalışır: bonusu bir basamak artırır (dakika doldu ya da F2 paneli).
func add_survival_step() -> void:
	if multiplayer.is_server() and state == State.UP:
		_set_survival_steps(mini(survival_steps + 1, StatRules.get_rules().survival_max_steps))


func _set_survival_steps(steps: int) -> void:
	_survival_timer = 0.0
	if steps == survival_steps:
		return
	survival_steps = steps
	# Azami can değişince Health kalkanı siler; bonus yüzünden kalkan kaybolmasın.
	var shield: int = _player.health.current_shield
	var shield_time: float = _player.health._shield_timer
	_player.refresh_stats()
	_player.health.apply_shield(shield, shield_time)


func _update_state() -> void:
	var was_negative: bool = is_lying() or state == State.DIEHARD
	var next: State = _get_state_for_health()
	if next == state:
		return
	if state == State.DEAD:
		reset_wounds()  # Canlandırıldı (co-op test haritası): temiz başlar.
	var is_negative: bool = next in [State.DYING, State.STABLE, State.DIEHARD]
	if is_negative and not was_negative:
		if wounds >= StatRules.get_rules().max_wounds:
			# 3 Yara'yla tekrar düşen doğrudan ölür.
			_player.health.set_health(_player.health.death_threshold)
			next = State.DEAD
		else:
			wounds += 1
			_turn_timer = 0.0
			_set_survival_steps(floori(float(survival_steps) / 2.0))
			_player.refresh_stats()
	if next == State.DEAD:
		_set_survival_steps(0)
	if next != State.UP:
		_player.halt()
	_set_state(next)


func _get_state_for_health() -> State:
	if _player.health.is_dead():
		return State.DEAD
	if _player.health.current_health > 0:
		return State.UP
	if get_points() == 0:
		return State.DISABLED
	if _get_feat(FeatData.Behavior.DIEHARD) != null:
		return State.DIEHARD
	return State.STABLE if state == State.STABLE else State.DYING


func _set_state(new_state: State) -> void:
	if new_state == state:
		return
	state = new_state
	revive_progress = 0.0
	_apply_pose()
	state_changed.emit(state)


## 3.5 turu: önce stabil olma zarı, tutmazsa 1 puan can kaybı.
func _take_turn() -> void:
	var endurance: FeatData = _get_feat(FeatData.Behavior.ENDURANCE)
	var chance: float = endurance.behavior_value if endurance != null else StatRules.get_rules().stabilize_chance
	if randf() < chance:
		_set_state(State.STABLE)
		_show_text("STABİL", Color(0.55, 0.85, 1.0))
		return
	spend_point()


## Sunucuda çalışır: 1 puan can götürür (tur kaybı, Aciz'ken saldırmak). -10'da ölür.
func spend_point() -> void:
	_player.health.set_health(_player.health.current_health - StatRules.get_rules().health_per_downed_point)
	_update_state()


## Sunucuda çalışır: kahraman saldırdı ya da yetenek kullandı. Aciz'se düşer, İnatçı'ysa 1 puan kaybeder.
func on_strenuous_action() -> void:
	if state == State.DISABLED or state == State.DIEHARD:
		spend_point()
		# Her saldırı yeni bir emir ister; yoksa İnatçı kahraman dalgınlıkla ölümüne vururdu.
		_player.halt()


func _update_revive(delta: float) -> void:
	if not is_down():
		revive_progress = 0.0
		return
	var helper: DownedState = _find_helper()
	if helper == null:
		revive_progress = 0.0
		return
	# Sersemleyen kaldıramaz, ama ilerleme kaybolmaz: geçince kaldığı yerden sürer.
	if helper._player.is_stunned():
		return
	# Hasar almak kesmez, sadece yavaşlatır.
	var is_slowed: bool = _hurt_timer > 0.0 or helper._hurt_timer > 0.0
	var speed: float = StatRules.get_rules().revive_hurt_speed if is_slowed else 1.0
	revive_progress += delta * speed / helper._get_revive_time()
	if revive_progress >= 1.0:
		_finish_revive(helper)


## Bu kahramanı şu an kaldıran: önce müttefik (en hızlısı), yoksa İkinci Nefes ile kendisi.
func _find_helper() -> DownedState:
	var best: DownedState = null
	for node: Node in get_tree().get_nodes_in_group(GROUP):
		var other := node as DownedState
		if other == self or not other._is_holding or not other._player.is_idle() or other.find_ally_to_revive() != self:
			continue
		if best == null or other._get_revive_time() < best._get_revive_time():
			best = other
	if best == null and _is_holding and has_second_wind and _player.is_idle():
		return self
	return best


## Bu kahramanın birini kaldırma süresi (İlk Yardım, CHA ve Saha Hekimi).
func _get_revive_time() -> float:
	var block: StatBlock = _player.stat_block
	if block == null:
		return StatRules.get_rules().revive_seconds
	var medic: FeatData = _get_feat(FeatData.Behavior.FIELD_MEDIC)
	return StatRules.revive_time(block.get_skill_ranks(SkillDefs.Skill.HEALING), block.get_mod(StatRules.Stat.CHA),
		medic.behavior_value if medic != null else 0.0)


func _finish_revive(helper: DownedState) -> void:
	var ratio: float = StatRules.get_rules().revive_health
	var medic: FeatData = helper._get_feat(FeatData.Behavior.FIELD_MEDIC)
	if medic != null:
		ratio += float(medic.behavior_count) / 100.0
	if helper == self:
		_second_wind_used = true
		has_second_wind = false
	_player.health.set_health(1 + roundi(float(_player.health.max_health) * ratio))
	_update_state()
	# Kalabalığın içinde kalkan hemen yine düşmesin.
	_player.health.protect_for(StatRules.get_rules().revive_protection_seconds)
	revived.emit(helper._player)
	_show_text("İKİNCİ NEFES" if helper == self else "KALKTI", Color(0.5, 1.0, 0.6))
	VfxHelper.spawn_ring(_player.get_parent(), _player.global_position, 2.0, Color(0.5, 1.0, 0.6), 0.5)
	var rally: FeatData = helper._get_feat(FeatData.Behavior.RALLY)
	if rally != null and helper != self:
		_haste_bonus = rally.behavior_value
		_haste_timer = float(rally.behavior_count)


func _can_use_second_wind() -> bool:
	if _second_wind_used or second_wind_mode == SecondWindMode.OFF:
		return false
	return second_wind_mode == SecondWindMode.ON or get_tree().get_node_count_in_group(GROUP) == 1


## Sunucuda çalışır: Yara'ları siler, İkinci Nefes'i geri verir (bölüm sonu, F2 paneli).
func reset_wounds() -> void:
	if not multiplayer.is_server():
		return
	wounds = 0
	_second_wind_used = false
	_player.refresh_stats()


func _get_feat(behavior: FeatData.Behavior) -> FeatData:
	return _player.stat_block.get_feat_with(behavior) if _player.stat_block != null else null


func _on_damaged(_amount: int, _is_critical: bool) -> void:
	_hurt_timer = StatRules.get_rules().revive_hurt_seconds
	# Beklemeden: aynı karedeki sonraki vuruş ya da iyileşme, düşen kahramanı hâlâ ayakta sanmasın.
	if not _player.health.is_dead():
		_update_state()


func _show_text(text: String, color: Color) -> void:
	VfxHelper.spawn_floating_text(_player.get_parent(), _player.global_position + Vector3.UP * 0.6, text, color, true)


# --- Eşitleme ve görüntü ---

## Sunucuda: Player.net_downed'a yazılan değerler.
func to_net() -> PackedFloat32Array:
	return PackedFloat32Array([state, wounds, snappedf(revive_progress, 0.01), 1.0 if has_second_wind else 0.0, survival_steps])


## İstemcide: sunucudan gelen değerleri uygular.
func apply_net(values: PackedFloat32Array) -> void:
	if multiplayer.is_server() or values.size() < 5:
		return
	wounds = int(values[1])
	has_second_wind = values[3] > 0.5
	survival_steps = int(values[4])
	_set_state(int(values[0]) as State)
	revive_progress = values[2]


## Kahramanın modeli yeniden kuruldu: yerdeyse yine yatsın.
func _on_hero_changed(_hero: ArpgHeroData) -> void:
	_apply_pose()


func _apply_pose() -> void:
	if state != State.DEAD:  # Ölüm animasyonunu Player oynatır.
		_player.set_lying(is_lying())
