class_name StageActor
extends Node3D
## Sinematikte koşan, dövüşen görüntü goblin, asker, sivil, kahraman ya da at (issue #169, #170).
##
## Sadece görüntüdür: canı, çarpışması, grubu yoktur. Sayaca, spawner'a ve ödüle karışmaz.
## Yönetimi RockfallStage ve RaidStage'dedir. Her bilgisayarda yerelde çalışır.

signal arrived

const ACCELERATION: float = 14.0
const TURN_SPEED: float = 9.0
const ARRIVE_DISTANCE: float = 0.35
const GROUND_RAY: float = 6.0
const FIGHT_LUNGE: float = 0.55
## Hamlede gövde bu hızla öne kayar (m/s, bkz. fight).
const LEAN_SPEED: float = 2.6
const FIGHT_ANGLE: float = deg_to_rad(40.0)
const HORSE_SCENE: PackedScene = preload("res://assets/models/animals/Horse.glb")
const HORSE_HEIGHT: float = 2.35
const WALK_CLIP: StringName = &"Walk"
## Yürüme klibinde ayağın yerdeki hızı (m/s): atta bu boyda, insanda modelin ölçeği 1 iken.
const HORSE_STRIDE: float = 1.25
const HUMAN_STRIDE: float = 1.8
const GOBLIN_HAND: StringName = &"handslot.r"
const HERO_IDLE: StringName = &"idle"
const HORSE_IDLE: StringName = &"Idle"
const SITTING: String = "sitting"
const SITTING_PATH: String = "res://assets/heroes/%s/model/sitting.res"
## Bekleme klibinin başında kahraman tam karşıya bakar, sonra çevresine bakınır (bkz. set_steady).
const STEADY_RATE: float = 0.25
const GOBLIN_DEATH: StringName = &"Death_A"
## Goblinin koşu klibinde ayağın yerdeki hızı (m/s, 1.45 m boyda): bkz. charge.
const GOBLIN_STRIDE: float = 2.35
## Savrulan gövde yerde bu yükseklikteki eksende yuvarlanır (m).
const ROLL_HEIGHT: float = 0.17
const LAUNCH_HOP: float = 0.45
## Yürürken yol kenarını kollayan askerin baktığı yer: yanına, yukarı, önüne (m).
const WATCH_POINT: Vector3 = Vector3(6.0, 1.9, 1.8)
## Yana bakma ve arada önüne bakma süresi (s). Herkeste aynıdır: farklı anda başlayanlar hiç aynı ana düşmez.
const WATCH_ASIDE: float = 1.7
const WATCH_AHEAD: float = 1.15
const WATCH_PACE: float = 5.0
## Sürücü sıradan atlarken bu kadar yükselir (m).
const HOP_HEIGHT: float = 0.5

## Yürüme hızı (m/s).
var speed: float = 5.0

var _human: HumanModel
## Goblin, kahraman ya da at.
var _rig: StylizedRig
var _is_goblin: bool = false
## Kervanla yürüyor: yerini CaravanConvoy verir (bkz. march).
var _is_marching: bool = false
var _driver: DriverPose
var _gaze: GazeBend
## Yol kenarını kollarken baktığı nokta (bkz. keep_watch).
var _watch_point: Marker3D
var _watch: Tween
var _hero_id: String = ""
var _knees: KneeBend
var _is_dead: bool = false
var _path: PackedVector3Array = PackedVector3Array()
var _path_index: int = 0
var _velocity: float = 0.0
## Dururken baktığı yer. Kendi yerinden bakmıyorsa Vector3.INF.
var _face_at: Vector3 = Vector3.INF
var _foe: StageActor
var _strike_left: float = 0.0
var _fight_origin: Vector3
var _lunge: float = 0.0
## Rakip bu kadar yakınında ve önünde değilse vurmaz (m).
var _reach: float = INF
## Hamlede gövdenin öne kaydığı uzaklık.
var _lean: float = 0.0
## Bu süre boyunca yerinde donar kalır (irkilme).
var _freeze_left: float = 0.0
## Barok'a koşan goblin: adımı hızına uyar, öne eğilir (bkz. charge).
var _is_charging: bool = false
var _arm: ArmRaise
## Savrulma (bkz. launch).
var _launch_time: float = 0.0
var _launch_elapsed: float = 0.0
var _launch_from: Vector3
var _launch_to: Vector3
var _launch_rolls: float = 0.0


