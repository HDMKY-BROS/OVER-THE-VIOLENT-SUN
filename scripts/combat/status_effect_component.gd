class_name StatusEffectComponent
extends Node
## Düşmanlara ve birimlere uygulanan durum etkileri:
## Ayaz (Chill), Donma (Freeze), Parçalanma (Shatter), Sersemletme (Stun),
## Yanma (Burn), Yavaşlatma (Slow), Geri İtme (Knockback) ve Av İşareti (Mark, issue #87).
##
## Ağ notu: tüm durum süreleri, yavaşlatma ve hasar yalnızca sunucuda hesaplanır
## (multiplayer.is_server()).

signal status_changed
signal frozen_started
signal shattered(origin: Vector3, radius: float, damage: int)
## Yanan hedef ağır darbeyle patladı (issue #87).
signal burn_blasted(origin: Vector3, radius: float, damage: int)
signal status_popup(text: String, color: Color)
## Donma ya da sersemletme gerçekten başladı (issue #159). Sadece max_control_seconds doluyken yayılır.
signal control_started
## Geri itildi (issue #160).
signal knocked_back

const CHILL_STACKS_TO_FREEZE: int = 3
const CHILL_SLOW_PER_STACK: float = 0.15
const CHILL_DURATION: float = 4.0
const FREEZE_DURATION: float = 1.5
const SHATTER_RADIUS: float = 3.5
const SHATTER_DAMAGE: int = 65
const BURN_TICK_INTERVAL: float = 0.5
const BLAST_RADIUS: float = 3.0
const BLAST_DAMAGE: int = 60

## Görünen etkiler. Enemy.net_status bunları tek sayıda istemciye gönderir.
## HASTED (Şef hızlandırdı), HASTE_AURA (hızlandıran Şef'in kendisi), LEADER (takım lideri) ve
## SHIELD_OPEN (Kalkanlı'nın kalkanı açık, issue #160) burada işlemez, Enemy ekler (issue #147).
enum Flag {
	FROZEN = 1, STUNNED = 2, BURNING = 4, CHILLED = 8, SLOWED = 16, MARKED = 32, HASTED = 64, HASTE_AURA = 128,
	LEADER = 256, SHIELD_OPEN = 512,
}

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
## Son donduran. Etki bitmeden silinmiş olabilir.
var _freeze_source: Variant = null
var mark_timer: float = 0.0
var _mark_bonus: float = 0.0
var _knockback_velocity: Vector3 = Vector3.ZERO
var _shattered_this_freeze: bool = false

# Boss ve Goblin Şefi kuralları (issue #159, #147). max_control_seconds 0 ise hiçbiri çalışmaz (diğer bütün düşmanlar).
enum ControlMode {
	NORMAL,
	OPEN, ## Direnç sayılmaz: büyü her zaman bozulur
	BLOCKED, ## Donma, sersemletme ve itme işlemez
}
## Donma ya da sersemletme en fazla bu kadar sürer. Sürerken gelen yenisi uzatmaz.
var max_control_seconds: float = 0.0
## Etki bitince bu kadar süre yenisi tutmaz.
var control_resist_seconds: float = 0.0
var control_mode: ControlMode = ControlMode.NORMAL
var _resist_timer: float = 0.0
var _has_shown_resist: bool = false
## Şu anki sersemleme boss'un kendi hatası mı (apply_stagger)? Direnci başlatmaz.
var _is_staggered: bool = false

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
	var was_immobilized: bool = is_immobilized()
	_resist_timer = maxf(_resist_timer - delta, 0.0)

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

	if was_immobilized and not is_immobilized():
		_on_control_ended()

	if slow_timer > 0.0:
		slow_timer -= delta
		if slow_timer <= 0.0:
			slow_timer = 0.0
			_slow_percent = 0.0
			changed = true

	if mark_timer > 0.0:
		mark_timer -= delta
		if mark_timer <= 0.0:
			mark_timer = 0.0
			_mark_bonus = 0.0
			changed = true

	if burn_timer > 0.0:
		burn_timer -= delta
		_burn_tick_accum += delta
		while _burn_tick_accum >= BURN_TICK_INTERVAL and _health != null and not _health.is_dead():
			_burn_tick_accum -= BURN_TICK_INTERVAL
			var tick_dmg: int = maxi(roundi(_burn_dps * BURN_TICK_INTERVAL), 1)
			var previous: Node = CombatLog.swap_source(_burn_source)
			var previous_sound: HitSound.Kind = HitSound.swap(HitSound.Kind.TICK)
			var previous_origin: Variant = CombatLog.swap_origin(CombatLog.NO_ORIGIN)
			_health.take_damage(tick_dmg, true, false)
			CombatLog.swap_origin(previous_origin)
			HitSound.swap(previous_sound)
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
		if max_control_seconds <= 0.0:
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


