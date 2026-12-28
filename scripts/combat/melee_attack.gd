class_name MeleeAttack
extends Node
## Yakın dövüş saldırı bileşeni. Hasar, saldırı hızı ve menzil burada,
## Inspector'dan ayarlanır. Oyuncu ve düşman aynı bileşeni kullanır.
##
## Bu bileşen kendi başına kimseye saldırmaz. Sahibi (Player, Enemy)
## hedefin menzilde olup olmadığını is_in_range() ile sorar, sonra
## try_attack() çağırır. Bekleme süresi (saldırı hızı) burada tutulur.
##
## Ağ notu: hasar sadece sunucuda verilir (multiplayer.is_server()).

## Her vuruşta verilen hasar.
@export_range(1, 1000, 1) var damage: int = 10

## Saniyede kaç vuruş yapılır. 2 ise yarım saniyede bir vurur.
@export_range(0.1, 10.0, 0.1, "suffix:vuruş/s") var attack_speed: float = 1.0

## Geçici hız çarpanı (Şef'in hızlandırması, issue #147). attack_speed'e yazılmaz, sadece sunucuda anlamlı.
var speed_multiplier: float = 1.0

## Saldırı menzili. Saldıranın ve hedefin merkezleri arasındaki yatay mesafe.
## Kapsüller 0.4 m yarıçaplı olduğu için 0.8 m'nin altı değmeden vuramaz.
@export_range(0.5, 20.0, 0.1, "suffix:m") var attack_range: float = 1.5

## Son vuruş isabet etti mi? Pasif ve can emme gibi "vurunca" etkileri buna bakar (issue #81).
var last_attack_hit: bool = true

var _cooldown: float = 0.0


## Sunucuda çalışır: bekleme süresini azaltır.
func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	if _cooldown > 0.0:
		_cooldown -= delta


## Hedef menzilde mi? Yükseklik farkı sayılmaz. tolerance: menzile eklenen pay (m).
func is_in_range(attacker: Node3D, target: Node3D, tolerance: float = 0.0) -> bool:
	var offset: Vector3 = target.global_position - attacker.global_position
	offset.y = 0.0
	return offset.length() <= attack_range + tolerance


## Sunucuda anlamlıdır: sıradaki vuruşa kalan süre (sn). Player silahı bu bitmeden savurmaya başlar.
func get_cooldown() -> float:
	return maxf(_cooldown, 0.0)


## Sunucuda çalışır: bekleme bitmişse hedefe hasar verir.
## Vuruş yapıldıysa (ıska olsa bile) true döner, isabet için last_attack_hit'e bakılır.
func try_attack(target_health: Health) -> bool:
	if not multiplayer.is_server():
		return false
	if _cooldown > 0.0 or target_health == null or target_health.is_dead():
		return false

	var target := target_health.get_parent() as Node3D
	# Yoğun dumanda ıska (SmokeCover), dumansız haritada etkisiz.
	last_attack_hit = not _misses_in_smoke(target) and CombatStats.roll_hit(CombatStats.get_melee_bonus_against(get_parent(), target), target)
	if last_attack_hit:
		target_health.take_damage(damage)
	_cooldown = 1.0 / (attack_speed * speed_multiplier)
	return true


## Sunucuda çalışır: try_attack gibi, ama hedef düğümü alır (issue #77). Hedefin kendi
## take_damage yöntemi varsa onu kullanır (Civilian: sayaç ve hasar yazısı onda).
## Vuruş yapıldıysa true döner.
func try_attack_node(target: Node3D) -> bool:
	if not multiplayer.is_server() or target == null:
		return false
	if not target.has_method("take_damage"):
		return try_attack(target.get_node_or_null("Health") as Health)
	if _cooldown > 0.0:
		return false
	# Sivile isabet zarı yok (CombatStats'ı yok), vuruş sadece yoğun dumanda ıskalar.
	last_attack_hit = not _misses_in_smoke(target)
	if last_attack_hit:
		target.call("take_damage", damage)
	_cooldown = 1.0 / (attack_speed * speed_multiplier)
	return true


## Sunucuda çalışır.
func _misses_in_smoke(target: Node3D) -> bool:
	return SmokeCover.roll_miss(SmokeCover.get_miss_chance((get_parent() as Node3D).global_position), target)