## archetype_id: EnemyVisualBuilder'ın tanıdığı düşman (ör. "goblin_warrior").
static func create_goblin(archetype_id: String) -> StageActor:
	var actor := StageActor.new()
	var archetype := EnemyArchetype.new()
	archetype.id = archetype_id
	actor._is_goblin = true
	actor._rig = EnemyVisualBuilder.apply_enemy_visuals(actor, null, archetype)
	return actor


static func create_human(kind: HumanModel.Kind, look_name: String) -> StageActor:
	var actor := StageActor.new()
	actor._human = HumanModel.new()
	# Boy ve renk addan seçilir.
	actor._human.name = look_name
	actor._human.kind = kind
	actor._human.height = 1.85 if kind == HumanModel.Kind.SOLDIER else 1.7
	actor.name = look_name
	actor.add_child(actor._human)
	return actor


## Kahraman modeli ve kendi animasyonları. Yerdeki seçim halkası gösterilmez.
static func create_hero(hero: ArpgHeroData) -> StageActor:
	var actor := StageActor.new()
	actor._hero_id = hero.id
	actor._rig = HeroVisualBuilder.apply_hero_visuals(actor, null, hero)
	for part: Node in actor._rig.get_children():
		if part is MeshInstance3D and (part as MeshInstance3D).mesh is PlaneMesh:
			(part as MeshInstance3D).hide()
	return actor


## tint: aynı model, farklı renkte atlar için.
static func create_horse(tint: Color) -> StageActor:
	var actor := StageActor.new()
	actor._rig = StylizedRig.new()
	actor.add_child(actor._rig)
	actor._rig.bind_glb_model(HORSE_SCENE, HORSE_HEIGHT, tint, ["Idle", "Idle_2"], ["Gallop"], ["Idle_HitReact1"], ["Gallop_Jump"])
	return actor


func is_goblin() -> bool:
	return _is_goblin


func move_along(path: PackedVector3Array, new_speed: float) -> void:
	halt()
	stop_fighting()
	_path = path
	_path_index = 0
	speed = new_speed


func stop() -> void:
	_path = PackedVector3Array()


func is_moving() -> bool:
	return _path_index < _path.size()


## Yürüdüğü yön.
func get_heading() -> Vector3:
	return global_position.direction_to(_path[_path_index] * Vector3(1.0, 0.0, 1.0) + Vector3.UP * global_position.y) if is_moving() else Vector3.ZERO


## Dışarıdan taşınır: yeri ve yönü verilir (önü -Z).
func carry(to: Transform3D) -> void:
	global_position = to.origin
	global_rotation.y = to.basis.get_euler().y + (PI if _human != null else 0.0)
	_face_at = to.origin - to.basis.z * 5.0


## Taşınırken yürür: adımları march_speed'e uyar, ayakları kaymaz. phase: herkes aynı adımda olmasın.
func march(march_speed: float, phase: float) -> void:
	_is_marching = true
	if _human != null:
		_human.set_physics_process(false)
	else:
		_rig.set_process(false)
	var player: AnimationPlayer = _get_walk_player()
	player.get_animation(WALK_CLIP).loop_mode = Animation.LOOP_LINEAR
	player.play(WALK_CLIP, 0.0)
	player.seek(fposmod(phase, 1.0) * player.current_animation_length, true)
	set_march_speed(march_speed)


