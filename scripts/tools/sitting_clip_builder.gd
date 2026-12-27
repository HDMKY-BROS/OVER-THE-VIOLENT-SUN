extends SceneTree
## Oturma kliplerini kahramanların iskeletine uyarlar (issue #170).
## Kaynak: Quaternius Universal Animation Library (CC0). Paket projede durmaz, yolu komutla verilir.
## Sonuç: assets/heroes/<kahraman>/model/sitting.res, içinde "sit_idle" ve "sit_talk".
##
## Kullanım (proje klasöründe):
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://scripts/tools/sitting_clip_builder.gd -- <UAL1_Standard.glb yolu>
##
## Her kemik kaynağın dünyadaki dönüşünü alır. İki iskeletin duruş pozu farklı olduğu için kol ve
## bacaklarda önce kemiğin yönü eşitlenir. Kalça sıranın üstüne konur, ayaklar tabana basar.
## Klibin sıfır noktası kalçanın altındaki tabandır, önü -Z.

const CLIPS: Dictionary[StringName, StringName] = {&"sit_idle": &"Sitting_Idle_Loop", &"sit_talk": &"Sitting_Talking_Loop"}
## Kahraman -> gövdenin kaynağa göre geriye doğrulması (derece). Barok dik oturur.
const HEROES: Dictionary[String, float] = {"barok": 13.0, "solarion": 4.0}
const OUT_PATH: String = "res://assets/heroes/%s/model/sitting.res"
const FPS: float = 15.0
## Sıranın tabandan yüksekliği (caravan_builder.gd) ve kalça ekleminin sıranın üstündeki yüksekliği (m).
const SEAT_HEIGHT: float = 0.4575
const HIP_ABOVE_SEAT: float = 0.15
const PREFIX: String = "mixamorig_"
## Mixamo kemiği -> [kaynak kemik, kaynakta sonraki kemik, Mixamo'da sonraki kemik]. Sonraki kemik
## boşsa yön eşitlenmez. Sıra: önce üst kemik.
const BONES: Dictionary[String, Array] = {
	"Hips": ["pelvis", "", ""],
	"Spine": ["spine_01", "", ""],
	"Spine1": ["spine_02", "", ""],
	"Spine2": ["spine_03", "", ""],
	"Neck": ["neck_01", "", ""],
	"Head": ["Head", "", ""],
	"LeftShoulder": ["clavicle_l", "", ""],
	"LeftArm": ["upperarm_l", "lowerarm_l", "LeftForeArm"],
	"LeftForeArm": ["lowerarm_l", "hand_l", "LeftHand"],
	"LeftHand": ["hand_l", "", ""],
	"RightShoulder": ["clavicle_r", "", ""],
	"RightArm": ["upperarm_r", "lowerarm_r", "RightForeArm"],
	"RightForeArm": ["lowerarm_r", "hand_r", "RightHand"],
	"RightHand": ["hand_r", "", ""],
	"LeftUpLeg": ["thigh_l", "calf_l", "LeftLeg"],
	"LeftLeg": ["calf_l", "foot_l", "LeftFoot"],
	"LeftFoot": ["foot_l", "", ""],
	"RightUpLeg": ["thigh_r", "calf_r", "RightLeg"],
	"RightLeg": ["calf_r", "foot_r", "RightFoot"],
	"RightFoot": ["foot_r", "", ""],
}

var _source: Skeleton3D
var _source_player: AnimationPlayer
## Hedef iskelet ve oyundaki yeri: kahraman sıfır noktasında, önü -Z.
var _skeleton: Skeleton3D
var _to_world: Transform3D
var _turn: Basis = Basis(Vector3.UP, PI)
## Mixamo kemiği -> duruş pozundaki dünya dönüşü, yönü kaynağa eşitlenmiş.
var _aligned: Dictionary[String, Basis] = {}
## İskelet biriminin metre karşılığı.
var _scale: float = 1.0
var _straighten: float = 0.0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("Kaynak dosya verilmedi: ... -- <UAL1_Standard.glb yolu>")
		quit(1)
		return
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(args[0], state) != OK:
		quit(1)
		return
	var scene: Node = document.generate_scene(state)
	root.add_child(scene)
	_source = scene.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_source_player = scene.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	for hero: String in HEROES:
		var actor: StageActor = StageActor.create_hero(HeroCatalog.get_by_id(hero))
		root.add_child(actor)
		await process_frame
		_bind(actor)
		_straighten = deg_to_rad(HEROES[hero])
		var library := AnimationLibrary.new()
		for clip: StringName in CLIPS:
			library.add_animation(clip, _convert(CLIPS[clip]))
		var path: String = OUT_PATH % hero
		print(path, " ", error_string(ResourceSaver.save(library, path, ResourceSaver.FLAG_COMPRESS)))
		actor.queue_free()
	quit()


func _bind(actor: StageActor) -> void:
	_skeleton = actor.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_to_world = _skeleton.global_transform
	_scale = _to_world.basis.get_scale().x
	_aligned.clear()
	for bone: String in BONES:
		var basis: Basis = (_to_world.basis * _rest(bone).basis).orthonormalized()
		if BONES[bone][1] != "":
			var from: Vector3 = _to_world.basis * (_rest(BONES[bone][2]).origin - _rest(bone).origin)
			var to: Vector3 = _turn * (_source_rest(BONES[bone][1]).origin - _source_rest(BONES[bone][0]).origin)
			basis = Basis(Quaternion(from.normalized(), to.normalized())) * basis
		_aligned[bone] = basis


