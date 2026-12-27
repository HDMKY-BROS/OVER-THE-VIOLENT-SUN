class_name HumanModel
extends Node3D
## Sivil ya da askerin görünüşü (issue #169): hazır model, boy ve renk farkı, yürüme animasyonu.
## Can, hız, çarpışma ve sayaç burada değildir. Modelin önü +Z'dir (Civilian de öyle döner).
##
## Hız, dünyadaki yer değişiminden okunur. Böylece sivilde de, tween ile yürüyen askerde de,
## istemcide NetSync ile gelen konumda da aynı çalışır.
##
## Ağ notu: sadece görüntüdür, her bilgisayarda yerelde çalışır. Boy ve renk düğümün adından
## seçilir, bu yüzden aynı kişi her bilgisayarda aynı görünür.

enum Kind { CIVILIAN, SOLDIER }

const MODELS: Dictionary[Kind, PackedScene] = {
	Kind.CIVILIAN: preload("res://assets/models/characters/Cleric.gltf"),
	Kind.SOLDIER: preload("res://assets/models/characters/Warrior.gltf"),
}
const IDLE_CLIPS: Dictionary[Kind, StringName] = {Kind.CIVILIAN: &"Idle", Kind.SOLDIER: &"Idle_Weapon"}
const RUN_CLIPS: Dictionary[Kind, StringName] = {Kind.CIVILIAN: &"Run", Kind.SOLDIER: &"Run_Weapon"}
const WALK_CLIP: StringName = &"Walk"
const DEATH_CLIP: StringName = &"Death"
## play_action ile oynatılanlar (sinematik).
const ATTACK_CLIP: StringName = &"Sword_Attack"
const FLINCH_CLIP: StringName = &"RecieveHit"
const DUCK_CLIP: StringName = &"PickUp"
## DUCK_CLIP'in uzunluğu (s).
const DUCK_LENGTH: float = 1.25
## Gizlenen parçalar: köylünün asası ve sivri omuzluğu olmasın.
const HIDDEN_PARTS: Array[StringName] = [&"Cleric_Staff", &"ShoulderPads"]
## Boy ölçülürken sayılmayan parça.
const WEAPON_PART: StringName = &"Warrior_Sword"
## Baş herkeste aynı tondadır. Cleric'in maskesi yeşilimsi, sıcak ton onu goblinden ayırır.
const HEAD_PARTS: Array[StringName] = [&"Head", &"Face"]
const HEAD_TINTS: Dictionary[Kind, Color] = {Kind.CIVILIAN: Color(1.15, 0.92, 0.78), Kind.SOLDIER: Color.WHITE}
## Kıyafet tonları (dokunun rengiyle çarpılır). Yeşil yok: goblinle karışmasın.
const TINTS: Dictionary[Kind, Array] = {
	Kind.CIVILIAN: [
		Color(1.3, 1.2, 1.05), Color(1.05, 0.85, 0.65), Color(0.95, 0.9, 0.9),
		Color(0.85, 0.95, 1.2), Color(1.25, 0.8, 0.65), Color(0.85, 0.72, 0.85),
	],
	Kind.SOLDIER: [Color(0.92, 0.72, 0.68), Color(0.8, 0.62, 0.6), Color(1.0, 0.82, 0.76), Color(0.84, 0.74, 0.74)],
}
## Boy bu oranda kısalıp uzayabilir.
const HEIGHT_VARIATION: float = 0.07
## Bu hızların altında durur / yürür, üstünde koşar (m/sn).
const WALK_SPEED: float = 0.35
const RUN_SPEED: float = 2.6
## Yürüme ve koşu kliplerinin doğal göründüğü hız (m/sn).
const WALK_CLIP_SPEED: float = 1.8
const RUN_CLIP_SPEED: float = 5.0
const BLEND_TIME: float = 0.2
## Hızın yumuşaması (1/sn): takılma anlarında animasyon titremesin.
const SPEED_SMOOTHING: float = 10.0
const TURN_SMOOTHING: float = 8.0
## Tek adımda bundan hızlı giden ışınlanmıştır, koşu sayılmaz (m/sn).
const TELEPORT_SPEED: float = 30.0

@export var kind: Kind = Kind.CIVILIAN
@export_range(0.5, 3.0, 0.05, "suffix:m") var height: float = 1.7
## Açıksa gittiği yöne kendisi döner, durunca ilk yönüne geri döner. Sivilde kapalı: gövdesini
## Civilian döndürür.
@export var turns_to_movement: bool = false

