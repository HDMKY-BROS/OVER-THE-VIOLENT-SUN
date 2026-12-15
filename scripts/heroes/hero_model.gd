class_name HeroModel
extends Node3D
## Kahramanın iskeletli 3D modeli ve animasyonları (Dota tarzı).
##
## Modeli ve animasyon dosyalarını (glTF/GLB) yükler, silahı (yay) ele takar
## ve kahramanın durumuna göre doğru animasyonu oynatır:
## - Boşta: idle_animation, savaşta beklerken: combat_idle_animation
## - Yürürken / koşarken: walk / run animasyonu, hıza göre hızlanır
## - Saldırı: yay gerilirken draw_animation (gerilme süresine sığdırılır),
##   ok çıkınca release_animation. Yayın kirişi de gerilir, ele ok gelir.
## - Yetenek: skill_animations[yetenek sırası]
## - Ölüm: death_animation
##
## Model değişince (ör. Veyra'nın kendi modeli gelince) sadece Inspector'daki
## dosyalar ve animasyon adları değişir, kod aynı kalır.
## Animasyonlar modelle aynı iskelet yollarını kullanmalıdır
## (ör. "Rig_Medium/Skeleton3D:hips").
## Mixamo gibi her dosyada tek animasyon varsa animasyonun adı dosyanın adı olur
## (ör. "standing_draw_arrow.fbx" -> "standing_draw_arrow").
##
## Kahramanın alt düğümüdür. Bu düğüm varsa kahraman 2D resmi gizler.
##
## Ağ notu: sadece görüntüdür, her bilgisayarda yerelde çalışır.
## Hareketi konum farkından ölçer, saldırıyı RangedAttack sinyallerinden alır.

@export_group("Model")
## Karakter modeli (glTF/GLB sahnesi).
@export var model_scene: PackedScene
## Animasyon dosyaları. İçlerindeki AnimationPlayer'ların animasyonları birleştirilir.
@export var animation_scenes: Array[PackedScene] = []
## Modelin boyu ile oynamak için.
@export_range(0.1, 5.0, 0.05) var model_scale: float = 0.9
## Model +Z yönüne bakıyorsa (glTF varsayılanı) açık kalsın. Kahramanın önü -Z.
@export var model_faces_positive_z: bool = true
## Model dosyası farklı birimle geldiyse (ör. Mixamo'dan çok küçük) bu çarpanla büyütülür.
## Silah bu büyütmeden etkilenmez.
@export var model_import_scale: float = 1.0
## Animasyonlardaki ileri kayma (kök hareketi) bu kemikten silinir, karakter yerinde kalır.
## Kahramanı oyun yürütür. Mixamo için "mixamorig_Hips". Boş: dokunulmaz.
@export var root_motion_bone: StringName = &""

@export_group("Silah")
## Elde tutulan silah (yay).
@export var weapon_scene: PackedScene
## Silahın takıldığı kemik.
@export var weapon_bone: StringName = &"handslot.l"
## Silahın el kemiğine göre dönüşü. Atışta ve yeteneklerde silah eli böyle izler.
## BowModel için: yayın +Y ekseni üst kol, -Z ekseni okun gittiği yön.
@export var weapon_rotation_degrees: Vector3 = Vector3(0, 0, 180)
## Silahın kemiğe göre kayması (metre). Kemik bileğe denk geliyorsa avuca taşımak için.
@export var weapon_offset: Vector3 = Vector3.ZERO
@export_range(0.1, 5.0, 0.05) var weapon_scale: float = 1.0
## Yayın kirişini geren karışım şekli (blend shape) adı. Yoksa boş bırak.
@export var weapon_draw_blend_shape: StringName = &"Draw"
## Yay gerilirken ele gelen ok. Ucu başlangıç noktasında, gövdesi +Z yönünde
## uzanmalı (ArrowModel gibi).
@export var nocked_arrow_scene: PackedScene
## Oku tutan elin kemiği.
@export var draw_hand_bone: StringName = &"handslot.r"
## Kirişi çeken parmakların el kemiğine göre yeri (metre, kemiğin kendi ekseninde).
## Mixamo'da el kemiği bilektedir, parmaklar kemiğin +Y yönündedir.
@export var draw_hand_offset: Vector3 = Vector3.ZERO
## Boştayken (bekleme, yürüme, koşu) silah elin dönüşünü değil, karaktere göre
## sabit bir duruşu izler. Silahın +Y ekseninin (yayın üst kolu) baktığı yön:
## x sol, y yukarı, z ileri. Sıfır: silah hep eli izler.
@export var carry_limb_direction: Vector3 = Vector3.ZERO
## Taşırken silahın -Z ekseninin (okun yönü) baktığı yön: x sol, y yukarı, z ileri.
@export var carry_arrow_direction: Vector3 = Vector3(0, 0, 1)

