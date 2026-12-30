class_name ChargerBehavior
extends KeepDistanceBehavior
## Hücumcu (issue #160): yere çizgi koyar, çizgi dolunca düz koşar. Hattaki ilk kahramana çarpar: hasar, Fort
## tutmazsa sersemletme. Ağır zırhlıya ya da duvara çarparsa, ya da kimseye çarpmazsa kendisi sersemler. Arada
## yakındakine normal vurur; sırası gelince dibindeki hedeften geri çekilip hız alır. Sayılar ChargerTuning'dedir.
##
## Hedefi arka sıradır: menzildeki ağır zırhlı olmayan en uzak kahraman. Meydan okuyan ya da kışkırtan önce gelir.
## Vuruş, çizgi dolduğu anda hesaplanır; koşu sadece görüntüdür.
##
## Ağ notu: sadece sunucuda çalışır. İstemci çizgiyi Enemy.add_telegraph ile, koşuyu konum eşitlemesiyle görür.

enum State { READY, WINDUP, DASH }

const COLOR_DASH := Color(1.0, 0.55, 0.15)
const COLOR_BROKEN := Color(1.0, 0.82, 0.25)
## Vuruş animasyonu çizgi dolmadan bu kadar önce başlar.
const ANIM_LEAD: float = 0.35
## Ortak aralığın bitmesine bu kadar kalınca olduğu yerde bekler ya da geri çekilir.
const PREPARE_SECONDS: float = 1.0

var _tuning: ChargerTuning = ChargerTuning.get_tuning()
var _state: State = State.READY
## Gerilmenin ya da koşunun kalanı.
var _state_timer: float = 0.0
## Sıradaki hücuma kalan süre. İlk hedef menzile girince işlemeye başlar.
var _charge_timer: float = 0.0
var _has_engaged: bool = false
var _has_swung: bool = false
var _direction: Vector3 = Vector3.FORWARD
var _dash_from: Vector3
var _dash_to: Vector3
## Koşu bitince kendisi sersemleyecek mi?
var _will_stagger: bool = false
## Durduğu yerde hücum sırasını bekliyor.
var _is_waiting: bool = false


func setup(enemy: Enemy) -> void:
	super(enemy)
	_charge_timer = _tuning.first_delay
	_enemy.status.status_changed.connect(_on_status_changed)
	_enemy.status.knocked_back.connect(_interrupt)


func removed() -> void:
	_enemy.status.status_changed.disconnect(_on_status_changed)
	_enemy.status.knocked_back.disconnect(_interrupt)
	if _state == State.WINDUP:
		_enemy.clear_telegraphs()
	_state = State.READY
	super()


func is_charging() -> bool:
	return _state != State.READY


func controls_facing() -> bool:
	return is_charging()


func can_attack(_target: Node3D) -> bool:
	return not is_charging() and not _is_retreating


func holds_position(_target: Node3D) -> bool:
	return not _is_retreating


func get_speed_multiplier() -> float:
	return 0.0 if is_charging() or _is_waiting else 1.0


func tick(delta: float) -> void:
	_state_timer -= delta
	_charge_timer -= delta if _has_engaged else 0.0
	match _state:
		State.READY:
			_tick_ready(delta)
		State.WINDUP:
			_enemy.rotation.y = atan2(-_direction.x, -_direction.z)
			if not _has_swung and _state_timer <= ANIM_LEAD and _enemy._rig != null:
				_has_swung = true
				_enemy._rig.trigger_attack_anim()
		State.DASH:
			_tick_dash()


## Takım dağılırken hücumu sürdürmez.
func tick_order(delta: float) -> void:
	_cancel()
	super(delta)


func _tick_ready(delta: float) -> void:
	_is_waiting = false
	if _has_engaged and _charge_timer > 0.0:
		return
	var target: Player = _pick_charge_target()
	_has_engaged = _has_engaged or target != null
	var gap_left: float = maxf(_tuning.party_gap - PartySignals.get_seconds_since_signal(),
		_tuning.charge_gap - PartySignals.get_seconds_since_charge())
	if not _has_engaged or _charge_timer > 0.0 or gap_left > PREPARE_SECONDS:
		_is_retreating = false
	elif target != null:
		_is_retreating = false
		_is_waiting = gap_left > 0.0
		if not _is_waiting:
			_start_charge(target)
	else:
		_back_off(delta)


## Sırası geldi ama hedefi dibinde: çizgiye yer açılana kadar geri çekilir. Açamazsa bir süre normal dövüşür.
func _back_off(delta: float) -> void:
	var target := _enemy._target as Player
	if target == null or _get_distance(target) >= _tuning.min_length:
		_is_retreating = false
		return
	if not _is_retreating:
		_is_retreating = true
		_retreat_time = 0.0
		_enemy._repath_timer = 0.0
	_retreat_time += delta
	if _retreat_time > MAX_RETREAT_TIME:
		_is_retreating = false
		_charge_timer = _tuning.retry_seconds


