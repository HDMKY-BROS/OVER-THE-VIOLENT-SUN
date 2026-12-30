class_name AllyBot
extends Node
## Test botu (issue #87): bir kahramanı insan yerine oynatır. Sadece combat_test_01'de, F2 > Parti
## sekmesinden eklenir (CombatTestMap.add_ally_bot). Kahraman normal bir Player'dır, bu düğüm sadece emir verir;
## emirler oyuncununkiyle aynı yoldan geçer (Player._request_...), bot hile yapamaz.
##
## - Tank: en yakın kalabalığa girer, arka sırayı kovalayan ve komboya hazır düşmanı seçer.
## - Okçu: menzilden vurur, yaklaşan düşmandan geri çekilir.
## - Destek: partinin ortasında durur (aurası yetişsin), düşeni savaşın içinde bile kaldırır.
##
## Öncelik sırası (issue #148) tek yerdedir, _think: işaretten kaç > düşeni kaldır > büyüyü boz > geri çekil >
## savaş > takip et. Boss dövüşünde de aynıdır. Ortak hedef (BotTargets) ve diziliş (BotFormation) sadece son iki
## adımda çalışır. Kim kimi kaldıracak BotParty'de, yetenek seçimi BotSkills'te, boss'a özel işler
## BotBossTactics'te, sayılar BotTuning'dedir.
##
## Botun yapısı (statlar, ağaç) kendine aittir, oyuncunun kayıtlı yapılarına dokunmaz.
##
## Ağ notu: düğüm sadece sunucuda vardır ve orada karar verir (multiplayer.is_server()). İstemci botu
## herhangi bir müttefik kahraman gibi NetSync ile görür.

enum Behavior { TANK, ARCHER, SUPPORT }

const NODE_NAME: String = "AllyBot"
const BEHAVIOR_NAMES: PackedStringArray = ["Tank", "Okçu", "Destek"]
var behavior: Behavior = Behavior.TANK
## Botun şu an ne yaptığı, F2 > Parti'de yazar. Sadece sunucuda dolar.
var intent: String = ""

var _player: Player
var _map: CoopMap
var _tuning: BotTuning = BotTuning.get_tuning()
var _party: BotParty
var _skills: BotSkills
var _boss_tactics: BotBossTactics
var _puddles: BotPuddles
var _think_timer: float = 0.0
var _is_retreating: bool = false
## Çekilirken: çekilmenin kalan süresi. Değilken: yeniden çekilebilmesine kalan süre.
var _retreat_timer: float = 0.0
## Dizilişteki yerine yürüyor.
var _is_forming: bool = false
## Kalkanın yanına geçmeye kalan süre. Eksiyken dinlenir (_try_flank).
var _flank_timer: float = _tuning.flank_seconds


static func find(target: Node) -> AllyBot:
	return target.get_node_or_null(NODE_NAME) as AllyBot if target != null else null


## Kahramanın rolüne uyan davranış.
static func get_default_behavior(hero: ArpgHeroData) -> Behavior:
	if hero.main_role == ArpgHeroData.Role.FRONTLINE:
		return Behavior.TANK
	if hero.main_role == ArpgHeroData.Role.SUPPORT or hero.side_role == ArpgHeroData.Role.SUPPORT:
		return Behavior.SUPPORT
	# Yakın dövüşçü okçu gibi uzakta durmasın.
	if not hero.is_ranged or hero.side_role == ArpgHeroData.Role.FRONTLINE:
		return Behavior.TANK
	return Behavior.ARCHER


## Sunucuda çalışır: bot olarak doğmuş kahramana bu düğümü takar.
static func attach(player: Player, map: CoopMap, new_behavior: Behavior) -> void:
	var bot := AllyBot.new()
	bot.name = NODE_NAME
	bot.behavior = new_behavior
	bot._player = player
	bot._map = map
	bot._party = BotParty.get_or_create(map)
	bot._skills = BotSkills.new(bot, player)
	bot._boss_tactics = BotBossTactics.new(bot, player)
	bot._puddles = BotPuddles.new(bot, player)
	# Bütün botlar aynı karede düşünmesin.
	bot._think_timer = bot._party.get_first_think_delay()
	player.add_child(bot)


