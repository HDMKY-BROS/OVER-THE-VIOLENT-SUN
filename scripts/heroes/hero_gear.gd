class_name HeroGear
extends Node3D
## Kahramanın silahını sırta asar ya da eline verir, tepesindeki çemberi söndürür ya da yakar
## (issue #170). HeroVisualBuilder kurar, varsayılan hâl oyundakidir: silah elde, çember açık.
## Sinematikler kullanır; oyun içi davranışı değiştirmez.
##
## Ağ notu: sadece görüntüdür, her bilgisayarda yerelde çalışır.

## Silahın sırttan ele geçmesi.
const CARRY_TIME: float = 0.16
## Çember yanarken: büyüyüp yerine oturma süresi ve ışığın sönme süresi.
const IGNITE_TIME: float = 0.45
const LIGHT_FADE: float = 1.6
const LIGHT_ENERGY: float = 5.0
const LIGHT_COLOR: Color = Color(1.0, 0.66, 0.28)

var _rig: StylizedRig
var _weapon: Node3D
var _hand: Node3D
var _in_hand: Transform3D
## Sırttaki tutucu: silah buradayken yerel dönüşümü sıfırdır.
var _back: Node3D
## Silahı sırttan alma hareketi (StylizedRig.play_step). İsabet karesi elin silaha değdiği andır.
var _draw_step: Dictionary = {}
var _light: OmniLight3D
var _tween: Tween
var _halo_tween: Tween


## weapon: rig.attach_to_bone ile ele takılmış silah. back: bu kemiğe, bu açı ve kaymayla asılır.
func setup(rig: StylizedRig, weapon: Node3D, draw_step: Dictionary, bone: StringName, rotation_deg: Vector3, offset: Vector3) -> void:
	_draw_step = draw_step
	_rig = rig
	_weapon = weapon
	_hand = weapon.get_parent()
	_in_hand = weapon.transform
	_back = rig.attach_to_bone(bone, Node3D.new(), rotation_deg, offset)


## Silahı hemen sırta asar.
func stow_weapon() -> void:
	_stop()
	# Bilek kırılması silahın açısını her karede yazar: sırttayken kapalı.
	_rig.set_wrist_item(null)
	_weapon.reparent(_back, false)
	_weapon.transform = Transform3D.IDENTITY


## Silahı spot'a dayar (oturan kahramanın yanına). stow_weapon ya da draw_weapon geri alır.
func lean_weapon(spot: Node3D) -> void:
	_stop()
	_rig.set_wrist_item(null)
	_weapon.reparent(spot, false)
	_weapon.transform = Transform3D.IDENTITY


## Silahı ele alır. animated: eli sırta uzanır, silahı çeker. Yoksa hemen elindedir.
func draw_weapon(animated: bool = false) -> void:
	if is_weapon_drawn():
		return
	_stop()
	if not animated:
		_take()
		return
	_rig.play_step(_draw_step)
	_tween = create_tween()
	_tween.tween_interval(maxf(float(_draw_step["windup"]) - CARRY_TIME * 0.5, 0.01))
	_tween.tween_method(_carry, 0.0, 1.0, CARRY_TIME)
	_tween.tween_callback(_take)


func is_weapon_drawn() -> bool:
	return _weapon.get_parent() == _hand


## Çemberi söndürür ya da yakar. flash: büyüyerek yanar, çevresini kısaca aydınlatır.
func set_halo(lit: bool, flash: bool = false) -> void:
	var halo: Node3D = _rig.orbit_pivot
	if halo == null:
		return
	if _halo_tween != null:
		_halo_tween.kill()
	if _light != null:
		_light.queue_free()
		_light = null
	halo.visible = lit
	halo.scale = Vector3.ONE
	if not lit or not flash:
		return
	_light = OmniLight3D.new()
	_light.light_color = LIGHT_COLOR
	_light.omni_range = 7.0
	_light.light_energy = 0.0
	_light.position = halo.position
	_rig.add_child(_light)
	halo.scale = Vector3.ONE * 0.05
	_halo_tween = create_tween()
	_halo_tween.tween_property(halo, ^"scale", Vector3.ONE, IGNITE_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_halo_tween.parallel().tween_property(_light, ^"light_energy", LIGHT_ENERGY, IGNITE_TIME * 0.5)
	_halo_tween.tween_property(_light, ^"light_energy", 0.0, LIGHT_FADE)
	_halo_tween.tween_callback(_light.queue_free)


func _carry(weight: float) -> void:
	var from: Transform3D = _back.global_transform.orthonormalized()
	var to: Transform3D = (_hand.global_transform * _in_hand).orthonormalized()
	_weapon.global_transform = from.interpolate_with(to, smoothstep(0.0, 1.0, weight))


func _take() -> void:
	_weapon.reparent(_hand, false)
	_weapon.transform = _in_hand
	_rig.set_wrist_item(_weapon)


func _stop() -> void:
	if _tween != null:
		_tween.kill()
