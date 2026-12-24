class_name VaelorBehavior
extends EnemyBehavior
## Kara Şövalye Vaelor'un dövüşü (issue #159): zayıf sırt, hücum, kara halka, kesilebilen büyü ve ikinci aşama.
## Bütün sayılar BossProfile'dadır. HordeDirector, boss_profiles'ta dosyası olan tipe takar.
##
## Aynı anda tek özel saldırı yapar, arada nefes payı vardır. Hedefini tehdit sistemiyle seçer, meydan okuma işlemez.
## Feat'leri: Ağır Darbe statlardadır (BossProfile.feats), Yarma attacked()'te, İnatçı _start_phase_two()'da,
## Kararlı Hücum _end_charge()'dadır. Kahramanların aynı adlı feat'lerini değiştirmez.
##
## Süreler Enemy._physics_process'te işler: durdurma menüsünde ve boss donukken durur.
##
## Ağ notu: sadece sunucuda çalışır. İstemci işaretleri Enemy.add_telegraph ile, sırt göstergesini, büyü
## çubuğunu ve sersemlemeyi Enemy.net_boss ile görür (BossVisual).

## Büyü bitti ya da bozuldu.
signal cast_ended(was_broken: bool)

enum Facing { FRONT, FLANK, BACK }
enum State { READY, RING, CHARGE, DASH, CAST, STAGGER }

## Hücum yolu bu aralıkla yoklanır; yürünebilir yerden bu kadar sapınca çizgi orada biter.
const PATH_STEP: float = 0.5
const PATH_TOLERANCE: float = 0.3
## Vuruş animasyonu işaret dolmadan bu kadar önce başlar.
const ANIM_LEAD: float = 0.35
const CAST_ANIM_INTERVAL: float = 1.0
## "SIRTTAN!" yazısı en fazla bu aralıkla çıkar.
const BACK_TEXT_INTERVAL_MSEC: int = 900
const COLOR_DARK := Color(0.92, 0.18, 0.34)
const COLOR_WEAK := Color(1.0, 0.82, 0.25)
const COLOR_HEAL := Color(0.45, 0.95, 0.5)

var profile: BossProfile

var _state: State = State.READY
## Şu anki adımın kalan süresi (işaret, geçiş ya da büyü).
var _state_timer: float = 0.0
var _special_timer: float = 0.0
var _cast_cooldown: float = 0.0
var _heals_done: int = 0
var _is_phase_two: bool = false
var _last_was_charge: bool = false
## Kararlı Hücum: serinin kaçıncı hücumu.
var _charge_index: int = 0
var _charge_missed: bool = false
var _dash_from: Vector3
var _dash_to: Vector3
var _locked_direction: Vector3 = Vector3.FORWARD
var _anim_timer: float = 0.0
var _last_back_text: int = -BACK_TEXT_INTERVAL_MSEC


func _init(boss_profile: BossProfile) -> void:
	profile = boss_profile


func setup(enemy: Enemy) -> void:
	super(enemy)
	_enemy._nav_agent.avoidance_priority = 1.0
	_enemy.status.max_control_seconds = profile.max_control_seconds
	_enemy.status.control_resist_seconds = profile.control_resist_seconds
	_enemy.status.control_started.connect(_on_control_started)
	_special_timer = profile.special_interval
	_set_state(State.READY)


func removed() -> void:
	super()
	_enemy.clear_telegraphs()
	_enemy.status.control_started.disconnect(_on_control_started)
	_enemy.status.max_control_seconds = 0.0
	_enemy.status.control_mode = StatusEffectComponent.ControlMode.NORMAL
	_enemy.net_boss = Vector4.ZERO


# --- Enemy'nin sorduğu kararlar ---

func can_be_taunted() -> bool:
	return false


func replaces_specials() -> bool:
	return true


func controls_facing() -> bool:
	return true


## Vuruş için hedefin önde olması gerekir: arkasına geçen oyuncuya önce dönmelidir.
func can_attack(target: Node3D) -> bool:
	return _state == State.READY and _angle_to(target.global_position) <= profile.attack_arc_degrees * 0.5