func set_march_speed(march_speed: float) -> void:
	if _is_marching:
		_get_walk_player().speed_scale = march_speed / (HORSE_STRIDE if _human == null else HUMAN_STRIDE * (_human.get_child(0) as Node3D).scale.x)


## Durur: kendi animasyonlarına döner.
func halt() -> void:
	if not _is_marching:
		return
	_is_marching = false
	if _watch != null:
		_watch.kill()
		_gaze.target = null
	if _human != null:
		_human.set_physics_process(true)
		return
	_rig.set_process(true)
	_get_walk_player().play(HORSE_IDLE, 0.3, 1.0)
	_get_walk_player().speed_scale = 1.0


## Asker yürürken yol kenarını kollar: başını bir o yana bir bu yana, ağaçlara çevirir.
## delay: ilk bakıştan önceki süre (s), side: ilk bakacağı yan (1 sağ, -1 sol). Durunca bırakır.
func keep_watch(delay: float, side: float) -> void:
	if _watch_point == null:
		_watch_point = Marker3D.new()
		add_child(_watch_point)
	get_gaze().target = null
	_gaze.pace = WATCH_PACE
	_wait_watch(delay, _look_aside.bind(side))


func _look_aside(side: float) -> void:
	# HumanModel'in önü +Z, sağı -X.
	_watch_point.position = WATCH_POINT * Vector3(-side, 1.0, 1.0)
	_gaze.target = _watch_point
	_wait_watch(WATCH_ASIDE, _look_ahead.bind(-side))


func _look_ahead(next_side: float) -> void:
	_gaze.target = null
	_wait_watch(WATCH_AHEAD, _look_aside.bind(next_side))


func _wait_watch(seconds: float, next: Callable) -> void:
	if _watch != null:
		_watch.kill()
	_watch = create_tween()
	_watch.tween_interval(seconds)
	_watch.tween_callback(next)


func _get_walk_player() -> AnimationPlayer:
	return find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer


func face(point: Vector3) -> void:
	_face_at = point


## Karşısındakiyle vuruşur: aralıklı hamle yapar. delay: ilk vuruştan önceki bekleme.
## reach verilirse sadece rakip bu uzaklıkta, önünde ve ayaktayken vurur, ayakları yerinde kalır.
func fight(foe: StageActor, delay: float, reach: float = INF) -> void:
	_foe = foe
	_reach = reach
	_strike_left = delay
	_fight_origin = global_position


func stop_fighting() -> void:
	if _is_goblin and _foe != null and _reach != INF:
		_rig.cancel_attack_anim()
	_foe = null
	_lunge = 0.0


func get_foe() -> StageActor:
	return _foe


func is_dead() -> bool:
	return _is_dead


func strike() -> void:
	if _rig != null:
		_rig.trigger_attack_anim()
	else:
		_human.play_action(HumanModel.ATTACK_CLIP, 1.4)


## Tek bir hareketi verilen hızda oynar (bkz. StylizedRig.play_step).
func perform(step: Dictionary) -> void:
	_rig.play_step(step)


## Goblinin sağ eline kısa, geniş bir satır verir.
func hold_cleaver() -> void:
	var cleaver := SwordModel.new()
	cleaver.blade_length = 0.55
	cleaver.blade_width = 0.2
	cleaver.gold_color = Color(0.2, 0.17, 0.14)
	cleaver.rune_color = cleaver.steel_color
	cleaver.rune_glow = 0.0
	var hand := BoneAttachment3D.new()
	hand.bone_name = GOBLIN_HAND
	_rig.find_children("*", "Skeleton3D", true, false)[0].add_child(hand)
	hand.add_child(cleaver)


## Dizlerini kırar: kalça depth metre alçalır, ayaklar yerinde kalır (sadece Mixamo kahramanı).
func bend_knees(depth: float) -> void:
	if _knees == null:
		_knees = KneeBend.new()
		_rig.find_children("*", "Skeleton3D", true, false)[0].add_child(_knees)
	_knees.depth = depth


