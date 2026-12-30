class_name Telegraph
extends Node3D
## Düşmanın yerdeki saldırı işareti (issue #159): çizgi ya da daire. Dolduğu anda içindeki oyunculara
## vurur, daha önce çıkan hiç hasar almaz.
##
## Elle eklenmez, Enemy.add_telegraph() ile açılır. Düşmanın çocuğudur: düşman ölünce ya da silinince
## işaret de her bilgisayarda onunla gider (Enemy.release_telegraphs ile haritaya bırakılan kalır). top_level olduğu için düşman yürüyünce yerinde kalır.
##
## Süre _physics_process'te sayılır, yani durdurma menüsünde (PauseMenu) donar.
##
## Ağ notu: hasar ve Ref zarı sadece sunucuda (multiplayer.is_server()). İstemcideki kopya aynı sürede
## dolar ama kimseye vurmaz.

enum Shape { CIRCLE, LINE }
## Yüzeydeki desen: işaretler sadece renkle ayrılmasın (issue #160). Çizgide ok, dairede halka.
enum Pattern { NONE, ARROWS, RINGS }

const SCENE_PATH: String = "res://scenes/combat/telegraph.tscn"

## Sunucuda: işaret doldu ve vurdu. hit_players: gerçekten hasar alanlar (kaçınanlar yok).
signal struck(hit_players: Array[Player])

const GROUP: StringName = &"telegraphs"

## Zeminden yükseklik, zeminle titreşmesin.
@export_range(0.0, 0.5, 0.01, "suffix:m") var ground_offset: float = 0.08
## Vuruştan sonra parlayıp sönme süresi. Bu sırada hasar yoktur.
@export_range(0.0, 1.0, 0.01, "suffix:s") var flash_seconds: float = 0.2

var shape: Shape = Shape.CIRCLE
## Metre. Daire: (çap, çap). Çizgi: (en, boy).
var size: Vector2 = Vector2.ONE
var fill_seconds: float = 1.0
## Saydamsa sahnedeki kırmızı kalır (Enemy.effect_color).
var color: Color = Color.TRANSPARENT
var pattern: Pattern = Pattern.NONE
## İçindekinin azami canının ne kadarını götürür (0.5 = yarısı). Zırh sayılmaz. Sadece sunucuda dolar.
var health_fraction: float = 0.0
## Ref kurtarma zorluğu. 0: kurtarma yok.
var save_dc: int = 0
## Sadece çizginin başına en yakın kahramana vurur, arkasındakiler korunur (issue #160).
var hits_first_only: bool = false
## CombatLog için vuran düşman: [tip, instance id].
var enemy_source: Array = []

var _elapsed: float = 0.0
var _has_struck: bool = false
var _material: ShaderMaterial

@onready var _surface: MeshInstance3D = $Surface


func _ready() -> void:
	# F2 > "Dondur" düşmanı durdurur, işaret yine dolsun. Durdurma menüsü ikisini de durdurur.
	process_mode = Node.PROCESS_MODE_PAUSABLE
	add_to_group(GROUP)
	_surface.position = Vector3(0.0, ground_offset, -size.y * 0.5 if shape == Shape.LINE else 0.0)
	_material = _surface.material_override as ShaderMaterial
	_material.set_shader_parameter(&"shape", shape)
	_material.set_shader_parameter(&"size", size)
	_material.set_shader_parameter(&"pattern", pattern)
	if color.a > 0.0:
		_material.set_shader_parameter(&"fill_color", Color(color.darkened(0.7), 0.8))
		_material.set_shader_parameter(&"edge_color", color)


## Dairede origin merkezdir. Çizgide başlangıçtır, çizgi direction yönünde uzar.
func place(origin: Vector3, direction: Vector3) -> void:
	global_transform = Transform3D(Basis(Vector3.UP, atan2(-direction.x, -direction.z)), origin)
	_surface.mesh = GroundMesh.build(_surface, size, global_position.y)


func _physics_process(delta: float) -> void:
	# Düşman bu karede öldüyse işareti vurmasın.
	if is_queued_for_deletion() or get_parent().is_queued_for_deletion():
		return
	_elapsed += delta
	_material.set_shader_parameter(&"progress", minf(_elapsed / fill_seconds, 1.0))
	if _elapsed < fill_seconds:
		return
	if not _has_struck:
		_has_struck = true
		AudioManager.play_combat("telegraph", _surface.global_position, -6.0)
		if multiplayer.is_server():
			_strike()
	var fade: float = (_elapsed - fill_seconds) / maxf(flash_seconds, 0.001)
	_material.set_shader_parameter(&"flash", maxf(1.0 - fade, 0.0))
	_material.set_shader_parameter(&"opacity", clampf(1.0 - fade, 0.0, 1.0))
	if fade >= 1.0:
		queue_free()


func has_struck() -> bool:
	return _has_struck


func get_seconds_left() -> float:
	return maxf(fill_seconds - _elapsed, 0.0)


## Nokta işaretin içinde mi? Yükseklik sayılmaz, oyuncunun merkezine bakılır. margin: kenara eklenen pay (m).
func contains(point: Vector3, margin: float = 0.0) -> bool:
	var local: Vector3 = global_transform.affine_inverse() * point
	if shape == Shape.CIRCLE:
		return Vector2(local.x, local.z).length() <= size.x * 0.5 + margin
	return absf(local.x) <= size.x * 0.5 + margin and local.z <= margin and local.z >= -size.y - margin


## Sunucuda çalışır: içerideki oyunculara vurur.
func _strike() -> void:
	var hit_players: Array[Player] = []
	var previous_enemy: Array = CombatLog.swap_enemy(enemy_source)
	var players: Array[Node] = get_tree().get_nodes_in_group(&"players")
	if hits_first_only:
		players.sort_custom(func(a: Node, b: Node) -> bool: return _get_depth(a) < _get_depth(b))
	for node: Node in players:
		var player := node as Player
		if player == null or not player.health.can_be_hit() or not contains(player.global_position):
			continue
		var damage: float = float(player.health.max_health) * health_fraction
		if CombatStats.roll_ref_save(save_dc, player):
			damage *= StatRules.get_rules().saved_damage_multiplier
		if player.health.take_damage(roundi(damage), true) > 0:
			hit_players.append(player)
			if hits_first_only:
				break
	CombatLog.swap_enemy(previous_enemy)
	struck.emit(hit_players)


## Çizginin başından uzaklığı.
func _get_depth(node: Node) -> float:
	return -(global_transform.affine_inverse() * (node as Node3D).global_position).z
