class_name StylizedRig
extends Node3D
## İskeletli/animasyonlu .glb/.gltf 3D karakter ve canavar modelleri için
## AnimationPlayer geçişleri (Idle/Run/Attack/Cast), hasar parlaması (hit flash)
## ve durum etkisi tonlaması (Ayaz/Donma/Sersem/Yanma) yöneticisi.

const UNIT_SHADER: Shader = preload("res://scenes/shaders/stylized_unit.gdshader")
## Mixamo modellerinde sürekli dönen animasyon rolleri.
const MIXAMO_LOOPING_ROLES: PackedStringArray = ["idle", "run"]
## Mixamo modellerinde yetenek sırası -> animasyon rolü (0 pasif, 1 Q, 2 W, 3 E, 4 R).
const MIXAMO_SKILL_ROLES: PackedStringArray = ["", "skill_q", "skill_w", "skill_e", "skill_r"]
## Mixamo iskeletinin kök kemiği. İleri kayması silinir, karakteri oyun yürütür.
const MIXAMO_ROOT_BONE: StringName = &"mixamorig_Hips"
## Gövdesi yatayda sabit kalan roller. Mixamo'daki öne adım modeli kapsülden çıkarıp geri ışınlıyordu;
## öne atılma hissini artık _update_swing_pose verir.
const MIXAMO_PINNED_ROLES: PackedStringArray = ["attack", "evade", "skill_q", "skill_w", "skill_e", "skill_r"]

## Vuruşun hazırlık süresi (sn), saniyede 1 vuruşta. Saldırı hızı arttıkça kısalır.
const BASE_WINDUP: float = 0.2
const WINDUP_LIMITS: Vector2 = Vector2(0.06, 0.18)
## Vuruştan sonraki toparlanma en fazla bu kadar sürer (sn).
const MAX_RECOVERY: float = 0.45
## Toparlanma sırasında yürümeye ve beklemeye geçiş süreleri (sn).
const RUN_CANCEL_BLEND: float = 0.12
const IDLE_BLEND: float = 0.2
const RUN_SPEED_THRESHOLD: float = 0.35
## Aynı klip üst üste oynarken ikinci adıyla başlar, böylece kendisinden kendisine de yumuşak geçer.
const REPLAY_SUFFIX: String = "_tekrar"

var shield_dome: MeshInstance3D
var orbit_pivot: Node3D

var _anim_player: AnimationPlayer
var _idle_anim: StringName = &""
var _run_anim: StringName = &""
var _attack_anim: StringName = &""
var _cast_anim: StringName = &""
var _roll_anim: StringName = &""
var _current_anim: StringName = &""

var _std_materials: Array[StandardMaterial3D] = []
var _base_albedos: Array[Color] = []
var _shader_materials: Array[ShaderMaterial] = []

var _action_lock_timer: float = 0.0
var _hit_flash: float = 0.0
var _status_tint: Color = Color.WHITE
var _last_parent_pos: Vector3 = Vector3.ZERO
var _has_last_pos: bool = false

# Mixamo modelleri (bind_mixamo_model) için:
var _skeleton: Skeleton3D
## Yetenek sırası -> klip adı.
var _skill_anims: Dictionary = {}
var _death_anim: StringName = &""
## Klip adı -> Vector3(başlangıç oranı, bitiş oranı, oynama süresi sn). Klibin sadece
## bu aralığı bu sürede oynar; Mixamo kliplerinin sondaki dinlenmeye dönüş kısmı atlanır.
var _clip_timing: Dictionary = {}
## Koşu klibinin normal hızda karşılık geldiği hareket hızı (m/sn). 0: hız ayarı yok.
var _run_reference_speed: float = 0.0
var _is_dead: bool = false

