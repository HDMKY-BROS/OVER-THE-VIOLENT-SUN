class_name ChiefBehavior
extends EnemyBehavior
## Goblin Şefi 2 ve 3 (issue #147): Koşucu gibi dövüşür, çevresindeki goblinleri hızlandırır. Şef 3 ayrıca hedefin
## olduğu yere daire işareti koyup vurur. Sayılar ChiefTuning'dedir. Şef 1 düz Koşucu'dur, bunu kullanmaz.
##
## Hızlandırma kısa sürelidir ve sürekli yenilenir (Enemy.apply_haste). Şef ölünce, uzaklaşınca, donunca ya da
## sersemleyince yenilenmez ve kendiliğinden biter.
## Birden çok Şef 3 varsa daireleri arasında ChiefTuning.slam_party_gap kadar boşluk olur.
##
## Ağ notu: sadece sunucuda çalışır. İstemci işareti Enemy.add_telegraph ile, halkayı ve hız simgesini
## Enemy.net_status ile görür.

const HASTE_INTERVAL: float = 0.2
## HASTE_INTERVAL'dan biraz uzun: arada kesilmesin, bitince de hemen kalksın.
const HASTE_SECONDS: float = 0.3
## Vuruş animasyonu daire dolmadan bu kadar önce başlar.
const ANIM_LEAD: float = 0.35
const COLOR_BROKEN := Color(1.0, 0.82, 0.25)

## Son dairenin başladığı fizik karesi, bütün Şef'ler için ortak.
static var _last_slam_frame: int = -1000000

var _tuning: ChiefTuning = ChiefTuning.get_tuning()
var _can_slam: bool
var _haste_timer: float = 0.0
## Sıradaki daireye kalan süre. Hedef ilk kez yaklaşınca işlemeye başlar.
var _slam_timer: float = 0.0
var _has_engaged: bool = false
## Dolmakta olan işaret. Yoksa null.
var _telegraph: Telegraph
var _has_swung: bool = false


func _init(can_slam: bool) -> void:
	_can_slam = can_slam


func setup(enemy: Enemy) -> void:
	super(enemy)
	_slam_timer = _tuning.slam_first_delay
	_enemy.status.status_changed.connect(_on_status_changed)


func removed() -> void:
	_enemy.status.status_changed.disconnect(_on_status_changed)
	if _is_slamming():
		_enemy.clear_telegraphs()
		_end_slam()
	super()


# --- Enemy'nin sorduğu kararlar ---

func can_attack(target: Node3D) -> bool:
	return not _is_slamming() and super(target)


func get_speed_multiplier() -> float:
	return 0.0 if _is_slamming() else super()


# --- Hızlandırma ---

func has_haste_aura() -> bool:
	return not _enemy.status.is_immobilized()


## Enemy her fizik karesinde çağırır. tick'ten farkı: Şef itilirken de çalışır, hız o sırada kesilmez.
func tick_haste(delta: float) -> void:
	_haste_timer -= delta
	if _haste_timer > 0.0:
		return
	_haste_timer = HASTE_INTERVAL
	if not has_haste_aura():
		return
	for node: Node in _enemy.get_tree().get_nodes_in_group(&"enemies"):
		var other := node as Enemy
		if other == null or other == _enemy or other.is_chief or other.health.is_dead():
			continue
		# Tarafa bakılmaz: taraf savaşı kapalıyken herkes güneş yaratığıdır (HordeDirector).
		if GoblinVoice.is_goblin(other.archetype_id) \
				and _flat_offset(_enemy.global_position, other.global_position).length() <= _tuning.haste_radius:
			other.apply_haste(1.0 + _tuning.haste_bonus, HASTE_SECONDS)


# --- Yere daire ---

func tick(delta: float) -> void:
	if not _can_slam:
		return
	var target := _enemy._target as Player  # İşaret sadece oyunculara vurur.
	var is_near: bool = target != null \
			and _flat_offset(_enemy.global_position, target.global_position).length() <= _tuning.slam_range
	_has_engaged = _has_engaged or is_near
	if _has_engaged:
		_slam_timer -= delta
	if _is_slamming():
		if not _has_swung and _telegraph.get_seconds_left() <= ANIM_LEAD:
			_has_swung = true
			if _enemy._rig != null:
				_enemy._rig.trigger_attack_anim()
	elif is_near and _slam_timer <= 0.0 and _is_party_gap_over():
		_start_slam(target)


func _is_slamming() -> bool:
	return _telegraph != null


func _is_party_gap_over() -> bool:
	var seconds: float = float(Engine.get_physics_frames() - _last_slam_frame) / float(Engine.physics_ticks_per_second)
	return seconds >= _tuning.slam_party_gap


func _start_slam(target: Player) -> void:
	_slam_timer = _tuning.slam_interval
	_telegraph = _enemy.add_telegraph(Telegraph.Shape.CIRCLE, target.global_position, Vector3.FORWARD,
		Vector2.ONE * _tuning.slam_diameter, _tuning.slam_fill_seconds, _tuning.slam_health_fraction)
	if _telegraph == null:
		return
	_last_slam_frame = Engine.get_physics_frames()
	_telegraph.struck.connect(func(_hit_players: Array[Player]) -> void: _end_slam())
	_has_swung = false
	# Beklerken kalabalık onu yerinden itmesin.
	_enemy._nav_agent.avoidance_priority = 1.0
	if _enemy._rig != null:
		_enemy._rig.trigger_cast_anim()


func _end_slam() -> void:
	_telegraph = null
	_enemy._nav_agent.avoidance_priority = AVOIDANCE_PRIORITY


## Yanma, yavaşlatma ve işaret de bu sinyali yayar: sadece donma ve sersemletme saldırıyı keser.
func _on_status_changed() -> void:
	if not _is_slamming() or not _enemy.status.is_immobilized():
		return
	_enemy.clear_telegraphs()
	_end_slam()
	VfxHelper.spawn_floating_text(_enemy.get_parent(), _enemy.global_position + Vector3.UP * 1.6,
		"SALDIRISI KESİLDİ!", COLOR_BROKEN, true)