## Sunucuda çalışır: önerilen statlar, seviye puanları ana stata, ağaç puanları sırayla. Feat almaz.
static func setup_build(player: Player, new_level: int) -> void:
	player.set_level(new_level)
	var block: StatBlock = player.stat_block
	while block.get_level_points_left() > 0 and block.change_stat(block.class_data.main_stat, 1):
		pass
	if block.tree != null:
		_fill_tree(block)
	player.refresh_stats(true)


## Önce aktif yetenekler, sonra pasifler; her turda her düğüme bir puan, puan bitene kadar.
static func _fill_tree(block: StatBlock) -> void:
	var nodes: Array[SkillTreeNode] = []
	for active: bool in [true, false]:
		for branch: SkillTreeBranch in block.tree.data.get_all_branches():
			for node: SkillTreeNode in branch.nodes:
				if node.is_active() == active:
					nodes.append(node)
	var has_added: bool = true
	while has_added:
		has_added = false
		for node: SkillTreeNode in nodes:
			if block.tree.add_point(node, block):
				has_added = true
				for tier: int in SkillTreeState.TIER_COUNT:
					block.tree.choose_upgrade(node, tier, 0)


## Sunucuda çalışır.
func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	_skills.tick(delta)
	_think_timer -= delta
	if _think_timer > 0.0:
		return
	_think_timer += _tuning.think_interval
	_think()


## Botun bütün öncelik sırası. İlk işe yarayan adım bu düşünmeyi bitirir.
func _think() -> void:
	if _player.downed == null or _player.health.is_dead() or _player.is_lying():
		_set_reviving(false)
		_is_retreating = false
		intent = "Öldü" if _player.health.is_dead() else "Yerde"
		return
	var leader: Player = _get_leader()
	if _player.is_down():
		_wait_for_help(leader)
		return
	var enemies: Array[Enemy] = _get_enemies(leader.global_position)
	_boss_tactics.observe(_tuning.think_interval, enemies)
	_puddles.observe(_tuning.think_interval)
	_update_retreat(enemies)
	if _boss_tactics.dodge():
		_set_reviving(false)
		intent = "İşaretten kaçıyor"
		return
	if _try_revive():
		return
	_set_reviving(false)
	if _puddles.leave():
		intent = "Birikintiden çıkıyor"
		return
	if _boss_tactics.interrupt():
		intent = "Büyüyü bozuyor"
		return
	if _skills.try_support(enemies):
		intent = "Destek veriyor"
		return
	if _is_retreating:
		intent = "Geri çekiliyor"
		_retreat(enemies, leader)
	elif not enemies.is_empty():
		_fight(enemies, leader)
	elif not _go_to_far_enemy(leader):
		intent = "Takip ediyor"
		_follow(leader)


# --- Davranışlar ---

## Aciz: saldırırsa düşer. Kaldıracak bot geliyorsa bekler, yoksa liderin yanına gider.
func _wait_for_help(leader: Player) -> void:
	_set_reviving(false)
	_is_retreating = false
	intent = "Aciz, yardım bekliyor"
	if not _party.has_rescuer(_player):
		_follow(leader)
	elif not _player.is_idle():
		_player.halt()


func _fight(enemies: Array[Enemy], leader: Player) -> void:
	var targets: Array[Enemy] = _party.get_enemies_to_clear(enemies)
	var guard_target: Enemy = _party.targets.get_guard_target(self)
	if not targets.is_empty():
		intent = "Düşenin çevresini temizliyor"
	elif guard_target != null:
		intent = "Arka sırayı koruyor"
		targets = [guard_target]
	elif _boss_tactics.fight(enemies):
		return
	else:
		intent = "Savaşıyor"
		targets = _boss_tactics.get_near_adds(enemies)
		if targets.is_empty():
			targets = enemies
	if behavior == Behavior.TANK:
		_fight_as_tank(targets, enemies)
	else:
		_fight_from_range(targets, enemies, leader)