## Kahraman oturur: yeri kalçasının altındaki tabandır (scripts/tools/sitting_clip_builder.gd).
## clip: "sit_idle" ya da "sit_talk". blend: önceki klipten geçiş süresi (s).
func sit(clip: StringName, blend: float = 0.4) -> void:
	var player := _rig.find_child("MixamoAnimations", true, false) as AnimationPlayer
	if not player.has_animation_library(SITTING):
		player.add_animation_library(SITTING, load(SITTING_PATH % _hero_id) as AnimationLibrary)
	# StylizedRig bekleme klibini geri açmasın.
	_rig.set_process(false)
	player.speed_scale = 1.0
	player.play(SITTING + "/" + clip, blend)
	set_process(false)


## Oturmadan önceki hâline döner. Kesmenin arkasında çağrılır, geçişi yoktur.
func stand() -> void:
	set_process(true)
	_rig.set_process(true)
	var player := _rig.find_child("MixamoAnimations", true, false) as AnimationPlayer
	player.play(HERO_IDLE, 0.0, 1.0)
	if _gaze != null:
		_gaze.queue_free()
		_gaze = null


## Başı ve üst gövdesi (GazeBend). İlk çağrıda kurulur.
func get_gaze() -> GazeBend:
	if _gaze == null:
		_gaze = GazeBend.new()
		_gaze.is_human = _human != null
		find_children("*", "Skeleton3D", true, false)[0].add_child(_gaze)
	return _gaze


## İnsan sürücü sırasına oturur, dizginleri tutar. Dizginlerin bağlanacağı ellerini verir (sol, sağ).
func sit_and_drive() -> Array[Node3D]:
	var skeleton := _human.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_driver = DriverPose.new()
	skeleton.add_child(_driver)
	var hands: Array[Node3D] = []
	for bone: StringName in DriverPose.HANDS:
		var hand := BoneAttachment3D.new()
		hand.bone_name = bone
		skeleton.add_child(hand)
		hands.append(hand)
	return hands


## Sürücü sıradan yere atlar, inerken doğrulur. on_ground: ayağı yere değince.
func hop_down(landing: Vector3, seconds: float, on_ground: Callable) -> void:
	var from: Vector3 = global_position
	var to: Vector3 = snap_to_ground(get_world_3d(), landing)
	face(to + from.direction_to(to) * 4.0)
	# Havadayken yer değiştirmesi koşu sayılmasın.
	_human.is_planted = true
	var fly: Callable = func(weight: float) -> void:
		global_position = from.lerp(to, weight) + Vector3.UP * sin(weight * PI) * HOP_HEIGHT
		_driver.weight = 1.0 - smoothstep(0.0, 0.55, weight)
	var land: Callable = func() -> void:
		_human.is_planted = false
		on_ground.call()
	var tween: Tween = create_tween()
	tween.tween_method(fly, 0.0, 1.0, seconds)
	tween.tween_callback(land)


## Kahraman bir yeteneğinin hareketini yapar. Etkisi yoktur, sadece görüntü.
func gesture(skill_id: String) -> void:
	_rig.trigger_cast_anim(-1, skill_id)


## Kahraman bakınmayı bırakır, gözü karşısındakindedir. Sadece dururken.
func set_steady(is_steady: bool) -> void:
	var player: AnimationPlayer
	for node: Node in _rig.find_children("*", "AnimationPlayer", true, false):
		if (node as AnimationPlayer).has_animation(HERO_IDLE):
			player = node as AnimationPlayer
	if player == null:
		return
	_rig.set_process(not is_steady)
	player.speed_scale = STEADY_RATE if is_steady else 1.0
	if is_steady and (player.current_animation != HERO_IDLE or player.current_animation_position > 0.8):
		player.stop(true)
		player.play(HERO_IDLE, 0.25)


## Kahramanın silahı ve çemberi (HeroGear). Yoksa null.
func get_gear() -> HeroGear:
	return _rig.gear if _rig != null else null