@export_group("Animasyonlar")
@export var idle_animation: StringName = &"Idle_A"
@export var combat_idle_animation: StringName = &"Ranged_Bow_Idle"
@export var walk_animation: StringName = &"Walking_A"
@export var run_animation: StringName = &"Running_A"
## Bu hızın üstünde koşu animasyonu oynar.
@export_range(0.0, 20.0, 0.1, "suffix:m/s") var run_threshold: float = 2.5
## Yürüme ve koşu animasyonlarının normal hızda karşılık geldiği hareket hızları.
@export_range(0.1, 20.0, 0.1, "suffix:m/s") var walk_reference_speed: float = 1.8
@export_range(0.1, 20.0, 0.1, "suffix:m/s") var run_reference_speed: float = 4.2
@export var draw_animation: StringName = &"Ranged_Bow_Draw"
## Boştayken saldırıya başlarken gerilme animasyonunun oynatılan bölümü (sn): x'ten y'ye.
@export var draw_segment_from_idle: Vector2 = Vector2(0.25, 1.25)
## Art arda atışlarda (yay zaten kalkık) oynatılan bölüm.
@export var draw_segment_in_combat: Vector2 = Vector2(0.6, 1.25)
## Animasyonun bu anından sonra kiriş gerilmeye başlar (sn).
@export var string_pull_start: float = 0.8
@export var release_animation: StringName = &"Ranged_Bow_Release"
@export var death_animation: StringName = &"Death_A"
## Her yetenek için animasyon (sıra HeroData.skills ile aynı). Boş: animasyon yok.
@export var skill_animations: PackedStringArray = PackedStringArray()
## Yetenek animasyonlarının oynatma hızları.
@export var skill_animation_speeds: PackedFloat32Array = PackedFloat32Array()

const BLEND_TIME: float = 0.12
## Silahın taşıma ve nişan duruşu arasındaki geçiş süresi.
const CARRY_BLEND_TIME: float = 0.2
## Germe başlarken kirişin parmaklara gelme süresi (animasyon saniyesi).
const STRING_GRAB_TIME: float = 0.08

## Aynı dosyalardan birleştirilen animasyonlar bir kez hazırlanır, kahramanlar paylaşır.
static var _library_cache: Dictionary = {}

var _hero: Hero
var _attack: RangedAttack
var _model: Node3D
var _player: AnimationPlayer
var _skeleton: Skeleton3D
var _weapon_mesh: MeshInstance3D
var _weapon_slot: BoneAttachment3D
## Yayın tutulduğu nokta (silahın kendisi).
var _grip: Node3D
var _hand_slot: BoneAttachment3D
var _nocked_arrow: Node3D
## Silah koddan çizilen bir yaysa (kirişi gerilebilir).
var _bow: BowModel
## 1: silah taşıma duruşunda, 0: eli izliyor (nişan).
var _carry_weight: float = 1.0

var _last_position: Vector3
var _speed: float = 0.0
## Son karedeki gerçek hareket (yatay).
var _last_motion: Vector3 = Vector3.ZERO
var _dead: bool = false
## Bu süre bitene kadar yetenek / atış animasyonu yarıda kesilmez (yürüme hariç).
var _action_lock: float = 0.0
var _draw_segment: Vector2 = Vector2.ZERO


