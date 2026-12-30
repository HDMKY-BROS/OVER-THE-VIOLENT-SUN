class_name Threat
extends Node
## Kahramanın tehdit puanı (issue #87). Düşmanlar hedefini yakınlık ve bu puana göre seçer
## (EnemyBehavior.pick_target). Player, stat sistemi açılınca alt düğüm olarak ekler.
##
## Verilen hasar, alınan hasar (kalkanın emdiği dahil) ve tank yetenekleri puanı artırır, zırh kazancı
## çoğaltır, puan zamanla azalır. Formüller StatRules'tadır.
##
## Ağ notu: sadece sunucuda hesaplanır (multiplayer.is_server()). İstemciye gitmez, düşmanın
## hareketi zaten sunucudan gelir.

const NODE_NAME: String = "Threat"

var value: float = 0.0
## Meydan okumanın kalan süresi (F4 kutusu gösterir). Asıl kilit EnemyBehavior'dadır.
var taunt_time: float = 0.0

var _player: Player


static func find(target: Node) -> Threat:
	return target.get_node_or_null(NODE_NAME) as Threat if target != null else null


static func get_or_create(player: Player) -> Threat:
	var threat: Threat = find(player)
	if threat == null:
		threat = Threat.new()
		threat.name = NODE_NAME
		threat._player = player
		player.add_child(threat)
	return threat


func _ready() -> void:
	if multiplayer.is_server():
		_player.health.damaged.connect(_on_damaged)


## Sunucuda çalışır: puan zamanla azalır, ölünce sıfırlanır.
func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	taunt_time = maxf(taunt_time - delta, 0.0)
	value = 0.0 if _player.health.is_dead() else StatRules.threat_after(value, delta)


## Sunucuda çalışır (CombatLog çağırır): düşmana verilen hasar.
func add_damage_dealt(lost_health: int) -> void:
	_add(float(lost_health) * StatRules.get_rules().threat_per_damage_dealt)


## Sunucuda çalışır: tank yeteneğinin vurduğu her düşman için ek puan. Düşman canı gibi seviyeyle büyür.
func add_skill_threat(points: float) -> void:
	_add(points * StatRules.enemy_health_multiplier(_player.level))


## Sunucuda çalışır: düşmanı süre boyunca bu kahramana kilitler (boss'lar ve kâğıdında
## "meydan okunabilir" kapalı olan Kuşatıcı, Pusucu ve Sürü hariç).
func taunt(enemy: Enemy, seconds: float) -> void:
	if enemy.behavior != null and enemy.behavior.taunt(_player, seconds):
		taunt_time = maxf(taunt_time, seconds)


## Sunucuda çalışır (CombatLog çağırır): ağır zırhlı kahramanın vurduğu kâğıtlı goblin kısa süre ona döner
## (issue #147). Meydan okumadan zayıftır. Boss'lar ve kâğıtsız düşmanlar etkilenmez.
func provoke(enemy: Enemy) -> void:
	if enemy.behavior == null or enemy.sheet_level <= 0 or _player.stat_block == null:
		return
	if StatRules.is_heavy_armor(_player.stat_block.class_data.ac_armor):
		enemy.behavior.provoke(_player, StatRules.get_rules().provoke_seconds)


func _on_damaged(amount: int, _is_critical: bool) -> void:
	# Son Kıvılcım'ın kalkanı büyücüyü tank yapmasın.
	var lifeline: Lifeline = Lifeline.find(_player)
	if lifeline != null and lifeline.is_spark_active():
		amount -= _player.health.last_absorbed
	_add(float(amount) * StatRules.get_rules().threat_per_damage_taken)


func _add(amount: float) -> void:
	if _player.stat_block != null and not _player.health.is_dead():
		value += amount * StatRules.threat_armor_multiplier(_player.stat_block.get_armor_bonus())
