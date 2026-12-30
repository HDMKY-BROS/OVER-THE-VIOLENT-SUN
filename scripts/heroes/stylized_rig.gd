class_name StylizedRig
extends Node3D
## İskeletli/animasyonlu .glb/.gltf 3D karakter ve canavar modelleri için
## AnimationPlayer geçişleri (Idle/Run/Attack/Cast), hasar parlaması (hit flash)
## ve durum etkisi tonlaması (Ayaz/Donma/Sersem/Yanma) yöneticisi.

const UNIT_SHADER: Shader = preload("res://scenes/shaders/stylized_unit.gdshader")
## Mixamo modellerinde sürekli dönen animasyon rolleri.
const MIXAMO_LOOPING_ROLES: PackedStringArray = ["idle", "run"]
## Mixamo iskeletinin kök kemiği. İleri kayması silinir, karakteri oyun yürütür.
const MIXAMO_ROOT_BONE: StringName = &"mixamorig_Hips"
## Gövdesi yatayda sabit kalan roller. Mixamo'daki öne adım modeli kapsülden çıkarıp geri ışınlıyordu;
## öne atılma hissini artık _update_pose verir.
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
## Yetenek adımında süre yazmıyorsa hazırlık ve toparlanma (sn).
const DEFAULT_CAST_WINDUP: float = 0.15
const DEFAULT_CAST_RECOVERY: float = 0.35
## Geri tepme (eksi lunge) isabetten sonra bu kadar sürede en geriye varır (sn).
const RECOIL_TIME: float = 0.06
## Büyü anında silahın parlaklığına eklenen miktar; güneş halesinin normal hızı ve hızlanması (rad/sn).
const CAST_GLOW_BOOST: float = 8.0
const ORBIT_SPEED: float = 1.6
const CAST_ORBIT_BOOST: float = 16.0
## Aynı klip üst üste oynarken ikinci adıyla başlar, böylece kendisinden kendisine de yumuşak geçer.
const REPLAY_SUFFIX: String = "_tekrar"
## Toplanan goblin takımının silah sallaması, bkz. play_step.
const TAUNT_STEP: Dictionary = {"clip": "Taunt", "start": 0.0, "impact": 0.5, "end": 1.0, "windup": 0.6, "recovery": 0.7}

var shield_dome: MeshInstance3D
var orbit_pivot: Node3D
## Silahı sırta asma, çemberi söndürme (Barok, Solarion). Diğer kahramanlarda null.
var gear: HeroGear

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
var _death_anim: StringName = &""
## Klip adı -> Vector3(başlangıç oranı, bitiş oranı, oynama süresi sn). Klibin sadece
## bu aralığı bu sürede oynar; Mixamo kliplerinin sondaki dinlenmeye dönüş kısmı atlanır.
var _clip_timing: Dictionary = {}
## Koşu klibinin normal hızda karşılık geldiği hareket hızı (m/sn). 0: hız ayarı yok.
var _run_reference_speed: float = 0.0
var _is_dead: bool = false