# Normal vuruş: hazırlık (korunur) -> isabet -> toparlanma (yürüyünce kesilir).
## Sahibinin saldırı hızı (vuruş/sn), animasyon süresini belirler. Player günceller.
var attack_speed: float = 1.0
## Kombo adımları, bkz. set_attack_combo.
var _attack_combo: Array[Dictionary] = []
var _is_swinging: bool = false
var _swing_step: Dictionary = {}
var _swing_elapsed: float = 0.0
var _swing_windup: float = 0.0
var _swing_recovery: float = 0.0
## 0: normal duruş, 1: isabet anı. Eksi: hazırlıkta hafif geri çekilme.
var _swing_pose: float = 0.0
var _model_holder: Node3D
var _model_yaw: float = 0.0
## Vuruşta bileği kırılan silah (kılıç) ve normal açısı.
var _wrist_item: Node3D
var _wrist_base: Basis = Basis.IDENTITY


## Yüklenen .glb/.gltf karakter sahnesini ölçekler, yönünü -Z'ye hizalar ve animasyonlarını bağlar.
func bind_glb_model(
	model_scene: PackedScene,
	target_height: float,
	tint_multiply: Color,
	idle_candidates: Array[String],
	run_candidates: Array[String],
	attack_candidates: Array[String],
	cast_candidates: Array[String],
	yaw_offset_deg: float = 180.0
) -> Node3D:
	if model_scene == null:
		return null
	var inst: Node3D = model_scene.instantiate() as Node3D
	if inst == null:
		return null

	var holder := Node3D.new()
	holder.name = "ModelHolder"
	holder.rotation_degrees.y = yaw_offset_deg
	add_child(holder)
	holder.add_child(inst)

	# Boyuta göre normalize et ve ayakları tam Y=0'a oturt
	var bounds: AABB = _compute_local_bounds(inst)
	if bounds.size.y > 0.01:
		var s: float = target_height / bounds.size.y
		inst.scale = Vector3.ONE * s
		inst.position.y = -bounds.position.y * s

	# Tüm yüzey materyallerini benzersiz kopyalayıp Diablo karanlık gotik tonuna uyarla
	_collect_and_tune_materials(inst, tint_multiply)

	# İskelet AnimationPlayer'ı bul ve animasyon kliplerini bağla
	_anim_player = _find_animation_player(inst)
	if _anim_player != null:
		_idle_anim = _pick_clip(_anim_player, idle_candidates)
		_run_anim = _pick_clip(_anim_player, run_candidates)
		_attack_anim = _pick_clip(_anim_player, attack_candidates)
		_cast_anim = _pick_clip(_anim_player, cast_candidates)
		_roll_anim = _pick_clip(_anim_player, ["Roll", "Dodge_Forward"])

		_set_loop(_anim_player, _idle_anim, true)
		_set_loop(_anim_player, _run_anim, true)
		_set_loop(_anim_player, _attack_anim, false)
		_set_loop(_anim_player, _cast_anim, false)
		_set_loop(_anim_player, _roll_anim, false)

		if not _idle_anim.is_empty():
			_anim_player.play(_idle_anim)
			_current_anim = _idle_anim

	return holder


