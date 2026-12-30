class_name BotSkills
extends RefCounted
## Botun yetenek seçimi (issue #148). Kahramanın adına bakmaz: yeteneğin hedef türüne ve kitin sayı tablosuna
## (HeroAbilityKit.get_numbers) bakar, yeni kahramanla da çalışır.
##
## - Müttefiki iyileştiren ya da kalkanlayan yetenek sadece yaralı ya da baskı altındaki müttefike atılır.
## - Diğerleri düşmana atılır.
##
## Ağ notu: AllyBot gibi sadece sunucuda çalışır ve emirleri oyuncununkiyle aynı yoldan verir.

var _bot: AllyBot
var _player: Player
var _tuning: BotTuning = BotTuning.get_tuning()
var _cast_timer: float = 0.0


func _init(bot: AllyBot, player: Player) -> void:
	_bot = bot
	_player = player


## Her fizik karesinde çağrılır.
func tick(delta: float) -> void:
	_cast_timer -= delta


# --- Yetenek ne yapıyor? ---

## Bir müttefiki iyileştiriyor ya da kalkanlıyor mu? Kendi çevresine açılanlar (ör. Barok W, R) sadece kendine işler.
static func helps_allies(player: Player, skill: ArpgSkillData) -> bool:
	if skill == null or skill.target_type == ArpgSkillData.TargetType.SELF_INSTANT:
		return false
	var numbers: Dictionary = player.abilities.get_skill_numbers(skill.id)
	return numbers.has("heal") or numbers.has("shield")


static func can_heal_allies(player: Player) -> bool:
	for slot: int in range(1, 5):
		var skill: ArpgSkillData = player.abilities.get_skill(slot)
		if helps_allies(player, skill) and player.abilities.get_skill_numbers(skill.id).has("heal"):
			return true
	return false


# --- Destek ---

## Yaralı ya da baskı altında müttefik varsa uygun yeteneği ona atar.
func try_support(enemies: Array[Enemy]) -> bool:
	if _cast_timer > 0.0:
		return false
	for slot: int in [4, 2, 1, 3]:
		if not _player.abilities.can_cast(slot):
			continue
		var skill: ArpgSkillData = _player.abilities.get_skill(slot)
		if not helps_allies(_player, skill):
			continue
		var point: Vector3 = _get_support_point(skill, enemies)
		if point != Vector3.INF:
			_cast(slot, point)
			return true
	return false


## Destek yeteneğinin atılacağı nokta. INF: şimdi gerek yok.
func _get_support_point(skill: ArpgSkillData, enemies: Array[Enemy]) -> Vector3:
	var heals: bool = _player.abilities.get_skill_numbers(skill.id).has("heal")
	var allies: Array[Player] = _get_allies_in_range(skill.cast_range)
	if skill.target_type == ArpgSkillData.TargetType.DIRECTION:
		return _get_heal_point(allies)
	# Alan yetenekleri savaş dışında harcanmaz.
	if enemies.is_empty():
		return Vector3.INF
	return _get_zone_point(allies, skill.radius) if heals else _get_shield_point(allies, enemies)


## Canı en düşük ya da arındırılabilecek müttefik. İhtiyacı olan yoksa kendisi: ışın müttefike değmeyince kendini iyileştirir.
func _get_heal_point(allies: Array[Player]) -> Vector3:
	var best: Player = null
	for ally: Player in allies:
		if ally != _player and _needs_heal(ally) and (best == null or _get_urgency(ally) < _get_urgency(best)):
			best = ally
	if best != null:
		return best.global_position
	return _player.global_position - _player.global_basis.z * 2.0 if _needs_heal(_player) else Vector3.INF


func _needs_heal(ally: Player) -> bool:
	return _get_health(ally) < _tuning.heal_health or _can_cleanse(ally)


## Küçük olan önce iyileştirilir.
func _get_urgency(ally: Player) -> float:
	return _get_health(ally) - (_tuning.poison_priority if _can_cleanse(ally) else 0.0)


