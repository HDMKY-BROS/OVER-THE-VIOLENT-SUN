class_name HealerBehavior
extends KeepDistanceBehavior
## İyileştirici (issue #160): geride durur, arada yakınındaki en yaralı goblini görünür bir ışınla iyileştirir. Can,
## ışın bitince gelir: sersemletme, dondurma, geri itme ya da ölüm ışını keserse hiç gelmez. Kendini, başka
## İyileştirici'yi ve boss'ları iyileştirmez. Sayılar HealerTuning'dedir.
##
## Ağ notu: sadece sunucuda çalışır. İstemci ışını Enemy.show_heal_beam ile görür.

const COLOR := Color(1.0, 0.92, 0.6)
const COLOR_BROKEN := Color(1.0, 0.82, 0.25)
const ANIM_INTERVAL: float = 1.0

var _tuning: HealerTuning = HealerTuning.get_tuning()
var _heal_timer: float = 0.0
## Işının kalan süresi ve ucundaki goblin. Hedef ışın sürerken ölmüş olabilir.
var _beam_left: float = 0.0
var _patient: Variant = null
var _anim_timer: float = 0.0


func setup(enemy: Enemy) -> void:
	super(enemy)
	_enemy.status.status_changed.connect(_on_status_changed)
	_enemy.status.knocked_back.connect(_interrupt)


func removed() -> void:
	_enemy.status.status_changed.disconnect(_on_status_changed)
	_enemy.status.knocked_back.disconnect(_interrupt)
	if is_casting():
		_end_beam()
	super()


func is_casting() -> bool:
	return _beam_left > 0.0


func can_attack(target: Node3D) -> bool:
	return not is_casting() and super(target)


func get_speed_multiplier() -> float:
	return 0.0 if is_casting() else super()


func tick(delta: float) -> void:
	super(delta)
	_heal_timer = maxf(_heal_timer - delta, 0.0)
	if is_casting():
		_tick_beam(delta)
	elif _heal_timer <= 0.0:
		var patient: Enemy = _find_patient()
		if patient != null:
			_start_beam(patient)


## Takım dağılırken ışını sürdürmez.
func tick_order(delta: float) -> void:
	if is_casting():
		_end_beam()
	super(delta)


## Menzildeki en yaralı goblin. Başka İyileştirici'nin iyileştirdiği seçilmez.
func _find_patient() -> Enemy:
	var best: Enemy = null
	var best_ratio: float = _tuning.heal_below
	var taken: Array = []
	var candidates: Array[Enemy] = []
	for node: Node in _enemy.get_tree().get_nodes_in_group(&"enemies"):
		var other := node as Enemy
		if other == null or other == _enemy:
			continue
		var healer := other.behavior as HealerBehavior
		if healer != null:
			if healer.is_casting():
				taken.append(healer._patient)
		elif _can_heal(other, _tuning.heal_range):
			candidates.append(other)
	for other: Enemy in candidates:
		var ratio: float = float(other.health.current_health) / float(other.health.max_health)
		if ratio < best_ratio and other not in taken:
			best_ratio = ratio
			best = other
	return best


func _can_heal(other: Enemy, reach: float) -> bool:
	return not other.is_queued_for_deletion() and not other.health.is_dead() and not other.net_hidden \
			and not other.is_boss and not other.is_miniboss and not (other is TrainingDummy) \
			and not Faction.is_hostile(_enemy.faction, other.faction) \
			and _flat_offset(_enemy.global_position, other.global_position).length() <= reach


func _start_beam(patient: Enemy) -> void:
	_heal_timer = _tuning.interval
	_beam_left = _tuning.beam_seconds
	_patient = patient
	_anim_timer = 0.0
	# Beklerken kalabalık onu yerinden itmesin.
	_enemy._nav_agent.avoidance_priority = 1.0
	_enemy.show_heal_beam(patient, _tuning.beam_seconds)


func _tick_beam(delta: float) -> void:
	if not is_instance_valid(_patient) or not _can_heal(_patient, _tuning.break_range):
		_end_beam()
		return
	var patient: Enemy = _patient
	_enemy._face(patient.global_position - _enemy.global_position, delta)
	_anim_timer -= delta
	if _anim_timer <= 0.0 and _enemy._rig != null:
		_anim_timer = ANIM_INTERVAL
		_enemy._rig.trigger_cast_anim()
	_beam_left -= delta
	if _beam_left > 0.0:
		return
	var amount: float = float(patient.health.max_health) * _tuning.heal_fraction
	if patient.is_chief:
		amount *= _tuning.chief_multiplier
	var gained: int = patient.health.heal(roundi(amount))
	VfxHelper.spawn_floating_text(patient.get_parent(), patient.global_position + Vector3.UP * 0.8, "+%d" % gained, COLOR, true)
	_end_beam()


func _end_beam() -> void:
	_beam_left = 0.0
	_patient = null
	_enemy._nav_agent.avoidance_priority = AVOIDANCE_PRIORITY
	_enemy.clear_heal_beam()


## Yanma, yavaşlatma ve işaret de bu sinyali yayar: sadece donma ve sersemletme ışını keser.
func _on_status_changed() -> void:
	if _enemy.status.is_immobilized():
		_interrupt()


func _interrupt() -> void:
	if not is_casting():
		return
	_end_beam()
	VfxHelper.spawn_floating_text(_enemy.get_parent(), _enemy.global_position + Vector3.UP * 1.6,
		"İYİLEŞTİRME KESİLDİ!", COLOR_BROKEN, true)
