class_name Lifeline
extends Node
## "Tek başına ayakta kal" düğümleri (issue #87, sınıf kökleri): Son Kıvılcım (Sorcerer, düşük canda
## kalkan) ve Toparlanma (Defender, düşük canda iyileşme). Tetikte (Ranger) sadece kaçınma beklemesini
## kısaltır, o Player.get_evade_cooldown'dadır. Player, stat sistemi açılınca ekler.
##
## Ağ notu: sadece sunucuda çalışır (multiplayer.is_server()). Can ve kalkan Player.net_vitals ile gider.

const NODE_NAME: String = "Lifeline"
const SPARK_HEALTH: float = 0.35
const SPARK_SECONDS: float = 4.0
const SPARK_COOLDOWN: float = 45.0
const RECOVERY_HEALTH: float = 0.4

var _player: Player
var _spark_time: float = 0.0
var _spark_cooldown: float = 0.0
var _is_recovering: bool = false
var _heal_remainder: float = 0.0


static func find(target: Node) -> Lifeline:
	return target.get_node_or_null(NODE_NAME) as Lifeline if target != null else null


static func get_or_create(player: Player) -> Lifeline:
	var lifeline: Lifeline = find(player)
	if lifeline == null:
		lifeline = Lifeline.new()
		lifeline.name = NODE_NAME
		lifeline._player = player
		player.add_child(lifeline)
	return lifeline


## Şu anki kalkan Son Kıvılcım'dan mı? (Emdiği hasar tehdide sayılmaz.)
func is_spark_active() -> bool:
	return _spark_time > 0.0


## Sunucuda çalışır.
func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	_spark_time = maxf(_spark_time - delta, 0.0)
	_spark_cooldown = maxf(_spark_cooldown - delta, 0.0)
	var health: Health = _player.health
	# Can 0 ve altı yere düşme sistemine aittir.
	if _player.stat_block == null or health.current_health <= 0:
		_is_recovering = false
		return
	var ratio: float = float(health.current_health) / float(health.max_health)
	if ratio < SPARK_HEALTH and _spark_cooldown <= 0.0:
		_try_spark(health)
	_update_recovery(health, ratio, delta)


func _try_spark(health: Health) -> void:
	var amount: int = roundi(_get_bonus(SkillModifier.Effect.LOW_HEALTH_SHIELD) * float(health.max_health))
	if amount <= 0:
		return
	_spark_time = SPARK_SECONDS
	_spark_cooldown = SPARK_COOLDOWN
	health.apply_shield(amount, SPARK_SECONDS)
	_announce("Son Kıvılcım: %d kalkan" % amount, Color(1.0, 0.72, 0.25))


func _update_recovery(health: Health, ratio: float, delta: float) -> void:
	var per_second: float = _get_bonus(SkillModifier.Effect.LOW_HEALTH_REGEN) * float(health.max_health)
	if ratio >= RECOVERY_HEALTH or per_second <= 0.0:
		_is_recovering = false
		return
	if not _is_recovering:
		_is_recovering = true
		_heal_remainder = 0.0
		_announce("Toparlanma: saniyede %.1f can" % per_second, Color(0.5, 1.0, 0.6))
	_heal_remainder += per_second * delta
	var whole: int = floori(_heal_remainder)
	if whole > 0:
		_heal_remainder -= float(whole)
		health.heal(whole)


func _get_bonus(effect: SkillModifier.Effect) -> float:
	return _player.stat_block.get_tree_multiplier(effect) - 1.0


func _announce(text: String, color: Color) -> void:
	CombatLog.report_event("%s, %s" % [CombatLog.get_actor_name(_player), text])
	VfxHelper.spawn_floating_text(_player.get_parent(), _player.global_position + Vector3.UP * 0.6, text, color, true)
