class_name HeroAbilityController
extends Node
## Kahramanların tüm pasif ve aktif Q / W / E / R yeteneklerini yürütür.
##
## Ağ notu: bekleme süreleri, mana tüketimi, hasar ve durum etkileri yalnızca sunucuda hesaplanır
## (multiplayer.is_server()).
##
## Yetenek ağacı (issue #84): Q/W/E/R'de ağaçta takılı yetenekler durur, sayıları ağaç değiştirir.
## Stat sistemi kapalı haritalarda (kampanya, bridge_01) ağaç yoktur, bütün çarpanlar 1 kalır.
## Ağaç sadece sunucuda durur. Co-op istemcisi HUD'da kahramanın asıl listesini görür:
## ağaç co-op haritalarda açılınca takılı yetenekler de eşitlenmeli (ayrı iş).

const Effect = SkillModifier.Effect

## Tank yeteneklerinin vurduğu düşman başına tehdit puanı (issue #87) ve Meydan okumanın süresi.
const BAROK_THREAT: Dictionary[String, float] = {"q": 60.0, "w": 80.0, "e": 40.0, "r": 100.0}
const TAUNT_SECONDS: float = 3.0
## Korgath'ın Öfke pasifi (issue #110).
const KORGATH_MAX_RAGE: int = 5
const KORGATH_RAGE_POWER: float = 1.25
const KORGATH_RAGE_HEAL: float = 0.08
const KORGATH_COLOR := Color(0.95, 0.42, 0.16)
## Aelira'nın Av İşareti pasifi (issue #111).
const AELIRA_MARK_BONUS: float = 0.15
const AELIRA_MARK_SECONDS: float = 4.0
const AELIRA_COLOR := Color(0.32, 0.90, 0.64)
## StatusEffectComponent geri itme hızını saniyede bu oranla söndürür: gidilen yol = hız / 9.
const KNOCKBACK_DECAY: float = 9.0

## Takılı yetenekler ya da sayıları değişince (HUD yenilensin).
signal skills_changed
signal mana_changed(current_mana: float, max_mana: float)
signal cooldowns_changed(cooldowns: Array[float], max_cooldowns: Array[float])
signal passive_stacks_changed(stacks: int, max_stacks: int)

var hero: ArpgHeroData
var current_mana: float = 250.0
var max_mana: float = 250.0
var mana_regen: float = 8.0
## Stat sisteminden gelen çarpan (WIS, issue #81). 1.0: etkisiz.
var mana_regen_multiplier: float = 1.0
var health_regen: float = 2.5

# İndeks 0 = P, 1 = Q, 2 = W, 3 = E, 4 = R
var cooldowns: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
var max_cooldowns: Array[float] = [0.0, 5.0, 10.0, 8.0, 25.0]
var passive_counter: int = 0

var _player: Player
## Yuva -> ağaçla değişmiş yetenek, boş yuvada null. Ağaç yoksa dizi boştur.
var _tree_skills: Array[ArpgSkillData] = []
## Takılı olmayan yeteneklerin kalan beklemesi: id -> saniye. Yer değiştirmek beklemeyi sıfırlamasın.
var _stored_cooldowns: Dictionary[String, float] = {}
## Şu an çalışan yeteneğin ağaç düğümü. Ağaç yoksa null.
var _cast_node: SkillTreeNode
## Şu anki ağır darbenin kalan kombo hakkı (Combo).
var _combos_left: int = 0
var _health_regen_accum: float = 0.0
## Aelira iyileştirme ya da kalkan verdi: sonraki normal saldırı işaret bırakır.
var _aelira_mark_ready: bool = false
var _cd_emit_timer: float = 0.0


func setup(p_player: Player, p_hero: ArpgHeroData, level: int = 1, reset_mana: bool = true) -> void:
	var same_hero: bool = hero != null and p_hero != null and hero.id == p_hero.id
	_player = p_player
	hero = p_hero
	var level_scale: float = 1.0 + float(maxi(level - 1, 0)) * 0.08
	if _player.stat_block != null:
		level_scale *= _player.stat_block.get_tree_multiplier(Effect.MAX_MANA)
	max_mana = p_hero.max_mana * level_scale
	mana_regen = p_hero.mana_regen
	health_regen = p_hero.health_regen
	if reset_mana:
		current_mana = max_mana
	else:
		current_mana = minf(current_mana, max_mana)

	if reset_mana or not same_hero:
		reset_cooldowns()
		passive_counter = 0
		_aelira_mark_ready = false
	max_cooldowns = [0.0, 5.0, 10.0, 8.0, 25.0]
	for i: int in mini(p_hero.skills.size(), 5):
		max_cooldowns[i] = p_hero.skills[i].cooldown
	refresh_tree()

	mana_changed.emit(current_mana, max_mana)
	cooldowns_changed.emit(cooldowns.duplicate(), max_cooldowns.duplicate())
	passive_stacks_changed.emit(passive_counter, _get_passive_max())


func reset_cooldowns() -> void:
	cooldowns = [0.0, 0.0, 0.0, 0.0, 0.0]
	_stored_cooldowns.clear()


func _get_tree_state() -> SkillTreeState:
	return _player.stat_block.tree if _player != null and _player.stat_block != null else null