## Seçtiği arınma hazır ve müttefikte temizleyeceği bir etki var mı? Arınması olmayan bot zehirliye sadece canına göre bakar.
func _can_cleanse(ally: Player) -> bool:
	return ally.effects != null and _player.abilities.cleanse_left <= 0.0 \
			and _player.abilities.get_cleanses().any(ally.effects.is_active)


func _get_shield_point(allies: Array[Player], enemies: Array[Enemy]) -> Vector3:
	var best: Player = null
	for ally: Player in allies:
		if ally.health.current_shield > 0 or (best != null and _get_health(ally) >= _get_health(best)):
			continue
		var attackers: int = _bot._count_near(enemies, ally.global_position, _tuning.pressure_radius)
		if attackers >= _tuning.pressure_count or (attackers > 0 and _get_health(ally) < _tuning.shield_health):
			best = ally
	return best.global_position if best != null else Vector3.INF


## En çok yaralıyı içine alan yer. Tek yaralı ancak düşmek üzereyse yeter.
func _get_zone_point(allies: Array[Player], radius: float) -> Vector3:
	var best: Vector3 = Vector3.INF
	var best_count: int = 0
	for center: Player in allies:
		if _get_health(center) >= _tuning.zone_health:
			continue
		var count: int = 0
		for ally: Player in allies:
			if _get_health(ally) < _tuning.zone_health and _bot._flat_distance(center.global_position, ally.global_position) <= radius:
				count += 1
		if count > best_count and (count >= _tuning.zone_count or _get_health(center) < _tuning.critical_health):
			best_count = count
			best = center.global_position
	return best


## Ayaktaki müttefikler, kendisi dahil. Yerdeki destek almaz.
func _get_allies_in_range(reach: float) -> Array[Player]:
	return _player.abilities.get_standing_allies().filter(func(ally: Player) -> bool: return _bot._distance_to(ally) <= reach)


func _get_health(ally: Player) -> float:
	return float(ally.health.current_health) / float(ally.health.max_health)


# --- Saldırı ---

## Düşmana atılacak uygun ilk yeteneği kullanır.
func try_attack(target: Enemy, enemies: Array[Enemy]) -> bool:
	if _cast_timer > 0.0:
		return false
	if _try_combo(enemies):
		return true
	for slot: int in [4, 2, 1, 3]:
		if not _player.abilities.can_cast(slot):
			continue
		var skill: ArpgSkillData = _player.abilities.get_skill(slot)
		if helps_allies(_player, skill):
			continue
		var point: Vector3 = _get_cast_point(skill, slot == 4, target, enemies)
		if _player.abilities._kit.is_taunt(skill.id) and _has_goblins_to_taunt(skill.radius, enemies):
			point = _player.global_position if _is_worth_taunt(skill.radius, enemies) else Vector3.INF
		if point == Vector3.INF:
			continue
		_cast(slot, point)
		return true
	return false


## Ağır darbesi olan bot, donmuş ya da yanan düşman menzildeyse onu patlatır. Hazır düşman yoksa beklemez.
func _try_combo(enemies: Array[Enemy]) -> bool:
	for slot: int in [1, 3, 4]:
		if not _player.abilities.can_cast(slot):
			continue
		var skill: ArpgSkillData = _player.abilities.get_skill(slot)
		if not _player.abilities._kit.is_heavy_blow(skill.id):
			continue
		for enemy: Enemy in enemies:
			if is_combo_ready(enemy) and _is_in_reach(skill, enemy) \
					and (slot != 4 or _is_worth_ultimate(enemy, enemies)):
				_cast(slot, enemy.global_position)
				_bot.intent = "Kombo yapıyor"
				return true
	return false


static func is_combo_ready(enemy: Enemy) -> bool:
	return enemy.status != null and (enemy.status.is_frozen() or enemy.status.is_burning())