func get_speed_multiplier() -> float:
	if _state != State.READY:
		return 0.0
	return profile.phase_two_move_speed if _is_phase_two else 1.0


## Ayarlar yeniden uygulandı (F2, bot eklendi): saldırı hızı 1. aşamaya döndü.
func retuned() -> void:
	if _is_phase_two:
		_enemy._attack.attack_speed *= profile.phase_two_attack_speed


## Vuran kahramanın o anki yerine göre hasar çarpanı.
func get_damage_taken_multiplier(attacker: Node3D) -> float:
	if _state == State.STAGGER:
		return profile.stagger_damage
	match get_side(attacker.global_position):
		Facing.FRONT:
			return profile.front_damage
		Facing.BACK:
			_show_back_text()
			return profile.back_damage
	return 1.0


func get_side(point: Vector3) -> Facing:
	var angle: float = _angle_to(point)
	if angle <= profile.front_degrees * 0.5:
		return Facing.FRONT
	return Facing.BACK if angle >= 180.0 - profile.back_degrees * 0.5 else Facing.FLANK


func is_casting() -> bool:
	return _state == State.CAST


func is_staggered() -> bool:
	return _state == State.STAGGER


## Yarma (boss hali): isabet eden normal vuruş yandaki ikinci kişiye de değer.
func attacked() -> void:
	if _enemy._attack.last_attack_hit and _enemy._target is Player:
		FeatEffects.boss_cleave(_enemy, _enemy._target as Player, profile.cleave_radius, profile.cleave_damage)


func damaged() -> void:
	var health: Health = _enemy.health
	if not _is_phase_two and not health.is_dead() \
			and float(health.current_health) <= float(health.max_health) * profile.phase_two_health:
		_start_phase_two()


# --- Akış ---

func tick(delta: float) -> void:
	_cast_cooldown -= delta
	match _state:
		State.READY:
			_tick_ready(delta)
		State.RING, State.CHARGE:
			# Hasarı işaretin kendisi verir (Telegraph.struck). Boss sadece kilitlenen yöne döner.
			_turn_to(_locked_direction, delta)
			_state_timer -= delta
			if _state_timer <= ANIM_LEAD and _anim_timer >= 0.0:
				_anim_timer = -1.0
				_play_anim(_state == State.RING)
		State.DASH:
			_tick_dash(delta)
		State.CAST:
			_tick_cast(delta)
		State.STAGGER:
			# Sersemken tick çağrılmaz; çağrıldıysa sersemleme bitti.
			_end_special()


func _tick_ready(delta: float) -> void:
	var target: Node3D = _enemy._target
	if target == null:
		return
	_turn_to(_flat_offset(_enemy.global_position, target.global_position), delta)
	_special_timer -= delta
	if _special_timer <= 0.0:
		_start_special(target)


func _start_special(target: Node3D) -> void:
	var health: Health = _enemy.health
	if _heals_done < profile.max_heals and _cast_cooldown <= 0.0 \
			and float(health.current_health) <= float(health.max_health) * profile.cast_below_health:
		_start_cast()
		return
	var distance: float = _flat_offset(_enemy.global_position, target.global_position).length()
	if distance > profile.charge_length:
		return  # Yaklaşana kadar yürür.
	var is_near: bool = distance <= profile.ring_radius
	if is_near and _last_was_charge:
		_start_ring()
		return
	_charge_index = 0
	if not _start_charge(target) and is_near:
		_start_ring()  # Önü duvar, hücuma yer yok.


## Özel saldırı bitti ya da iptal oldu: nefes payı başlar.
func _end_special() -> void:
	_special_timer = profile.phase_two_special_interval if _is_phase_two else profile.special_interval
	_enemy.status.control_mode = StatusEffectComponent.ControlMode.NORMAL
	_set_state(State.READY)