func _ready() -> void:
	_hero = get_parent() as Hero
	if model_scene == null or _hero == null:
		return
	_model = model_scene.instantiate() as Node3D
	if _model == null:
		return
	add_child(_model)
	_model.scale = Vector3.ONE * model_import_scale
	rotation.y = PI if model_faces_positive_z else 0.0
	scale = Vector3.ONE * model_scale

	var skeletons: Array[Node] = _model.find_children("*", "Skeleton3D", true, false)
	_skeleton = skeletons[0] as Skeleton3D if not skeletons.is_empty() else null
	_player = AnimationPlayer.new()
	_player.name = "AnimationPlayer"
	_model.add_child(_player)
	_player.add_animation_library(&"", _get_library())
	_attach_weapon()

	_last_position = _hero.global_position
	# Not: alt düğümler üstten önce hazır olur, kahramanın @onready değişkenleri henüz boş.
	_attack = _hero.get_node_or_null("MeleeAttack") as RangedAttack
	if _attack != null:
		_attack.windup_started.connect(_on_windup_started)
		_attack.windup_canceled.connect(_on_windup_canceled)
		_attack.released.connect(_on_released)
	_hero.skill_cooldown_started.connect(_on_skill_used)
	(_hero.get_node("Health") as Health).died.connect(_on_died)
	_play(idle_animation, 0.0)


## Model yüklendi mi? Yüklenmediyse kahraman 2D resmi gösterir.
func is_active() -> bool:
	return _model != null


## Okun çıktığı yer: yayın tutulduğu el. Model yoksa göğüs hizası.
func get_projectile_origin() -> Vector3:
	if _grip != null:
		return _grip.global_position
	return _hero.global_position + Vector3.UP * 1.3


## Şu an oynayan animasyonun adı (test ve hata ayıklama için).
func get_current_animation() -> StringName:
	return _player.current_animation if _player != null else &""


func _process(delta: float) -> void:
	if _model == null:
		return
	_measure_speed(delta)
	_update_weapon_pose(delta)
	_update_bow()
	if _dead:
		return

	var moving: bool = _speed > 0.3
	if _action_lock > 0.0:
		_action_lock -= delta
		# Dota'daki gibi: yürümeye başlamak atış sonrası / yetenek animasyonunu keser.
		# Sadece yürüme emri keser. Yeteneğin kendi itmesi (ör. Veyra'nın atılması)
		# kahramanı oynatsa da animasyon sürer.
		if not _is_walking_by_order():
			return
		_action_lock = 0.0
	if _attack != null and _attack.is_winding_up():
		return

	if moving:
		if _speed > run_threshold:
			_play(run_animation, BLEND_TIME, _speed / run_reference_speed)
		else:
			_play(walk_animation, BLEND_TIME, _speed / walk_reference_speed)
	elif _is_in_combat():
		_play(combat_idle_animation, 0.2)
	else:
		_play(idle_animation, 0.2)


func _measure_speed(delta: float) -> void:
	var moved: Vector3 = _hero.global_position - _last_position
	_last_position = _hero.global_position
	moved.y = 0.0
	_last_motion = moved
	var speed_now: float = moved.length() / maxf(delta, 0.0001)
	_speed = lerpf(_speed, speed_now, 1.0 - exp(-15.0 * delta))


## Kahraman kendi yürüyüşüyle mi gidiyor? Yürürken hızı (velocity) dolu olur ve
## kahraman o yöne gider. Yetenek itmesinde (tween) ise kahraman başka yöne itilir
## (yol bulucu onu başladığı yere geri çekmeye çalışır, hız ters yöndedir).
## Ağ notu: velocity sunucuda hesaplanır. İstemcide boş kalırsa animasyon kesilmez,
## kısa süre sonra kendiliğinden yürümeye geçer.
func _is_walking_by_order() -> bool:
	var walk := Vector3(_hero.velocity.x, 0.0, _hero.velocity.z)
	if walk.length() < 0.3:
		return false
	return _last_motion.dot(walk) > 0.0


func _is_in_combat() -> bool:
	var target: Enemy = _hero._attack_target
	return target != null and is_instance_valid(target) and not target.health.is_dead()