## Mixamo'dan gelen modeli bağlar: model ve her animasyon ayrı .fbx dosyasıdır.
## clips: rol -> PackedScene. Roller: idle, run, attack, evade, death,
## skill_q, skill_w, skill_e, skill_r. Olmayan rol oynatılmaz.
## timing: rol -> Vector3(başlangıç oranı, bitiş oranı, süre sn), bkz. _clip_timing.
## Mixamo iskeletinde zemin Y=0'dadır; model sadece boyuna göre ölçeklenir.
func bind_mixamo_model(
	model_scene: PackedScene,
	target_height: float,
	tint_multiply: Color,
	clips: Dictionary,
	timing: Dictionary = {},
	yaw_offset_deg: float = 180.0
) -> Node3D:
	if model_scene == null:
		return null
	var inst: Node3D = model_scene.instantiate() as Node3D
	if inst == null:
		return null

	var holder := Node3D.new()
	holder.name = "ModelHolder"
	holder.rotation_degrees.y = yaw_offset_deg
	add_child(holder)
	holder.add_child(inst)

	# Bağlanma (bind) kutusu modelin boyunu verir, yerini değil (yeri iskeletten gelir).
	var bounds: AABB = _compute_local_bounds(inst)
	var s: float = target_height / bounds.size.y if bounds.size.y > 0.0001 else 1.0
	inst.scale = Vector3.ONE * s
	_collect_and_tune_materials(inst, tint_multiply)

	var skeletons: Array[Node] = inst.find_children("*", "Skeleton3D", true, false)
	_skeleton = skeletons[0] as Skeleton3D if not skeletons.is_empty() else null

	var library := AnimationLibrary.new()
	for role: String in clips:
		var anim: Animation = _load_mixamo_clip(clips[role] as PackedScene)
		if anim == null:
			continue
		anim.loop_mode = Animation.LOOP_LINEAR if role in MIXAMO_LOOPING_ROLES else Animation.LOOP_NONE
		var drift: float = _remove_root_drift(anim)
		if role in MIXAMO_PINNED_ROLES:
			_pin_root(anim)
		if role == "run" and anim.length > 0.0:
			_run_reference_speed = drift * s / anim.length
		library.add_animation(StringName(role), anim)
		if role in MIXAMO_PINNED_ROLES:
			library.add_animation(StringName(role + REPLAY_SUFFIX), anim)
	_anim_player = AnimationPlayer.new()
	_anim_player.name = "MixamoAnimations"
	inst.add_child(_anim_player)
	_anim_player.add_animation_library(&"", library)

	_idle_anim = _role_clip(library, "idle")
	_run_anim = _role_clip(library, "run")
	_attack_anim = _role_clip(library, "attack")
	_roll_anim = _role_clip(library, "evade")
	_death_anim = _role_clip(library, "death")
	for slot: int in MIXAMO_SKILL_ROLES.size():
		var clip: StringName = _role_clip(library, MIXAMO_SKILL_ROLES[slot])
		if not clip.is_empty():
			_skill_anims[slot] = clip
	for role: String in timing:
		_clip_timing[StringName(role)] = timing[role]
	_model_holder = holder
	_model_yaw = holder.rotation.y
	if not _attack_anim.is_empty() and _clip_timing.has(_attack_anim):
		# Komboyu olmayan kahraman: tek vuruş, süresi saldırı hızına uyar.
		var range_ratio: Vector3 = _clip_timing[_attack_anim]
		_attack_combo = [{
			"clip": String(_attack_anim),
			"start": range_ratio.x,
			"impact": lerpf(range_ratio.x, range_ratio.y, 0.4),
			"end": range_ratio.y,
		}]

	if not _idle_anim.is_empty():
		_anim_player.play(_idle_anim)
		_current_anim = _idle_anim
	return holder


## Bir parçayı (ör. kılıç, kalkan) iskeletin kemiğine takar, kemikle birlikte hareket eder.
## rotation_deg ve offset kemiğin kendi eksenindedir; ölçüler metre kalır.
## Mixamo el kemiği: +Y parmaklara, +X başparmak tarafına doğru.
func attach_to_bone(bone_name: StringName, item: Node3D, rotation_deg: Vector3, offset: Vector3) -> Node3D:
	if _skeleton == null or _skeleton.find_bone(bone_name) < 0:
		item.free()
		return null
	var slot := BoneAttachment3D.new()
	slot.bone_name = bone_name
	_skeleton.add_child(slot)
	# Modelin ölçeği parçayı büyütmesin.
	var holder := Node3D.new()
	holder.scale = Vector3.ONE / maxf(_get_relative_transform(_skeleton, self).basis.get_scale().x, 0.0001)
	slot.add_child(holder)
	item.rotation_degrees = rotation_deg
	item.position = offset
	holder.add_child(item)
	return item


