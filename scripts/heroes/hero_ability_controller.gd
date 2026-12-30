class_name HeroAbilityController
extends Node
## Kahramanın pasif ve aktif Q / W / E / R yeteneklerini yürütür: mana, bekleme süresi, yetenek ağacı.
## Yeteneklerin kendisi kahraman başına ayrı dosyadadır: scripts/heroes/abilities/ (HeroAbilityKit).
##
## Ağ notu: bekleme süreleri, mana tüketimi, hasar ve durum etkileri yalnızca sunucuda hesaplanır
## (multiplayer.is_server()).
##
## Yetenek ağacı (issue #84): Q/W/E/R'de ağaçta takılı yetenekler durur, sayıları ağaç değiştirir.
## Stat sistemi kapalı haritalarda (kampanya, bridge_01) ağaç yoktur, bütün çarpanlar 1 kalır.
## Ağacın doğrusu sunucudadır. Co-op'ta kahramanın sahibine gösterim kopyası gider
## (Player.net_build, StatSync): HUD takılı yetenekleri gösterir. Diğer oyunculara gitmez.

const Effect = SkillModifier.Effect

## Aelira'nın Av İşareti pasifi (issue #111). Player da okuduğu için AeliraKit'te değil, burada.
const AELIRA_MARK_BONUS: float = 0.15
const AELIRA_MARK_SECONDS: float = 4.0

## Hazırlıkta hedefe dönüş, normal dönüşün kaç katı.
const CAST_TURN_BOOST: float = 3.0
## Atılma izinin (ateş, buz) aralığı (sn).
const DASH_TRAIL_INTERVAL: float = 0.05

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
## Arınmanın kalan beklemesi (issue #189). Yeteneğin beklemesinden ayrıdır, ağaç onu kısaltmaz.
var cleanse_left: float = 0.0
var passive_counter: int = 0

var player: Player
## Aktif kahramanın pasifi ve yetenekleri. setup çağrılana kadar null.
var _kit: HeroAbilityKit
## Yuva -> ağaçla değişmiş yetenek, boş yuvada null. Ağaç yoksa dizi boştur.
var _tree_skills: Array[ArpgSkillData] = []
## Takılı olmayan yeteneklerin kalan beklemesi: id -> saniye. Yer değiştirmek beklemeyi sıfırlamasın.
var _stored_cooldowns: Dictionary[String, float] = {}
## Şu an çalışan yeteneğin ağaç düğümü. Ağaç yoksa null.
var _cast_node: SkillTreeNode
## Şu anki ağır darbenin kalan kombo hakkı (Combo).
var _combos_left: int = 0

# Yetenek kullanımı (sunucuda): hazırlık -> büyünün çıkışı -> E'lerde atılma.
## Kullanılan yetenek. null: kullanılmıyor.
var _cast_skill: ArpgSkillData
var _cast_target: Vector3 = Vector3.ZERO
var _cast_power: float = 1.0
var _cast_radius: float = 1.0
## Büyünün çıkmasına kalan süre.
var _cast_timer: float = 0.0
var _is_dashing: bool = false
var _dash_from: Vector3 = Vector3.ZERO
var _dash_to: Vector3 = Vector3.ZERO
var _dash_elapsed: float = 0.0
var _dash_duration: float = 0.0
## Yere inince çağrılır (varış darbesi).
var _dash_landing: Callable
## İzin rengi, saydamsa iz yok.
var _dash_trail: Color = Color.TRANSPARENT
var _dash_trail_timer: float = 0.0
var _health_regen_accum: float = 0.0
var _cd_emit_timer: float = 0.0


func setup(p_player: Player, p_hero: ArpgHeroData, level: int = 1, reset_mana: bool = true) -> void:
	var same_hero: bool = hero != null and p_hero != null and hero.id == p_hero.id
	player = p_player
	hero = p_hero
	var level_scale: float = 1.0 + float(maxi(level - 1, 0)) * 0.08
	if player.stat_block != null:
		level_scale *= player.stat_block.get_tree_multiplier(Effect.MAX_MANA)
	max_mana = p_hero.max_mana * level_scale
	mana_regen = p_hero.mana_regen
	health_regen = p_hero.health_regen
	if reset_mana:
		current_mana = max_mana
	else:
		current_mana = minf(current_mana, max_mana)

	if not same_hero:
		cancel_cast()
	if reset_mana or not same_hero:
		reset_cooldowns()
		if not same_hero:
			_kit = _create_kit(hero.id)
		_kit.reset_passive()
	max_cooldowns = [0.0, 5.0, 10.0, 8.0, 25.0]
	for i: int in mini(p_hero.skills.size(), 5):
		max_cooldowns[i] = p_hero.skills[i].cooldown
	refresh_tree()

	mana_changed.emit(current_mana, max_mana)
	cooldowns_changed.emit(cooldowns.duplicate(), max_cooldowns.duplicate())
	emit_passive_stacks()


