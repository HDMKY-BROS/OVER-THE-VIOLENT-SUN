class_name PoisonerBehavior
extends KeepDistanceBehavior
## Zehirci (issue #160): uzakta durup ateş eder, arada hedefin olduğu yere yeşil daire koyar. Daire dolunca
## içindekiler zehirlenir, yerde zehirli birikinti kalır (PoisonPuddle, issue #189). Yürüyerek ya da kaçınarak çıkan etkilenmez; normal vuruşu zehirlemez.
## Sayılar PoisonerTuning'dedir. Sersemletilir ya da dondurulursa daire iptal olur, ölürse olmaz.
##
## Ağ notu: sadece sunucuda çalışır. İstemci daireyi Enemy.add_telegraph ile, zehri HeroStatusEffects ile görür.

## Çıkış yolu ararken bakılan yön sayısı ve dairenin kenarından öteye pay (m).
const ESCAPE_DIRECTIONS: int = 16
const ESCAPE_MARGIN: float = 0.6
## Çıkış yolu yoksa bu kadar sonra yeniden bakar (sn).
const ESCAPE_RETRY: float = 0.5
const COLOR_BROKEN := Color(1.0, 0.82, 0.25)

var _tuning: PoisonerTuning = PoisonerTuning.get_tuning()
## Sıradaki daireye kalan süre. Hedef ilk kez yaklaşınca işlemeye başlar.
var _cast_timer: float = 0.0
var _has_engaged: bool = false
## Dolmakta olan işaret. Yoksa null.
var _telegraph: Telegraph
## Daire konurken saklanır: Zehirci patlamadan önce ölebilir.
var _map: Node
var _save_dc: int = 0
var _source: Array = []


func setup(enemy: Enemy) -> void:
	super(enemy)
	_cast_timer = _tuning.first_delay
	_enemy.status.status_changed.connect(_on_status_changed)


func removed() -> void:
	_enemy.status.status_changed.disconnect(_on_status_changed)
	if is_casting():
		_enemy.clear_telegraphs()
		_end_cast()
	super()


func died() -> void:
	if not is_casting() or not _tuning.outlives_caster:
		return
	_telegraph.set_meta(&"caster", self)  # Düşman silinince bu profil de silinmesin, patlamayı o işler.
	_enemy.release_telegraphs()


func can_attack(target: Node3D) -> bool:
	return not is_casting() and super(target)


func get_speed_multiplier() -> float:
	return 0.0 if is_casting() else super()


func tick(delta: float) -> void:
	super(delta)
	var target := _enemy._target as Player  # İşaret sadece oyunculara vurur.
	var is_near: bool = target != null \
			and _flat_offset(_enemy.global_position, target.global_position).length() <= _tuning.cast_range
	_has_engaged = _has_engaged or is_near
	if _has_engaged:
		_cast_timer -= delta
	if is_near and _cast_timer <= 0.0 and not is_casting() and PartySignals.get_seconds_since_signal() >= _tuning.party_gap:
		var circle_target: Player = _pick_circle_target(target)
		if _tuning.puddle_seconds > 0.0 and not _has_escapes(circle_target.global_position):
			_cast_timer = ESCAPE_RETRY
		else:
			_start_cast(circle_target)


func is_casting() -> bool:
	return _telegraph != null


## Daire bu kahramanın olduğu yere gelir.
func _pick_circle_target(target: Player) -> Player:
	return target


## Buraya konacak daireden yürüyerek yeterince yöne çıkılır mı: yol düz, yürünebilir ve başka tehlikeye girmiyor.
## Sadece daire konacağı an bakılır, yeterli yön bulununca durur.
func _has_escapes(center: Vector3) -> bool:
	var nav_map: RID = _enemy.get_world_3d().navigation_map
	var puddles: Array[PoisonPuddle] = PoisonPuddle.get_active(_enemy.get_tree())
	var marks: Array[Node] = _enemy.get_tree().get_nodes_in_group(Telegraph.GROUP).filter(func(node: Node) -> bool:
		return not (node as Telegraph).has_struck())
	var reach: float = _tuning.diameter * 0.5 + ESCAPE_MARGIN
	var count: int = 0
	for i: int in ESCAPE_DIRECTIONS:
		var direction: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, TAU * float(i) / float(ESCAPE_DIRECTIONS))
		if _is_escape(center, direction * reach, nav_map, puddles, marks):
			count += 1
		if count >= _tuning.min_escapes:
			return true
	return false


func _is_escape(center: Vector3, way: Vector3, nav_map: RID, puddles: Array[PoisonPuddle], marks: Array[Node]) -> bool:
	for part: float in [0.5, 1.0]:
		var point: Vector3 = center + way * part
		if _flat_offset(point, NavigationServer3D.map_get_closest_point(nav_map, point)).length() > 0.2:
			return false
		# Zaten içinde durduğu birikintiden geçmek zorunda, ama orada bitmesin.
		if puddles.any(func(puddle: PoisonPuddle) -> bool: return puddle.contains(point) and (part == 1.0 or not puddle.contains(center))):
			return false
	return not marks.any(func(node: Node) -> bool: return (node as Telegraph).contains(center + way))


func _start_cast(target: Player) -> void:
	_cast_timer = _tuning.interval
	_telegraph = _enemy.add_telegraph(Telegraph.Shape.CIRCLE, target.global_position, Vector3.FORWARD,
		Vector2.ONE * _tuning.diameter, _tuning.fill_seconds, _tuning.health_fraction)
	if _telegraph == null:
		return
	_telegraph.save_dc = 0  # Ref zarı yok, etkinin kendi zarı var.
	_map = _enemy.get_parent().get_parent()
	_save_dc = _enemy._get_save_dc()
	_source = [_enemy.archetype_id, _enemy.get_instance_id()]
	PartySignals.report_signal()
	_telegraph.struck.connect(_on_struck)
	# Beklerken kalabalık onu yerinden itmesin.
	_enemy._nav_agent.avoidance_priority = 1.0
	if _enemy._rig != null:
		_enemy._rig.trigger_cast_anim()


## hit_players: gerçekten vurulanlar. Kaçınma taklasındaki aralarında yoktur.
func _on_struck(hit_players: Array[Player]) -> void:
	for player: Player in hit_players:
		_apply_effect(player)
	if _tuning.puddle_seconds > 0.0:
		PoisonPuddle.spawn(_map, _telegraph.global_position, _tuning.diameter, _tuning.puddle_seconds,
			_tuning.puddle_roll_interval, _save_dc, _source)
	_end_cast()


func _apply_effect(player: Player) -> void:
	HeroStatusEffects.try_apply(player, HeroStatusEffects.Kind.POISON, false, _save_dc, _source)


func _end_cast() -> void:
	_telegraph = null
	if is_instance_valid(_enemy):
		_enemy._nav_agent.avoidance_priority = AVOIDANCE_PRIORITY


## Yanma, yavaşlatma ve işaret de bu sinyali yayar: sadece donma ve sersemletme daireyi keser.
func _on_status_changed() -> void:
	# Öldüren vuruş aynı anda dondurabilir: bırakılmış daireye dokunulmaz.
	if not is_casting() or _enemy.health.is_dead() or not _enemy.status.is_immobilized():
		return
	_enemy.clear_telegraphs()
	_end_cast()
	VfxHelper.spawn_floating_text(_enemy.get_parent(), _enemy.global_position + Vector3.UP * 1.6,
		"SALDIRISI KESİLDİ!", COLOR_BROKEN, true)
