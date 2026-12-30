class_name PoisonPuddle
extends Node3D
## Zehirli birikinti (issue #189): Zehirci'nin patlayan dairesinden yerde kalır. İçine giren ya da içinde duran
## kahraman Fort zarı atar, tutmazsa zehirlenir. Doğrudan hasarı yoktur, yürümeyi engellemez. Taklayla geçene işlemez.
##
## Haritaya eklenir, onu bırakan ölse de süresi dolana kadar kalır. Zar sayacı bütün birikintiler için ortaktır:
## üst üste binenler zar yağdırmaz.
##
## Ağ notu: zar sadece sunucuda (multiplayer.is_server()). İstemcide görüntü kopyası oluşur (VfxHelper.relay_node).

const GROUP: StringName = &"poison_puddles"
const SHADER: Shader = preload("res://scenes/shaders/poison_puddle.gdshader")
## Yerde aynı anda en fazla bu kadar durur, yenisi gelince en eskisi solar.
const MAX_COUNT: int = 4
const GROUND_OFFSET: float = 0.06
## Son bu kadar saniyede soluklaşır, bitince bu kadar sürede kaybolur (o sırada zehirlemez).
const WARN_SECONDS: float = 1.0
const FADE_SECONDS: float = 0.3

## Metre ve saniye. İstemciye de gider.
var diameter: float = 4.0
var seconds: float = 4.0

# --- Sadece sunucuda dolar ---
var _dc: int = 0
var _roll_interval: float = 2.0
## CombatLog için bırakan düşman: [tip, instance id].
var _source: Array = []

var _elapsed: float = 0.0
var _material: ShaderMaterial

## Kahramanın instance id'si -> birikintide son zar attığı fizik karesi.
static var _last_rolls: Dictionary[int, int] = {}


## Sunucuda çalışır. point: zemindeki merkez.
static func spawn(parent: Node, point: Vector3, new_diameter: float, new_seconds: float, roll_interval: float, dc: int, source: Array) -> void:
	var puddle := PoisonPuddle.new()
	puddle.diameter = new_diameter
	puddle.seconds = new_seconds
	puddle._roll_interval = roll_interval
	puddle._dc = dc
	puddle._source = source
	puddle.position = point
	parent.add_child(puddle)
	# Patlamada içeride olanlar zarını orada attı: ikinciye kadar çıkmaya vakitleri var.
	for player: Player in puddle._get_players_inside():
		puddle._mark_roll(player)
	VfxHelper.relay_node(puddle, &"puddle")


## Sunucuda çalışır: yerdeki bütün birikintileri siler (yeni deneme).
static func clear_all(tree: SceneTree) -> void:
	_last_rolls.clear()
	for node: Node in tree.get_nodes_in_group(GROUP):
		node.queue_free()


static func get_active(tree: SceneTree) -> Array[PoisonPuddle]:
	var result: Array[PoisonPuddle] = []
	for node: Node in tree.get_nodes_in_group(GROUP):
		var puddle := node as PoisonPuddle
		if puddle.is_active():
			result.append(puddle)
	return result


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	# Sınır her bilgisayarda aynı sırayla işler, ayrıca haber vermek gerekmez.
	var others: Array[PoisonPuddle] = get_active(get_tree())
	if others.size() >= MAX_COUNT:
		others[0]._elapsed = others[0].seconds
	add_to_group(GROUP)
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"radius", diameter * 0.5)
	_build_surface.call_deferred()  # İstemcide yeri, eklendikten sonra belli olur.


func _build_surface() -> void:
	var surface := MeshInstance3D.new()
	surface.material_override = _material
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	surface.position = Vector3.UP * GROUND_OFFSET
	add_child(surface)
	surface.mesh = GroundMesh.build(surface, Vector2.ONE * diameter, global_position.y)


func _physics_process(delta: float) -> void:
	_elapsed += delta
	_material.set_shader_parameter(&"age", _elapsed)
	var paling: float = clampf((_elapsed - seconds + WARN_SECONDS) / WARN_SECONDS, 0.0, 1.0)
	var fading: float = clampf((_elapsed - seconds) / FADE_SECONDS, 0.0, 1.0)
	_material.set_shader_parameter(&"opacity", (1.0 - 0.4 * paling) * (1.0 - fading))
	if fading >= 1.0:
		queue_free()
	elif is_active() and multiplayer.is_server():
		for player: Player in _get_players_inside():
			_try_poison(player)


func is_active() -> bool:
	return _elapsed < seconds and not is_queued_for_deletion()


## Yükseklik sayılmaz, kahramanın merkezine bakılır. margin: kenara eklenen pay (m).
func contains(point: Vector3, margin: float = 0.0) -> bool:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length() <= diameter * 0.5 + margin


func _get_players_inside() -> Array[Player]:
	var result: Array[Player] = []
	for node: Node in get_tree().get_nodes_in_group(&"players"):
		var player := node as Player
		if player != null and contains(player.global_position):
			result.append(player)
	return result


func _try_poison(player: Player) -> void:
	if player.effects == null or not player.effects.can_receive():
		return
	var last: int = _last_rolls.get(player.get_instance_id(), -1000000)
	if Engine.get_physics_frames() - last < roundi(_roll_interval * Engine.physics_ticks_per_second):
		return
	_mark_roll(player)
	HeroStatusEffects.try_apply(player, HeroStatusEffects.Kind.POISON, false, _dc, _source)


func _mark_roll(player: Player) -> void:
	_last_rolls[player.get_instance_id()] = Engine.get_physics_frames()
