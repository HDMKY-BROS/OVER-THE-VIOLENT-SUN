class_name FeatEffects
extends Node
## Kahramanın feat'lerinin savaş anındaki etkileri (issue #83): Yarma, Çoklu Ok, duruma bağlı AC...
## Player, stat sistemi açıksa alt düğüm olarak ekler. Sürekli bonuslar (can, isabet) StatBlock'tadır.
##
## Ağ notu: hepsi sadece sunucuda çalışır (multiplayer.is_server()). Görüntüler VfxHelper ile
## istemcilere gider. Tek oyunculuda bu bilgisayar istemcisi olmayan bir host'tur.

const NODE_NAME: String = "FeatEffects"
const CROWD_CHECK_INTERVAL: float = 0.2
## Çoklu Ok: ilk şarttan sonra kaç BAB'da bir ok eklenir (6, 11, 16).
const BAB_PER_EXTRA_ARROW: int = 5

var _player: Player
var _crowd_timer: float = 0.0
var _is_crowded: bool = false


static func get_or_create(player: Player) -> FeatEffects:
	var effects := player.get_node_or_null(NODE_NAME) as FeatEffects
	if effects == null:
		effects = FeatEffects.new()
		effects.name = NODE_NAME
		effects._player = player
		player.add_child(effects)
	return effects


func _get_feat(behavior: FeatData.Behavior) -> FeatData:
	return _player.stat_block.get_feat_with(behavior) if _player.stat_block != null else null


## Sunucuda çalışır: yürürken ve kalabalıkta gelen AC'yi günceller.
func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	var stats: CombatStats = CombatStats.find(_player)
	if stats == null:
		return
	var armor: float = 0.0
	var mobility: FeatData = _get_feat(FeatData.Behavior.MOBILITY)
	if mobility != null and _player.velocity.length_squared() > 0.01:
		armor += mobility.behavior_value
	var crowd: FeatData = _get_feat(FeatData.Behavior.CROWD_FIGHTER)
	if crowd != null:
		_crowd_timer -= delta
		if _crowd_timer <= 0.0:
			_crowd_timer = CROWD_CHECK_INTERVAL
			_is_crowded = _get_enemies_near(_player.global_position, crowd.behavior_radius).size() >= crowd.behavior_count
		if _is_crowded:
			armor += crowd.behavior_value
	stats.situational_ac = int(armor)


## Vur-Kaç: yürürken durmadan vurabilir mi?
func can_attack_while_moving() -> bool:
	return _get_feat(FeatData.Behavior.SPRING_ATTACK) != null


## Sunucuda çalışır: normal yakın saldırı bir düşmanı öldürünce Yarma'nın bedava vuruşu.
## Büyük Yarma varsa vuruş ıskalayana ya da öldüremeyene kadar zincir sürer.
func on_melee_kill(victim: Enemy) -> void:
	var cleave: FeatData = _get_feat(FeatData.Behavior.CLEAVE)
	if cleave == null or not multiplayer.is_server():
		return
	var is_great: bool = _get_feat(FeatData.Behavior.GREAT_CLEAVE) != null
	var from: Vector3 = victim.global_position
	var hits: int = 0
	# Düşmanlar her halkada azalır (sadece ölürse devam eder), bu yüzden döngü biter.
	while not _player.health.is_dead():
		var target: Enemy = _get_nearest(_get_enemies_near(from, cleave.behavior_radius), from)
		if target == null:
			break
		var to: Vector3 = target.global_position
		VfxHelper.spawn_beam(_player.get_parent(), from, to, 0.7, Color(1.0, 0.72, 0.25), 0.35)
		if not CombatStats.roll_hit(CombatStats.get_bonus_against(_player, target), target):
			break
		hits += 1
		VfxHelper.spawn_ring(_player.get_parent(), to, 1.1, Color(1.0, 0.72, 0.25), 0.3)
		var previous_sound: HitSound.Kind = HitSound.swap(_player.get_melee_hit_kind())
		target.health.take_damage(_player._attack.damage)
		HitSound.swap(previous_sound)
		if not is_great or not target.health.is_dead():
			break
		from = to
	if hits > 0:
		VfxHelper.spawn_floating_text(_player.get_parent(), _player.global_position + Vector3.UP * 0.8,
			"YARMA x%d" % hits if hits > 1 else "YARMA", Color(1.0, 0.78, 0.3), true)