func _start_ring() -> void:
	_last_was_charge = false
	_locked_direction = -_enemy.global_basis.z
	_set_state(State.RING, profile.ring_fill_seconds)
	_enemy.add_telegraph(Telegraph.Shape.CIRCLE, _enemy.global_position, _locked_direction, Vector2.ONE * profile.ring_radius * 2.0,
		profile.ring_fill_seconds, profile.telegraph_health_fraction).struck.connect(_on_ring_struck)


func _on_ring_struck(_hit_players: Array[Player]) -> void:
	VfxHelper.spawn_ring(_enemy.get_parent(), _enemy.global_position, profile.ring_radius, COLOR_DARK, 0.35)
	_end_special()


## Hücum çizgisi. Yön burada kilitlenir, sonradan dönmez. Yer yoksa false.
func _start_charge(target: Node3D) -> bool:
	var origin: Vector3 = _enemy.global_position
	var direction: Vector3 = _flat_offset(origin, target.global_position).normalized()
	if direction == Vector3.ZERO:
		direction = -_enemy.global_basis.z
	var end: Vector3 = _find_charge_end(origin, direction)
	var length: float = _flat_offset(origin, end).length()
	if length < profile.min_charge_length:
		return false
	_last_was_charge = true
	_locked_direction = direction
	_dash_to = end
	var seconds: float = profile.charge_fill_seconds if _charge_index == 0 else profile.repeat_charge_fill_seconds
	_set_state(State.CHARGE, seconds)
	_enemy.add_telegraph(Telegraph.Shape.LINE, origin, direction, Vector2(profile.charge_width, length),
		seconds, profile.telegraph_health_fraction).struck.connect(_on_charge_struck)
	return true


## Çizgi doldu ve vurdu: boss hattı hızla geçer. Bu kısa sürede durdurulamaz.
func _on_charge_struck(hit_players: Array[Player]) -> void:
	_charge_missed = hit_players.is_empty()
	_dash_from = _enemy.global_position
	_enemy.rotation.y = atan2(-_locked_direction.x, -_locked_direction.z)
	_enemy.status.control_mode = StatusEffectComponent.ControlMode.BLOCKED
	_set_state(State.DASH, profile.charge_dash_seconds)
	VfxHelper.spawn_beam(_enemy.get_parent(), _dash_from, _dash_to, profile.charge_width * 0.5, COLOR_DARK, 0.3)


func _tick_dash(delta: float) -> void:
	_state_timer -= delta
	var ratio: float = 1.0 - maxf(_state_timer, 0.0) / profile.charge_dash_seconds
	_enemy.global_position = HordeSpawner.get_ground_point(_get_nav_map(), _dash_from.lerp(_dash_to, ratio))
	if _state_timer <= 0.0:
		_end_charge()


## Kararlı Hücum: ikinci aşamada hücumlar peş peşe gelir, sadece sonuncusu boşa giderse sersemler.
func _end_charge() -> void:
	_enemy.status.control_mode = StatusEffectComponent.ControlMode.NORMAL
	_charge_index += 1
	if _is_phase_two and _charge_index < profile.phase_two_charges and _enemy._target != null and _start_charge(_enemy._target):
		return
	if not _charge_missed:
		_end_special()
		return
	_set_state(State.STAGGER, profile.stagger_seconds)
	_enemy.status.apply_stagger(profile.stagger_seconds)


## Çizginin duvara, boşluğa ya da harita kenarına gelmeden bittiği yer.
func _find_charge_end(origin: Vector3, direction: Vector3) -> Vector3:
	var nav_map: RID = _get_nav_map()
	var end: Vector3 = origin
	for i: int in range(1, floori(profile.charge_length / PATH_STEP) + 1):
		var wanted: Vector3 = origin + direction * PATH_STEP * float(i)
		wanted.y = end.y
		var point: Vector3 = HordeSpawner.get_ground_point(nav_map, wanted)
		if _flat_offset(wanted, point).length() > PATH_TOLERANCE:
			break
		end = Vector3(wanted.x, point.y, wanted.z)
	return end


