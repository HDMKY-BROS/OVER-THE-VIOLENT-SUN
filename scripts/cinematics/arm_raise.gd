class_name ArmRaise
extends SkeletonModifier3D
## KayKit iskeletli goblinin sağ kolunu kaldırır, oynayan animasyonun geri kalanına karışmaz: bacaklar
## koşarken satır havaya kalkar (issue #170).
##
## Ağ notu: sadece görüntüdür, her bilgisayarda yerelde çalışır.

const ARM: Array[StringName] = [&"upperarm.r", &"lowerarm.r", &"hand.r"]
## Üst kolun ve ön kolun kalkınca baktığı yön, iskeletin eksenlerinde (önü +Z, sağı -X).
const RAISED: Array[Vector3] = [Vector3(-1.0, 0.35, 0.25), Vector3(-0.3, 1.0, 0.2)]

## Bilek bu kadar geriye kıvrılır, satırın ucu yukarı bakar (radyan).
const WRIST: float = -1.15

## 0: animasyondaki yeri, 1: tam kalkık.
var weight: float = 0.0


func _process_modification() -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if weight < 0.001 or skeleton == null:
		return
	for i: int in RAISED.size():
		var bone: int = skeleton.find_bone(ARM[i])
		var pose: Transform3D = skeleton.get_bone_global_pose(bone)
		var tip: Vector3 = skeleton.get_bone_global_pose(skeleton.find_bone(ARM[i + 1])).origin
		var turn := Quaternion(pose.origin.direction_to(tip), RAISED[i].normalized())
		pose.basis = Basis(Quaternion.IDENTITY.slerp(turn, weight)) * pose.basis
		skeleton.set_bone_global_pose(bone, pose)
	var hand: int = skeleton.find_bone(ARM[2])
	var grip: Transform3D = skeleton.get_bone_global_pose(hand)
	grip.basis = Basis(Vector3.RIGHT, WRIST * weight) * grip.basis
	skeleton.set_bone_global_pose(hand, grip)
