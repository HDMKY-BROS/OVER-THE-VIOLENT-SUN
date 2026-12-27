class_name KneeBend
extends SkeletonModifier3D
## Mixamo iskeletli modelin dizlerini kırar: kalça alçalır, ayaklar yerinde kalır (issue #170).
## Oynayan animasyonun üstüne eklenir. Atlayıp yere inen ya da başını eğip geçen karakter içindir.
##
## Ağ notu: sadece görüntüdür, her bilgisayarda yerelde çalışır.

const HIPS: StringName = &"mixamorig_Hips"
const SPINE: StringName = &"mixamorig_Spine"
const LEGS: Array[Array] = [
	[&"mixamorig_LeftUpLeg", &"mixamorig_LeftLeg", &"mixamorig_LeftFoot"],
	[&"mixamorig_RightUpLeg", &"mixamorig_RightLeg", &"mixamorig_RightFoot"],
]
## 1 metre çökmede gövdenin öne eğilmesi (radyan).
const LEAN: float = 1.1

## Kalçanın alçalması (m).
var depth: float = 0.0


func _process_modification() -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if depth < 0.001 or skeleton == null:
		return
	var feet: Array[Transform3D] = []
	for leg: Array in LEGS:
		feet.append(skeleton.get_bone_global_pose(skeleton.find_bone(leg[2])))
	# Aşağı ve öne, iskeletin kendi eksenlerinde ve ölçeğinde. Mixamo modelinin önü +Z.
	var to_local: Basis = skeleton.global_basis.inverse()
	var down: Vector3 = to_local * Vector3.DOWN * depth
	var forward: Vector3 = Vector3.BACK
	var hips: int = skeleton.find_bone(HIPS)
	var pose: Transform3D = skeleton.get_bone_global_pose(hips)
	pose.origin += down
	skeleton.set_bone_global_pose(hips, pose)
	_turn(skeleton, skeleton.find_bone(SPINE), Quaternion(Vector3.RIGHT, depth * LEAN))
	for i: int in LEGS.size():
		_reach(skeleton, LEGS[i], feet[i], forward)


## Uyluğu ve baldırı, ayak eski yerinde kalacak şekilde döndürür. Diz öne kırılır.
func _reach(skeleton: Skeleton3D, leg: Array, foot: Transform3D, forward: Vector3) -> void:
	var thigh: int = skeleton.find_bone(leg[0])
	var shin: int = skeleton.find_bone(leg[1])
	var ankle: int = skeleton.find_bone(leg[2])
	var hip_at: Vector3 = skeleton.get_bone_global_pose(thigh).origin
	var knee_at: Vector3 = skeleton.get_bone_global_pose(shin).origin
	var ankle_at: Vector3 = skeleton.get_bone_global_pose(ankle).origin
	var upper: float = hip_at.distance_to(knee_at)
	var lower: float = knee_at.distance_to(ankle_at)
	var along: Vector3 = foot.origin - hip_at
	var reach: float = clampf(along.length(), absf(upper - lower) + 0.001, upper + lower - 0.001)
	along = along.normalized()
	var ahead: float = (upper * upper - lower * lower + reach * reach) / (2.0 * reach)
	var out: float = sqrt(maxf(upper * upper - ahead * ahead, 0.0))
	var pole: Vector3 = (forward - along * forward.dot(along)).normalized()
	var knee_goal: Vector3 = hip_at + along * ahead + pole * out
	_turn(skeleton, thigh, Quaternion((knee_at - hip_at).normalized(), (knee_goal - hip_at).normalized()))
	knee_at = skeleton.get_bone_global_pose(shin).origin
	ankle_at = skeleton.get_bone_global_pose(ankle).origin
	_turn(skeleton, shin, Quaternion((ankle_at - knee_at).normalized(), (foot.origin - knee_at).normalized()))
	var ankle_pose: Transform3D = skeleton.get_bone_global_pose(ankle)
	ankle_pose.basis = foot.basis
	skeleton.set_bone_global_pose(ankle, ankle_pose)


func _turn(skeleton: Skeleton3D, bone: int, turn: Quaternion) -> void:
	var pose: Transform3D = skeleton.get_bone_global_pose(bone)
	pose.basis = Basis(turn) * pose.basis
	skeleton.set_bone_global_pose(bone, pose)