## Goblin öne eğilip tam hızla koşar: adımları hızına uyar, ayakları kaymaz.
func charge(path: PackedVector3Array, new_speed: float) -> void:
	move_along(path, new_speed)
	_is_charging = true


## Goblin koşarken silahını bu sürede kaldırır.
func raise_arm(seconds: float) -> void:
	_arm = ArmRaise.new()
	_rig.find_children("*", "Skeleton3D", true, false)[0].add_child(_arm)
	create_tween().tween_property(_arm, ^"weight", 1.0, seconds).set_trans(Tween.TRANS_SINE)


## Goblin ölür: push kadar öteye savrulur, yere düşünce hızıyla yuvarlanıp durur. rolls: kaç tam tur.
func launch(push: Vector3, time: float, rolls: float) -> void:
	die()
	if _arm != null:
		create_tween().tween_property(_arm, ^"weight", 0.0, 0.12)
	(_rig.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer).speed_scale = 1.7
	_launch_from = global_position
	_launch_to = snap_to_ground(get_world_3d(), global_position + push)
	_launch_time = time
	_launch_elapsed = 0.0
	# Yanına savrulursa o yana yuvarlanır (Z'de artı açı gövdeyi -X'e devirir).
	_launch_rolls = -rolls * signf(push.dot(global_basis.x))


## Yavaşça silikleşip kaybolur.
func fade_away(seconds: float) -> void:
	var tween: Tween = create_tween().set_parallel(true)
	for node: Node in find_children("*", "GeometryInstance3D", true, false):
		tween.tween_property(node, ^"transparency", 1.0, seconds)
	tween.chain().tween_callback(hide)


## Yere yığılır ve öyle kalır (sadece insan ve goblin).
func die() -> void:
	stop_fighting()
	stop()
	_is_dead = true
	if _human != null:
		_human.play_death()
	elif _is_goblin:
		# StylizedRig'in goblin için ölüm klibi yok, klip doğrudan oynar.
		_rig.set_process(false)
		var player := _rig.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		player.speed_scale = 1.0
		player.play(GOBLIN_DEATH, 0.1)


## Eğilip korkar. time: ne kadar sürer.
func cower(time: float) -> void:
	if _human != null and not _is_dead:
		_human.play_action(HumanModel.DUCK_CLIP, HumanModel.DUCK_LENGTH / time)


## Nefes nefese durur: rate 1'den büyükse bekleme animasyonu hızlanır.
func pant(rate: float) -> void:
	if _human != null:
		_human.idle_rate = rate


## Patlamada irkilir: durur, goblin yana sarsılır, asker eğilir.
func startle(time: float, from: Vector3) -> void:
	stop_fighting()
	stop()
	_velocity = 0.0
	_freeze_left = time
	_face_at = from
	if _human != null:
		_human.play_action(HumanModel.DUCK_CLIP, 1.6, time)


func _process(delta: float) -> void:
	if _is_dead:
		_tumble(delta)
		return
	_match_stride()
	_lean_body(delta)
	if _freeze_left > 0.0:
		_freeze_left -= delta
		_turn_to(_face_at, delta)
		return
	if is_moving():
		_walk(delta)
		return
	_velocity = 0.0
	if is_instance_valid(_foe):
		_fight(delta)
	_turn_to(_face_at, delta)


func _walk(delta: float) -> void:
	_velocity = move_toward(_velocity, speed, ACCELERATION * delta)
	var target: Vector3 = _path[_path_index]
	var to := Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)
	var step: float = _velocity * delta
	if to.length() <= maxf(ARRIVE_DISTANCE, step):
		_path_index += 1
		if not is_moving():
			arrived.emit()
		return
	global_position = snap_to_ground(get_world_3d(), global_position + to.normalized() * step)
	_turn_to(global_position + to, delta)