## Sunucuda, co-op'ta kahramanın sahibinde de çalışır: ağaç değişince takılı yetenekleri ve sayılarını yeniler.
## Bekleme yuvaya değil yeteneğe aittir: yetenek başka tuşa geçince kalan süresi de taşınır.
func refresh_tree() -> void:
	var tree: SkillTreeState = _get_tree_state()
	if tree == null or hero == null:
		_tree_skills = []
		skills_changed.emit()
		return
	for slot: int in range(1, _tree_skills.size()):
		if _tree_skills[slot] != null and cooldowns[slot] > 0.0:
			_stored_cooldowns[_tree_skills[slot].id] = cooldowns[slot]
	_tree_skills = []
	_tree_skills.resize(SkillTreeState.SLOT_COUNT)
	for slot: int in range(1, SkillTreeState.SLOT_COUNT):
		var node: SkillTreeNode = tree.get_equipped(slot)
		var base: ArpgSkillData = _find_hero_skill(node.skill_id) if node != null else null
		cooldowns[slot] = 0.0
		if base == null:
			continue
		_tree_skills[slot] = tree.create_tuned_skill(node, base, slot)
		max_cooldowns[slot] = _tree_skills[slot].cooldown
		cooldowns[slot] = _stored_cooldowns.get(base.id, 0.0)
		_stored_cooldowns.erase(base.id)
	cooldowns_changed.emit(cooldowns.duplicate(), max_cooldowns.duplicate())
	skills_changed.emit()


func _find_hero_skill(skill_id: String) -> ArpgSkillData:
	for skill: ArpgSkillData in hero.skills:
		if skill.id == skill_id:
			return skill
	return null


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or _player == null or _player.health.is_dead():
		return

	# Mana yenilenmesi
	if current_mana < max_mana:
		current_mana = minf(current_mana + mana_regen * mana_regen_multiplier * delta, max_mana)
		mana_changed.emit(current_mana, max_mana)

	# Can yenilenmesi
	# Yere düşen (Aciz dahil) kendiliğinden iyileşmez, yoksa herkes bedavaya kalkardı (issue #85).
	if health_regen > 0.0 and not _player.is_down() and _player.health.current_health < _player.health.max_health:
		_health_regen_accum += health_regen * delta
		if _health_regen_accum >= 1.0:
			var whole: int = int(_health_regen_accum)
			_health_regen_accum -= float(whole)
			_player.health.heal(whole)

	# Bekleme süreleri
	var any_active: bool = false
	for i: int in 5:
		if cooldowns[i] > 0.0:
			cooldowns[i] = maxf(cooldowns[i] - delta, 0.0)
			any_active = true
	for skill_id: String in _stored_cooldowns:
		_stored_cooldowns[skill_id] = maxf(_stored_cooldowns[skill_id] - delta, 0.0)

	_cd_emit_timer += delta
	if any_active or _cd_emit_timer >= 0.15:
		_cd_emit_timer = 0.0
		cooldowns_changed.emit(cooldowns.duplicate(), max_cooldowns.duplicate())


func restore_mana(amount: float) -> void:
	if not multiplayer.is_server() or amount <= 0.0:
		return
	current_mana = minf(current_mana + amount, max_mana)
	mana_changed.emit(current_mana, max_mana)


func get_skill(slot_index: int) -> ArpgSkillData:
	if hero == null or slot_index < 0 or slot_index >= hero.skills.size():
		return null
	# P (yuva 0) ağaçtan bağımsız, her zaman açık.
	if slot_index > 0 and not _tree_skills.is_empty():
		return _tree_skills[slot_index]
	return hero.skills[slot_index]


func can_cast(slot_index: int) -> bool:
	var skill: ArpgSkillData = get_skill(slot_index)
	if skill == null or skill.target_type == ArpgSkillData.TargetType.PASSIVE:
		return false
	if cooldowns[slot_index] > 0.0:
		return false
	if current_mana < skill.mana_cost:
		return false
	return true


## Sunucuda çalışır: normal saldırı vuruşu olduğunda kahraman pasiflerini tetikler.
func on_auto_attack_hit(target_enemy: Enemy) -> void:
	if not multiplayer.is_server() or hero == null or not is_instance_valid(target_enemy):
		return
	match hero.id:
		"barok":
			passive_counter += 1
			if passive_counter >= 4:
				passive_counter = 0
				_barok_passive_cleave(target_enemy.global_position)
			passive_stacks_changed.emit(passive_counter, 4)
		"veyra":
			if target_enemy.status != null:
				target_enemy.status.apply_chill(1)
		"korgath":
			passive_counter = mini(passive_counter + 1, KORGATH_MAX_RAGE)
			passive_stacks_changed.emit(passive_counter, KORGATH_MAX_RAGE)


## Sunucuda çalışır: menzilli normal saldırı atılırken Player sorar. Aelira'nın işareti hazırsa harcar.
## Menzilli kahramanlarda on_auto_attack_hit çalışmaz, işareti mermi taşır.
func take_mark_shot() -> bool:
	if not multiplayer.is_server() or not _aelira_mark_ready:
		return false
	_aelira_mark_ready = false
	return true