## Kışkırtan varsa o. Yoksa menzildeki, son hücumu yememiş, ağır zırhlı olmayan en uzak kahraman. Uyan yoksa
## koşullar sondan başa gevşer.
func _pick_charge_target() -> Player:
	if is_pulled():
		var puller := _enemy._target as Player
		return puller if puller != null and _is_reachable(puller) else null
	var candidates: Array[Player] = _get_players().filter(_is_reachable)
	for rule: Callable in [_is_light, func(player: Player) -> bool: return not PartySignals.was_last_charged(player)]:
		var fitting: Array[Player] = candidates.filter(rule)
		if not fitting.is_empty():
			candidates = fitting
	var best: Player = null
	for player: Player in candidates:
		if best == null or _get_distance(player) > _get_distance(best):
			best = player
	return best


func _get_distance(player: Player) -> float:
	return _flat_offset(_enemy.global_position, player.global_position).length()


func _is_reachable(player: Player) -> bool:
	var distance: float = _get_distance(player)
	return distance >= _tuning.min_length and distance <= _tuning.length


static func _is_light(player: Player) -> bool:
	return player.stat_block == null or not StatRules.is_heavy_armor(player.stat_block.class_data.ac_armor)


func _start_charge(target: Player) -> void:
	_charge_timer = _tuning.retry_seconds  # Önü duvarsa her karede denemesin.
	var origin: Vector3 = _enemy.global_position
	_direction = _flat_offset(origin, target.global_position).normalized()
	_dash_to = ChargePath.find_end(_enemy.get_world_3d().navigation_map, origin, _direction, _tuning.length)
	var length: float = _flat_offset(origin, _dash_to).length()
	if length < _tuning.min_length:
		return
	var telegraph: Telegraph = _enemy.add_telegraph(Telegraph.Shape.LINE, origin, _direction,
		Vector2(_tuning.width, length), _tuning.fill_seconds, _tuning.health_fraction)
	if telegraph == null:
		return
	telegraph.hits_first_only = true
	telegraph.save_dc = 0  # Ref zarı yok, sersemletmenin kendi Fort zarı var.
	telegraph.struck.connect(_on_struck)
	PartySignals.report_charge(target)
	_charge_timer = _tuning.interval
	_state = State.WINDUP
	_state_timer = _tuning.fill_seconds
	_has_swung = false
	# Beklerken kalabalık onu yerinden itmesin.
	_enemy._nav_agent.avoidance_priority = 1.0


## hit_players: en fazla bir kişi, hattaki ilk vurulan. Kaçınma taklasındaki atlanır, arkasındaki vurulur.
func _on_struck(hit_players: Array[Player]) -> void:
	_will_stagger = true
	_dash_from = _enemy.global_position
	if not hit_players.is_empty():
		var player: Player = hit_players[0]
		_will_stagger = not _is_light(player)
		HeroStatusEffects.try_apply(player, HeroStatusEffects.Kind.STUN, false, _enemy._get_save_dc(),
			[_enemy.archetype_id, _enemy.get_instance_id()])
		var reach: float = _flat_offset(_dash_from, player.global_position).dot(_direction) - _tuning.stop_distance
		_dash_to = _dash_from + _direction * maxf(reach, 0.0)
	_state = State.DASH
	_state_timer = _tuning.dash_seconds
	VfxHelper.spawn_beam(_enemy.get_parent(), _dash_from, _dash_to, _tuning.width * 0.4, COLOR_DASH, 0.25)


func _tick_dash() -> void:
	var ratio: float = 1.0 - maxf(_state_timer, 0.0) / _tuning.dash_seconds
	_enemy.global_position = HordeSpawner.get_ground_point(_enemy.get_world_3d().navigation_map, _dash_from.lerp(_dash_to, ratio))
	if _state_timer > 0.0:
		return
	_end_charge()
	if _will_stagger:
		_enemy.status.apply_stagger(_tuning.stagger_seconds)


func _end_charge() -> void:
	_state = State.READY
	_enemy._nav_agent.avoidance_priority = AVOIDANCE_PRIORITY


## Hücum sürüyorsa bitirir, dolmamış çizgi vurmaz. Çizgi iptal olduysa true.
func _cancel() -> bool:
	_is_retreating = false
	_is_waiting = false
	if not is_charging():
		return false
	var was_winding_up: bool = _state == State.WINDUP
	if was_winding_up:
		_enemy.clear_telegraphs()
	_end_charge()
	return was_winding_up


## Yanma, yavaşlatma ve işaret de bu sinyali yayar: sadece donma ve sersemletme hücumu keser.
func _on_status_changed() -> void:
	if _enemy.status.is_immobilized():
		_interrupt()


func _interrupt() -> void:
	if _cancel():
		VfxHelper.spawn_floating_text(_enemy.get_parent(), _enemy.global_position + Vector3.UP * 1.6,
			"SALDIRISI KESİLDİ!", COLOR_BROKEN, true)
