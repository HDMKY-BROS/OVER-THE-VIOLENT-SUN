class_name MobaCamera
extends TopDownCamera
## Dota 2 tarzı serbest kamera. TopDownCamera'nın açısını ve zoom'unu
## kullanır, ama kahramanı sürekli takip etmez:
## - Kenar kaydırma: fare ekran kenarına gelince kamera o yöne kayar.
## - Orta tuşla sürükleme: orta tuş basılıyken harita sürüklenir.
## - Kahramana odaklanma: Space / F1'e basınca kamera kahramana döner,
##   basılı tutulursa takip eder.
## - Sınırlar: kamera haritanın dışına çıkmaz.
## - Kilitli mod: oyun kilitli başlar, kamera kahramanı takip eder ve yukarıdaki
##   kenar kaydırma / sürükleme kapalıdır. Y ile serbest moda geçilir.
##
## Ağ notu: kamera sadece görüntüdür, her bilgisayar kendi kamerasını
## yerelde çalıştırır. Bu yüzden multiplayer.is_server() kontrolü yoktur.

## Farenin kenara ne kadar yaklaşınca kaydırmaya başlayacağı.
@export_range(1.0, 100.0, 1.0, "suffix:px") var edge_margin: float = 20.0

## Kenar kaydırma hızı (20 m zoom'da). Uzaklaştıkça hızlanır.
@export_range(1.0, 100.0, 1.0, "suffix:m/s") var edge_pan_speed: float = 18.0

## Kenar kaydırma açık mı? (Pencere modunda kapatmak isteyen olabilir.)
@export var edge_pan_enabled: bool = true

## Kameranın merkezinin gidebileceği alan (x, z). Test haritası 40x40 m.
@export var bounds_min: Vector2 = Vector2(-20.0, -20.0)
@export var bounds_max: Vector2 = Vector2(20.0, 20.0)

var _dragging: bool = false
var _focusing: bool = false
## Fare oyun penceresinin içinde mi? Dışındayken kenar kaydırma yapılmaz.
var _mouse_inside: bool = false


func _ready() -> void:
	super()
	GameInput.ensure_actions()
	_clamp_to_bounds()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_mouse_inside = false
		_dragging = false
	elif what == NOTIFICATION_WM_MOUSE_ENTER:
		_mouse_inside = true


func _unhandled_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion != null:
		_mouse_inside = true
		if _dragging:
			_drag(motion.relative)
		return

	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_MIDDLE:
		# Kilitli modda sürükleme kapalı.
		_dragging = button.pressed and not camera_locked
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed(&"camera_focus_hero", false):
		focus_hero()
		get_viewport().set_input_as_handled()
		return

	# Fare tekerleği zoom'u TopDownCamera'da.
	super(event)


func _process(delta: float) -> void:
	# Kilitli modda (Y) kamera kahramanı sürekli takip eder, kenar kaydırma kapalıdır.
	var holding_focus: bool = Input.is_action_pressed(&"camera_focus_hero") or camera_locked
	if camera_locked:
		_dragging = false
	if (holding_focus or _focusing) and target != null and is_instance_valid(target):
		var weight: float = 1.0 - exp(-follow_speed * 2.0 * delta)
		global_position = global_position.lerp(target.global_position, weight)
		if not holding_focus and _flat_distance_to(target.global_position) < 0.1:
			_focusing = false
	elif edge_pan_enabled and not _dragging:
		_edge_pan(delta)
	_clamp_to_bounds()

	# Zoom yumuşatma (TopDownCamera ile aynı).
	_target_distance = _clamp_distance(_target_distance)
	var zoom_weight: float = 1.0 - exp(-zoom_speed * delta)
	_current_distance = lerpf(_current_distance, _target_distance, zoom_weight)
	_update_camera_offset()


## Kamerayı yumuşakça kahramana götürür.
func focus_hero() -> void:
	_focusing = true


## Kamerayı dünyada (x, z) kadar kaydırır, sınırların dışına çıkmaz.
func pan_by(world_offset: Vector2) -> void:
	_focusing = false
	global_position += Vector3(world_offset.x, 0.0, world_offset.y)
	_clamp_to_bounds()


func _edge_pan(delta: float) -> void:
	if not _mouse_inside or not get_window().has_focus():
		return
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var mouse: Vector2 = get_viewport().get_mouse_position()
	var direction := Vector2.ZERO
	if mouse.x <= edge_margin:
		direction.x = -1.0
	elif mouse.x >= viewport_size.x - edge_margin:
		direction.x = 1.0
	if mouse.y <= edge_margin:
		direction.y = -1.0
	elif mouse.y >= viewport_size.y - edge_margin:
		direction.y = 1.0
	if direction == Vector2.ZERO:
		return
	var speed: float = edge_pan_speed * (_current_distance / 20.0)
	pan_by(direction.normalized() * speed * delta)


## Fare ne kadar kaydıysa harita o kadar sürüklenir (harita fareyle birlikte gider).
func _drag(relative: Vector2) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	var viewport_height: float = maxf(get_viewport().get_visible_rect().size.y, 1.0)
	var fov: float = camera.fov if camera != null else 75.0
	var meters_per_pixel: float = 2.0 * _current_distance * tan(deg_to_rad(fov) * 0.5) / viewport_height
	var pitch: float = deg_to_rad(pitch_degrees)
	pan_by(Vector2(-relative.x * meters_per_pixel, -relative.y * meters_per_pixel / maxf(sin(pitch), 0.2)))


func _clamp_to_bounds() -> void:
	global_position.x = clampf(global_position.x, bounds_min.x, bounds_max.x)
	global_position.z = clampf(global_position.z, bounds_min.y, bounds_max.y)


func _flat_distance_to(point: Vector3) -> float:
	return Vector2(global_position.x - point.x, global_position.z - point.z).length()