## Normal vuruşun kombo adımlarını tanımlar. Her adım bir klip aralığıdır:
## clip: rol adı; start, impact, end: klibin 0-1 oranları (impact isabet karesi);
## yaw: gövdenin ek dönüşü (derece); lunge: isabette öne atılma (m);
## wrist: isabette silahın öne kırılması (derece, set_wrist_item gerekir).
func set_attack_combo(steps: Array[Dictionary]) -> void:
	var usable: Array[Dictionary] = []
	for step: Dictionary in steps:
		if _anim_player != null and _anim_player.has_animation(step["clip"]):
			usable.append(step)
	if not usable.is_empty():
		_attack_combo = usable


## attach_to_bone ile takılan silah vuruşta bilekten öne kırılsın.
func set_wrist_item(item: Node3D) -> void:
	_wrist_item = item
	if item != null:
		_wrist_base = item.basis


func get_combo_size() -> int:
	return maxi(_attack_combo.size(), 1)


## Vuruş emrinden isabete kadar geçen süre (sn). Player hasarı bu anda verir.
func get_windup_time() -> float:
	return clampf(BASE_WINDUP / maxf(attack_speed, 0.1), WINDUP_LIMITS.x, WINDUP_LIMITS.y)


## Saldırı / yetenek / kaçış / vurulma tetiklendi (kind: attack, attack_cancel, cast, roll, hit).
## attack için slot_index kombo adımıdır (0, 1, 2); -1: ilk adım.
## Sunucuda Player ve Enemy bunu dinleyip istemcilere iletir (co-op, karar kaydı 0005 adım 5).
signal action_triggered(kind: StringName, slot_index: int)


## İstemcide çalışır: sunucudan gelen tetiklemeyi oynatır.
func play_action(kind: StringName, slot_index: int) -> void:
	match kind:
		&"attack":
			trigger_attack_anim(slot_index)
		&"attack_cancel":
			cancel_attack_anim()
		&"cast":
			trigger_cast_anim(slot_index)
		&"roll":
			trigger_roll_anim()
		&"hit":
			trigger_hit_flash()


## Yere düşen kahraman yatar, kaldırılınca normal animasyona döner (issue #85).
func set_lying(lying: bool) -> void:
	if lying:
		trigger_death_anim()
	elif _is_dead:
		_is_dead = false
		_current_anim = &""


## Ölüm animasyonunu oynatır ve son karede bırakır. Zaten yatıyorsa baştan oynatmaz.
func trigger_death_anim() -> void:
	if _anim_player == null or _death_anim.is_empty() or _is_dead:
		return
	_is_dead = true
	_is_swinging = false
	_action_lock_timer = 0.0
	_current_anim = _death_anim
	_anim_player.speed_scale = 1.0
	_anim_player.play(_death_anim, 0.12)


## combo_step: kombonun kaçıncı vuruşu (0'dan). Düşmanlar parametresiz çağırır.
func trigger_attack_anim(combo_step: int = -1) -> void:
	action_triggered.emit(&"attack", combo_step)
	if _anim_player == null or _attack_anim.is_empty() or _is_dead:
		return
	if not _attack_combo.is_empty():
		_start_swing(_attack_combo[maxi(combo_step, 0) % _attack_combo.size()])
		return
	var anim: Animation = _anim_player.get_animation(_attack_anim)
	var dur: float = minf(anim.length, 0.52) if anim != null else 0.35
	_action_lock_timer = dur
	if _current_anim == _attack_anim and _anim_player.is_playing():
		_anim_player.seek(0.0)
	_current_anim = _attack_anim
	_anim_player.play(_attack_anim, 0.08, 1.35)


## Vuruşu isabetten önce bırakır (yürüme, takla, yetenek). Model normal animasyona yumuşak döner.
func cancel_attack_anim() -> void:
	if not _is_swinging:
		return
	action_triggered.emit(&"attack_cancel", -1)
	_is_swinging = false
	_current_anim = &""