## Kiriş ve eldeki ok, gerilme animasyonunun anına göre.
func _update_bow() -> void:
	var pull: float = 0.0
	var drawing: bool = not _dead and _player.current_animation == draw_animation
	var time: float = _player.current_animation_position if drawing else 0.0
	var on_string: bool = drawing and time > string_pull_start
	if drawing:
		pull = clampf((time - string_pull_start) / maxf(_draw_segment.y - string_pull_start, 0.01), 0.0, 1.0)
	if _weapon_mesh != null and weapon_draw_blend_shape != &"":
		var shape: int = _weapon_mesh.find_blend_shape_by_name(weapon_draw_blend_shape)
		if shape >= 0:
			_weapon_mesh.set_blend_shape_value(shape, pull)
	var fingers: Vector3 = _get_draw_point()
	if _bow != null and _hand_slot != null:
		if on_string:
			# Kiriş önce parmaklara gelir, sonra elle birlikte geri çekilir.
			var grab: float = clampf((time - string_pull_start) / STRING_GRAB_TIME, 0.0, 1.0)
			_bow.pull_string_to(_bow.get_rest_nock_global().lerp(fingers, grab))
		else:
			_bow.release_string()
	if _nocked_arrow != null:
		_nocked_arrow.visible = drawing and time > string_pull_start - 0.15
		if _nocked_arrow.visible:
			_place_nocked_arrow(fingers, on_string)


## Eldeki ok: arka ucu kirişte (germeden önce parmaklarda), ucu yaya doğru.
## Ok sahnesinin ucu başlangıç noktasındadır, gövdesi +Z yönünde uzanır (ArrowModel).
func _place_nocked_arrow(fingers: Vector3, on_string: bool) -> void:
	if _hand_slot == null or _grip == null:
		return
	var nock: Vector3 = fingers
	var rest: Vector3 = _grip.global_position
	if _bow != null:
		rest = _bow.get_arrow_rest_global()
		if on_string:
			nock = _bow.get_nock_global()
	if nock.distance_squared_to(rest) < 0.0001:
		return
	var direction: Vector3 = (rest - nock).normalized()
	var up: Vector3 = Vector3.UP if absf(direction.y) < 0.98 else Vector3.FORWARD
	var arrow := _nocked_arrow as ArrowModel
	var length: float = arrow.length if arrow != null else 0.8
	_nocked_arrow.global_transform = Transform3D(Basis.looking_at(direction, up), nock + direction * length)


## Kirişi çeken parmakların yeri (dünya). El kemiği bilekte olduğu için
## draw_hand_offset eklenir (model dosyasının birim büyütmesi hesaba katılır).
func _get_draw_point() -> Vector3:
	if _hand_slot == null:
		return Vector3.ZERO
	return _hand_slot.global_transform * (draw_hand_offset / maxf(model_import_scale, 0.0001))


## Boştayken (bekleme, yürüme, koşu) silah karaktere göre sabit bir duruşta durur,
## atışta, yeteneklerde ve ölürken eli izler. Geçiş yumuşaktır.
func _update_weapon_pose(delta: float) -> void:
	if _grip == null or carry_limb_direction == Vector3.ZERO:
		return
	var current: StringName = _player.current_animation
	var carrying: bool = not _dead and current in [idle_animation, combat_idle_animation, walk_animation, run_animation]
	_carry_weight = move_toward(_carry_weight, 1.0 if carrying else 0.0, delta / CARRY_BLEND_TIME)
	var parent_rotation: Quaternion = _grip.get_parent_node_3d().global_basis.get_rotation_quaternion()
	var aim: Quaternion = parent_rotation * Basis.from_euler(weapon_rotation_degrees * PI / 180.0).get_rotation_quaternion()
	var rotation_now: Quaternion = aim.slerp(_carry_rotation(), _carry_weight)
	_grip.basis = Basis(parent_rotation.inverse() * rotation_now).scaled(Vector3.ONE * weapon_scale)