## Sunucuda çalışır: Q/W/E/R (slot 1..4) yeteneğini çalıştırır.
func execute_skill(slot_index: int, target_point: Vector3, damage_scale: float = 1.0) -> bool:
	if not multiplayer.is_server() or _player == null or _player.health.is_dead():
		return false
	if not can_cast(slot_index):
		return false

	var skill: ArpgSkillData = get_skill(slot_index)
	current_mana = maxf(current_mana - skill.mana_cost, 0.0)
	cooldowns[slot_index] = skill.cooldown
	max_cooldowns[slot_index] = skill.cooldown
	mana_changed.emit(current_mana, max_mana)
	cooldowns_changed.emit(cooldowns.duplicate(), max_cooldowns.duplicate())

	# Solarion pasifi: her 3. yetenek %35 daha güçlü ve daha geniş!
	var empowered: bool = false
	if hero.id == "solarion":
		passive_counter += 1
		if passive_counter >= 3:
			passive_counter = 0
			empowered = true
			VfxHelper.spawn_floating_text(_player.get_parent(), _player.global_position + Vector3.UP * 0.5, "GÜÇLENDİRİLDİ!", Color(1.0, 0.72, 0.15), true)
		passive_stacks_changed.emit(passive_counter, 3)

	_combos_left = Combo.MAX_PER_BLOW
	var mult: float = damage_scale * (1.35 if empowered else 1.0)
	if hero.id == "korgath":
		mult *= _korgath_use_rage()
	var tree: SkillTreeState = _get_tree_state()
	_cast_node = tree.get_equipped(slot_index) if tree != null else null
	if _cast_node != null:
		mult *= tree.get_power_multiplier(_cast_node)
	var radius_mult: float = (1.25 if empowered else 1.0) * _tree_mult(Effect.RADIUS)

	match skill.id:
		"barok_q":
			_cast_barok_q(target_point, mult)
		"barok_w":
			_cast_barok_w(mult)
		"barok_e":
			_cast_barok_e(target_point, mult)
		"barok_r":
			_cast_barok_r(mult)
		"veyra_q":
			_cast_veyra_q(target_point, mult)
		"veyra_w":
			_cast_veyra_w(target_point, mult)
		"veyra_e":
			_cast_veyra_e(target_point, mult)
		"veyra_r":
			_cast_veyra_r(target_point, mult)
		"solarion_q":
			_cast_solarion_q(target_point, mult, radius_mult)
		"solarion_w":
			_cast_solarion_w(target_point, mult, radius_mult)
		"solarion_e":
			_cast_solarion_e(target_point, mult, radius_mult)
		"solarion_r":
			_cast_solarion_r(target_point, mult, radius_mult)
		"korgath_q":
			_cast_korgath_q(target_point, mult)
		"korgath_w":
			_cast_korgath_w(mult)
		"korgath_e":
			_cast_korgath_e(target_point, mult)
		"korgath_r":
			_cast_korgath_r(target_point, mult)
		"aelira_q":
			_cast_aelira_q(target_point, mult)
		"aelira_w":
			_cast_aelira_w(target_point, mult)
		"aelira_e":
			_cast_aelira_e(target_point, mult)
		"aelira_r":
			_cast_aelira_r(target_point, mult)
		_:
			return false

	return true


## Çalışan yeteneğin ağaçtan gelen çarpanı. Ağaç yoksa 1.
func _tree_mult(effect: Effect) -> float:
	return _get_tree_state().get_skill_multiplier(_cast_node, effect) if _cast_node != null else 1.0


## Çalışan yeteneğin ağaçtan gelen tam sayı eki (sekme, Ayaz yükü, mermi). Ağaç yoksa 0.
func _tree_bonus(effect: Effect) -> int:
	return roundi(_get_tree_state().sum_skill(_cast_node, effect)) if _cast_node != null else 0


# ==============================================================================
# BAROK (TANK) YETENEKLERİ
# ==============================================================================

## Sunucuda çalışır: ağır darbe değdi, hasardan önce çağrılır. Donmuşu parçalar, yananı patlatır.
## Stat sistemi kapalı haritalarda (Arena, kampanya) hiçbir şey yapmaz.
func _heavy_blow(enemy: Enemy) -> void:
	if _player.stat_block != null and _combos_left > 0:
		_combos_left -= Combo.detonate(enemy, _player.get_skill_scale(), _combos_left)


func _add_threat(points: float) -> void:
	var threat: Threat = Threat.find(_player)
	if threat != null:
		threat.add_skill_threat(points)


func _barok_passive_cleave(center: Vector3) -> void:
	_combos_left = Combo.MAX_PER_BLOW
	VfxHelper.spawn_ring(_player.get_parent(), center, 2.8, Color(1.0, 0.8, 0.3), 0.35)
	for enemy: Enemy in _get_enemies_in_radius(center, 2.8):
		_heavy_blow(enemy)
		enemy.health.take_damage(35, false, true)


func _cast_barok_q(target_point: Vector3, mult: float) -> void:
	var dir: Vector3 = _flat_direction_to(target_point)
	_face_player(dir)
	var origin: Vector3 = _player.global_position
	var size: float = _tree_mult(Effect.RADIUS)
	VfxHelper.spawn_beam(_player.get_parent(), origin, origin + dir * 5.0 * size, 2.2, Color(1.0, 0.78, 0.25), 0.32)
	VfxHelper.spawn_ring(_player.get_parent(), origin + dir * 2.4 * size, 3.0 * size, Color(1.0, 0.75, 0.22), 0.35)

	var dmg: int = roundi(70.0 * mult)
	for enemy: Enemy in _get_enemies_in_radius(origin, 5.5 * size):
		var to_enemy: Vector3 = enemy.global_position - origin
		to_enemy.y = 0.0
		if to_enemy.length_squared() < 0.01 or dir.dot(to_enemy.normalized()) >= 0.35:
			_heavy_blow(enemy)
			_add_threat(BAROK_THREAT["q"])
			enemy.health.take_damage(dmg, false, false)
			if enemy.status != null:
				enemy.status.apply_knockback(dir, 11.0 * _tree_mult(Effect.KNOCKBACK))
				enemy.status.apply_stun(1.5 * _tree_mult(Effect.STUN_DURATION))


func _cast_barok_w(mult: float) -> void:
	var shield_amount: int = roundi(240.0 * mult * _tree_mult(Effect.SHIELD))
	var radius: float = 5.5 * _tree_mult(Effect.RADIUS)
	_player.health.apply_shield(shield_amount, 4.0 * _tree_mult(Effect.DURATION))
	VfxHelper.spawn_ring(_player.get_parent(), _player.global_position, radius, Color(0.45, 0.88, 1.0), 0.45)
	VfxHelper.spawn_floating_text(_player.get_parent(), _player.global_position + Vector3.UP * 0.4, "KALKAN +%d" % shield_amount, Color(0.45, 0.9, 1.0), true)
	# Demir Kalkan aynı zamanda Meydan okumadır (issue #87).
	var threat: Threat = Threat.find(_player)

	for enemy: Enemy in _get_enemies_in_radius(_player.global_position, radius):
		enemy.health.take_damage(roundi(25.0 * mult), false, false)
		_add_threat(BAROK_THREAT["w"])
		if threat != null:
			threat.taunt(enemy, TAUNT_SECONDS)
		if enemy.status != null:
			enemy.status.apply_slow(0.35, 2.5)