## targets: vurulabilecekler. enemies: çevredeki herkes, kalabalık hesabı için.
func _fight_as_tank(targets: Array[Enemy], enemies: Array[Enemy]) -> void:
	var best: Enemy = null
	var best_score: float = INF
	var shared: Enemy = _party.targets.get_shared()
	for enemy: Enemy in targets:
		var score: float = _distance_to(enemy) - 1.5 * float(mini(_count_near(enemies, enemy.global_position, _tuning.cluster_radius), 5))
		if enemy == shared and not _is_own_choice():
			score -= _tuning.shared_bonus
		if enemy.effect_color.a > 0.0:
			score -= _tuning.effect_giver_bonus
		if _is_healing(enemy):
			score -= _tuning.healer_cast_bonus
		elif _is_filling_circle(enemy):
			score -= _tuning.mage_cast_bonus
		if BotSkills.is_combo_ready(enemy):
			score -= 3.0  # Komboya hazır.
		if is_instance_valid(enemy._target) and enemy._target is Player and enemy._target != _player:
			score -= 3.0  # Arka sırayı kovalıyor.
		if enemy == _player._attack_target:
			score -= 2.0
		if score < best_score:
			best_score = score
			best = enemy
	_describe_target(best, shared)
	if _try_flank(best):
		return
	_skills.try_attack(best, enemies)
	_attack(best)


func _fight_from_range(targets: Array[Enemy], enemies: Array[Enemy], leader: Player) -> void:
	var nearest: Enemy = _get_nearest_enemy(enemies)
	var target: Enemy = _get_ranged_target(targets)
	_describe_target(target, _party.targets.get_shared())
	var distance: float = _distance_to(nearest)
	var center: Vector3 = _get_party_center(leader)
	if distance < _tuning.evade_trigger and _player.evade_charges > 0 and _player.trigger_evade(_get_retreat_point(enemies, center)):
		return
	if _try_flank(target):
		return
	if _skills.try_attack(target, enemies):
		return
	# Vurduktan sonra, sıradaki vuruşu beklerken geri çekilir.
	if distance < _tuning.kite_distance and _player._ranged_cooldown > 0.1:
		_move_to(_get_retreat_point(enemies, center))
		return
	# Atışlar arasında ya da hedef uzaktayken dizilişteki yerine geçer.
	var has_shot: bool = _is_attack_ready() and _player._attack.is_in_range(_player, target)
	if not has_shot and _take_slot():
		return
	if behavior == Behavior.SUPPORT and _distance_to(target) > _player._attack.attack_range:
		# Düşmanı kovalamaz, partiyle kalır.
		_move_to(center)
		return
	if behavior == Behavior.SUPPORT and _party.formation.get_slot(self) == Vector3.INF \
			and _flat_distance(_player.global_position, center) > _tuning.support_leash:
		_move_to(center)
		return
	_attack(target)


## Menzilde ışın atan İyileştirici varsa o, yoksa daire dolduran büyücü, yoksa uyarı veren herhangi biri, yoksa
## menzildeki ortak hedef, o da yoksa en yakın düşman.
func _get_ranged_target(targets: Array[Enemy]) -> Enemy:
	var givers: Array[Enemy] = targets.filter(func(enemy: Enemy) -> bool:
		return enemy.effect_color.a > 0.0 and _player._attack.is_in_range(_player, enemy))
	for group: Array[Enemy] in [givers.filter(_is_healing), givers.filter(_is_filling_circle), givers]:
		var giver: Enemy = _get_nearest_enemy(group)
		if giver != null:
			return giver
	var shared: Enemy = _party.targets.get_shared()
	if shared in targets and _player._attack.is_in_range(_player, shared):
		return shared
	return _get_nearest_enemy(targets)


static func _is_healing(enemy: Enemy) -> bool:
	return enemy.behavior is HealerBehavior and (enemy.behavior as HealerBehavior).is_casting()


static func _is_filling_circle(enemy: Enemy) -> bool:
	return enemy.behavior is AreaMageBehavior and (enemy.behavior as AreaMageBehavior).is_casting()