func _is_in_reach(skill: ArpgSkillData, enemy: Enemy) -> bool:
	var reach: float = skill.radius if skill.target_type == ArpgSkillData.TargetType.SELF_INSTANT else skill.cast_range
	return _bot._distance_to(enemy) <= reach * 0.9


## Ulti tek zayıf düşmana harcanmaz.
func _is_worth_ultimate(target: Enemy, enemies: Array[Enemy]) -> bool:
	return target.is_elite or target.is_boss or target.is_miniboss or target.is_chief \
			or _bot._count_near(enemies, target.global_position, _tuning.cluster_radius) >= 3


## Meydan okuma saklanmalı mı: menzilde kâğıtlı goblin ve partide korunacak uzak menzilli var mı? Yoksa eski kural.
func _has_goblins_to_taunt(radius: float, enemies: Array[Enemy]) -> bool:
	return _player.abilities.get_standing_allies().any(func(ally: Player) -> bool: return ally.arpg_hero_data.is_ranged) \
			and enemies.any(func(enemy: Enemy) -> bool: return enemy.sheet_level > 0 and _bot._distance_to(enemy) <= radius)


## Arka sırayı kovalayan yeterince goblin ya da başkasına giden bir Şef veya takım lideri menzilde mi?
func _is_worth_taunt(radius: float, enemies: Array[Enemy]) -> bool:
	var chasers: int = 0
	for enemy: Enemy in enemies:
		var hero: Player = enemy._target as Player if is_instance_valid(enemy._target) else null
		if enemy.sheet_level <= 0 or hero == null or hero == _player or _bot._distance_to(enemy) > radius:
			continue
		if enemy.is_chief or enemy.is_squad_leader():
			return true
		if hero.arpg_hero_data.is_ranged:
			chasers += 1
	return chasers >= _tuning.taunt_min_chasers


func _cast(slot: int, point: Vector3) -> void:
	_cast_timer = _tuning.cast_gap
	_player._request_cast_skill(slot, point)


## Yeteneğin atılacağı nokta. INF: şimdi atma.
func _get_cast_point(skill: ArpgSkillData, is_ultimate: bool, target: Enemy, enemies: Array[Enemy]) -> Vector3:
	var needed: int = 3 if is_ultimate else 2
	if target.is_elite or target.is_boss or target.is_miniboss or target.is_chief:
		needed = 1
	var distance: float = _bot._distance_to(target)
	match skill.target_type:
		ArpgSkillData.TargetType.SELF_INSTANT:
			if _bot._count_near(enemies, _player.global_position, skill.radius) >= needed:
				return _player.global_position
		ArpgSkillData.TargetType.DIRECTION:
			var is_worth: bool = not is_ultimate or _bot._count_near(enemies, target.global_position, _tuning.cluster_radius) >= needed
			if distance <= skill.cast_range * 0.9 and is_worth:
				return target.global_position
		ArpgSkillData.TargetType.POINT_AOE:
			return _get_crowded_point(enemies, skill, needed)
		ArpgSkillData.TargetType.DASH:
			# Tank içeri, diğerleri dışarı atılır.
			if _bot.behavior == AllyBot.Behavior.TANK:
				if distance > 4.0 and distance <= skill.cast_range:
					return target.global_position
			elif distance < 3.5:
				return _bot._get_retreat_point(enemies, target.global_position)
	return Vector3.INF


## Menzildeki en kalabalık yer. Yeterince düşman yoksa INF.
func _get_crowded_point(enemies: Array[Enemy], skill: ArpgSkillData, needed: int) -> Vector3:
	var best: Vector3 = Vector3.INF
	var best_count: int = needed - 1
	for enemy: Enemy in enemies:
		if _bot._distance_to(enemy) > skill.cast_range:
			continue
		var count: int = _bot._count_near(enemies, enemy.global_position, skill.radius)
		if count > best_count:
			best_count = count
			best = enemy.global_position
	return best