func _cast_barok_e(target_point: Vector3, mult: float) -> void:
	var start: Vector3 = _player.global_position
	var dest: Vector3 = _resolve_dash_destination(target_point, 8.5 * _tree_mult(Effect.RANGE))
	var dir: Vector3 = _flat_direction_to(dest)
	_face_player(dir)
	VfxHelper.spawn_beam(_player.get_parent(), start, dest, 1.2, Color(1.0, 0.58, 0.2), 0.35)

	# Yol üstündeki düşmanlara hasar ve yavaşlatma
	var path_dmg: int = roundi(60.0 * mult)
	var hit_set: Dictionary = {}
	for enemy: Enemy in _get_all_alive_enemies():
		var closest: Vector3 = _closest_point_on_segment_xz(enemy.global_position, start, dest)
		if _flat_dist(enemy.global_position, closest) <= 2.1:
			hit_set[enemy.get_instance_id()] = true
			enemy.health.take_damage(path_dmg, false, false)
			_add_threat(BAROK_THREAT["e"])
			if enemy.status != null:
				enemy.status.apply_slow(0.35, 2.0)

	_teleport_player(dest)
	var blast_radius: float = 3.2 * _tree_mult(Effect.RADIUS)
	VfxHelper.spawn_ring(_player.get_parent(), dest, blast_radius, Color(1.0, 0.65, 0.2), 0.4)
	for enemy: Enemy in _get_enemies_in_radius(dest, blast_radius):
		_heavy_blow(enemy)
		if not hit_set.has(enemy.get_instance_id()):
			_add_threat(BAROK_THREAT["e"])
			enemy.health.take_damage(roundi(45.0 * mult), false, false)
		if enemy.status != null:
			enemy.status.apply_stun(0.7 * _tree_mult(Effect.STUN_DURATION))


func _cast_barok_r(mult: float) -> void:
	var origin: Vector3 = _player.global_position
	var radius: float = 6.5 * _tree_mult(Effect.RADIUS)
	_player.health.apply_shield(roundi(180.0 * mult * _tree_mult(Effect.SHIELD)), 5.0)
	VfxHelper.spawn_pillar(_player.get_parent(), origin, radius, Color(1.0, 0.82, 0.24), 0.6)
	VfxHelper.spawn_ring(_player.get_parent(), origin, radius, Color(1.0, 0.85, 0.3), 0.65)

	var dmg: int = roundi(145.0 * mult)
	for enemy: Enemy in _get_enemies_in_radius(origin, radius):
		_heavy_blow(enemy)
		_add_threat(BAROK_THREAT["r"])
		enemy.health.take_damage(dmg, true, true)
		if enemy.status != null:
			enemy.status.apply_stun(2.2 * _tree_mult(Effect.STUN_DURATION))

	# 5 saniyelik can yenileyen altın kale alanı
	var zone := AoeZone.new()
	zone.radius = radius
	zone.duration = 5.0 * _tree_mult(Effect.DURATION)
	zone.tick_interval = 0.5
	zone.tick_damage = 0
	zone.heal_per_tick = roundi(22.0 * mult * _tree_mult(Effect.HEAL))
	zone.heal_target = _player
	zone.color = Color(1.0, 0.82, 0.24)
	_player.get_parent().add_child(zone)
	zone.global_position = Vector3(origin.x, 0.0, origin.z)


# ==============================================================================
# VEYRA (SAVAŞÇI / BUZ OKÇUSU — #19) YETENEKLERİ
# ==============================================================================

func _cast_veyra_q(target_point: Vector3, mult: float) -> void:
	var dir: Vector3 = _flat_direction_to(target_point)
	_face_player(dir)
	var proj := SpellProjectile.new()
	proj.speed = 28.0
	proj.max_range = 15.0 * _tree_mult(Effect.RANGE)
	proj.hit_radius = 1.25
	proj.damage = roundi(80.0 * mult)
	proj.ignore_armor = true
	proj.pierce = true
	proj.is_skill = true
	proj.chill_stacks = 2 + _tree_bonus(Effect.CHILL_STACKS)
	proj.freeze_mult = _tree_mult(Effect.FREEZE_DURATION)
	proj.frozen_bonus_mult = _tree_mult(Effect.FROZEN_DAMAGE)
	proj.bounces = _tree_bonus(Effect.BOUNCES)
	proj.color = Color(0.45, 0.92, 1.0)
	proj.projectile_scale = 1.35
	proj.direction = dir
	_player.get_parent().add_child(proj)
	proj.global_position = _player.global_position + Vector3.UP * 1.0 + dir * 0.6


func _cast_veyra_w(target_point: Vector3, mult: float) -> void:
	var clamped: Vector3 = _clamp_point_in_range(target_point, 13.0 * _tree_mult(Effect.RANGE))
	_face_player(_flat_direction_to(clamped))
	var zone := AoeZone.new()
	zone.radius = 4.5 * _tree_mult(Effect.RADIUS)
	zone.duration = 3.0 * _tree_mult(Effect.DURATION)
	zone.tick_interval = 0.5
	zone.tick_damage = roundi(26.0 * mult)
	zone.save_dc = _get_save_dc()
	zone.ignore_armor = true
	zone.chill_per_tick = 1 + _tree_bonus(Effect.CHILL_STACKS)
	zone.freeze_mult = _tree_mult(Effect.FREEZE_DURATION)
	zone.frozen_bonus_mult = _tree_mult(Effect.FROZEN_DAMAGE)
	zone.color = Color(0.32, 0.76, 1.0)
	zone.is_skill = true
	_player.get_parent().add_child(zone)
	zone.global_position = Vector3(clamped.x, 0.0, clamped.z)