func _start_swing(step: Dictionary) -> void:
	var clip: String = step["clip"]
	if _current_anim == StringName(clip):
		clip += REPLAY_SUFFIX
	_swing_step = step
	_swing_elapsed = 0.0
	_swing_windup = get_windup_time()
	# Sıradaki vuruştan önce bitsin.
	_swing_recovery = clampf(1.0 / maxf(attack_speed, 0.1) - _swing_windup, 0.05, MAX_RECOVERY)
	_is_swinging = true
	_action_lock_timer = 0.0
	_current_anim = StringName(clip)
	_anim_player.speed_scale = 1.0
	_anim_player.play(_current_anim, 0.07)
	_anim_player.seek(float(step["start"]) * _anim_player.current_animation_length, true)


## Vuruşun klipteki yeri (sn): hazırlık hızlanarak iner, isabette kısa durur, yumuşak toparlanır.
func _get_swing_clip_time(elapsed: float) -> float:
	var ratio: float
	if elapsed < _swing_windup:
		ratio = lerpf(_swing_step["start"], _swing_step["impact"], pow(elapsed / _swing_windup, 1.6))
	else:
		var recovery: float = clampf((elapsed - _swing_windup) / _swing_recovery, 0.0, 1.0)
		ratio = lerpf(_swing_step["impact"], _swing_step["end"], smoothstep(0.0, 1.0, recovery))
	return ratio * _anim_player.current_animation_length


## Vuruşu ilerletir. Vuruş sürüyorsa true; false: yürüme ya da bekleme animasyonuna geçilebilir.
func _advance_swing(delta: float, speed: float) -> bool:
	var is_protected: bool = _swing_elapsed < _swing_windup
	if not is_protected and (speed > RUN_SPEED_THRESHOLD or _swing_elapsed >= _swing_windup + _swing_recovery):
		_is_swinging = false
		return false
	_swing_elapsed += delta
	# AnimationPlayer aynı karede bizden sonra işler, hızı ayarlayınca tam bu yere gelir.
	var step_time: float = _get_swing_clip_time(_swing_elapsed) - _anim_player.current_animation_position
	_anim_player.speed_scale = maxf(step_time / maxf(delta, 0.0001), 0.0)
	return true


## Vuruşun koddan verilen kısmı: kısa öne atılma, gövde dönüşü ve bilek. Hep yumuşak değişir, ışınlanmaz.
func _update_swing_pose(delta: float) -> void:
	if _model_holder == null or (not _is_swinging and is_zero_approx(_swing_pose)):
		return
	var target: float = 0.0
	if _is_swinging:
		var progress: float = _swing_elapsed / _swing_windup
		if progress < 0.45:
			target = -0.25
		elif progress < 1.0:
			target = 1.0
		else:
			target = 1.0 - smoothstep(0.15, 0.8, (_swing_elapsed - _swing_windup) / _swing_recovery)
	# İsabete yetişsin diye hazırlıkta hızlı, dönüşte yavaş.
	var rate: float = 4.0 / _swing_windup if _is_swinging and target > 0.99 else 14.0
	_swing_pose = lerpf(_swing_pose, target, 1.0 - exp(-rate * delta))
	if not _is_swinging and absf(_swing_pose) < 0.002:
		_swing_pose = 0.0
	_model_holder.position.z = -float(_swing_step.get("lunge", 0.0)) * _swing_pose
	_model_holder.rotation.y = _model_yaw + deg_to_rad(float(_swing_step.get("yaw", 0.0))) * _swing_pose
	if _wrist_item != null:
		var wrist: float = deg_to_rad(float(_swing_step.get("wrist", 0.0))) * maxf(_swing_pose, 0.0)
		_wrist_item.basis = Basis(Vector3.BACK, wrist) * _wrist_base


## slot_index: yeteneğin sırası (1 Q, 2 W, 3 E, 4 R). Kahramanın o yeteneğe özel
## animasyonu varsa o oynar, yoksa genel büyü animasyonu.
func trigger_cast_anim(slot_index: int = -1) -> void:
	action_triggered.emit(&"cast", slot_index)
	if _is_dead:
		return
	var skill_clip: StringName = _skill_anims.get(slot_index, &"")
	if not skill_clip.is_empty() and _play_timed(skill_clip):
		return
	var clip: StringName = _cast_anim if not _cast_anim.is_empty() else _attack_anim
	if _anim_player == null or clip.is_empty():
		return
	var anim: Animation = _anim_player.get_animation(clip)
	var dur: float = minf(anim.length, 0.55) if anim != null else 0.4
	_action_lock_timer = dur
	_current_anim = clip
	_anim_player.play(clip, 0.08, 1.25)