## Hedef Kalkanlı ve bot kalkanının önündeyse yanına yürür (issue #160). Süresi dolunca bir süre denemez, önden vurur.
## Kalkanlı'yı üstünde tutan öndeki kahraman yerinde kalır ki diğerleri dolanabilsin.
func _try_flank(enemy: Enemy) -> bool:
	var shield := enemy.behavior as ShieldbearerBehavior
	if shield == null or not shield.blocks_from(_player.global_position):
		return false
	if _party.is_front(self) and _party.get_standing().size() > 1 and enemy._target == _player:
		return false
	_flank_timer -= _tuning.think_interval
	if _flank_timer < -_tuning.flank_rest:
		_flank_timer = _tuning.flank_seconds
	if _flank_timer <= 0.0:
		return false
	var offset: Vector3 = _player.global_position - enemy.global_position
	offset.y = 0.0
	var side: float = signf((-enemy.global_basis.z).signed_angle_to(offset, Vector3.UP))
	var distance: float = clampf(offset.length(), 1.2, _player._attack.attack_range * 0.8)
	var step: Vector3 = offset.normalized().rotated(Vector3.UP, (side if side != 0.0 else 1.0) * PI * 0.3) * distance
	intent = "Kalkanın yanına geçiyor"
	_move_to(_to_ground(enemy.global_position + step))
	return true


## Ortak hedefi bu bot mu seçti? O zaman ona ayrıca öncelik vermez, yoksa hedefini hiç değiştirmezdi.
func _is_own_choice() -> bool:
	return _party.targets.is_chosen_by(_player)


func _describe_target(target: Enemy, shared: Enemy) -> void:
	if intent != "Savaşıyor" or target == null or target != shared or _is_own_choice():
		return
	intent = _party.targets.get_shared_intent()


## Dizilişteki yerinden uzaksa oraya yürür. Varana kadar durmaz, yarı yolda gidip gelmesin.
func _take_slot() -> bool:
	var slot: Vector3 = _party.formation.get_slot(self)
	if slot == Vector3.INF:
		_is_forming = false
		return false
	var distance: float = _distance_to_point(slot)
	_is_forming = distance > (0.6 if _is_forming else _tuning.formation_slack)
	if _is_forming:
		_move_to(slot)
	return _is_forming


## Liderin yanında kimse kalmadıysa uzakta takılan düşmana gider, dalga beklemesin.
func _go_to_far_enemy(leader: Player) -> bool:
	var enemy: Enemy = _party.targets.get_far_enemy()
	if enemy == null or _get_health_ratio() < _tuning.retreat_health:
		return false
	if _distance_to(enemy) <= _player._attack.attack_range:
		_fight(_get_enemies(enemy.global_position), leader)
	else:
		_attack(enemy)
	intent = "Uzaktaki düşmana gidiyor"
	return true


## BotParty bu botu seçtiyse düşen müttefike gider ve kaldırır. Yapacak iş yoksa false.
func _try_revive() -> bool:
	var fallen: Player = _party.get_fallen_for(self)
	if fallen == null:
		return false
	if _distance_to(fallen) <= StatRules.get_rules().revive_range * 0.8:
		if not _player.is_idle():
			_player.halt()
		_set_reviving(true)
		intent = "Kaldırıyor"
		return true
	_set_reviving(false)
	intent = "Kaldırmaya gidiyor"
	if _boss_tactics.is_in_danger(fallen.global_position):
		# Düşen işaretin içinde: vurana kadar dışarıda bekler.
		if not _player.is_idle():
			_player.halt()
	else:
		_move_to(fallen.global_position)
	return true


# --- Geri çekilme ---

## Kaldırmaya gidebilir mi: canı yerinde ve boss'un hedefi değil.
func is_safe() -> bool:
	return not _is_retreating and _get_health_ratio() >= _tuning.retreat_health and not _boss_tactics.is_boss_target()


func is_retreating() -> bool:
	return _is_retreating


## Eşikler ayrı ki gidip gelmesin. Süre dolunca can dolmasa da savaşa döner.
func _update_retreat(enemies: Array[Enemy]) -> void:
	_retreat_timer -= _tuning.think_interval
	if _is_retreating:
		if enemies.is_empty() or _get_health_ratio() > _tuning.return_health or _retreat_timer <= 0.0 or not _can_retreat():
			_is_retreating = false
			_retreat_timer = _tuning.retreat_cooldown
	elif _retreat_timer <= 0.0 and not enemies.is_empty() and _get_health_ratio() < _tuning.retreat_health and _can_retreat():
		_is_retreating = true
		_retreat_timer = _tuning.retreat_seconds


## Öndeki kahraman sadece bir iyileştiriciye doğru çekilir, yoksa düşmanlar arka sıraya dönerdi.
func _can_retreat() -> bool:
	return not _party.is_front(self) or _party.get_nearest_healer(self) != null