# Normal vuruş ve yetenek: hazırlık (korunur) -> isabet -> toparlanma (yürüyünce kesilir).
## Sahibinin saldırı hızı (vuruş/sn), animasyon süresini belirler. Player günceller.
var attack_speed: float = 1.0
## Kombo adımları, bkz. set_attack_combo.
var _attack_combo: Array[Dictionary] = []
var _is_swinging: bool = false
var _swing_step: Dictionary = {}
var _swing_elapsed: float = 0.0
var _swing_windup: float = 0.0
var _swing_recovery: float = 0.0
## Yetenek id -> adım, bkz. set_skill_casts.
var _skill_casts: Dictionary[String, Dictionary] = {}
## Şu anki savurma bir yetenek mi? Vuruş iptali yeteneği kesmesin.
var _is_casting: bool = false
var _is_taunting: bool = false
## Koddan verilen pozun şu anki değeri: x öne kayma (m), y gövde dönüşü, z öne eğilme, w bilek (derece).
var _pose: Vector4 = Vector4.ZERO
var _pose_lift: float = 0.0
## Büyü parıltısı: 0 yok, 1 büyünün çıktığı an.
var _cast_glow: float = 0.0
var _model_holder: Node3D
var _model_yaw: float = 0.0
## Vuruşta bileği kırılan silah (kılıç, asa) ve normal açısı.
var _wrist_item: Node3D
var _wrist_base: Basis = Basis.IDENTITY
## Büyü anında parlayan silah, ışıklı materyalleri ve normal parlaklıkları.
var _glow_item: Node3D
var _glow_materials: Array[StandardMaterial3D] = []
var _glow_energies: Array[float] = []
## Yay, kirişi çeken parmaklar ve yaydaki ok (Veyra). Diğer kahramanlarda null.
var _bow: BowModel
var _draw_point: Node3D
var _nocked_arrow: ArrowModel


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


## Büyü anında silahın ışıklı parçaları (asa küresi, yayın buzu) parlasın.
func set_glow_item(item: Node3D) -> void:
	_glow_item = item


## Yetenekte kirişi gerilen yay. draw_point: çeken parmakların yeri; arrow: yaya takılan ok.
func set_bow(bow: BowModel, draw_point: Node3D, arrow: ArrowModel) -> void:
	_bow = bow
	_draw_point = draw_point
	_nocked_arrow = arrow
	arrow.top_level = true
	arrow.visible = false
	add_child(arrow)


## Yetenek animasyonlarını tanımlar: yetenek id -> adım. Sıra önemlidir, istemciye sıra numarası gider.
## Adım, set_attack_combo'daki alanlara ek olarak (hepsi isteğe bağlı):
## windup, recovery: hazırlık ve toparlanma süresi (sn); ease: hazırlığın hızlanması (1: sabit hız);
## pitch: isabette öne eğilme (derece, eksi: geriye); lunge eksi ise büyü çıkınca geri tepme;
## lift: yükselme (m); lift_at: yükselmenin tepesi, hazırlığın oranı (1: tam büyü anında);
## draw_clip, draw_start, draw_end: hazırlıkta oynayan ayrı klip aralığı (yay germe);
## shake: büyü anındaki kamera sarsıntısı.
func set_skill_casts(casts: Dictionary[String, Dictionary]) -> void:
	_skill_casts = casts


## Yeteneğin tuşa basmadan büyünün çıkmasına (atılmada yere inmesine) kadar geçen süresi (sn).
func get_cast_windup(skill_id: String) -> float:
	return float(_get_cast(skill_id).get("windup", DEFAULT_CAST_WINDUP))


func get_cast_shake(skill_id: String) -> float:
	return float(_get_cast(skill_id).get("shake", 0.0))


## Yeteneğin istemciye giden numarası (1'den). Hangi tuşa takılı olduğundan bağımsızdır. 0: tanımsız.
func get_cast_number(skill_id: String) -> int:
	return _skill_casts.keys().find(skill_id) + 1


## get_cast_number'ın tersi. Tanımsızsa boş.
func get_cast_id(number: int) -> String:
	return _skill_casts.keys()[number - 1] if number > 0 and number <= _skill_casts.size() else ""


func _get_cast(skill_id: String) -> Dictionary:
	return _skill_casts.get(skill_id, {})


func get_combo_size() -> int:
	return maxi(_attack_combo.size(), 1)


## Vuruş emrinden isabete kadar geçen süre (sn). Player hasarı bu anda verir.
func get_windup_time() -> float:
	return clampf(BASE_WINDUP / maxf(attack_speed, 0.1), WINDUP_LIMITS.x, WINDUP_LIMITS.y)