func _convert(source_clip: StringName) -> Animation:
	var length: float = _source_player.get_animation(source_clip).length
	var clip := Animation.new()
	clip.length = length
	clip.loop_mode = Animation.LOOP_LINEAR
	var tracks: Dictionary[String, int] = {}
	for bone: String in BONES:
		tracks[bone] = clip.add_track(Animation.TYPE_ROTATION_3D)
		clip.track_set_path(tracks[bone], "Skeleton3D:" + PREFIX + bone)
	var hips_track: int = clip.add_track(Animation.TYPE_POSITION_3D)
	clip.track_set_path(hips_track, "Skeleton3D:" + PREFIX + "Hips")
	_source_player.play(source_clip)
	var steps: int = roundi(length * FPS)
	for step: int in steps + 1:
		var time: float = length * step / steps
		# Son kare ilk karedir: döngüde sıçrama olmaz.
		_source_player.seek(0.0 if step == steps else time, true)
		var pose: Dictionary[String, Transform3D] = _pose_bones()
		for side: String in ["Left", "Right"]:
			_plant_foot(pose, side)
		for bone: String in BONES:
			var parent: Basis = _to_world.basis.orthonormalized() if bone == "Hips" else pose[_parent_of(bone)].basis
			clip.rotation_track_insert_key(tracks[bone], time, (parent.inverse() * pose[bone].basis).get_rotation_quaternion())
		clip.position_track_insert_key(hips_track, time, _to_world.affine_inverse() * pose["Hips"].origin)
	return clip


## Kaynağın o anki pozu, hedefin ölçüleriyle (dünya, metre).
func _pose_bones() -> Dictionary[String, Transform3D]:
	var pose: Dictionary[String, Transform3D] = {}
	for bone: String in BONES:
		var source_name: String = BONES[bone][0]
		var now: Basis = _source.get_bone_global_pose(_source.find_bone(source_name)).basis.orthonormalized()
		var delta: Basis = _turn * now * _source_rest(source_name).basis.orthonormalized().inverse() * _turn.inverse()
		var origin := Vector3(0.0, SEAT_HEIGHT + HIP_ABOVE_SEAT, 0.0)
		if bone != "Hips":
			var parent: String = _parent_of(bone)
			var offset: Vector3 = _skeleton.get_bone_rest(_skeleton.find_bone(PREFIX + bone)).origin * _scale
			origin = pose[parent] * offset
		# Bel üç omurda doğrulur, baş da kalkar. Kollar kaynaktaki yönünde kalır.
		if bone in ["Spine", "Spine1", "Spine2", "Neck", "Head"]:
			var share: float = {"Spine": 0.45, "Spine1": 0.8, "Head": 1.8}.get(bone, 1.0)
			delta = Basis(Vector3.RIGHT, _straighten * share) * delta
		pose[bone] = Transform3D(delta * _aligned[bone], origin)
	return pose


## Ayağı tabana indirir, diz olduğu yöne bükülür, taban düz basar.
func _plant_foot(pose: Dictionary[String, Transform3D], side: String) -> void:
	var thigh: String = side + "UpLeg"
	var shin: String = side + "Leg"
	var foot: String = side + "Foot"
	var sole: float = (_to_world * _rest(side + "Toe_End").origin).y - 0.01
	var hip: Vector3 = pose[thigh].origin
	var knee: Vector3 = pose[shin].origin
	var goal: Vector3 = pose[foot].origin
	goal.y = (_to_world * _rest(foot).origin).y - sole
	var upper: float = hip.distance_to(knee)
	var lower: float = knee.distance_to(pose[foot].origin)
	var along: Vector3 = goal - hip
	var reach: float = clampf(along.length(), absf(upper - lower) + 0.001, upper + lower - 0.001)
	along = along.normalized()
	var ahead: float = (upper * upper - lower * lower + reach * reach) / (2.0 * reach)
	var pole: Vector3 = knee - hip
	pole = (pole - along * pole.dot(along)).normalized()
	var new_knee: Vector3 = hip + along * ahead + pole * sqrt(maxf(upper * upper - ahead * ahead, 0.0))
	var new_foot: Vector3 = hip + along * reach
	var old_foot: Vector3 = pose[foot].origin
	pose[thigh] = Transform3D(Basis(Quaternion((knee - hip).normalized(), (new_knee - hip).normalized())) * pose[thigh].basis, hip)
	pose[shin] = Transform3D(Basis(Quaternion((old_foot - knee).normalized(), (new_foot - new_knee).normalized())) * pose[shin].basis, new_knee)
	pose[foot] = Transform3D(pose[foot].basis, new_foot)


func _parent_of(bone: String) -> String:
	return _skeleton.get_bone_name(_skeleton.get_bone_parent(_skeleton.find_bone(PREFIX + bone))).trim_prefix(PREFIX)


func _rest(bone: String) -> Transform3D:
	return _skeleton.get_bone_global_rest(_skeleton.find_bone(PREFIX + bone))


func _source_rest(bone: String) -> Transform3D:
	return _source.get_bone_global_rest(_source.find_bone(bone))
