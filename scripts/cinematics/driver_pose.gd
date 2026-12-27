class_name DriverPose
extends SkeletonModifier3D
## HumanModel'in insanını sürücü sırasına oturtur, ellerini dizginleri tutar gibi öne uzatır (issue #170).
## Oynayan animasyonun üstüne eklenir: nefes alması ondan gelir. Yeri ayaklarının bastığı yerdir.
##
## Ağ notu: sadece görüntüdür, her bilgisayarda yerelde çalışır.

const BODY: StringName = &"Body"
const TORSO: StringName = &"Torso"
## Kalça, diz, ayak ve omuz, dirsek, el. Ayak kemiği baldıra değil köke bağlıdır.
const LEGS: Array[Array] = [[&"UpperLeg.L", &"LowerLeg.L", &"Foot.L"], [&"UpperLeg.R", &"LowerLeg.R", &"Foot.R"]]
const ARMS: Array[Array] = [[&"UpperArm.L", &"LowerArm.L", &"Fist.L"], [&"UpperArm.R", &"LowerArm.R", &"Fist.R"]]
## Dizginleri tutan kemikler.
const HANDS: Array[StringName] = [&"Fist1.L", &"Fist1.R"]
## Ellerin yeri, kalçaya göre (m, önü +Z).
const HAND_SIDE: float = 0.12
const HAND_HEIGHT: float = 0.20
const HAND_AHEAD: float = 0.34

## 0: ayakta, 1: oturuyor.
var weight: float = 1.0
## Kalçanın ayaklardan yüksekliği ve ayakların kalçadan ne kadar önde durduğu (m).
var hip_height: float = 0.50
var foot_ahead: float = 0.30
## Eller dizginle birlikte hafifçe gidip gelir (m).
var pull: float = 0.03

var _time: float = randf() * 10.0


func _process_modification() -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if weight < 0.001 or skeleton == null:
		return
	_time += get_process_delta_time()
	var factor: float = skeleton.global_basis.get_scale().x
	var body: int = skeleton.find_bone(BODY)
	var hip: Vector3 = skeleton.get_bone_global_rest(skeleton.find_bone(LEGS[0][0])).origin
	var pose: Transform3D = skeleton.get_bone_global_pose(body)
	var drop := Vector3(0.0, hip_height / factor - hip.y, -foot_ahead / factor)
	pose.origin += drop * weight
	skeleton.set_bone_global_pose(body, pose)
	_turn(skeleton, skeleton.find_bone(TORSO), Quaternion(Vector3.RIGHT, (0.10 + 0.03 * sin(_time * 1.9)) * weight))
	for i: int in 2:
		var side: float = 1.0 if i == 0 else -1.0
		var foot: int = skeleton.find_bone(LEGS[i][2])
		var step: Transform3D = skeleton.get_bone_global_pose(foot)
		var ground: Transform3D = skeleton.get_bone_global_rest(foot)
		skeleton.set_bone_global_pose(foot, step.interpolate_with(ground, weight))
		_bend(skeleton, LEGS[i], skeleton.get_bone_global_pose(foot).origin, Vector3(0.1 * side, 0.3, 1.0))
		var reach: float = sin(_time * 2.7 + i * 0.9) * pull
		var hand := Vector3(side * HAND_SIDE, hip_height + HAND_HEIGHT, -foot_ahead + HAND_AHEAD + reach) / factor
		_bend(skeleton, ARMS[i], hand, Vector3(0.9 * side, -1.0, -0.3))


## Uzuvu ucu goal'e değecek şekilde kırar. pole: eklemin çıktığı yön.
func _bend(skeleton: Skeleton3D, limb: Array, goal: Vector3, pole: Vector3) -> void:
	var upper: int = skeleton.find_bone(limb[0])
	var lower: int = skeleton.find_bone(limb[1])
	var tip: Vector3 = skeleton.get_bone_global_rest(skeleton.find_bone(limb[2])).origin
	var root_at: Vector3 = skeleton.get_bone_global_pose(upper).origin
	var joint_rest: Vector3 = skeleton.get_bone_global_rest(lower).origin
	var first: float = skeleton.get_bone_global_rest(upper).origin.distance_to(joint_rest)
	var second: float = joint_rest.distance_to(tip)
	var to: Vector3 = goal - root_at
	var length: float = clampf(to.length(), absf(first - second) + 0.001, first + second - 0.001)
	var along: Vector3 = to.normalized()
	var ahead: float = (first * first - second * second + length * length) / (2.0 * length)
	var out: Vector3 = (pole - along * pole.dot(along)).normalized() * sqrt(maxf(first * first - ahead * ahead, 0.0))
	var joint: Vector3 = root_at + along * ahead + out
	# Blender iskeletinde kemik kendi +Y yönünde uzanır.
	_aim(skeleton, upper, joint - root_at)
	_aim(skeleton, lower, root_at + along * length - joint)


func _aim(skeleton: Skeleton3D, bone: int, direction: Vector3) -> void:
	var now: Vector3 = skeleton.get_bone_global_pose(bone).basis.y.normalized()
	_turn(skeleton, bone, Quaternion.IDENTITY.slerp(Quaternion(now, direction.normalized()), weight))


func _turn(skeleton: Skeleton3D, bone: int, turn: Quaternion) -> void:
	var pose: Transform3D = skeleton.get_bone_global_pose(bone)
	pose.basis = Basis(turn) * pose.basis
	skeleton.set_bone_global_pose(bone, pose)