## Saldırı / yetenek / kaçış / vurulma tetiklendi (kind: attack, attack_cancel, cast, roll, hit, taunt).
## attack için slot_index kombo adımıdır (0, 1, 2); -1: ilk adım. cast için yeteneğin numarasıdır (get_cast_number).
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
		&"taunt":
			trigger_taunt_anim()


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
		var windup: float = get_windup_time()
		# Sıradaki vuruştan önce bitsin.
		var recovery: float = clampf(1.0 / maxf(attack_speed, 0.1) - windup, 0.05, MAX_RECOVERY)
		_is_casting = false
		_start_swing(_attack_combo[maxi(combo_step, 0) % _attack_combo.size()], windup, recovery)
		return
	if _is_taunting:
		_is_taunting = false
		_is_swinging = false  # Yarım kalan meydan okuma vuruşun üstüne binmesin.
	var anim: Animation = _anim_player.get_animation(_attack_anim)
	var dur: float = minf(anim.length, 0.52) if anim != null else 0.35
	_action_lock_timer = dur
	if _current_anim == _attack_anim and _anim_player.is_playing():
		_anim_player.seek(0.0)
	_current_anim = _attack_anim
	_anim_player.play(_attack_anim, 0.08, 1.35)


## Vuruşu isabetten önce bırakır (yürüme, takla, yetenek). Model normal animasyona yumuşak döner.
func cancel_attack_anim() -> void:
	if not _is_swinging or _is_casting:
		return
	action_triggered.emit(&"attack_cancel", -1)
	_is_swinging = false
	_current_anim = &""


func _start_swing(step: Dictionary, windup: float, recovery: float) -> void:
	_swing_step = step
	_swing_elapsed = 0.0
	_swing_windup = maxf(windup, 0.01)
	_swing_recovery = maxf(recovery, 0.01)
	_is_swinging = true
	_action_lock_timer = 0.0
	if step.has("draw_clip"):
		_play_swing_clip(step["draw_clip"], step["draw_start"], 0.07)
	else:
		_play_swing_clip(step["clip"], step["start"], 0.07)


## Klibi verilen orandan (0-1) başlatır, sonrasını _advance_swing yürütür.
func _play_swing_clip(clip: String, ratio: float, blend: float) -> void:
	if _current_anim == StringName(clip):
		clip += REPLAY_SUFFIX
	_current_anim = StringName(clip)
	_anim_player.speed_scale = 1.0
	_anim_player.play(_current_anim, blend)
	_anim_player.seek(ratio * _anim_player.current_animation_length, true)


## Vuruşun klipteki yeri (sn): hazırlık hızlanarak iner, isabette kısa durur, yumuşak toparlanır.
func _get_swing_clip_time(elapsed: float) -> float:
	var ratio: float
	if elapsed < _swing_windup:
		var progress: float = pow(elapsed / _swing_windup, float(_swing_step.get("ease", 1.6)))
		if _swing_step.has("draw_clip"):
			ratio = lerpf(_swing_step["draw_start"], _swing_step["draw_end"], progress)
		else:
			ratio = lerpf(_swing_step["start"], _swing_step["impact"], progress)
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
	if is_protected and _swing_elapsed >= _swing_windup and _swing_step.has("draw_clip"):
		# Yay gerildi, bırakma klibi başlar.
		_play_swing_clip(_swing_step["clip"], _swing_step["impact"], 0.04)
	# AnimationPlayer aynı karede bizden sonra işler, hızı ayarlayınca tam bu yere gelir.
	var step_time: float = _get_swing_clip_time(_swing_elapsed) - _anim_player.current_animation_position
	_anim_player.speed_scale = maxf(step_time / maxf(delta, 0.0001), 0.0)
	return true