## İyileştiricinin, yoksa partinin arkasına çekilir. Öndeki kahraman dışındakiler yolda da vurur.
func _retreat(enemies: Array[Enemy], leader: Player) -> void:
	var healer: Player = _party.get_nearest_healer(self)
	var center: Vector3 = healer.global_position if healer != null else _get_party_center(leader)
	var away: Vector3 = center - _get_middle(enemies)
	away.y = 0.0
	var back: float = 1.5 if healer != null else _tuning.retreat_distance
	var point: Vector3 = _to_ground(center + away.normalized() * back)
	var has_arrived: bool = _distance_to_point(point) <= 1.5
	var nearest: Enemy = _get_nearest_enemy(enemies)
	var is_pressed: bool = _player.arpg_hero_data.is_ranged and _distance_to(nearest) < _tuning.kite_distance
	var can_attack: bool = has_arrived or (not _party.is_front(self) and not is_pressed)
	if can_attack and _is_attack_ready() and _player._attack.is_in_range(_player, nearest):
		_attack(nearest)
	elif not has_arrived and not _boss_tactics.is_in_danger(point):
		_move_to(point)
	elif not _player.is_idle():
		_player.halt()


func _is_attack_ready() -> bool:
	return (_player._ranged_cooldown if _player.arpg_hero_data.is_ranged else _player._attack.get_cooldown()) <= 0.1


func _get_health_ratio() -> float:
	return float(_player.health.current_health) / float(_player.health.max_health)


## Dizilişteki yerini korur. Lider kendisiyse (ölçümde host'un kahramanı) durur, diğerleri gelir.
func _follow(leader: Player) -> void:
	if _party.get_leader() != _player and _party.formation.get_slot(self) == Vector3.INF:
		# Aciz ya da yeni kalkmış: yeri henüz yok, lidere yürür.
		if _distance_to(leader) > _tuning.formation_spacing:
			_move_to(leader.global_position)
			return
	elif _take_slot():
		return
	if not _player.is_idle():
		_player.halt()


# --- Emirler ---

func _attack(enemy: Enemy) -> void:
	if _boss_tactics.must_wait_for_circle(enemy):
		intent = "İşaretin sönmesini bekliyor"
		if not _player.is_idle():
			_player.halt()
		return
	if _puddles.must_wait_for(enemy):
		intent = "Birikintinin kurumasını bekliyor"
		if not _player.is_idle():
			_player.halt()
		return
	if not _player._attack.is_in_range(_player, enemy):
		var around: Vector3 = _puddles.steer(enemy.global_position)
		if around != enemy.global_position:
			_walk_to(around)
			return
	if not _player._has_attack_target or _player._attack_target != enemy:
		_player._request_attack_path(enemy.get_path())


## Fark ettiği bir işaretin içine yürümez, sönmesini bekler. İşaretten çıkarken _walk_to kullanılır.
func _move_to(point: Vector3) -> void:
	point = _puddles.steer(point)
	var step: Vector3 = (point - _player.global_position).limit_length(_tuning.danger_look_ahead)
	if not _boss_tactics.is_in_danger(_player.global_position + step):
		_walk_to(point)
	elif not _player.is_idle():
		_player.halt()


func _walk_to(point: Vector3) -> void:
	if _player._has_attack_target or _flat_distance(_player._nav_agent.target_position, point) > 0.5:
		_player._request_move(point)


## Oyuncunun X tuşunu basılı tutması gibi.
func _set_reviving(value: bool) -> void:
	if _player.downed != null:
		_player.downed.set_holding(value)


# --- Sorular ---

## Kuklalar, pusudaki görünmeyenler ve ölüler sayılmaz.
static func is_valid_enemy(enemy: Enemy) -> bool:
	return enemy != null and not (enemy is TrainingDummy) and not enemy.net_hidden and not enemy.is_queued_for_deletion() \
			and not enemy.health.is_dead()


## İlk yaşayan gerçek oyuncu, yoksa yaşayan başka bir üye, yoksa kendisi.
func _get_leader() -> Player:
	for ally: Player in _map.get_real_players() + _map.get_all_players():
		if ally != _player and not ally.health.is_dead():
			return ally
	return _player