func _cast_veyra_e(target_point: Vector3, mult: float) -> void:
	var start: Vector3 = _player.global_position
	var dest: Vector3 = _resolve_dash_destination(target_point, 8.0 * _tree_mult(Effect.RANGE))
	_face_player(_flat_direction_to(dest))

	# Çıkış noktasında iten ve donduran buz kapanı!
	var radius: float = 3.6 * _tree_mult(Effect.RADIUS)
	VfxHelper.spawn_burst(_player.get_parent(), start, radius, Color(0.55, 0.94, 1.0), 0.35)
	VfxHelper.spawn_ring(_player.get_parent(), start, radius, Color(0.62, 0.96, 1.0), 0.45)
	var trap_dmg: int = roundi(55.0 * mult)
	for enemy: Enemy in _get_enemies_in_radius(start, radius):
		var push_dir: Vector3 = enemy.global_position - start
		enemy.health.take_damage(trap_dmg, true, false)
		if enemy.status != null:
			enemy.status.apply_knockback(push_dir, 9.5 * _tree_mult(Effect.KNOCKBACK))
			enemy.status.apply_freeze(1.5 * _tree_mult(Effect.FREEZE_DURATION))

	VfxHelper.spawn_beam(_player.get_parent(), start, dest, 0.65, Color(0.55, 0.95, 1.0), 0.25)
	_teleport_player(dest)
	VfxHelper.spawn_ring(_player.get_parent(), dest, 1.4, Color(0.55, 0.95, 1.0), 0.25)


func _cast_veyra_r(target_point: Vector3, mult: float) -> void:
	var base_dir: Vector3 = _flat_direction_to(target_point)
	_face_player(base_dir)
	var count: int = 7 + _tree_bonus(Effect.PROJECTILES)
	var spread_deg: float = 52.0
	for i: int in count:
		var t: float = float(i) / float(count - 1) - 0.5
		var angle_rad: float = deg_to_rad(t * spread_deg)
		var dir: Vector3 = base_dir.rotated(Vector3.UP, angle_rad).normalized()
		var proj := SpellProjectile.new()
		proj.speed = 26.0
		proj.max_range = 15.0 * _tree_mult(Effect.RANGE)
		proj.hit_radius = 1.0
		proj.damage = roundi(90.0 * mult)
		proj.ignore_armor = true
		proj.pierce = true
		proj.is_skill = true
		proj.chill_stacks = 2 + _tree_bonus(Effect.CHILL_STACKS)
		proj.freeze_mult = _tree_mult(Effect.FREEZE_DURATION)
		proj.frozen_bonus_mult = 1.5 * _tree_mult(Effect.FROZEN_DAMAGE)
		proj.color = Color(0.55, 0.65, 1.0)
		proj.projectile_scale = 1.2
		proj.direction = dir
		_player.get_parent().add_child(proj)
		proj.global_position = _player.global_position + Vector3.UP * 1.0 + dir * 0.7


# ==============================================================================
# SOLARION (BÜYÜCÜ / GÜNEŞ ATEŞİ) YETENEKLERİ
# ==============================================================================

func _cast_solarion_q(target_point: Vector3, mult: float, radius_mult: float) -> void:
	var dir: Vector3 = _flat_direction_to(target_point)
	_face_player(dir)
	var proj := SpellProjectile.new()
	proj.speed = 24.0
	proj.max_range = 15.5 * _tree_mult(Effect.RANGE)
	proj.hit_radius = 1.0
	proj.explode_radius = 2.8 * radius_mult
	proj.damage = roundi(85.0 * mult)
	proj.ignore_armor = true
	proj.is_skill = true
	proj.burn_dps = 14.0 * _tree_mult(Effect.BURN_DAMAGE)
	proj.burn_duration = 4.0
	proj.color = Color(1.0, 0.45, 0.12)
	proj.projectile_scale = 1.4
	proj.direction = dir
	_player.get_parent().add_child(proj)
	proj.global_position = _player.global_position + Vector3.UP * 1.05 + dir * 0.6


func _cast_solarion_w(target_point: Vector3, mult: float, radius_mult: float) -> void:
	var clamped: Vector3 = _clamp_point_in_range(target_point, 14.0 * _tree_mult(Effect.RANGE))
	_face_player(_flat_direction_to(clamped))
	var zone := AoeZone.new()
	zone.radius = 4.2 * radius_mult
	zone.delay_before_hit = 0.45
	zone.burst_damage = roundi(120.0 * mult)
	zone.save_dc = _get_save_dc()
	zone.ignore_armor = true
	zone.burn_dps = 14.0 * _tree_mult(Effect.BURN_DAMAGE)
	zone.burn_duration = 4.0
	zone.stun_on_burst = 0.9 * _tree_mult(Effect.STUN_DURATION)
	zone.color = Color(1.0, 0.72, 0.18)
	zone.spawn_pillar_on_burst = true
	_player.get_parent().add_child(zone)
	zone.global_position = Vector3(clamped.x, 0.0, clamped.z)


func _cast_solarion_e(target_point: Vector3, mult: float, radius_mult: float) -> void:
	var start: Vector3 = _player.global_position
	var dest: Vector3 = _resolve_dash_destination(target_point, 9.5 * _tree_mult(Effect.RANGE))
	_face_player(_flat_direction_to(dest))
	var blast_radius: float = 3.0 * radius_mult
	var dmg: int = roundi(60.0 * mult)

	for blast_pos: Vector3 in [start, dest]:
		VfxHelper.spawn_burst(_player.get_parent(), blast_pos, blast_radius, Color(1.0, 0.38, 0.18), 0.32)
		VfxHelper.spawn_ring(_player.get_parent(), blast_pos, blast_radius, Color(1.0, 0.6, 0.2), 0.4)
		for enemy: Enemy in _get_enemies_in_radius(blast_pos, blast_radius):
			enemy.health.take_damage(dmg, true, false)
			if enemy.status != null:
				enemy.status.apply_burn(14.0 * _tree_mult(Effect.BURN_DAMAGE), 4.0)

	VfxHelper.spawn_beam(_player.get_parent(), start, dest, 0.7, Color(1.0, 0.55, 0.18), 0.28)
	_teleport_player(dest)