## Beklerken animasyonun hızı. Sinematikte nefes nefese duran asker için artar.
var idle_rate: float = 1.0
## Ayakları yerinde: gövdesi kaysa da yürüme klibi oynamaz.
var is_planted: bool = false

var _anim: AnimationPlayer
var _speed: float = 0.0
var _last_pos: Vector3
var _rest_yaw: float = 0.0
var _is_dead: bool = false
## Bu süre boyunca yürüme animasyonu play_action'ın klibini kesmez.
var _action_left: float = 0.0


func _ready() -> void:
	_last_pos = global_position
	_rest_yaw = global_rotation.y
	_build()


## Ölünce yere yığılır ve öyle kalır.
func play_death() -> void:
	if _is_dead:
		return
	_is_dead = true
	if _anim != null:
		_anim.speed_scale = 1.0
		_anim.play(DEATH_CLIP, BLEND_TIME)


## Bir hareketi bir kez oynatır. rate: oynatma hızı. Yarıda kesmek için time verilir (s).
func play_action(clip: StringName, rate: float = 1.0, time: float = 0.0) -> void:
	if _is_dead or _anim == null:
		return
	_action_left = time if time > 0.0 else _anim.get_animation(clip).length / rate
	_anim.speed_scale = rate
	_anim.stop(true)
	_anim.play(clip, 0.1)


func _build() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = hash("%s/%s" % [get_parent().name, name])
	var tint: Color = TINTS[kind][random.randi() % TINTS[kind].size()]
	var model := MODELS[kind].instantiate() as Node3D
	add_child(model)
	_dress(model, tint)
	var bounds: AABB = _get_bounds(model)
	var factor: float = height * random.randf_range(1.0 - HEIGHT_VARIATION, 1.0 + HEIGHT_VARIATION) / maxf(bounds.size.y, 0.01)
	model.scale *= factor
	model.position.y = -bounds.position.y * factor

	_anim = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim == null:
		return
	for clip: StringName in [IDLE_CLIPS[kind], WALK_CLIP, RUN_CLIPS[kind]]:
		_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_anim.play(IDLE_CLIPS[kind])
	# Herkes aynı anda nefes almasın.
	_anim.seek(random.randf() * _anim.current_animation_length, true)


func _dress(model: Node3D, tint: Color) -> void:
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		part.visible = not HIDDEN_PARTS.has(part.name)
		var part_tint: Color = HEAD_TINTS[kind] if HEAD_PARTS.has(part.name) else tint
		for surface: int in part.mesh.get_surface_count():
			var source := part.get_active_material(surface) as StandardMaterial3D
			if source == null:
				continue
			var material := source.duplicate() as StandardMaterial3D
			material.albedo_color = source.albedo_color * part_tint
			part.set_surface_override_material(surface, material)


## Görünen parçaların kutusu (silah hariç), modelin kendi ölçüsünde.
func _get_bounds(model: Node3D) -> AABB:
	var bounds := AABB()
	var to_model: Transform3D = model.global_transform.affine_inverse()
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part.visible and part.name != WEAPON_PART:
			var box: AABB = to_model * part.global_transform * part.get_aabb()
			bounds = box if bounds.size == Vector3.ZERO else bounds.merge(box)
	return bounds


## Konumlar fizik adımında değişir, hız da burada ölçülür.
func _physics_process(delta: float) -> void:
	var step: Vector3 = global_position - _last_pos
	step.y = 0.0
	_last_pos = global_position
	if _is_dead or _anim == null:
		return
	var measured: float = step.length() / delta
	if measured > TELEPORT_SPEED:
		measured = 0.0
	_speed = 0.0 if is_planted else lerpf(_speed, measured, minf(SPEED_SMOOTHING * delta, 1.0))
	_action_left -= delta
	if _action_left <= 0.0:
		_update_clip()
	if turns_to_movement:
		var yaw: float = atan2(step.x, step.z) if _speed > WALK_SPEED and step.length_squared() > 0.000001 else _rest_yaw
		global_rotation.y = lerp_angle(global_rotation.y, yaw, minf(TURN_SMOOTHING * delta, 1.0))


func _update_clip() -> void:
	var clip: StringName = IDLE_CLIPS[kind]
	var rate: float = idle_rate
	if _speed > RUN_SPEED:
		clip = RUN_CLIPS[kind]
		rate = clampf(_speed / RUN_CLIP_SPEED, 0.6, 1.5)
	elif _speed > WALK_SPEED:
		clip = WALK_CLIP
		rate = clampf(_speed / WALK_CLIP_SPEED, 0.5, 1.5)
	_anim.speed_scale = rate
	if _anim.current_animation != clip:
		_anim.play(clip, BLEND_TIME)