func trigger_roll_anim() -> void:
	action_triggered.emit(&"roll", -1)
	if _anim_player == null or _roll_anim.is_empty() or _is_dead:
		return
	if _play_timed(_roll_anim):
		return
	_action_lock_timer = 0.34
	_current_anim = _roll_anim
	_anim_player.play(_roll_anim, 0.05, 1.55)


func trigger_hit_flash() -> void:
	action_triggered.emit(&"hit", -1)
	_hit_flash = 1.0
	_refresh_material_effects()


func set_status_tint(tint: Color) -> void:
	if tint == _status_tint:
		return
	_status_tint = tint
	_refresh_material_effects()


## Mimari ve çevre nesneleri için karanlık gotik ShaderMaterial yardımcısı.
static func make_unit_material(
	color: Color,
	rim_color: Color = Color(0.75, 0.78, 0.92),
	metallic: float = 0.25,
	roughness: float = 0.46,
	emission_color: Color = Color.BLACK,
	emission_energy: float = 0.0,
	rim_strength: float = 0.42
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = UNIT_SHADER
	mat.set_shader_parameter("albedo_color", color)
	mat.set_shader_parameter("shadow_tint", Color(0.07, 0.06, 0.12))
	mat.set_shader_parameter("rim_color", rim_color)
	mat.set_shader_parameter("rim_power", 3.0)
	mat.set_shader_parameter("rim_strength", rim_strength)
	mat.set_shader_parameter("metallic_amount", metallic)
	mat.set_shader_parameter("roughness_amount", roughness)
	mat.set_shader_parameter("emission_color", emission_color)
	mat.set_shader_parameter("emission_energy", emission_energy)
	return mat


func _process(delta: float) -> void:
	if orbit_pivot != null:
		orbit_pivot.rotate_y(delta * 1.6)

	if _hit_flash > 0.0:
		_hit_flash = maxf(_hit_flash - delta * 8.5, 0.0)
		_refresh_material_effects()

	_update_swing_pose(delta)

	if _anim_player == null or _is_dead:
		return

	if _action_lock_timer > 0.0:
		_action_lock_timer -= delta
		return

	var speed: float = _get_move_speed(delta)
	var was_swinging: bool = _is_swinging
	if _is_swinging and _advance_swing(delta, speed):
		return

	var is_running: bool = speed > RUN_SPEED_THRESHOLD and not _run_anim.is_empty()
	var desired: StringName = _run_anim if is_running else _idle_anim
	if not desired.is_empty() and desired != _current_anim:
		var blend: float = 0.16
		if was_swinging or _current_anim.is_empty():
			blend = RUN_CANCEL_BLEND if is_running else IDLE_BLEND
		_current_anim = desired
		_anim_player.speed_scale = 1.0
		_anim_player.play(desired, blend, 1.0)
	# Mixamo: koşu adımları hareket hızına uysun, ayaklar kaymasın.
	if _run_reference_speed > 0.0:
		_anim_player.speed_scale = clampf(speed / _run_reference_speed, 0.6, 1.8) if desired == _run_anim else 1.0


## Sahibinin yatay hızı (m/sn).
func _get_move_speed(delta: float) -> float:
	var speed: float = 0.0
	var parent_3d := get_parent() as Node3D
	if parent_3d != null:
		var body := parent_3d as CharacterBody3D
		if body != null:
			speed = Vector2(body.velocity.x, body.velocity.z).length()
		elif _has_last_pos and delta > 0.0001:
			var d: Vector3 = parent_3d.global_position - _last_parent_pos
			speed = Vector2(d.x, d.z).length() / delta
		_last_parent_pos = parent_3d.global_position
		_has_last_pos = true
	return speed


## Klibi _clip_timing'deki aralık ve süreyle oynatır. Ayarı yoksa false döner.
func _play_timed(clip: StringName) -> bool:
	if _anim_player == null or not _clip_timing.has(clip) or not _anim_player.has_animation(clip):
		return false
	var timing: Vector3 = _clip_timing[clip]
	var length: float = _anim_player.get_animation(clip).length
	var duration: float = maxf(timing.z, 0.05)
	_is_swinging = false
	_action_lock_timer = duration
	# Kombo da aynı klibi kullanabilir (Barok Q): kendisinden kendisine yumuşak geçsin.
	if _current_anim == clip and _anim_player.has_animation(clip + REPLAY_SUFFIX):
		clip = StringName(clip + REPLAY_SUFFIX)
	_current_anim = clip
	_anim_player.speed_scale = 1.0
	_anim_player.play(clip, 0.08, maxf((timing.y - timing.x) * length / duration, 0.05))
	_anim_player.seek(timing.x * length, true)
	return true


func _role_clip(library: AnimationLibrary, role: String) -> StringName:
	return StringName(role) if not role.is_empty() and library.has_animation(StringName(role)) else &""


## Mixamo .fbx dosyasındaki tek animasyonun kopyasını döndürür.
static func _load_mixamo_clip(scene: PackedScene) -> Animation:
	if scene == null:
		return null
	var holder: Node = scene.instantiate()
	var result: Animation = null
	for found: Node in holder.find_children("*", "AnimationPlayer", true, false):
		var source := found as AnimationPlayer
		var names: PackedStringArray = source.get_animation_list()
		if not names.is_empty():
			result = source.get_animation(names[0]).duplicate() as Animation
			break
	holder.free()
	return result


## Kök kemiğin baştan sona yatay kaymasını (X ve Z) siler, karakter yerinde kalır.
## Silinen kaymanın uzunluğunu döndürür (iskelet biriminde).
static func _remove_root_drift(anim: Animation) -> float:
	for track: int in anim.get_track_count():
		if anim.track_get_type(track) != Animation.TYPE_POSITION_3D:
			continue
		if StringName(anim.track_get_path(track).get_concatenated_subnames()) != MIXAMO_ROOT_BONE:
			continue
		var count: int = anim.track_get_key_count(track)
		if count < 2:
			return 0.0
		var first: Vector3 = anim.track_get_key_value(track, 0)
		var last: Vector3 = anim.track_get_key_value(track, count - 1)
		var end_time: float = maxf(anim.track_get_key_time(track, count - 1), 0.0001)
		for key: int in count:
			var value: Vector3 = anim.track_get_key_value(track, key)
			var t: float = anim.track_get_key_time(track, key) / end_time
			value.x -= (last.x - first.x) * t
			value.z -= (last.z - first.z) * t
			anim.track_set_key_value(track, key, value)
		return Vector2(last.x - first.x, last.z - first.z).length()
	return 0.0


## Kök kemiği yatayda (X ve Z) iskeletin ortasına sabitler, sadece yukarı aşağı oynar.
## Klibin ortasında ileri atılan hareketlerde model kahramanın yerinden ayrılmasın diye.
static func _pin_root(anim: Animation) -> void:
	for track: int in anim.get_track_count():
		if anim.track_get_type(track) != Animation.TYPE_POSITION_3D:
			continue
		if StringName(anim.track_get_path(track).get_concatenated_subnames()) != MIXAMO_ROOT_BONE:
			continue
		for key: int in anim.track_get_key_count(track):
			var value: Vector3 = anim.track_get_key_value(track, key)
			anim.track_set_key_value(track, key, Vector3(0.0, value.y, 0.0))


func _refresh_material_effects() -> void:
	var has_status: bool = _status_tint != Color.WHITE
	for i: int in _std_materials.size():
		var mat: StandardMaterial3D = _std_materials[i]
		var base_col: Color = _base_albedos[i]
		var col: Color = base_col
		if has_status:
			col = col.lerp(_status_tint, 0.58)
		if _hit_flash > 0.01:
			col = col.lerp(Color(1.0, 0.96, 0.90), _hit_flash * 0.85)
		mat.albedo_color = col

		if _hit_flash > 0.05:
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.94, 0.86)
			mat.emission_energy_multiplier = _hit_flash * 1.4
		elif has_status:
			mat.emission_enabled = true
			mat.emission = _status_tint
			mat.emission_energy_multiplier = 0.55
		else:
			mat.emission_enabled = false

	for sm: ShaderMaterial in _shader_materials:
		sm.set_shader_parameter("status_tint", _status_tint)
		sm.set_shader_parameter("status_mix", 1.0 if has_status else 0.0)
		sm.set_shader_parameter("hit_flash", _hit_flash)