## Taşıma duruşunda silahın dünya dönüşü (carry_limb_direction, carry_arrow_direction).
func _carry_rotation() -> Quaternion:
	# Model dosyası +Z'ye bakıyorsa bu düğüm çevrilmiştir, karakterin önü yerelde +Z olur.
	var forward: Vector3 = Vector3.BACK if model_faces_positive_z else Vector3.FORWARD
	var left: Vector3 = Vector3.UP.cross(forward)
	var limb: Vector3 = (left * carry_limb_direction.x + Vector3.UP * carry_limb_direction.y + forward * carry_limb_direction.z).normalized()
	var aim: Vector3 = left * carry_arrow_direction.x + Vector3.UP * carry_arrow_direction.y + forward * carry_arrow_direction.z
	aim -= limb * aim.dot(limb)
	if aim.length_squared() < 0.0001:
		aim = forward - limb * forward.dot(limb)
	var z_axis: Vector3 = -aim.normalized()
	var local := Basis(limb.cross(z_axis), limb, z_axis)
	return global_basis.get_rotation_quaternion() * local.get_rotation_quaternion()


# --- Sinyaller ---

func _on_windup_started(_target: Node3D, duration: float) -> void:
	if _dead:
		return
	# Yay zaten kalkıksa (art arda atış) baştaki kaldırma kısmını atla.
	var current: StringName = _player.current_animation
	var in_combat: bool = current == release_animation or current == combat_idle_animation or current == draw_animation
	_draw_segment = draw_segment_in_combat if in_combat else draw_segment_from_idle
	var length: float = maxf(_draw_segment.y - _draw_segment.x, 0.05)
	# Gerilme süresince animasyonu tut. Sunucuda RangedAttack.is_winding_up() de tutar,
	# ama istemcide gerilme bilgisi yok; orada bu kilit tutar. İptal olursa kilit sıfırlanır.
	_action_lock = duration
	_play(draw_animation, 0.08, length / maxf(duration, 0.05), true)
	_player.seek(_draw_segment.x, true)


func _on_windup_canceled() -> void:
	_action_lock = 0.0


func _on_released(_target: Node3D) -> void:
	if _dead:
		return
	_play(release_animation, 0.05, 1.0, true)
	# Atış sonrası kısa bir süre kollar inmeden yürümeye kesilebilir, beklemeye kesilmez.
	_action_lock = 0.45


func _on_skill_used(skill_index: int, _duration: float) -> void:
	if _dead or skill_index < 0 or skill_index >= skill_animations.size():
		return
	var anim_name := StringName(skill_animations[skill_index])
	if anim_name == &"" or not _player.has_animation(anim_name):
		return
	var speed: float = skill_animation_speeds[skill_index] if skill_index < skill_animation_speeds.size() else 1.0
	_play(anim_name, 0.06, speed, true)
	_action_lock = _player.get_animation(anim_name).length / maxf(speed, 0.05) * 0.8


func _on_died() -> void:
	_dead = true
	_action_lock = 0.0
	_play(death_animation, 0.1, 1.0, true)


# --- Kurulum ---

## Aynı animasyonu tekrar baştan başlatmadan oynatır (restart: baştan başlat).
func _play(anim_name: StringName, blend: float, speed: float = 1.0, restart: bool = false) -> void:
	if not _player.has_animation(anim_name):
		return
	if _player.current_animation == anim_name and not restart:
		_player.speed_scale = clampf(speed, 0.3, 3.0)
		return
	_player.speed_scale = 1.0
	_player.play(anim_name, blend, clampf(speed, 0.05, 10.0))
	if restart:
		_player.seek(0.0, true)


