class_name EnemyBehavior
extends RefCounted
## Düşman davranış profili (issue #86). Bu temel sınıf "Koşucu"dur: hedefe düz koşar,
## menzile girince durup vurur. Diğer profiller bundan türer ve sadece değişen kararı yeniden yazar.
##
## Enemy.behavior boşsa düşman bunların hiçbirini kullanmaz, eskisi gibi davranır (bridge_01,
## Arena, kampanya). Profili sadece combat_test_01'deki HordeDirector takar.
##
## Hedef, yakınlık ve tehdide göre seçilir (issue #87, StatRules.threat_score): işini yapan tank düşmanı
## üstüne çeker. Kâğıtlı goblin tehdide bakmaz, en yakın kahramana gider (issue #147): tank onu yeteneği ve
## yeriyle çeker. Sıra: meydan okuma (taunt), kışkırtma (provoke), takımın hedefi (Squad), profilin kendi seçimi.
##
## Ağ notu: bütün yöntemler sadece sunucuda çağrılır (Enemy._physics_process).

## Hedef bu aralıkla yeniden aranır (performans). Hedef ölürse beklenmez.
const SEARCH_INTERVAL: float = 0.5
## Kaçınmada Duvar'a (1.0) yol verilsin.
const AVOIDANCE_PRIORITY: float = 0.5

var _enemy: Enemy
var _current_target: Node3D
var _search_timer: float = 0.0
## Meydan okuyan oyuncu. Oyundan çıkmış olabilir.
var _taunter: Variant = null
var _taunt_time: float = 0.0
## Son kışkırtan oyuncu. Oyundan çıkmış olabilir.
var _provoker: Variant = null
var _provoke_time: float = 0.0
## Koordineli dalgadaki takımı. Yoksa null.
var squad: Squad
## Kaotik dalga (issue #147): hedefini sık sık yeniden seçer.
var is_chaotic: bool = false
var _chaos_timer: float = 0.0
## Kaotik düşmanın rastgele seçtiği kahraman. null: kendi kuralını izliyor. Oyundan çıkmış olabilir.
var _chaos_target: Variant = null


## Düşman hazır olunca bir kez çağrılır.
func setup(enemy: Enemy) -> void:
	_enemy = enemy
	# Bütün düşmanlar aynı karede hedef aramasın.
	_search_timer = randf() * SEARCH_INTERVAL
	_enemy._nav_agent.avoidance_priority = AVOIDANCE_PRIORITY


## Profil değişirken çağrılır: düşmanda bıraktığı izi geri alır.
func removed() -> void:
	_enemy._nav_agent.avoidance_priority = 1.0


## Enemy.repath_interval'da bir çağrılır, hedefi döndürür (yoksa null).
func update_target() -> Node3D:
	var provoker: Player = _tick_provoke()  # Meydan okuma sürerken de işler.
	if _taunt_time > 0.0:
		_taunt_time -= _enemy.repath_interval
		if is_instance_valid(_taunter) and _enemy._is_target_valid(_taunter):
			_current_target = _taunter
			return _current_target
		_taunt_time = 0.0
	if provoker != null:
		_current_target = provoker
		return _current_target
	var shared: Node3D = squad.get_shared_target(_enemy) if squad != null else null
	if shared != null:
		_current_target = shared
		return _current_target
	_search_timer -= _enemy.repath_interval
	if _search_timer <= 0.0 or not is_instance_valid(_current_target) or not _enemy._is_target_valid(_current_target):
		_search_timer = SEARCH_INTERVAL
		_current_target = _pick_chaotic_target() if is_chaotic else pick_target()
	return _current_target


## Hedefi süre boyunca bu oyuncuya kilitler. Etkilenmeyen profilde false döner.
func taunt(player: Player, seconds: float) -> bool:
	if not can_be_taunted() and not _enemy.is_tauntable:
		return false
	_taunter = player
	_taunt_time = seconds
	_enemy._repath_timer = 0.0
	return true


## Hedefi kısa süre bu oyuncuya çevirir (issue #147). Meydan okuma bitmeden geçerli olmaz, son kışkırtan kazanır.
func provoke(player: Player, seconds: float) -> void:
	if not can_be_taunted() and not _enemy.is_tauntable:
		return
	_provoker = player
	_provoke_time = seconds
	if _enemy._target != player:
		_enemy._repath_timer = 0.0


## Meydan okuma ya da kışkırtma sürüyor.
func is_pulled() -> bool:
	return _taunt_time > 0.0 or _provoke_time > 0.0


## Süreyi işletir. Kışkırtma sürüyorsa kışkırtanı, yoksa null döner.
func _tick_provoke() -> Player:
	if _provoke_time <= 0.0:
		return null
	_provoke_time -= _enemy.repath_interval
	if is_instance_valid(_provoker) and _enemy._is_target_valid(_provoker):
		return _provoker
	_provoke_time = 0.0
	return null


## Kaotik: arada bir kendi kuralını bırakıp yakındaki kahramanlardan rastgele birine takılır.
func _pick_chaotic_target() -> Node3D:
	var tuning: SquadTuning = SquadTuning.get_tuning()
	var near: Array[Player] = []
	var nearest: Node3D = _enemy._find_nearest_target()
	if nearest is Player:
		var reach: float = _flat_offset(_enemy.global_position, nearest.global_position).length() + tuning.chaos_reach
		near = _get_players().filter(func(player: Player) -> bool:
			return _flat_offset(_enemy.global_position, player.global_position).length() <= reach)
	_chaos_timer -= SEARCH_INTERVAL
	if _chaos_timer <= 0.0:
		_chaos_timer = randf_range(tuning.chaos_min_seconds, tuning.chaos_max_seconds)
		_chaos_target = near.pick_random() if near.size() > 1 and randf() < tuning.chaos_chance else null
	if is_instance_valid(_chaos_target) and _chaos_target in near:
		return _chaos_target
	return pick_target()


# --- Takım emri (Squad): toplanırken ve dağılırken profilin kararlarından önce gelir ---

func is_ordered() -> bool:
	return squad != null and squad.has_order()


func get_order_point() -> Vector3:
	return squad.get_order_point(_enemy)


## Emir varken tick yerine çağrılır. Toplanan takım kahramana bakar.
func tick_order(delta: float) -> void:
	if squad.is_gathering() and _enemy._target != null and _enemy._nav_agent.is_navigation_finished():
		_enemy._face(_enemy._target.global_position - _enemy.global_position, delta)


## Her fizik karesinde çağrılır (sersem ya da donmuşken çağrılmaz).
func tick(_delta: float) -> void:
	pass


# --- Profillerin değiştirdiği kararlar ---

## Tehdidi yüksek oyuncu daha yakınmış gibi sayılır. Kâğıtlı goblinde tehdit sayılmaz, sadece uzaklığa bakılır.
func pick_target() -> Node3D:
	var nearest: Node3D = _enemy._find_nearest_target()
	var players: Array[Player] = _get_players()
	# Yakındaki sivil, rakip düşman ve ayakta tek kalan oyuncu için eski kural geçerli.
	if not (nearest is Player) or players.size() < 2:
		return nearest
	var highest: float = 0.0
	if _enemy.sheet_level <= 0:
		for player: Player in players:
			highest = maxf(highest, _get_threat(player))
	var best: Player = null
	var best_score: float = INF
	for player: Player in players:
		var distance: float = _flat_offset(_enemy.global_position, player.global_position).length()
		var score: float = StatRules.threat_score(distance, _get_threat(player), highest, player == _current_target)
		if score < best_score:
			best_score = score
			best = player
	return best


## false: Meydan okuma işlemez (kâğıdında "meydan okunabilir" açık düşman hariç).
func can_be_taunted() -> bool:
	return true


## Enemy.repath_interval'da bir çağrılır: yürünecek nokta.
func get_move_point(target: Node3D) -> Vector3:
	return target.global_position


## Hedef saldırı menzilindeyken dursun mu? false: yürümeye devam eder.
func holds_position(_target: Node3D) -> bool:
	return true


func can_attack(_target: Node3D) -> bool:
	return true


func get_speed_multiplier() -> float:
	return 1.0


## true: Enemy'nin boss tipine bağlı eski alan darbesi çalışmaz, özel saldırıları profil yapar (issue #159).
func replaces_specials() -> bool:
	return false


## true: dönmeyi profil yapar, Enemy hedefe ya da yürüdüğü yöne kendisi dönmez.
func controls_facing() -> bool:
	return false


## Bu kahramandan gelen hasarın çarpanı (Combo.get_damage_multiplier sorar).
func get_damage_taken_multiplier(_attacker: Node3D) -> float:
	return 1.0


## Son hasarı kalkan mı karşıladı? Bir kez true döner, sesi buna göre çalınır (issue #160).
func consume_block() -> bool:
	return false


## Enemy.retune yaşayan düşmanın sayılarını yeniden yazdı.
func retuned() -> void:
	pass


## Saldırdı (ıska da sayılır).
func attacked() -> void:
	pass


func damaged() -> void:
	pass


## Düşman öldü, birazdan silinecek.
func died() -> void:
	pass


# --- Yardımcılar ---

## Saldırılabilir, yani ayaktaki oyuncular.
func _get_players() -> Array[Player]:
	var result: Array[Player] = []
	for node: Node in _enemy.get_tree().get_nodes_in_group(&"players"):
		var player := node as Player
		if player != null and _enemy._is_target_valid(player):
			result.append(player)
	return result


func _get_threat(player: Player) -> float:
	var threat: Threat = Threat.find(player)
	return threat.value if threat != null else 0.0


func _flat_offset(from: Vector3, to: Vector3) -> Vector3:
	return Vector3(to.x - from.x, 0.0, to.z - from.z)
