class_name StatusEffectComponent
extends Node
## Düşmanlara ve birimlere uygulanan durum etkileri:
## Ayaz (Chill), Donma (Freeze), Parçalanma (Shatter), Sersemletme (Stun),
## Yanma (Burn), Yavaşlatma (Slow) ve Geri İtme (Knockback).
##
## Ağ notu: tüm durum süreleri, yavaşlatma ve hasar yalnızca sunucuda hesaplanır
## (multiplayer.is_server()).

signal status_changed
signal frozen_started
signal shattered(origin: Vector3, radius: float, damage: int)
signal status_popup(text: String, color: Color)

const CHILL_STACKS_TO_FREEZE: int = 3
const CHILL_SLOW_PER_STACK: float = 0.15
const CHILL_DURATION: float = 4.0
const FREEZE_DURATION: float = 1.5
const SHATTER_RADIUS: float = 3.5
const SHATTER_DAMAGE: int = 65
const BURN_TICK_INTERVAL: float = 0.5

var chill_stacks: int = 0
var _chill_timer: float = 0.0
var freeze_timer: float = 0.0
var stun_timer: float = 0.0
var slow_timer: float = 0.0
var _slow_percent: float = 0.0
var burn_timer: float = 0.0
var _burn_dps: float = 0.0
var _burn_tick_accum: float = 0.0
## Son yakan (ölçüm için, CombatLog). Yanma bitmeden silinmiş olabilir.
var _burn_source: Variant = null
var _knockback_velocity: Vector3 = Vector3.ZERO
var _shattered_this_freeze: bool = false

var _health: Health


func _ready() -> void:
	_health = get_parent().get_node_or_null("Health") as Health
	if _health != null:
		_health.died.connect(_on_owner_died)


## Sunucuda çalışır: aktif durum etkilerinin sürelerini ve yanma hasarını işler.
func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return

	var changed: bool = false

	if _chill_timer > 0.0:
		_chill_timer -= delta
		if _chill_timer <= 0.0 and chill_stacks > 0:
			chill_stacks = 0
			changed = true

	if freeze_timer > 0.0:
		freeze_timer -= delta
		if freeze_timer <= 0.0:
			freeze_timer = 0.0
			_shattered_this_freeze = false
			changed = true

	if stun_timer > 0.0:
		stun_timer -= delta
		if stun_timer <= 0.0:
			stun_timer = 0.0
			changed = true

	if slow_timer > 0.0:
		slow_timer -= delta
		if slow_timer <= 0.0:
			slow_timer = 0.0
			_slow_percent = 0.0
			changed = true

	if burn_timer > 0.0:
		burn_timer -= delta
		_burn_tick_accum += delta
		while _burn_tick_accum >= BURN_TICK_INTERVAL and _health != null and not _health.is_dead():
			_burn_tick_accum -= BURN_TICK_INTERVAL
			var tick_dmg: int = maxi(roundi(_burn_dps * BURN_TICK_INTERVAL), 1)
			var previous: Node = CombatLog.swap_source(_burn_source)
			_health.take_damage(tick_dmg, true, false)
			CombatLog.swap_source(previous)
		if burn_timer <= 0.0:
			burn_timer = 0.0
			_burn_dps = 0.0
			_burn_tick_accum = 0.0
			changed = true

	if _knockback_velocity.length_squared() > 0.01:
		_knockback_velocity = _knockback_velocity.lerp(Vector3.ZERO, minf(1.0, delta * 9.0))
	else:
		_knockback_velocity = Vector3.ZERO

	if changed:
		status_changed.emit()


## Sunucuda çalışır: Ayaz (Chill) yükü ekler; 3 yükte Donma (Freeze) tetikler.
## freeze_mult donma süresini uzatır (yetenek ağacı, issue #84).
func apply_chill(stacks: int = 1, freeze_mult: float = 1.0) -> void:
	if not multiplayer.is_server() or stacks <= 0:
		return
	if is_frozen():
		freeze_timer = maxf(freeze_timer, FREEZE_DURATION * 0.6 * freeze_mult)
		return
	chill_stacks += stacks
	_chill_timer = CHILL_DURATION
	if chill_stacks >= CHILL_STACKS_TO_FREEZE:
		chill_stacks = 0
		_chill_timer = 0.0
		apply_freeze(FREEZE_DURATION * freeze_mult)
	else:
		status_changed.emit()