## Boss kuralları: bu donma ya da sersemletme kaç saniye tutar? 0: tutmaz.
func _limit_control(duration: float) -> float:
	if max_control_seconds <= 0.0:
		return duration
	if is_immobilized() or control_mode == ControlMode.BLOCKED:
		return 0.0
	if _resist_timer > 0.0 and control_mode != ControlMode.OPEN:
		if not _has_shown_resist:
			_has_shown_resist = true
			status_popup.emit("DİRENÇLİ", Color(0.8, 0.8, 0.88))
		return 0.0
	return minf(duration, max_control_seconds)


func _on_control_ended() -> void:
	if max_control_seconds > 0.0 and not _is_staggered:
		_resist_timer = control_resist_seconds
		_has_shown_resist = false
	_is_staggered = false


## Sunucuda çalışır: boss'un kendi hatası (boşa giden hücum). Dirençten etkilenmez, direnci başlatmaz.
func apply_stagger(duration: float) -> void:
	if not multiplayer.is_server() or duration <= 0.0:
		return
	_is_staggered = true
	stun_timer = duration
	status_popup.emit("SERSEM!", Color(1.0, 0.85, 0.25))
	status_changed.emit()


## Sunucuda çalışır: donma, sersemletme ve yavaşlatmayı atar (boss'un İnatçı'sı). apply_stagger sürer.
func shake_off_control() -> void:
	if not multiplayer.is_server():
		return
	chill_stacks = 0
	_chill_timer = 0.0
	slow_timer = 0.0
	_slow_percent = 0.0
	if is_immobilized() and not _is_staggered:
		freeze_timer = 0.0
		stun_timer = 0.0
		_shattered_this_freeze = false
		_on_control_ended()
	status_changed.emit()


## Sunucuda çalışır: hedefi doğrudan dondurur.
func apply_freeze(duration: float = FREEZE_DURATION) -> void:
	if not multiplayer.is_server():
		return
	duration = _limit_control(duration)
	if duration <= 0.0:
		return
	var was_frozen: bool = is_frozen()
	freeze_timer = maxf(freeze_timer, duration)
	_freeze_source = CombatLog.source
	_shattered_this_freeze = false
	if not was_frozen:
		frozen_started.emit()
		status_popup.emit("DONDU!", Color(0.55, 0.92, 1.0))
	status_changed.emit()
	if max_control_seconds > 0.0:
		control_started.emit()


## Sunucuda çalışır: donmuş hedefte Parçalanma (Shatter) patlamasını tetikler.
func try_trigger_shatter(bonus_damage: int = 0) -> bool:
	if not multiplayer.is_server() or not is_frozen() or _shattered_this_freeze:
		return false
	_shattered_this_freeze = true
	var owner_3d := get_parent() as Node3D
	if owner_3d != null:
		status_popup.emit("PARÇALANMA!", Color(0.65, 0.96, 1.0))
		CombatLog.report_combo(_freeze_source, "dondurdu", "parçaladı")
		shattered.emit(owner_3d.global_position, SHATTER_RADIUS, SHATTER_DAMAGE + bonus_damage)
	return true


