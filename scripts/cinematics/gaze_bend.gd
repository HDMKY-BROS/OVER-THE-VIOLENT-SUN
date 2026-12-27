class_name GazeBend
extends SkeletonModifier3D
## Kahramanın (Mixamo iskeleti) ya da insanın (HumanModel) başını ve üst gövdesini bir noktaya
## çevirir, gövdesini öne eğer (issue #170). Oynayan animasyonun üstüne eklenir.
## Ağzı oynamayan konuşmacının beden dili budur.
##
## Ağ notu: sadece görüntüdür, her bilgisayarda yerelde çalışır.

## Dönüşün kemiklere paylaşımı: en çok baş döner.
const SHARES: Dictionary[StringName, float] = {
	&"mixamorig_Spine2": 0.18, &"mixamorig_Neck": 0.32, &"mixamorig_Head": 0.5,
}
const SPINE: StringName = &"mixamorig_Spine"
const HEAD: StringName = &"mixamorig_Head"
## HumanModel'de. Elindeki kılıç savrulmasın diye gövde az döner.
const HUMAN_SHARES: Dictionary[StringName, float] = {&"Torso": 0.12, &"Neck": 0.33, &"Head": 0.55}
const HUMAN_SPINE: StringName = &"Abdomen"
const HUMAN_HEAD: StringName = &"Head"
const MAX_YAW: float = deg_to_rad(82.0)
const MAX_PITCH: float = deg_to_rad(28.0)

## Bakılan yer. Yoksa baş animasyondaki yerine döner.
var target: Node3D
## Başın dönme çabukluğu (1/s).
var pace: float = 3.5
## Öne eğilme (radyan).
var lean: float = 0.0
## İskelet HumanModel'in mi?
var is_human: bool = false

var _yaw: float = 0.0
var _pitch: float = 0.0
var _lean: float = 0.0


## Yumuşatmadan hemen o hâle geçer (kesmenin arkasında).
func snap() -> void:
	var angles: Vector2 = _get_angles()
	_yaw = angles.x
	_pitch = angles.y
	_lean = lean


func _process_modification() -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null:
		return
	var weight: float = 1.0 - exp(-pace * get_process_delta_time())
	var angles: Vector2 = _get_angles()
	_yaw = lerpf(_yaw, angles.x, weight)
	_pitch = lerpf(_pitch, angles.y, weight)
	_lean = lerpf(_lean, lean, 1.0 - exp(-2.2 * get_process_delta_time()))
	_turn(skeleton, skeleton.find_bone(HUMAN_SPINE if is_human else SPINE), Quaternion(Vector3.RIGHT, _lean))
	var shares: Dictionary[StringName, float] = HUMAN_SHARES if is_human else SHARES
	for bone: StringName in shares:
		var turn := Quaternion(Vector3.UP, _yaw * shares[bone]) * Quaternion(Vector3.RIGHT, (_pitch - _lean * 0.7) * shares[bone])
		_turn(skeleton, skeleton.find_bone(bone), turn)


## x: sağa sola, y: aşağı yukarı. İki modelin de önü +Z.
func _get_angles() -> Vector2:
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null or not is_instance_valid(target):
		return Vector2.ZERO
	var head: Vector3 = skeleton.get_bone_global_pose(skeleton.find_bone(HUMAN_HEAD if is_human else HEAD)).origin
	var to: Vector3 = skeleton.global_transform.affine_inverse() * target.global_position - head
	var pitch: float = -atan2(to.y, Vector2(to.x, to.z).length())
	return Vector2(clampf(atan2(to.x, to.z), -MAX_YAW, MAX_YAW), clampf(pitch, -MAX_PITCH, MAX_PITCH))


func _turn(skeleton: Skeleton3D, bone: int, turn: Quaternion) -> void:
	var pose: Transform3D = skeleton.get_bone_global_pose(bone)
	pose.basis = Basis(turn) * pose.basis
	skeleton.set_bone_global_pose(bone, pose)