func _create_kit(hero_id: String) -> HeroAbilityKit:
	match hero_id:
		"barok":
			return BarokKit.new(self)
		"veyra":
			return VeyraKit.new(self)
		"solarion":
			return SolarionKit.new(self)
		"korgath":
			return KorgathKit.new(self)
		"aelira":
			return AeliraKit.new(self)
	return HeroAbilityKit.new(self)


func reset_cooldowns() -> void:
	cooldowns = [0.0, 0.0, 0.0, 0.0, 0.0]
	_stored_cooldowns.clear()
	cleanse_left = 0.0


func _get_tree_state() -> SkillTreeState:
	return player.stat_block.tree if player != null and player.stat_block != null else null


## Ağaçta seçilen arınmanın temizlediği etkiler. Boş: arınma yok.
func get_cleanses() -> Array[HeroStatusEffects.Kind]:
	var tree: SkillTreeState = _get_tree_state()
	if tree == null:
		return []
	return tree.get_cleanses()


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
	if not multiplayer.is_server() or player == null or player.health.is_dead():
		return

	# Mana yenilenmesi
	if current_mana < max_mana:
		current_mana = minf(current_mana + mana_regen * mana_regen_multiplier * delta, max_mana)
		mana_changed.emit(current_mana, max_mana)

	# Can yenilenmesi
	# Yere düşen (Aciz dahil) kendiliğinden iyileşmez, yoksa herkes bedavaya kalkardı (issue #85).
	if health_regen > 0.0 and not player.is_down() and player.health.current_health < player.health.max_health:
		_health_regen_accum += health_regen * delta
		if _health_regen_accum >= 1.0:
			var whole: int = int(_health_regen_accum)
			_health_regen_accum -= float(whole)
			player.health.heal(whole)

	# Bekleme süreleri
	var any_active: bool = false
	for i: int in 5:
		if cooldowns[i] > 0.0:
			cooldowns[i] = maxf(cooldowns[i] - delta, 0.0)
			any_active = true
	if cleanse_left > 0.0:
		cleanse_left = maxf(cleanse_left - delta, 0.0)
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


## Yeteneğin kitteki sayı tablosu, açıklama metni için (issue #145). Yetenek yoksa boş.
func get_skill_numbers(skill_id: String) -> Dictionary:
	return _kit.get_numbers().get(skill_id, {}) if _kit != null else {}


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
	_kit.on_auto_attack_hit(target_enemy)


## Sunucuda çalışır: menzilli normal saldırı atılırken Player sorar. Aelira'nın işareti hazırsa harcar.
## Menzilli kahramanlarda on_auto_attack_hit çalışmaz, işareti mermi taşır.
func take_mark_shot() -> bool:
	if not multiplayer.is_server() or _kit == null:
		return false
	return _kit.take_mark_shot()


## Yetenek kullanılıyor mu (hazırlık ya da atılma)? Bu sırada kahraman yürümez ve vurmaz.
func is_casting() -> bool:
	return _cast_skill != null


## Atılma yeteneğiyle yolda mı?
func is_dashing() -> bool:
	return _is_dashing


## Kullanılan yeteneğin id'si, yoksa boş.
func get_casting_id() -> String:
	return _cast_skill.id if _cast_skill != null else ""


