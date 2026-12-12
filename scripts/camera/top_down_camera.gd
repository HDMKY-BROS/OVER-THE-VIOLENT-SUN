class_name TopDownCamera
extends Node3D
## Yukarıdan eğik bakan ve bir hedefi yumuşakça takip eden kamera.
##
## Bu düğüm hedefin konumuna kayar, alt düğümündeki Camera3D ise
## belirlenen açı ve mesafede geride ve yukarıda durur.
##
## Ağ notu: kamera sadece görüntüdür, oyunun doğrusunu etkilemez.
## Her bilgisayar (host, istemci veya tek oyunculu) kendi kamerasını
## yerelde çalıştırır. Bu yüzden multiplayer.is_server() kontrolü yoktur.

## Takip edilecek düğüm. Boşsa kamera olduğu yerde durur.
@export var target: Node3D

## Kameranın yere bakış açısı. 90 tam tepeden bakar.
@export_range(10.0, 89.0, 1.0, "suffix:°") var pitch_degrees: float = 60.0

## Oyun açıldığında kameranın hedefe olan uzaklığı.
@export_range(1.0, 100.0, 0.5, "suffix:m") var distance: float = 20.0

## Fare tekerleğiyle en fazla ne kadar yaklaşılabilir.
@export_range(1.0, 100.0, 0.5, "suffix:m") var min_distance: float = 10.0

## Fare tekerleğiyle en fazla ne kadar uzaklaşılabilir.
@export_range(1.0, 100.0, 0.5, "suffix:m") var max_distance: float = 35.0

## Tekerleğin her tıkında mesafe ne kadar değişir.
@export_range(0.1, 10.0, 0.1, "suffix:m") var zoom_step: float = 2.0

## Hedefi takip hızı. Büyüdükçe kamera hedefe daha çabuk yetişir.
@export_range(0.1, 30.0, 0.1) var follow_speed: float = 5.0

## Yakınlaştırma hızı. Büyüdükçe mesafe değişimi daha çabuk biter.
@export_range(0.1, 30.0, 0.1) var zoom_speed: float = 8.0

@onready var _camera: Camera3D = $Camera3D

var _target_distance: float = 0.0
var _current_distance: float = 0.0


func _ready() -> void:
	_target_distance = _clamp_distance(distance)
	_current_distance = _target_distance
	# İlk karede kamera hedefin üstünden başlasın, uzaktan kaymasın.
	if target != null:
		global_position = target.global_position
	_update_camera_offset()


func _unhandled_input(event: InputEvent) -> void:
	var mouse_event := event as InputEventMouseButton
	if mouse_event == null or not mouse_event.pressed:
		return

	if mouse_event.button_index == MOUSE_BUTTON_WHEEL_UP:
		_target_distance -= zoom_step
	elif mouse_event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		_target_distance += zoom_step
	else:
		return

	_target_distance = _clamp_distance(_target_distance)
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	# 1 - exp(-hız * delta): kare hızından bağımsız yumuşak geçiş.
	if target != null:
		var follow_weight: float = 1.0 - exp(-follow_speed * delta)
		global_position = global_position.lerp(target.global_position, follow_weight)

	# Sınırlar oyun sırasında Inspector'dan değişirse de uyulsun.
	_target_distance = _clamp_distance(_target_distance)
	var zoom_weight: float = 1.0 - exp(-zoom_speed * delta)
	_current_distance = lerpf(_current_distance, _target_distance, zoom_weight)
	_update_camera_offset()


## Camera3D'yi açı ve mesafeye göre hedefin arkasına ve üstüne yerleştirir.
func _update_camera_offset() -> void:
	var pitch: float = deg_to_rad(pitch_degrees)
	_camera.position = Vector3(0.0, sin(pitch), cos(pitch)) * _current_distance
	_camera.rotation = Vector3(-pitch, 0.0, 0.0)


func _clamp_distance(value: float) -> float:
	return clampf(value, min_distance, maxf(min_distance, max_distance))