func _cast_solarion_r(target_point: Vector3, mult: float, radius_mult: float) -> void:
	var clamped: Vector3 = _clamp_point_in_range(target_point, 13.0 * _tree_mult(Effect.RANGE))
	_face_player(_flat_direction_to(clamped))
	var zone := AoeZone.new()
	zone.radius = 6.0 * radius_mult
	zone.duration = 4.0 * _tree_mult(Effect.DURATION)
	zone.tick_interval = 0.5
	zone.tick_damage = roundi(48.0 * mult)
	zone.burst_damage = roundi(140.0 * mult)
	zone.save_dc = _get_save_dc()
	zone.ignore_armor = true
	zone.burn_dps = 18.0 * _tree_mult(Effect.BURN_DAMAGE)
	zone.burn_duration = 4.0
	zone.stun_on_burst = 1.1 * _tree_mult(Effect.STUN_DURATION)
	zone.pull_strength = 4.2 * _tree_mult(Effect.PULL)
	zone.spawn_sun_orb = true
	zone.spawn_pillar_on_burst = true
	zone.color = Color(1.0, 0.32, 0.08)
	_player.get_parent().add_child(zone)
	zone.global_position = Vector3(clamped.x, 0.0, clamped.z)


# ==============================================================================
# KORGATH (DÖVÜŞÇÜ / GÜREŞÇİ, issue #110) YETENEKLERİ
# Hepsi execute_skill'den çağrılır, yani sadece sunucuda çalışır.
# ==============================================================================

## Yetenek kullanılınca: 5 yük varsa harcar ve güç çarpanını döner, yoksa 1 yük ekler.
func _korgath_use_rage() -> float:
	var power: float = 1.0
	if passive_counter >= KORGATH_MAX_RAGE:
		passive_counter = 0
		power = KORGATH_RAGE_POWER
		# Aciz kahraman (canı 0 puanda) bedavaya kalkmasın (issue #85).
		if not _player.is_down():
			_player.health.heal(roundi(float(_player.health.max_health - _player.health.current_health) * KORGATH_RAGE_HEAL))
		VfxHelper.spawn_floating_text(_player.get_parent(), _player.global_position + Vector3.UP * 0.5, "ÖFKE PATLAMASI!", KORGATH_COLOR, true)
	else:
		passive_counter += 1
	passive_stacks_changed.emit(passive_counter, KORGATH_MAX_RAGE)
	return power


## Düşmanı noktaya çeker. part: aradaki yolun ne kadarı (1 = tamamı), noktayı geçmez.
func _pull_enemy_to(enemy: Enemy, point: Vector3, part: float) -> void:
	if enemy.status == null:
		return
	var way: Vector3 = point - enemy.global_position
	way.y = 0.0
	enemy.status.apply_knockback(way, way.length() * KNOCKBACK_DECAY * minf(part * _tree_mult(Effect.PULL), 1.0))


func _cast_korgath_q(target_point: Vector3, mult: float) -> void:
	var dir: Vector3 = _flat_direction_to(target_point)
	_face_player(dir)
	var origin: Vector3 = _player.global_position
	var reach: float = 4.5 * _tree_mult(Effect.RADIUS)
	var front: Vector3 = origin + dir * 1.6
	VfxHelper.spawn_beam(_player.get_parent(), origin + dir * reach, front, 1.8, KORGATH_COLOR, 0.3)
	VfxHelper.spawn_burst(_player.get_parent(), front, 2.0, KORGATH_COLOR, 0.35)

	var dmg: int = roundi(85.0 * mult)
	for enemy: Enemy in _get_enemies_in_radius(origin, reach):
		var to_enemy: Vector3 = enemy.global_position - origin
		to_enemy.y = 0.0
		if to_enemy.length_squared() < 0.01 or dir.dot(to_enemy.normalized()) >= 0.35:
			_pull_enemy_to(enemy, front, 0.8)
			_heavy_blow(enemy)
			enemy.health.take_damage(dmg, false, false)
			if enemy.status != null:
				enemy.status.apply_stun(0.8 * _tree_mult(Effect.STUN_DURATION))


func _cast_korgath_w(mult: float) -> void:
	var origin: Vector3 = _player.global_position
	var radius: float = 4.5 * _tree_mult(Effect.RADIUS)
	var shield_amount: int = roundi(160.0 * mult * _tree_mult(Effect.SHIELD))
	_player.health.apply_shield(shield_amount, 4.0 * _tree_mult(Effect.DURATION))
	VfxHelper.spawn_ring(_player.get_parent(), origin, radius, Color(0.72, 0.62, 0.55), 0.45)
	VfxHelper.spawn_floating_text(_player.get_parent(), origin + Vector3.UP * 0.4, "KALKAN +%d" % shield_amount, KORGATH_COLOR, true)
	for enemy: Enemy in _get_enemies_in_radius(origin, radius):
		enemy.health.take_damage(roundi(55.0 * mult), false, false)
		if enemy.status != null:
			enemy.status.apply_slow(0.3, 2.5)