## Sunucuda çalışır (Enemy çağırır): düşman bir oyuncuya saldırdı, ıska da sayılır. Yanında Koruyucu feat'li
## ayakta bir müttefiki varsa düşman yavaşlar (issue #87).
static func on_enemy_attack(enemy: Enemy, target: Node3D) -> void:
	if not (target is Player) or enemy.status == null:
		return
	for node: Node in enemy.get_tree().get_nodes_in_group(&"players"):
		var protector := node as Player
		if protector == null or protector == target or protector.stat_block == null or protector.is_lying():
			continue
		var feat: FeatData = protector.stat_block.get_feat_with(FeatData.Behavior.PROTECTOR)
		var offset: Vector3 = target.global_position - protector.global_position
		if feat != null and Vector2(offset.x, offset.z).length() <= feat.behavior_radius:
			enemy.status.apply_slow(feat.behavior_value, float(feat.behavior_count))


## Sunucuda çalışır: Yarma'nın boss hali (issue #159). İsabet eden normal vuruş, hedefin yanındaki en yakın ikinci
## kahramana da vurur, zar atılmaz. Kahramanın Yarma feat'inden ayrıdır, sayıları BossProfile'dan gelir.
static func boss_cleave(enemy: Enemy, target: Player, radius: float, damage_ratio: float) -> void:
	if not enemy.multiplayer.is_server():
		return
	var second: Player = null
	var nearest: float = radius
	for node: Node in enemy.get_tree().get_nodes_in_group(&"players"):
		var player := node as Player
		if player == null or player == target or player.health.is_dead() or player.is_lying():
			continue
		var offset: Vector3 = player.global_position - target.global_position
		var distance: float = Vector2(offset.x, offset.z).length()
		if distance <= nearest:
			nearest = distance
			second = player
	if second == null:
		return
	VfxHelper.spawn_beam(enemy.get_parent(), target.global_position, second.global_position, 0.6, Color(0.92, 0.18, 0.34), 0.3)
	var previous_enemy: Array = CombatLog.swap_enemy([enemy.archetype_id, enemy.get_instance_id()])
	second.health.take_damage(roundi(float(enemy._attack.damage) * damage_ratio))
	CombatLog.swap_enemy(previous_enemy)


## Yakın Atış: hedef yakınsa normal saldırı mermisinin hasar çarpanı.
func get_shot_damage_multiplier(target: Node3D) -> float:
	var feat: FeatData = _get_feat(FeatData.Behavior.POINT_BLANK)
	if feat == null or _flat_distance(_player.global_position, target.global_position) > feat.behavior_radius:
		return 1.0
	return 1.0 + feat.behavior_value


## İnce Nişan: hedefin yanında başka düşman varsa isabet bonusu.
func get_shot_attack_bonus(target: Enemy) -> int:
	var feat: FeatData = _get_feat(FeatData.Behavior.PRECISE_SHOT)
	if feat == null or _get_enemies_near(target.global_position, feat.behavior_radius, target).is_empty():
		return 0
	return int(feat.behavior_value)


## Çoklu Ok: ek okların hedefleri. Önce asıl hedefe en yakın başka düşmanlar, yetmezse asıl hedef.
func get_extra_shot_targets(main_target: Enemy) -> Array[Enemy]:
	var result: Array[Enemy] = []
	var feat: FeatData = _get_feat(FeatData.Behavior.MANYSHOT)
	if feat == null:
		return result
	var arrows: int = 2 + floori(float(_player.stat_block.get_bab() - feat.required_bab) / float(BAB_PER_EXTRA_ARROW))
	var others: Array[Enemy] = _get_enemies_near(_player.global_position, _player._attack.attack_range, main_target)
	for i: int in mini(arrows, feat.behavior_count) - 1:
		var next: Enemy = _get_nearest(others, main_target.global_position)
		others.erase(next)
		result.append(next if next != null else main_target)
	return result


## Ek okların hasar oranı.
func get_extra_shot_multiplier() -> float:
	var feat: FeatData = _get_feat(FeatData.Behavior.MANYSHOT)
	return feat.behavior_value if feat != null else 1.0


# --- Yardımcılar ---

func _get_enemies_near(center: Vector3, radius: float, except: Enemy = null) -> Array[Enemy]:
	var result: Array[Enemy] = []
	for node: Node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy == null or enemy == except or enemy.is_queued_for_deletion() or enemy.health.is_dead():
			continue
		if _flat_distance(enemy.global_position, center) <= radius:
			result.append(enemy)
	return result


func _get_nearest(enemies: Array[Enemy], point: Vector3) -> Enemy:
	var nearest: Enemy = null
	for enemy: Enemy in enemies:
		if nearest == null or _flat_distance(enemy.global_position, point) < _flat_distance(nearest.global_position, point):
			nearest = enemy
	return nearest


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
