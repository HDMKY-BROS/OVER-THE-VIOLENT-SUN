class_name TumblingCart
extends Node
## Haritadaki devrik arabayı sahne başında yola diker, kütük çarpınca bugünkü yerine ve hâline
## yuvarlar (issue #170). Yükü de arabadan saçılıp kendi yerine düşer.
##
## Sadece modeller taşınır. Çarpışma kutuları hep son yerindedir, navmesh değişmez.
## Ağ notu: sadece görüntüdür, her bilgisayarda yerelde çalışır.

const CART_NAME: StringName = &"CartModel"

## Sahne başında arabanın durduğu yer. Önü (okları) +Z.
@export var stand_point: Node3D
@export_range(0.3, 4.0, 0.05, "suffix:s") var tumble_time: float = 1.4
@export_range(0.0, 3.0, 0.1, "suffix:m") var hop_height: float = 0.25
## Fazladan kaç tam tur döner.
@export_range(0, 3) var extra_turns: int = 1

var _model: Node3D
var _cargo: Array[Node3D] = []
## Yük -> sahnedeki yeri.
var _rest: Dictionary[Node3D, Transform3D] = {}
var _cargo_from: Dictionary[Node3D, Vector3] = {}
var _bounds: AABB
var _time: float = -1.0


func _ready() -> void:
	set_process(false)


## cart: haritadaki araba. Çocukları son yerlerindeyken çağrılır.
func setup(cart: Node3D) -> void:
	for child: Node in cart.get_children():
		if child is PhysicsBody3D or not child is Node3D:
			continue
		_rest[child as Node3D] = (child as Node3D).global_transform
		if child.name == CART_NAME:
			_model = child as Node3D
		else:
			_cargo.append(child as Node3D)
	for node: Node in _model.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		var box: AABB = _model.global_transform.affine_inverse() * part.global_transform * part.get_aabb()
		_bounds = box if _bounds.size == Vector3.ZERO else _bounds.merge(box)


func stand() -> void:
	_time = -1.0
	set_process(false)
	_model.global_transform = Transform3D(_get_stand_basis(), stand_point.global_position)
	for i: int in _cargo.size():
		# Kasanın içinde, tavanın altında.
		_cargo_from[_cargo[i]] = stand_point.global_transform * Vector3(0.25 * (i % 2) - 0.1, 1.15, 0.5 - 0.35 * i)
		_cargo[i].global_position = _cargo_from[_cargo[i]]


func knock() -> void:
	_time = 0.0
	set_process(true)


## Hemen haritadaki yerine geçer.
func settle() -> void:
	_time = -1.0
	set_process(false)
	for node: Node3D in _rest:
		node.global_transform = _rest[node]


func get_center() -> Vector3:
	return _model.global_transform * _bounds.get_center()


func _process(delta: float) -> void:
	_time += delta
	if _time >= tumble_time:
		settle()
		return
	var weight: float = ease(_time / tumble_time, 0.55)
	_tumble(weight)
	for item: Node3D in _cargo:
		var to: Vector3 = _rest[item].origin
		item.global_position = _cargo_from[item].lerp(to, weight) + Vector3.UP * sin(weight * PI) * (1.2 + 0.5 * (_cargo.find(item) % 3))


## Devrilen kutunun en alt köşesi hep yerde (ya da sekerken biraz üstünde) kalır.
func _tumble(weight: float) -> void:
	var rest: Transform3D = _rest[_model]
	var size: Vector3 = rest.basis.get_scale()
	var center: Vector3 = _bounds.get_center()
	var from: Vector3 = Transform3D(_get_stand_basis(), stand_point.global_position) * center
	var to: Vector3 = rest * center
	var axis: Vector3 = Vector3.UP.cross((to - from).slide(Vector3.UP)).normalized()
	var turn := Quaternion(axis, TAU * extra_turns * weight) * _get_stand_basis().get_rotation_quaternion().slerp(rest.basis.get_rotation_quaternion(), weight)
	var basis := Basis(turn).scaled_local(size)
	var lowest: float = INF
	for i: int in 8:
		lowest = minf(lowest, (basis * (_bounds.get_endpoint(i) - center)).y)
	var at: Vector3 = from.lerp(to, weight)
	at.y = lerpf(-lowest, to.y, pow(weight, 6.0)) + absf(sin(weight * PI * 2.0)) * hop_height * (1.0 - weight)
	_model.global_transform = Transform3D(basis, at - basis * center)


func _get_stand_basis() -> Basis:
	return stand_point.global_basis.orthonormalized().scaled_local(_rest[_model].basis.get_scale())