## Sunucuda çalışır: Q/W/E/R (slot 1..4) yeteneğini başlatır; mana ve bekleme süresi hemen harcanır.
## Büyü hazırlık bitince, advance_cast içinde çıkar. E'lerde hazırlık yoktur, atılma hemen başlar.
func begin_cast(slot_index: int, target_point: Vector3, damage_scale: float = 1.0) -> bool:
	if not multiplayer.is_server() or player == null or player.health.is_dead():
		return false
	if is_casting() or not can_cast(slot_index):
		return false

	var skill: ArpgSkillData = get_skill(slot_index)
	current_mana = maxf(current_mana - skill.mana_cost, 0.0)
	cooldowns[slot_index] = skill.cooldown
	max_cooldowns[slot_index] = skill.cooldown
	mana_changed.emit(current_mana, max_mana)
	cooldowns_changed.emit(cooldowns.duplicate(), max_cooldowns.duplicate())

	var prep: Dictionary = _kit.prepare_cast(slot_index, skill)
	var mult: float = damage_scale * float(prep["power"])
	var tree: SkillTreeState = _get_tree_state()
	_cast_node = tree.get_equipped(slot_index) if tree != null else null
	if _cast_node != null:
		mult *= tree.get_power_multiplier(_cast_node)
	_cast_skill = skill
	_cast_target = target_point
	_cast_power = mult
	_cast_radius = float(prep["radius"]) * tree_mult(Effect.RADIUS)
	_cast_timer = 0.0 if skill.target_type == ArpgSkillData.TargetType.DASH else player.get_cast_windup(skill.id)
	return true


## Sunucuda çalışır, Player her fizik karesinde çağırır: hazırlığı ve atılmayı ilerletir.
## Bitince (büyü çıktı ya da kahraman yere indi) true döner.
func advance_cast(delta: float) -> bool:
	if _is_dashing:
		_advance_dash(delta)
	else:
		_cast_timer -= delta
		if flat_dist(_cast_target, player.global_position) > 0.1:
			player._turn_towards(_cast_target - player.global_position, delta * CAST_TURN_BOOST)
		if _cast_timer > 0.0:
			return false
		reset_combos()
		# Atılma yetenekleri burada start_dash çağırır.
		_kit.cast_skill(_cast_skill.id, _cast_target, _cast_power, _cast_radius)
	if _is_dashing:
		return false
	_cast_skill = null
	return true


## Sunucuda çalışır: ölüm, yere düşme ve kahraman değişimi yeteneği bırakır. Mana geri gelmez.
func cancel_cast() -> void:
	if _is_dashing:
		# Yarım kalan atılma duvarın içinde bitmesin.
		_is_dashing = false
		var nav_map: RID = player.get_world_3d().navigation_map
		if NavigationServer3D.map_get_iteration_id(nav_map) != 0:
			var safe: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, player.global_position)
			player.global_position = Vector3(safe.x, player.global_position.y, safe.z)
		player.sync_navigation_after_dash(player.global_position)
	_cast_skill = null


## Sunucuda çalışır: kahramanı dest'e atılma animasyonu süresince götürür. Yol üstünde takılmaz,
## varışta tam dest'e oturur ve on_landing çağrılır.
func start_dash(dest: Vector3, on_landing: Callable, trail: Color = Color.TRANSPARENT) -> void:
	# Eski yürüme emri düşer; atılırken verilen yeni emir varışta devam eder.
	player.sync_navigation_after_dash(dest)
	_is_dashing = true
	_dash_from = player.global_position
	_dash_to = dest
	_dash_elapsed = 0.0
	_dash_duration = maxf(player.get_cast_windup(_cast_skill.id), 0.01)
	_dash_landing = on_landing
	_dash_trail = trail
	_dash_trail_timer = 0.0


## Sunucuda çalışır: kahraman başka bir yere taşındı (geçit, engel alanı); atılma orada biter.
func interrupt_dash() -> void:
	if _is_dashing:
		_dash_to = player.global_position
		_dash_elapsed = _dash_duration


func _advance_dash(delta: float) -> void:
	_dash_elapsed += delta
	if _dash_elapsed < _dash_duration:
		# Hızlı çıkar, varışta hafif yavaşlar.
		player.global_position = _dash_from.lerp(_dash_to, 1.0 - pow(1.0 - _dash_elapsed / _dash_duration, 1.25))
		_dash_trail_timer -= delta
		if _dash_trail.a > 0.0 and _dash_trail_timer <= 0.0:
			_dash_trail_timer = DASH_TRAIL_INTERVAL
			VfxHelper.spawn_burst(world_parent(), player.global_position, 0.7, _dash_trail, 0.4)
		return
	player.global_position = _dash_to
	_is_dashing = false
	_dash_landing.call()


## Çalışan yeteneğin ağaçtan gelen çarpanı. Ağaç yoksa 1.
func tree_mult(effect: Effect) -> float:
	return _get_tree_state().get_skill_multiplier(_cast_node, effect) if _cast_node != null else 1.0


