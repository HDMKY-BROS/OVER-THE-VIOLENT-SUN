class_name PoisonerBehavior
extends KeepDistanceBehavior
## Zehirci (issue #160): uzakta durup ateş eder, arada hedefin olduğu yere yeşil daire koyar. Daire dolunca
## içindekiler zehirlenir. Yürüyerek ya da kaçınarak çıkan etkilenmez; normal vuruşu zehirlemez.
## Sayılar PoisonerTuning'dedir. Sersemletilir ya da dondurulursa daire iptal olur.
##
## Ağ notu: sadece sunucuda çalışır. İstemci daireyi Enemy.add_telegraph ile, zehri HeroStatusEffects ile görür.

const COLOR_BROKEN := Color(1.0, 0.82, 0.25)

## Son dairenin başladığı fizik karesi, bütün Zehirci'ler için ortak.
static var _last_cast_frame: int = -1000000

var _tuning: PoisonerTuning = PoisonerTuning.get_tuning()
## Sıradaki daireye kalan süre. Hedef ilk kez yaklaşınca işlemeye başlar.
var _cast_timer: float = 0.0
var _has_engaged: bool = false
## Dolmakta olan işaret. Yoksa null.
var _telegraph: Telegraph


func setup(enemy: Enemy) -> void:
	super(enemy)
	_cast_timer = _tuning.first_delay
	_enemy.status.status_changed.connect(_on_status_changed)


func removed() -> void:
	_enemy.status.status_changed.disconnect(_on_status_changed)
	if _is_casting():
		_enemy.clear_telegraphs()
		_end_cast()
	super()


func can_attack(target: Node3D) -> bool:
	return not _is_casting() and super(target)


func get_speed_multiplier() -> float:
	return 0.0 if _is_casting() else super()


func tick(delta: float) -> void:
	super(delta)
	var target := _enemy._target as Player  # İşaret sadece oyunculara vurur.
	var is_near: bool = target != null \
			and _flat_offset(_enemy.global_position, target.global_position).length() <= _tuning.cast_range
	_has_engaged = _has_engaged or is_near
	if _has_engaged:
		_cast_timer -= delta
	if is_near and _cast_timer <= 0.0 and not _is_casting() and _is_party_gap_over():
		_start_cast(target)


func _is_casting() -> bool:
	return _telegraph != null


func _is_party_gap_over() -> bool:
	var seconds: float = float(Engine.get_physics_frames() - _last_cast_frame) / float(Engine.physics_ticks_per_second)
	return seconds >= _tuning.party_gap


func _start_cast(target: Player) -> void:
	_cast_timer = _tuning.interval
	_telegraph = _enemy.add_telegraph(Telegraph.Shape.CIRCLE, target.global_position, Vector3.FORWARD,
		Vector2.ONE * _tuning.diameter, _tuning.fill_seconds, _tuning.health_fraction)
	if _telegraph == null:
		return
	_telegraph.save_dc = 0  # Ref zarı yok, zehrin kendi Fort zarı var.
	_last_cast_frame = Engine.get_physics_frames()
	_telegraph.struck.connect(_on_struck)
	# Beklerken kalabalık onu yerinden itmesin.
	_enemy._nav_agent.avoidance_priority = 1.0
	if _enemy._rig != null:
		_enemy._rig.trigger_cast_anim()


## hit_players: gerçekten vurulanlar. Kaçınma taklasındaki aralarında yoktur.
func _on_struck(hit_players: Array[Player]) -> void:
	for player: Player in hit_players:
		HeroStatusEffects.try_apply(player, HeroStatusEffects.Kind.POISON, false, _enemy._get_save_dc(),
			[_enemy.archetype_id, _enemy.get_instance_id()])
	_end_cast()


func _end_cast() -> void:
	_telegraph = null
	_enemy._nav_agent.avoidance_priority = AVOIDANCE_PRIORITY


## Yanma, yavaşlatma ve işaret de bu sinyali yayar: sadece donma ve sersemletme daireyi keser.
func _on_status_changed() -> void:
	if not _is_casting() or not _enemy.status.is_immobilized():
		return
	_enemy.clear_telegraphs()
	_end_cast()
	VfxHelper.spawn_floating_text(_enemy.get_parent(), _enemy.global_position + Vector3.UP * 1.6,
		"SALDIRISI KESİLDİ!", COLOR_BROKEN, true)