## Vuruşun ve yeteneğin koddan verilen kısmı: öne kayma, gövde dönüşü, eğilme, bilek, yükselme ve parıltı.
## Değerler hedefe doğru süzülür, yeni bir vuruş başlasa da ışınlanmaz.
func _update_pose(delta: float) -> void:
	if _model_holder == null:
		return
	var is_resting: bool = _pose.is_zero_approx() and is_zero_approx(_pose_lift) and is_zero_approx(_cast_glow)
	if not _is_swinging and is_resting:
		return
	var weight: float = 0.0
	var recoil: float = 0.0
	var lift: float = 0.0
	var glow: float = 0.0
	# İsabete yetişsin diye hazırlıkta hızlı, dönüşte yavaş.
	var rate: float = 14.0
	if _is_swinging:
		var progress: float = _swing_elapsed / _swing_windup
		var after: float = _swing_elapsed - _swing_windup
		if progress < 0.45:
			weight = -0.25
		elif progress < 1.0:
			weight = 1.0
			rate = 4.0 / _swing_windup
		else:
			weight = 1.0 - smoothstep(0.15, 0.8, after / _swing_recovery)
			recoil = 1.0 if after < RECOIL_TIME else 1.0 - smoothstep(0.1, 0.8, after / _swing_recovery)
			rate = 45.0 if after < RECOIL_TIME else rate
		lift = _get_lift_curve(progress, after / _swing_recovery)
		glow = clampf(progress, 0.0, 1.0) * weight if _is_casting else 0.0
	var lunge: float = float(_swing_step.get("lunge", 0.0))
	var target := Vector4(
		lunge * (weight if lunge >= 0.0 else recoil),
		float(_swing_step.get("yaw", 0.0)) * weight,
		float(_swing_step.get("pitch", 0.0)) * weight,
		float(_swing_step.get("wrist", 0.0)) * maxf(weight, 0.0)
	)
	_pose = _pose.lerp(target, 1.0 - exp(-rate * delta))
	_pose_lift = lerpf(_pose_lift, float(_swing_step.get("lift", 0.0)) * lift, 1.0 - exp(-45.0 * delta))
	_set_cast_glow(lerpf(_cast_glow, maxf(glow, 0.0), 1.0 - exp(-maxf(rate, 20.0) * delta)))
	if not _is_swinging and _pose.length() < 0.002 and absf(_pose_lift) < 0.002 and _cast_glow < 0.01:
		_pose = Vector4.ZERO
		_pose_lift = 0.0
		_set_cast_glow(0.0)
	_model_holder.position = Vector3(0.0, _pose_lift, -_pose.x)
	_model_holder.basis = Basis(Vector3.RIGHT, -deg_to_rad(_pose.z)) * Basis(Vector3.UP, _model_yaw + deg_to_rad(_pose.y))
	if _wrist_item != null:
		_wrist_item.basis = Basis(Vector3.BACK, deg_to_rad(_pose.w)) * _wrist_base


## Yükselme eğrisi (0-1): lift_at'te tepede. lift_at 1'den küçükse tam isabette yere iner,
## 1 ise toparlanmada süzülerek iner.
func _get_lift_curve(progress: float, recovery: float) -> float:
	var peak: float = float(_swing_step.get("lift_at", 0.5))
	if progress < peak:
		return sin(progress / peak * PI * 0.5)
	if progress < 1.0:
		return cos((progress - peak) / (1.0 - peak) * PI * 0.5)
	return 1.0 - smoothstep(0.0, 0.7, recovery) if peak >= 1.0 else 0.0


func _set_cast_glow(value: float) -> void:
	if is_equal_approx(value, _cast_glow):
		return
	_cast_glow = value
	if _glow_materials.is_empty() and _glow_item != null:
		# Silah modelleri parçalarını _ready'de kurar, bu yüzden ilk büyüde toplanır.
		for node: Node in _glow_item.find_children("*", "MeshInstance3D", true, false):
			var material := (node as MeshInstance3D).material_override as StandardMaterial3D
			if material != null and material.emission_enabled and not _glow_materials.has(material):
				_glow_materials.append(material)
				_glow_energies.append(material.emission_energy_multiplier)
	for i: int in _glow_materials.size():
		_glow_materials[i].emission_energy_multiplier = _glow_energies[i] + CAST_GLOW_BOOST * _cast_glow