## Çalışan yeteneğin ağaçtan gelen tam sayı eki (sekme, Ayaz yükü, mermi). Ağaç yoksa 0.
func tree_bonus(effect: Effect) -> int:
	return roundi(_get_tree_state().sum_skill(_cast_node, effect)) if _cast_node != null else 0


# ==============================================================================
# KİTLERİN KULLANDIĞI ORTAK YARDIMCILAR
# ==============================================================================

## Efektlerin, mermilerin ve alanların eklendiği düğüm.
func world_parent() -> Node:
	return player.get_parent()


func emit_passive_stacks() -> void:
	passive_stacks_changed.emit(passive_counter, _get_passive_max())


## Yeni bir ağır darbe başlıyor: kombo hakkını doldurur (Combo).
func reset_combos() -> void:
	_combos_left = Combo.MAX_PER_BLOW


## Sunucuda çalışır: ağır darbe değdi, hasardan önce çağrılır. Donmuşu parçalar, yananı patlatır.
## Stat sistemi kapalı haritalarda (Arena, kampanya) hiçbir şey yapmaz.
func heavy_blow(enemy: Enemy) -> void:
	if player.stat_block != null and _combos_left > 0:
		_combos_left -= Combo.detonate(enemy, player.get_skill_scale(), _combos_left)


func add_threat(points: float) -> void:
	var threat: Threat = Threat.find(player)
	if threat != null:
		threat.add_skill_threat(points)


## Alan büyülerinin Ref kurtarma zorluğu (issue #81). Stat sistemi kapalıysa 0: kurtarma yok.
func get_save_dc() -> int:
	return player.stat_block.get_save_dc() if player.stat_block != null else 0


func _get_passive_max() -> int:
	return _kit.get_passive_max() if _kit != null else 0


func flat_direction_to(point: Vector3) -> Vector3:
	var diff: Vector3 = point - player.global_position
	diff.y = 0.0
	if diff.length_squared() < 0.0001:
		return -player.global_transform.basis.z
	return diff.normalized()


func face_player(dir: Vector3) -> void:
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() > 0.0001:
		player.rotation.y = atan2(-flat.x, -flat.z)


func clamp_point_in_range(point: Vector3, max_range: float) -> Vector3:
	var offset: Vector3 = point - player.global_position
	offset.y = 0.0
	if offset.length() > max_range:
		offset = offset.normalized() * max_range
	return Vector3(player.global_position.x + offset.x, 0.0, player.global_position.z + offset.z)


func resolve_dash_destination(target_point: Vector3, max_range: float) -> Vector3:
	var desired: Vector3 = clamp_point_in_range(target_point, max_range)
	var world_3d: World3D = player.get_world_3d()
	if world_3d != null:
		var nav_map: RID = world_3d.navigation_map
		if nav_map.is_valid():
			var safe: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, desired)
			return Vector3(safe.x, player.global_position.y, safe.z)
	return desired


func get_all_alive_enemies() -> Array[Enemy]:
	var result: Array[Enemy] = []
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy != null and is_instance_valid(enemy) and not enemy.health.is_dead():
			result.append(enemy)
	return result


## Ayaktaki kahramanlar (kendisi dahil). Yerdeki, Aciz ve ölü olanlar destek almaz.
func get_standing_allies() -> Array[Player]:
	var result: Array[Player] = []
	for node: Node in get_tree().get_nodes_in_group("players"):
		var ally := node as Player
		if ally != null and not ally.health.is_dead() and not ally.is_down():
			result.append(ally)
	return result


func get_enemies_in_radius(center: Vector3, radius: float) -> Array[Enemy]:
	var result: Array[Enemy] = []
	var r_sq: float = radius * radius
	for enemy: Enemy in get_all_alive_enemies():
		var offset: Vector3 = enemy.global_position - center
		offset.y = 0.0
		if offset.length_squared() <= r_sq:
			result.append(enemy)
	return result


func flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func closest_point_on_segment_xz(p: Vector3, a: Vector3, b: Vector3) -> Vector3:
	var ab := Vector2(b.x - a.x, b.z - a.z)
	var len_sq: float = ab.length_squared()
	if len_sq < 0.0001:
		return a
	var ap := Vector2(p.x - a.x, p.z - a.z)
	var t: float = clampf(ap.dot(ab) / len_sq, 0.0, 1.0)
	return Vector3(a.x + ab.x * t, a.y, a.z + ab.y * t)