func _cast_korgath_e(target_point: Vector3, mult: float) -> void:
	var start: Vector3 = _player.global_position
	var dest: Vector3 = _resolve_dash_destination(target_point, 8.0 * _tree_mult(Effect.RANGE))
	_face_player(_flat_direction_to(dest))
	VfxHelper.spawn_beam(_player.get_parent(), start, dest, 1.0, KORGATH_COLOR, 0.3)
	_teleport_player(dest)

	var radius: float = 3.4 * _tree_mult(Effect.RADIUS)
	VfxHelper.spawn_burst(_player.get_parent(), dest, radius, KORGATH_COLOR, 0.4)
	VfxHelper.spawn_ring(_player.get_parent(), dest, radius, KORGATH_COLOR, 0.45)
	var dmg: int = roundi(75.0 * mult)
	for enemy: Enemy in _get_enemies_in_radius(dest, radius):
		_pull_enemy_to(enemy, dest, 0.4)
		_heavy_blow(enemy)
		enemy.health.take_damage(dmg, false, false)
		if enemy.status != null:
			enemy.status.apply_stun(1.0 * _tree_mult(Effect.STUN_DURATION))


func _cast_korgath_r(target_point: Vector3, mult: float) -> void:
	var center: Vector3 = _clamp_point_in_range(target_point, 7.5 * _tree_mult(Effect.RANGE))
	_face_player(_flat_direction_to(center))
	var radius: float = 5.5 * _tree_mult(Effect.RADIUS)
	VfxHelper.spawn_pillar(_player.get_parent(), center, radius, KORGATH_COLOR, 0.6)
	VfxHelper.spawn_ring(_player.get_parent(), center, radius, KORGATH_COLOR, 0.6)
	var dmg: int = roundi(175.0 * mult)
	for enemy: Enemy in _get_enemies_in_radius(center, radius):
		_heavy_blow(enemy)
		enemy.health.take_damage(dmg, false, true)
		if enemy.status != null:
			enemy.status.apply_stun(1.8 * _tree_mult(Effect.STUN_DURATION))

	# Çatlak zemin
	var zone := AoeZone.new()
	zone.radius = radius
	zone.duration = 4.0 * _tree_mult(Effect.DURATION)
	zone.tick_interval = 0.5
	zone.tick_damage = roundi(28.0 * mult)
	zone.save_dc = _get_save_dc()
	zone.ignore_armor = false
	zone.color = KORGATH_COLOR
	_player.get_parent().add_child(zone)
	zone.global_position = Vector3(center.x, 0.0, center.z)


# ==============================================================================
# AELIRA (DESTEK, issue #111) YETENEKLERİ
# Hepsi execute_skill'den çağrılır, yani sadece sunucuda çalışır.
# ==============================================================================

## Ayaktaki kahramanlar (kendisi dahil). Yerdeki, Aciz ve ölü olanlar destek almaz.
func _get_standing_allies() -> Array[Player]:
	var result: Array[Player] = []
	for node: Node in get_tree().get_nodes_in_group("players"):
		var ally := node as Player
		if ally != null and not ally.health.is_dead() and not ally.is_down():
			result.append(ally)
	return result


func _aelira_heal(ally: Player, amount: int) -> void:
	_aelira_mark_ready = true
	var gained: int = ally.health.heal(amount)
	if gained > 0:
		VfxHelper.spawn_floating_text(_player.get_parent(), ally.global_position, "+%d" % gained, Color(0.35, 0.95, 0.45))


## Alandaki ayaktaki müttefiklere kalkan verir.
func _aelira_shield_allies(center: Vector3, radius: float, amount: int, duration: float) -> void:
	for ally: Player in _get_standing_allies():
		if _flat_dist(ally.global_position, center) <= radius:
			_aelira_mark_ready = true
			ally.health.apply_shield(amount, duration)
			VfxHelper.spawn_floating_text(_player.get_parent(), ally.global_position + Vector3.UP * 0.4, "KALKAN +%d" % amount, AELIRA_COLOR, true)


func _cast_aelira_q(target_point: Vector3, mult: float) -> void:
	var dir: Vector3 = _flat_direction_to(target_point)
	_face_player(dir)
	var start: Vector3 = _player.global_position
	var end: Vector3 = start + dir * 14.0 * _tree_mult(Effect.RANGE)
	var width: float = 1.6 * _tree_mult(Effect.RADIUS)
	VfxHelper.spawn_beam(_player.get_parent(), start, end, width, Color(0.45, 0.96, 0.70), 0.35)

	var heal_mult: float = mult * _tree_mult(Effect.HEAL)
	var reached_ally: bool = false
	for ally: Player in _get_standing_allies():
		var closest: Vector3 = _closest_point_on_segment_xz(ally.global_position, start, end)
		if ally != _player and _flat_dist(ally.global_position, closest) <= width:
			reached_ally = true
			_aelira_heal(ally, roundi(95.0 * heal_mult))
	if not reached_ally and not _player.is_down():
		_aelira_heal(_player, roundi(48.0 * heal_mult))

	for enemy: Enemy in _get_all_alive_enemies():
		var closest: Vector3 = _closest_point_on_segment_xz(enemy.global_position, start, end)
		if _flat_dist(enemy.global_position, closest) <= width:
			enemy.health.take_damage(roundi(65.0 * mult), true, false)
			if enemy.status != null:
				enemy.status.apply_slow(0.3, 2.5)


func _cast_aelira_w(target_point: Vector3, mult: float) -> void:
	var center: Vector3 = _clamp_point_in_range(target_point, 12.0 * _tree_mult(Effect.RANGE))
	_face_player(_flat_direction_to(center))
	var radius: float = 4.5 * _tree_mult(Effect.RADIUS)
	VfxHelper.spawn_burst(_player.get_parent(), center, radius, AELIRA_COLOR, 0.4)
	VfxHelper.spawn_ring(_player.get_parent(), center, radius, AELIRA_COLOR, 0.5)
	_aelira_shield_allies(center, radius, roundi(180.0 * mult * _tree_mult(Effect.SHIELD)), 4.0 * _tree_mult(Effect.DURATION))
	for enemy: Enemy in _get_enemies_in_radius(center, radius):
		enemy.health.take_damage(roundi(35.0 * mult), true, false)
		if enemy.status != null:
			enemy.status.apply_knockback(enemy.global_position - center, 10.0 * _tree_mult(Effect.KNOCKBACK))