func _collect_and_tune_materials(root_node: Node, tint_multiply: Color) -> void:
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			var mesh: Mesh = mi.mesh
			if mesh != null:
				for surf_idx: int in mesh.get_surface_count():
					var src: Material = mi.get_active_material(surf_idx)
					var std := src as StandardMaterial3D
					if std != null:
						var dup := std.duplicate() as StandardMaterial3D
						# Diablo karanlık gotik tonlama: doygunluğu hafif olgunlaştır, pürüzlülüğü dengele
						dup.albedo_color = Color(
							dup.albedo_color.r * tint_multiply.r,
							dup.albedo_color.g * tint_multiply.g,
							dup.albedo_color.b * tint_multiply.b,
							dup.albedo_color.a
						)
						dup.roughness = clampf(dup.roughness * 0.85, 0.30, 0.82)
						dup.rim_enabled = true
						dup.rim = 0.35
						dup.rim_tint = 0.5
						mi.set_surface_override_material(surf_idx, dup)
						_std_materials.append(dup)
						_base_albedos.append(dup.albedo_color)
		for child: Node in n.get_children():
			stack.append(child)


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for c: Node in node.get_children():
		var found := _find_animation_player(c)
		if found != null:
			return found
	return null


func _pick_clip(ap: AnimationPlayer, candidates: Array[String]) -> StringName:
	for name_str: String in candidates:
		if ap.has_animation(name_str):
			return StringName(name_str)
	var all_list: PackedStringArray = ap.get_animation_list()
	if not all_list.is_empty():
		return StringName(all_list[0])
	return &""