func _start_cast() -> void:
	_cast_cooldown = profile.cast_interval
	_anim_timer = 0.0
	_enemy.status.control_mode = StatusEffectComponent.ControlMode.OPEN
	_set_state(State.CAST, profile.cast_seconds)
	_show_text("KARA ŞİFA! Sersemlet ya da dondur", COLOR_HEAL)


func _tick_cast(delta: float) -> void:
	_anim_timer -= delta
	if _anim_timer <= 0.0:
		_anim_timer = CAST_ANIM_INTERVAL
		_play_anim(true)
	_state_timer -= delta
	if _state_timer > 0.0:
		return
	_heals_done += 1
	var gained: int = _enemy.health.heal(roundi(float(_enemy.health.max_health) * profile.heal_fraction))
	_show_text("+%d" % gained, COLOR_HEAL)
	_end_special()
	cast_ended.emit(false)


## Donma ya da sersemletme tuttu: işaret iptal olur (hasar yok), büyü bozulur. İkisi de yapılmış sayılır.
func _on_control_started() -> void:
	match _state:
		State.RING, State.CHARGE:
			_enemy.clear_telegraphs()
			_show_text("SALDIRISI KESİLDİ!", COLOR_WEAK)
			_end_special()
		State.CAST:
			_show_text("BÜYÜ BOZULDU!", COLOR_WEAK)
			CombatLog.report_event("%s, Vaelor'un büyüsünü bozdu" % CombatLog.get_actor_name(CombatLog.source))
			_end_special()
			cast_ended.emit(true)


## Bir kez olur: can sonra yeniden yükselip inse de tekrarlanmaz.
func _start_phase_two() -> void:
	_is_phase_two = true
	_enemy._attack.attack_speed *= profile.phase_two_attack_speed
	_special_timer = minf(_special_timer, profile.phase_two_special_interval)
	_enemy.status.shake_off_control()  # İnatçı (boss hali).
	VfxHelper.spawn_ring(_enemy.get_parent(), _enemy.global_position, 6.5, COLOR_DARK, 0.6)
	_show_text("KARANLIK YEMİN!", COLOR_DARK)


# --- Yardımcılar ---

func _set_state(state: State, seconds: float = 0.0) -> void:
	_state = state
	_state_timer = seconds
	if state == State.RING or state == State.CHARGE:
		_anim_timer = 0.0
	var visual: BossVisual.Mode = BossVisual.Mode.NORMAL
	if state == State.CAST:
		visual = BossVisual.Mode.CASTING
	elif state == State.STAGGER:
		visual = BossVisual.Mode.STAGGERED
	_enemy.net_boss = Vector4(float(visual), seconds if visual != BossVisual.Mode.NORMAL else 0.0,
		profile.front_degrees, profile.back_degrees)


func _turn_to(direction: Vector3, delta: float) -> void:
	if direction.length_squared() < 0.0001:
		return
	_enemy.rotation.y = rotate_toward(_enemy.rotation.y, atan2(-direction.x, -direction.z), deg_to_rad(profile.turn_degrees) * delta)


## Baktığı yön ile nokta arasındaki açı, 0 - 180 derece.
func _angle_to(point: Vector3) -> float:
	var offset: Vector3 = _flat_offset(_enemy.global_position, point)
	if offset.length_squared() < 0.0001:
		return 0.0
	return rad_to_deg(_flat_offset(Vector3.ZERO, -_enemy.global_basis.z).angle_to(offset))


func _play_anim(is_spin: bool) -> void:
	if _enemy._rig == null:
		return
	if is_spin:
		_enemy._rig.trigger_cast_anim()
	else:
		_enemy._rig.trigger_attack_anim()


func _show_text(text: String, color: Color) -> void:
	VfxHelper.spawn_floating_text(_enemy.get_parent(), _enemy.global_position + Vector3.UP * 1.6, text, color, true)


func _show_back_text() -> void:
	var now: int = Time.get_ticks_msec()
	if now - _last_back_text >= BACK_TEXT_INTERVAL_MSEC:
		_last_back_text = now
		_show_text("SIRTTAN!", COLOR_WEAK)


func _get_nav_map() -> RID:
	return _enemy.get_world_3d().navigation_map