func _cast_aelira_e(target_point: Vector3, mult: float) -> void:
	var center: Vector3 = _clamp_point_in_range(target_point, 13.0 * _tree_mult(Effect.RANGE))
	_face_player(_flat_direction_to(center))
	var zone := AoeZone.new()
	zone.radius = 4.0 * _tree_mult(Effect.RADIUS)
	zone.duration = 3.5 * _tree_mult(Effect.DURATION)
	zone.tick_interval = 0.5
	zone.tick_damage = roundi(22.0 * mult)
	zone.save_dc = _get_save_dc()
	zone.mana_per_tick_allies = 10
	zone.slow_percent = 0.4
	zone.mark_bonus = AELIRA_MARK_BONUS
	zone.color = AELIRA_COLOR
	_player.get_parent().add_child(zone)
	zone.global_position = Vector3(center.x, 0.0, center.z)


func _cast_aelira_r(target_point: Vector3, mult: float) -> void:
	var center: Vector3 = _clamp_point_in_range(target_point, 12.0 * _tree_mult(Effect.RANGE))
	_face_player(_flat_direction_to(center))
	var radius: float = 6.5 * _tree_mult(Effect.RADIUS)
	var color := Color(0.35, 0.95, 0.68)
	VfxHelper.spawn_pillar(_player.get_parent(), center, radius, color, 0.6)
	VfxHelper.spawn_ring(_player.get_parent(), center, radius, color, 0.6)
	_aelira_shield_allies(center, radius, roundi(150.0 * mult * _tree_mult(Effect.SHIELD)), 4.0)
	for enemy: Enemy in _get_enemies_in_radius(center, radius):
		enemy.health.take_damage(roundi(85.0 * mult), true, false)
		if enemy.status != null:
			enemy.status.apply_knockback(enemy.global_position - center, 11.0 * _tree_mult(Effect.KNOCKBACK))
			enemy.status.apply_stun(1.2 * _tree_mult(Effect.STUN_DURATION))

	# Şafak sunağı
	var zone := AoeZone.new()
	zone.radius = radius
	zone.duration = 5.0 * _tree_mult(Effect.DURATION)
	zone.tick_interval = 0.5
	zone.tick_damage = 0
	zone.heal_allies = true
	zone.heal_per_tick = roundi(36.0 * mult * _tree_mult(Effect.HEAL))
	zone.color = color
	_player.get_parent().add_child(zone)
	zone.global_position = Vector3(center.x, 0.0, center.z)


# ==============================================================================
# YARDIMCILAR
# ==============================================================================

## Alan büyülerinin Ref kurtarma zorluğu (issue #81). Stat sistemi kapalıysa 0: kurtarma yok.
func _get_save_dc() -> int:
	return _player.stat_block.get_save_dc() if _player.stat_block != null else 0


func _get_passive_max() -> int:
	if hero == null:
		return 0
	if hero.id == "barok":
		return 4
	if hero.id == "solarion":
		return 3
	if hero.id == "korgath":
		return KORGATH_MAX_RAGE
	return 0


func _flat_direction_to(point: Vector3) -> Vector3:
	var diff: Vector3 = point - _player.global_position
	diff.y = 0.0
	if diff.length_squared() < 0.0001:
		return -_player.global_transform.basis.z
	return diff.normalized()


func _face_player(dir: Vector3) -> void:
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() > 0.0001:
		_player.rotation.y = atan2(-flat.x, -flat.z)


func _clamp_point_in_range(point: Vector3, max_range: float) -> Vector3:
	var offset: Vector3 = point - _player.global_position
	offset.y = 0.0
	if offset.length() > max_range:
		offset = offset.normalized() * max_range
	return Vector3(_player.global_position.x + offset.x, 0.0, _player.global_position.z + offset.z)


func _resolve_dash_destination(target_point: Vector3, max_range: float) -> Vector3:
	var desired: Vector3 = _clamp_point_in_range(target_point, max_range)
	var world_3d: World3D = _player.get_world_3d()
	if world_3d != null:
		var nav_map: RID = world_3d.navigation_map
		if nav_map.is_valid():
			var safe: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, desired)
			return Vector3(safe.x, _player.global_position.y, safe.z)
	return desired


func _teleport_player(dest: Vector3) -> void:
	_player.global_position = dest
	_player.sync_navigation_after_dash(dest)


func _get_all_alive_enemies() -> Array[Enemy]:
	var result: Array[Enemy] = []
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy != null and is_instance_valid(enemy) and not enemy.health.is_dead():
			result.append(enemy)
	return result


func _get_enemies_in_radius(center: Vector3, radius: float) -> Array[Enemy]:
	var result: Array[Enemy] = []
	var r_sq: float = radius * radius
	for enemy: Enemy in _get_all_alive_enemies():
		var offset: Vector3 = enemy.global_position - center
		offset.y = 0.0
		if offset.length_squared() <= r_sq:
			result.append(enemy)
	return result


func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _closest_point_on_segment_xz(p: Vector3, a: Vector3, b: Vector3) -> Vector3:
	var ab := Vector2(b.x - a.x, b.z - a.z)
	var len_sq: float = ab.length_squared()
	if len_sq < 0.0001:
		return a
	var ap := Vector2(p.x - a.x, p.z - a.z)
	var t: float = clampf(ap.dot(ab) / len_sq, 0.0, 1.0)
	return Vector3(a.x + ab.x * t, a.y, a.z + ab.y * t)