## Yetenekte kiriş çeken elle geri gelir, ok yaya oturur; büyü çıkınca kiriş titreyerek döner.
func _update_bow() -> void:
	if _bow == null:
		return
	var is_drawing: bool = _is_swinging and not _is_dead and _swing_step.has("draw_clip") and _swing_elapsed < _swing_windup
	_nocked_arrow.visible = is_drawing
	if not is_drawing:
		_bow.release_string()
		return
	# Kiriş önce parmaklara gelir, sonra elle birlikte çekilir.
	var grab: float = clampf(_swing_elapsed / _swing_windup * 3.0, 0.0, 1.0)
	_bow.pull_string_to(_bow.get_rest_nock_global().lerp(_draw_point.global_position, grab))
	var nock: Vector3 = _bow.get_nock_global()
	var direction: Vector3 = _bow.get_arrow_rest_global() - nock
	if direction.length_squared() < 0.0001:
		return
	direction = direction.normalized()
	var up: Vector3 = Vector3.UP if absf(direction.y) < 0.98 else Vector3.FORWARD
	_nocked_arrow.global_transform = Transform3D(Basis.looking_at(direction, up), nock + direction * _nocked_arrow.length)


## Yetenek animasyonu. skill_id verilirse numarası ondan bulunur, çünkü ağaçta yetenek başka tuşa
## takılabilir; istemci sadece numarayla (slot_index) çağırır. Tanımı yoksa genel büyü animasyonu
## oynar (düşmanlar parametresiz çağırır).
func trigger_cast_anim(slot_index: int = -1, skill_id: String = "") -> void:
	if _skill_casts.has(skill_id):
		slot_index = get_cast_number(skill_id)
	action_triggered.emit(&"cast", slot_index)
	if _is_dead:
		return
	var step: Dictionary = _get_cast(get_cast_id(slot_index))
	if _can_play_step(step):
		_is_casting = true
		_start_swing(step, float(step.get("windup", DEFAULT_CAST_WINDUP)), float(step.get("recovery", DEFAULT_CAST_RECOVERY)))
		return
	var clip: StringName = _cast_anim if not _cast_anim.is_empty() else _attack_anim
	if _anim_player == null or clip.is_empty():
		return
	var anim: Animation = _anim_player.get_animation(clip)
	var dur: float = minf(anim.length, 0.55) if anim != null else 0.4
	_action_lock_timer = dur
	_current_anim = clip
	_anim_player.play(clip, 0.08, 1.25)


## Bir klip aralığını yetenekten bağımsız oynatır (ör. silah çekme). Alanlar: set_skill_casts.
func play_step(step: Dictionary) -> void:
	if _is_dead or not _can_play_step(step):
		return
	_is_casting = true
	_start_swing(step, float(step.get("windup", DEFAULT_CAST_WINDUP)), float(step.get("recovery", DEFAULT_CAST_RECOVERY)))


## Silahını sallayıp meydan okur (toplanan goblin takımı). Yürüyünce kesilir.
func trigger_taunt_anim() -> void:
	action_triggered.emit(&"taunt", -1)
	play_step(TAUNT_STEP)
	_is_taunting = _is_swinging


func _can_play_step(step: Dictionary) -> bool:
	if _anim_player == null or not _anim_player.has_animation(step.get("clip", "")):
		return false
	return not step.has("draw_clip") or _anim_player.has_animation(step["draw_clip"])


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
		orbit_pivot.rotate_y(delta * (ORBIT_SPEED + CAST_ORBIT_BOOST * _cast_glow))

	if _hit_flash > 0.0:
		_hit_flash = maxf(_hit_flash - delta * 8.5, 0.0)
		_refresh_material_effects()

	_update_pose(delta)
	_update_bow()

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