## Animasyon dosyalarını tek kütüphanede birleştirir. Döngüsü olması gerekenleri döngüye alır.
func _get_library() -> AnimationLibrary:
	var key: String = ""
	for scene: PackedScene in animation_scenes:
		if scene != null:
			key += scene.resource_path + ";"
	key += "|" + ",".join([idle_animation, combat_idle_animation, walk_animation, run_animation, root_motion_bone])
	if _library_cache.has(key):
		return _library_cache[key]

	var library := AnimationLibrary.new()
	var looping: Array[StringName] = [idle_animation, combat_idle_animation, walk_animation, run_animation]
	for scene: PackedScene in animation_scenes:
		if scene == null:
			continue
		var holder: Node = scene.instantiate()
		var file_name := StringName(scene.resource_path.get_file().get_basename())
		for found: Node in holder.find_children("*", "AnimationPlayer", true, false):
			var source := found as AnimationPlayer
			for lib_name: StringName in source.get_animation_library_list():
				var source_library: AnimationLibrary = source.get_animation_library(lib_name)
				var names: Array[StringName] = source_library.get_animation_list()
				for source_name: StringName in names:
					# Dosyada tek animasyon varsa (Mixamo: hepsinin adı "mixamo_com") dosya adını kullan.
					var anim_name: StringName = file_name if names.size() == 1 else source_name
					if library.has_animation(anim_name):
						continue
					var anim: Animation = source_library.get_animation(source_name)
					var is_looping: bool = anim_name in looping
					if is_looping or root_motion_bone != &"":
						anim = anim.duplicate() as Animation
					if is_looping:
						anim.loop_mode = Animation.LOOP_LINEAR
					if root_motion_bone != &"":
						_remove_root_drift(anim)
					library.add_animation(anim_name, anim)
		holder.free()
	_library_cache[key] = library
	return library


## Kök kemiğin baştan sona yatay kaymasını (X ve Z) siler. Yürüme sırasındaki
## doğal sallanma kalır, sadece animasyonun karakteri ileri götürmesi kalkar.
func _remove_root_drift(anim: Animation) -> void:
	for track: int in anim.get_track_count():
		if anim.track_get_type(track) != Animation.TYPE_POSITION_3D:
			continue
		if StringName(anim.track_get_path(track).get_concatenated_subnames()) != root_motion_bone:
			continue
		var count: int = anim.track_get_key_count(track)
		if count < 2:
			return
		var first: Vector3 = anim.track_get_key_value(track, 0)
		var last: Vector3 = anim.track_get_key_value(track, count - 1)
		var end_time: float = maxf(anim.track_get_key_time(track, count - 1), 0.0001)
		for key: int in count:
			var value: Vector3 = anim.track_get_key_value(track, key)
			var t: float = anim.track_get_key_time(track, key) / end_time
			value.x -= (last.x - first.x) * t
			value.z -= (last.z - first.z) * t
			anim.track_set_key_value(track, key, value)
		return


func _attach_weapon() -> void:
	if _skeleton == null:
		return
	if weapon_scene != null and _skeleton.find_bone(weapon_bone) >= 0:
		_weapon_slot = BoneAttachment3D.new()
		_weapon_slot.bone_name = weapon_bone
		_skeleton.add_child(_weapon_slot)
		# Modelin dosya birimi büyütmesi silahı etkilemesin.
		var holder := Node3D.new()
		holder.scale = Vector3.ONE / maxf(model_import_scale, 0.0001)
		_weapon_slot.add_child(holder)
		var weapon: Node = weapon_scene.instantiate()
		holder.add_child(weapon)
		if weapon is Node3D:
			var weapon_3d := weapon as Node3D
			_grip = weapon_3d
			weapon_3d.rotation_degrees = weapon_rotation_degrees
			weapon_3d.position = weapon_offset
			weapon_3d.scale = Vector3.ONE * weapon_scale
		_bow = weapon as BowModel
		var meshes: Array[Node] = weapon.find_children("*", "MeshInstance3D", true, false)
		if weapon is MeshInstance3D:
			meshes.push_front(weapon)
		# Koddan çizilen yayın kirişi kendisi gerilir, karışım şekline gerek yok.
		if _bow == null and not meshes.is_empty():
			_weapon_mesh = meshes[0] as MeshInstance3D
	if (nocked_arrow_scene != null or _bow != null) and _skeleton.find_bone(draw_hand_bone) >= 0:
		_hand_slot = BoneAttachment3D.new()
		_hand_slot.bone_name = draw_hand_bone
		_skeleton.add_child(_hand_slot)
	if nocked_arrow_scene != null and _hand_slot != null:
		_nocked_arrow = nocked_arrow_scene.instantiate() as Node3D
		_nocked_arrow.top_level = true
		_nocked_arrow.visible = false
		add_child(_nocked_arrow)