## Liderin çevresindeki düşmanlar.
func _get_enemies(center: Vector3) -> Array[Enemy]:
	var result: Array[Enemy] = []
	for node: Node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if is_valid_enemy(enemy) and _flat_distance(enemy.global_position, center) <= _tuning.leash:
			result.append(enemy)
	if result.size() > _tuning.max_enemies:
		result.sort_custom(func(a: Enemy, b: Enemy) -> bool: return _distance_to(a) < _distance_to(b))
		result.resize(_tuning.max_enemies)
	return result


## Ayaktaki diğer üyelerin ortası.
func _get_party_center(leader: Player) -> Vector3:
	var total: Vector3 = Vector3.ZERO
	var count: int = 0
	for ally: Player in _map.get_all_players():
		if ally != _player and not ally.health.is_dead() and not ally.is_lying():
			total += ally.global_position
			count += 1
	return total / float(count) if count > 0 else leader.global_position


## Kâğıtlı goblin kovalıyorsa öndeki kahramanın arkası: goblin en yakına gittiği için ona takılır (issue #147).
## INF: kovalayan ya da önde kimse yok, zaten arkasında ya da yol kovalayanın içinden geçiyor.
func _get_cover_point(enemies: Array[Enemy]) -> Vector3:
	var front: Player = _party.get_front()
	var chaser: Enemy = _get_nearest_enemy(enemies.filter(func(enemy: Enemy) -> bool:
		return enemy.sheet_level > 0 and is_instance_valid(enemy._target) and enemy._target == _player))
	if front == null or front == _player or chaser == null or _distance_to(chaser) > _tuning.kite_distance * 1.5:
		return Vector3.INF
	var away: Vector3 = front.global_position - chaser.global_position
	away.y = 0.0
	var point: Vector3 = _to_ground(front.global_position + away.normalized() * _tuning.cover_depth)
	var way: Vector3 = point - _player.global_position
	var to_chaser: Vector3 = chaser.global_position - _player.global_position
	way.y = 0.0
	to_chaser.y = 0.0
	if way.length() <= 1.5 or way.normalized().dot(to_chaser.normalized()) > 0.5:
		return Vector3.INF
	return point


## Kovalanıyorsa öndeki kahramanın arkası, yoksa yakındaki düşmanlardan uzak nokta. Köşeye sıkıştıysa fallback'e
## doğru gider.
func _get_retreat_point(enemies: Array[Enemy], fallback: Vector3) -> Vector3:
	var cover: Vector3 = _get_cover_point(enemies)
	if cover != Vector3.INF:
		return cover
	var away: Vector3 = Vector3.ZERO
	for enemy: Enemy in enemies:
		var offset: Vector3 = _player.global_position - enemy.global_position
		offset.y = 0.0
		if offset.length() < _tuning.kite_distance * 1.5:
			away += offset.normalized() / maxf(offset.length(), 0.5)
	if away.length_squared() < 0.0001:
		away = _player.global_transform.basis.z
	var point: Vector3 = _to_ground(_player.global_position + away.normalized() * 4.5)
	return point if _distance_to_point(point) > 1.5 else fallback


func _to_ground(point: Vector3) -> Vector3:
	return HordeSpawner.get_ground_point(_player.get_world_3d().navigation_map, point)


func _get_nearest_enemy(enemies: Array[Enemy]) -> Enemy:
	var nearest: Enemy = null
	for enemy: Enemy in enemies:
		if nearest == null or _distance_to(enemy) < _distance_to(nearest):
			nearest = enemy
	return nearest


func _get_middle(enemies: Array[Enemy]) -> Vector3:
	var total: Vector3 = Vector3.ZERO
	for enemy: Enemy in enemies:
		total += enemy.global_position
	return total / float(maxi(enemies.size(), 1))


func _count_near(enemies: Array[Enemy], center: Vector3, radius: float) -> int:
	var count: int = 0
	for enemy: Enemy in enemies:
		if _flat_distance(enemy.global_position, center) <= radius:
			count += 1
	return count


func _distance_to(target: Node3D) -> float:
	return _distance_to_point(target.global_position)


func _distance_to_point(point: Vector3) -> float:
	return _flat_distance(_player.global_position, point)


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