func _set_loop(ap: AnimationPlayer, clip: StringName, should_loop: bool) -> void:
	if clip.is_empty() or not ap.has_animation(clip):
		return
	var anim: Animation = ap.get_animation(clip)
	if anim != null:
		anim.loop_mode = Animation.LOOP_LINEAR if should_loop else Animation.LOOP_NONE


func _compute_local_bounds(root_node: Node3D) -> AABB:
	var result := AABB()
	var has_any: bool = false
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			var aabb: AABB = mi.get_aabb()
			if aabb.size.length_squared() > 0.0001:
				var rel_xf: Transform3D = _get_relative_transform(mi, root_node)
				var corners: Array[Vector3] = [
					rel_xf * aabb.position,
					rel_xf * (aabb.position + Vector3(aabb.size.x, 0, 0)),
					rel_xf * (aabb.position + Vector3(0, aabb.size.y, 0)),
					rel_xf * (aabb.position + Vector3(0, 0, aabb.size.z)),
					rel_xf * (aabb.position + Vector3(aabb.size.x, aabb.size.y, 0)),
					rel_xf * (aabb.position + Vector3(aabb.size.x, 0, aabb.size.z)),
					rel_xf * (aabb.position + Vector3(0, aabb.size.y, aabb.size.z)),
					rel_xf * (aabb.position + aabb.size),
				]
				for c: Vector3 in corners:
					if not has_any:
						result = AABB(c, Vector3.ZERO)
						has_any = true
					else:
						result = result.expand(c)
		for child: Node in n.get_children():
			stack.append(child)
	return result


func _get_relative_transform(node: Node3D, ancestor: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf
