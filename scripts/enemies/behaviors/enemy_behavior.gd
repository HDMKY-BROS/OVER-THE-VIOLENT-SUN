class_name EnemyBehavior
extends RefCounted
## Düşman davranış profili (issue #86). Bu temel sınıf "Koşucu"dur: en yakın hedefe düz koşar,
## menzile girince durup vurur. Diğer profiller bundan türer ve sadece değişen kararı yeniden yazar.
##
## Enemy.behavior boşsa düşman bunların hiçbirini kullanmaz, eskisi gibi davranır (bridge_01,
## Arena, kampanya). Profili sadece combat_test_01'deki HordeDirector takar.
##
## Ağ notu: bütün yöntemler sadece sunucuda çağrılır (Enemy._physics_process).

## Hedef bu aralıkla yeniden aranır (performans). Hedef ölürse beklenmez.
const SEARCH_INTERVAL: float = 0.5
## Kaçınmada Duvar'a (1.0) yol verilsin.
const AVOIDANCE_PRIORITY: float = 0.5

var _enemy: Enemy
var _current_target: Node3D
var _search_timer: float = 0.0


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
	_search_timer -= _enemy.repath_interval
	if _search_timer <= 0.0 or not is_instance_valid(_current_target) or not _enemy._is_target_valid(_current_target):
		_search_timer = SEARCH_INTERVAL
		_current_target = pick_target()
	return _current_target


## Her fizik karesinde çağrılır (sersem ya da donmuşken çağrılmaz).
func tick(_delta: float) -> void:
	pass


# --- Profillerin değiştirdiği kararlar ---

func pick_target() -> Node3D:
	return _enemy._find_nearest_target()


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


## Saldırdı (ıska da sayılır).
func attacked() -> void:
	pass


func damaged() -> void:
	pass


# --- Yardımcılar ---

## Yaşayan, saldırılabilir oyuncular.
func _get_players(include_lying: bool) -> Array[Player]:
	var result: Array[Player] = []
	for node: Node in _enemy.get_tree().get_nodes_in_group(&"players"):
		var player := node as Player
		if player != null and _enemy._is_target_valid(player) and (include_lying or not player.is_lying()):
			result.append(player)
	return result


func _flat_offset(from: Vector3, to: Vector3) -> Vector3:
	return Vector3(to.x - from.x, 0.0, to.z - from.z)