func _match_stride() -> void:
	if not _is_charging:
		return
	_rig.rotation.x = -deg_to_rad(13.0) * clampf(_velocity / speed, 0.0, 1.0)
	var player := _rig.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	if player.current_animation.begins_with("Running"):
		player.speed_scale = maxf(_velocity / GOBLIN_STRIDE, 0.6)


func _tumble(delta: float) -> void:
	if _launch_elapsed >= _launch_time:
		return
	_launch_elapsed = minf(_launch_elapsed + delta, _launch_time)
	var progress: float = _launch_elapsed / _launch_time
	var hop: float = sin(minf(progress / 0.4, 1.0) * PI) * LAUNCH_HOP
	global_position = _launch_from.lerp(_launch_to, 1.0 - pow(1.0 - progress, 2.0)) + Vector3.UP * hop
	var turn: float = _launch_rolls * TAU * (1.0 - pow(1.0 - clampf((progress - 0.25) / 0.75, 0.0, 1.0), 2.0))
	var axis := Vector3.UP * (ROLL_HEIGHT + 0.16 * absf(sin(turn)))
	_rig.transform = Transform3D(Basis(Vector3.BACK, turn), axis) * Transform3D(Basis(), Vector3.DOWN * ROLL_HEIGHT)


func _fight(delta: float) -> void:
	_face_at = _foe.global_position
	_strike_left -= delta
	if _strike_left <= 0.0 and _can_reach():
		_strike_left = randf_range(0.7, 1.2)
		_lunge = FIGHT_LUNGE
		strike()
	# Hamlede öne atılır, sonra geri çekilir.
	_lunge = move_toward(_lunge, 0.0, delta * 1.1)
	if _reach != INF:
		return
	var toward: Vector3 = _fight_origin.direction_to(_foe._fight_origin)
	var goal: Vector3 = _fight_origin + toward * sin(_lunge / FIGHT_LUNGE * PI) * FIGHT_LUNGE
	global_position = snap_to_ground(get_world_3d(), global_position.lerp(goal, minf(delta * 9.0, 1.0)))


func _can_reach() -> bool:
	if _reach == INF:
		return true
	if _foe._is_dead or _foe.is_moving() or not _foe.is_visible_in_tree():
		return false
	var to: Vector3 = (_foe.global_position - global_position) * Vector3(1.0, 0.0, 1.0)
	var front: Vector3 = global_basis.z if _human != null else -global_basis.z
	return to.length() < _reach and front.angle_to(to) < FIGHT_ANGLE


## Ayakları yerinde hamle: model öne kayar, yürüme animasyonu başlamaz.
func _lean_body(delta: float) -> void:
	if _reach == INF:
		return
	var goal: float = sin(_lunge / FIGHT_LUNGE * PI) * FIGHT_LUNGE * 0.6 if is_instance_valid(_foe) else 0.0
	_lean = move_toward(_lean, goal, delta * LEAN_SPEED)
	if _human != null:
		_human.position.z = _lean
		_human.is_planted = not is_moving()
	else:
		_rig.position.z = -_lean


func _turn_to(point: Vector3, delta: float) -> void:
	var to: Vector3 = point - global_position
	if not point.is_finite() or Vector2(to.x, to.z).length_squared() < 0.01:
		return
	# HumanModel'in önü +Z, StylizedRig'in önü -Z.
	var yaw: float = atan2(to.x, to.z) if _human != null else atan2(-to.x, -to.z)
	global_rotation.y = lerp_angle(global_rotation.y, yaw, minf(TURN_SPEED * delta, 1.0))


## Noktayı altındaki ya da biraz üstündeki zemine oturtur. Karakterler zemin sayılmaz.
static func snap_to_ground(world: World3D, point: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * GROUND_RAY * 0.5, point + Vector3.DOWN * GROUND_RAY)
	var hit: Dictionary = world.direct_space_state.intersect_ray(query)
	if not hit.is_empty() and not hit["collider"] is CharacterBody3D:
		point.y = (hit["position"] as Vector3).y
	return point