## Sunucuda çalışır: yanan hedefi patlatır, yanma biter (issue #87). power: patlatanın yetenek gücü.
func try_trigger_blast(power: float = 1.0) -> bool:
	if not multiplayer.is_server() or not is_burning():
		return false
	burn_timer = 0.0
	_burn_dps = 0.0
	_burn_tick_accum = 0.0
	status_changed.emit()
	var owner_3d := get_parent() as Node3D
	if owner_3d != null:
		status_popup.emit("PATLAMA!", Color(1.0, 0.55, 0.15))
		CombatLog.report_combo(_burn_source, "yaktı", "patlattı")
		burn_blasted.emit(owner_3d.global_position, BLAST_RADIUS, roundi(BLAST_DAMAGE * power))
	return true


## Sunucuda çalışır: Av İşareti. bonus: bütün partinin bu hedefe ek hasarı, 0.15 = +%15.
func apply_mark(bonus: float, duration: float) -> void:
	if not multiplayer.is_server() or bonus <= 0.0 or duration <= 0.0:
		return
	if mark_timer <= 0.0:
		status_popup.emit("İŞARETLENDİ!", Color(1.0, 0.4, 0.35))
	_mark_bonus = maxf(_mark_bonus, bonus)
	mark_timer = maxf(mark_timer, duration)
	status_changed.emit()


func get_mark_bonus() -> float:
	return _mark_bonus if mark_timer > 0.0 else 0.0


## Parçalanma zincirinde yeni donmayı da ilk donduran kurmuş sayılır.
func get_freeze_source() -> Variant:
	return _freeze_source


## Sunucuda çalışır: hedefi sersemletir.
func apply_stun(duration: float) -> void:
	if not multiplayer.is_server():
		return
	duration = _limit_control(duration)
	if duration <= 0.0:
		return
	var was_stunned: bool = is_stunned()
	stun_timer = maxf(stun_timer, duration)
	if not was_stunned:
		status_popup.emit("SERSEM!", Color(1.0, 0.85, 0.25))
	status_changed.emit()
	if max_control_seconds > 0.0:
		control_started.emit()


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
	if not multiplayer.is_server() or strength <= 0.0 or control_mode == ControlMode.BLOCKED:
		return
	var flat_dir: Vector3 = Vector3(direction.x, 0.0, direction.z)
	if flat_dir.length_squared() < 0.0001:
		return
	_knockback_velocity = flat_dir.normalized() * strength
	knocked_back.emit()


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


## Sunucuda: şu an görünen etkiler (Flag toplamı).
func get_flags() -> int:
	var flags: int = 0
	if is_frozen():
		flags |= Flag.FROZEN
	if is_stunned():
		flags |= Flag.STUNNED
	if is_burning():
		flags |= Flag.BURNING
	if chill_stacks > 0:
		flags |= Flag.CHILLED
	if slow_timer > 0.0:
		flags |= Flag.SLOWED
	if mark_timer > 0.0:
		flags |= Flag.MARKED
	return flags


## Görsel geri bildirim için birim renginin harmanlanacağı durum tonu.
static func get_tint(flags: int) -> Color:
	if flags & Flag.FROZEN:
		return Color(0.45, 0.9, 1.0)
	if flags & Flag.STUNNED:
		return Color(1.0, 0.88, 0.35)
	if flags & Flag.BURNING:
		return Color(1.0, 0.5, 0.18)
	if flags & Flag.CHILLED:
		return Color(0.65, 0.85, 1.0)
	if flags & Flag.SLOWED:
		return Color(0.75, 0.78, 0.95)
	return Color.WHITE


func _on_owner_died() -> void:
	if is_frozen():
		try_trigger_shatter(0)
