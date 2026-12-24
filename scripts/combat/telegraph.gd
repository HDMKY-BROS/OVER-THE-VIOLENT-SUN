class_name Telegraph
extends Node3D
## Düşmanın yerdeki saldırı işareti (issue #159): çizgi ya da daire. Dolduğu anda içindeki oyunculara
## vurur, daha önce çıkan hiç hasar almaz.
##
## Elle eklenmez, Enemy.add_telegraph() ile açılır. Düşmanın çocuğudur: düşman ölünce ya da silinince
## işaret de her bilgisayarda onunla gider. top_level olduğu için düşman yürüyünce yerinde kalır.
##
## Süre _physics_process'te sayılır, yani durdurma menüsünde (PauseMenu) donar.
##
## Ağ notu: hasar ve Ref zarı sadece sunucuda (multiplayer.is_server()). İstemcideki kopya aynı sürede
## dolar ama kimseye vurmaz.

enum Shape { CIRCLE, LINE }

const SCENE_PATH: String = "res://scenes/combat/telegraph.tscn"

## Sunucuda: işaret doldu ve vurdu. hit_players: gerçekten hasar alanlar (kaçınanlar yok).
signal struck(hit_players: Array[Player])

## Zeminden yükseklik, zeminle titreşmesin.
@export_range(0.0, 0.5, 0.01, "suffix:m") var ground_offset: float = 0.08
## Vuruştan sonra parlayıp sönme süresi. Bu sırada hasar yoktur.
@export_range(0.0, 1.0, 0.01, "suffix:s") var flash_seconds: float = 0.2

var shape: Shape = Shape.CIRCLE
## Metre. Daire: (çap, çap). Çizgi: (en, boy).
var size: Vector2 = Vector2.ONE
var fill_seconds: float = 1.0
## İçindekinin azami canının ne kadarını götürür (0.5 = yarısı). Zırh sayılmaz. Sadece sunucuda dolar.
var health_fraction: float = 0.0
## Ref kurtarma zorluğu. 0: kurtarma yok.
var save_dc: int = 0
## CombatLog için vuran düşman: [tip, instance id].
var enemy_source: Array = []

var _elapsed: float = 0.0
var _has_struck: bool = false
var _material: ShaderMaterial

@onready var _surface: MeshInstance3D = $Surface


func _ready() -> void:
	# F2 > "Dondur" düşmanı durdurur, işaret yine dolsun. Durdurma menüsü ikisini de durdurur.
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var plane := PlaneMesh.new()
	plane.size = size
	_surface.mesh = plane
	_surface.position = Vector3(0.0, ground_offset, -size.y * 0.5 if shape == Shape.LINE else 0.0)
	_material = _surface.material_override as ShaderMaterial
	_material.set_shader_parameter(&"shape", shape)
	_material.set_shader_parameter(&"size", size)


## Dairede origin merkezdir. Çizgide başlangıçtır, çizgi direction yönünde uzar.
func place(origin: Vector3, direction: Vector3) -> void:
	global_transform = Transform3D(Basis(Vector3.UP, atan2(-direction.x, -direction.z)), origin)


func _physics_process(delta: float) -> void:
	# Düşman bu karede öldüyse işareti vurmasın.
	if get_parent().is_queued_for_deletion():
		return
	_elapsed += delta
	_material.set_shader_parameter(&"progress", minf(_elapsed / fill_seconds, 1.0))
	if _elapsed < fill_seconds:
		return
	if not _has_struck:
		_has_struck = true
		AudioManager.play_sfx("slam", -6.0)
		if multiplayer.is_server():
			_strike()
	var fade: float = (_elapsed - fill_seconds) / maxf(flash_seconds, 0.001)
	_material.set_shader_parameter(&"flash", maxf(1.0 - fade, 0.0))
	_material.set_shader_parameter(&"opacity", clampf(1.0 - fade, 0.0, 1.0))
	if fade >= 1.0:
		queue_free()


## Nokta işaretin içinde mi? Yükseklik sayılmaz, oyuncunun merkezine bakılır.
func contains(point: Vector3) -> bool:
	var local: Vector3 = global_transform.affine_inverse() * point
	if shape == Shape.CIRCLE:
		return Vector2(local.x, local.z).length() <= size.x * 0.5
	return absf(local.x) <= size.x * 0.5 and local.z <= 0.0 and local.z >= -size.y


## Sunucuda çalışır: içerideki oyunculara vurur.
func _strike() -> void:
	var hit_players: Array[Player] = []
	var previous_enemy: Array = CombatLog.swap_enemy(enemy_source)
	for node: Node in get_tree().get_nodes_in_group(&"players"):
		var player := node as Player
		if player == null or player.health.is_dead() or not contains(player.global_position):
			continue
		var damage: float = float(player.health.max_health) * health_fraction
		if CombatStats.roll_ref_save(save_dc, player):
			damage *= StatRules.get_rules().saved_damage_multiplier
		if player.health.take_damage(roundi(damage), true) > 0:
			hit_players.append(player)
	CombatLog.swap_enemy(previous_enemy)
	struck.emit(hit_players)