## Sunucuda çalışır: hedefi doğrudan dondurur.
func apply_freeze(duration: float = FREEZE_DURATION) -> void:
	if not multiplayer.is_server() or duration <= 0.0:
		return
	var was_frozen: bool = is_frozen()
	freeze_timer = maxf(freeze_timer, duration)
	_shattered_this_freeze = false
	if not was_frozen:
		frozen_started.emit()
		status_popup.emit("DONDU!", Color(0.55, 0.92, 1.0))
	status_changed.emit()


## Sunucuda çalışır: donmuş hedefte Parçalanma (Shatter) patlamasını tetikler.
func try_trigger_shatter(bonus_damage: int = 0) -> bool:
	if not multiplayer.is_server() or not is_frozen() or _shattered_this_freeze:
		return false
	_shattered_this_freeze = true
	var owner_3d := get_parent() as Node3D
	if owner_3d != null:
		status_popup.emit("PARÇALANDI!", Color(0.65, 0.96, 1.0))
		shattered.emit(owner_3d.global_position, SHATTER_RADIUS, SHATTER_DAMAGE + bonus_damage)
	return true


## Sunucuda çalışır: hedefi sersemletir.
func apply_stun(duration: float) -> void:
	if not multiplayer.is_server() or duration <= 0.0:
		return
	var was_stunned: bool = is_stunned()
	stun_timer = maxf(stun_timer, duration)
	if not was_stunned:
		status_popup.emit("SERSEM!", Color(1.0, 0.85, 0.25))
	status_changed.emit()


## Sunucuda çalışır: yavaşlatma uygular (0.0 - 0.75).
func apply_slow(percent: float, duration: float) -> void:
	if not multiplayer.is_server() or duration <= 0.0 or percent <= 0.0:
		return
	_slow_percent = maxf(_slow_percent, clampf(percent, 0.0, 0.75))
	slow_timer = maxf(slow_timer, duration)
	status_changed.emit()


## Sunucuda çalışır: zamanla yanma hasarı uygular.
func apply_burn(dps: float, duration: float) -> void:
	if not multiplayer.is_server() or duration <= 0.0 or dps <= 0.0:
		return
	_burn_dps = maxf(_burn_dps, dps)
	burn_timer = maxf(burn_timer, duration)
	_burn_source = CombatLog.source
	status_changed.emit()


## Sunucuda çalışır: hedefi yatay yönde geri iter.
func apply_knockback(direction: Vector3, strength: float) -> void:
	if not multiplayer.is_server() or strength <= 0.0:
		return
	var flat_dir: Vector3 = Vector3(direction.x, 0.0, direction.z)
	if flat_dir.length_squared() < 0.0001:
		return
	_knockback_velocity = flat_dir.normalized() * strength


func is_frozen() -> bool:
	return freeze_timer > 0.0


func is_stunned() -> bool:
	return stun_timer > 0.0


func is_immobilized() -> bool:
	return freeze_timer > 0.0 or stun_timer > 0.0


func is_burning() -> bool:
	return burn_timer > 0.0


func get_knockback_velocity() -> Vector3:
	return _knockback_velocity


## Yavaşlatma ve donma etkilerine göre hareket hızı çarpanı döndürür.
func get_speed_multiplier() -> float:
	if is_immobilized():
		return 0.0
	var total_slow: float = float(chill_stacks) * CHILL_SLOW_PER_STACK
	if slow_timer > 0.0:
		total_slow += _slow_percent
	return clampf(1.0 - total_slow, 0.25, 1.0)


## Görsel geri bildirim için birim renginin harmanlanacağı durum tonu.
func get_visual_tint() -> Color:
	if is_frozen():
		return Color(0.45, 0.9, 1.0)
	if is_stunned():
		return Color(1.0, 0.88, 0.35)
	if is_burning():
		return Color(1.0, 0.5, 0.18)
	if chill_stacks > 0:
		return Color(0.65, 0.85, 1.0)
	if slow_timer > 0.0:
		return Color(0.75, 0.78, 0.95)
	return Color.WHITE


func _on_owner_died() -> void:
	if is_frozen():
		try_trigger_shatter(0)
