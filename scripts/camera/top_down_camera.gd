class_name TopDownCamera
extends Node3D
## Yukarıdan eğik bakan Dota 2 tarzı serbest MOBA kamera. Karakterin çocuğu değildir:
## haritada bağımsız durur, takip edeceği kahramanı target ile bilir.
##
## - Serbest başlar. Y (toggle_camera_lock) ya da köşedeki düğme (CameraHud) kahramana kilitler.
##   Son seçim, tuşlar ve kaydırma hızı SettingsManager'dadır (Ayarlar menüsü).
## - Kenar kaydırma: fare ekran kenarına (scroll_edge_margin px) gelince kamera o yöne akar.
## - Orta tuşla sürükleme: orta tuş basılıyken harita fareyle 1:1 sürüklenir.
## - Kahramana odaklanma: Space veya F1 (center_on_hero) basılı tutulduğu sürece kamera
##   yumuşakça hedefi takip eder, bırakılınca olduğu yerde serbest kalır.
## - Mini harita: sol tık basılıyken kamera tıklanan yere bakar (peek_at).
## - Zoom ve sınırlar: fare tekerleğiyle sınırlı zoom yapılır, kamera harita
##   sınırlarının dışına çıkmaz ve menü açıkken kaymaz.
##
## Ağ notu: kamera sadece görüntüdür, oyunun doğrusunu etkilemez.
## Her bilgisayar (host, istemci veya tek oyunculu) kendi kamerasını
## yerelde çalıştırır. Bu yüzden multiplayer.is_server() kontrolü yoktur.

## Kilit durumu değişti (CameraHud dinler).
signal lock_changed

## Bu gruptaki bir panel açıkken kenar kaydırma durur, kamera takibe devam eder.
const EDGE_PAN_BLOCKERS: StringName = &"edge_pan_blockers"

## Odaklanılacak / takip edilecek düğüm (ör. oyuncu kahramanı). Boşsa sadece serbest gezinir.
## Oyun sırasında değişirse (co-op'ta kendi kahramanı doğdu) kamera serbestken de bir kez ona gider.
@export var target: Node3D:
	set(value):
		if value == target:
			return
		target = value
		if is_node_ready() and target != null:
			focus_hero()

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

## Space / F1 ile hedefe dönüş ve takip hızı. Büyüdükçe daha çabuk yetişir.
@export_range(0.1, 30.0, 0.1) var follow_speed: float = 8.0

## Yakınlaştırma hızı. Büyüdükçe mesafe değişimi daha çabuk biter.
@export_range(0.1, 30.0, 0.1) var zoom_speed: float = 8.0

@export_group("Kenar Kaydırma")
## Kenar kaydırmanın devreye gireceği ekran kenarı kalınlığı.
@export_range(1.0, 100.0, 1.0, "suffix:px") var scroll_edge_margin: float = 20.0

@export_group("Sürükleme")
## Orta tuşla sürükleme hassasiyeti. 1.0 = zemin imlecin altında birebir kayar.
@export_range(0.1, 5.0, 0.1) var drag_sensitivity: float = 1.0

@export_group("Harita Sınırları")
## Kamera odak noktasını harita sınırları içinde tutar.
@export var use_map_bounds: bool = true

## Haritanın sol-üst (minimum X, Z) sınırı.
@export var map_bounds_min: Vector2 = Vector2(-20.0, -20.0)

## Haritanın sağ-alt (maksimum X, Z) sınırı.
@export var map_bounds_max: Vector2 = Vector2(20.0, 20.0)

## focus_hero ile odaklanma bu mesafeye inince tamamlanır ve kamera yeniden serbest kalır.
const FOCUS_ARRIVE_EPSILON: float = 0.05

@onready var _camera: Camera3D = $Camera3D

static var active_camera: TopDownCamera = null

var _target_distance: float = 0.0
var _current_distance: float = 0.0
var _is_dragging: bool = false
var _drag_last_mouse_pos: Vector2 = Vector2.ZERO
var _returning_to_target: bool = false
## Mini haritaya sol tık basılı: kamera kahramanı değil, tıklanan yeri gösterir.
var _is_peeking: bool = false
var _window_focused: bool = true
## Fare görülene kadar false: imleç pencere dışındayken konumu (0, 0) görünür, kamera köşeye kaymasın.
var _mouse_inside_window: bool = false
var diablo_follow_mode: bool = false
## true: kamera kahramana kilitli ve onu takip eder. false: serbest (MOBA) kamera.
var is_camera_locked: bool = false
## Sinematikte açılır: tuşlar, tekerlek ve kenar kaydırma çalışmaz, kamera yerinde bekler (issue #169).
var is_cinematic_locked: bool = false:
	set(value):
		is_cinematic_locked = value
		_end_drag()
		_is_peeking = false
		# Sahne Space ile atlandıysa aynı basış kamerayı kahramana kaydırmasın.
		_ignores_focus_key = true
var _ignores_focus_key: bool = false
var _shake_trauma: float = 0.0
var _shake_time: float = 0.0


static func shake_active(amount: float) -> void:
	if active_camera != null and is_instance_valid(active_camera):
		active_camera.add_trauma(amount)


func add_trauma(amount: float) -> void:
	_shake_trauma = clampf(_shake_trauma + amount, 0.0, 1.0)


## Sefer haritalarının yakın izometrik görünümü. Kilit yine oyuncunun seçimine uyar.
func enable_diablo_follow_mode(bounds_min: Vector2, bounds_max: Vector2) -> void:
	diablo_follow_mode = true
	pitch_degrees = 53.0
	distance = 17.5
	min_distance = 11.5
	max_distance = 25.0
	follow_speed = 7.5
	_target_distance = distance
	_current_distance = distance
	use_map_bounds = true
	map_bounds_min = bounds_min
	map_bounds_max = bounds_max
	_update_camera_offset()


func _ready() -> void:
	active_camera = self
	is_camera_locked = SettingsManager.camera_locked
	var hud := CameraHud.new()
	hud.name = "CameraHud"
	hud.add_to_group(CinematicDirector.HUD_GROUP)
	hud.setup(self)
	add_child(hud)
	_target_distance = _clamp_distance(distance)
	_current_distance = _target_distance
	if DisplayServer.get_name() != "headless":
		_window_focused = DisplayServer.window_is_focused()
	# İlk karede kamera hedefin üstünden başlasın, uzaktan kaymasın.
	if target != null:
		global_position = _clamp_world_to_bounds(target.global_position)
	else:
		global_position = _clamp_world_to_bounds(global_position)
	_update_camera_offset()


func _exit_tree() -> void:
	if active_camera == self:
		active_camera = null
	_end_drag()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_WINDOW_FOCUS_IN:
			_window_focused = true
		NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			_window_focused = false
			_end_drag()
		NOTIFICATION_WM_MOUSE_ENTER:
			_mouse_inside_window = true
		NOTIFICATION_WM_MOUSE_EXIT:
			_mouse_inside_window = false


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse_inside_window = true


func _unhandled_input(event: InputEvent) -> void:
	if is_cinematic_locked or _is_menu_open():
		return

	if event.is_action_pressed(&"toggle_camera_lock"):
		toggle_camera_lock()
		get_viewport().set_input_as_handled()
		return

	# Takibi _process yapar (tuş basılı mı diye bakar).
	if event.is_action(&"center_on_hero"):
		get_viewport().set_input_as_handled()
		return

	var motion_event := event as InputEventMouseMotion
	if motion_event != null and _is_dragging:
		_handle_drag_motion(motion_event.position)
		get_viewport().set_input_as_handled()
		return

	var mouse_event := event as InputEventMouseButton
	if mouse_event == null:
		return

	if mouse_event.button_index == MOUSE_BUTTON_MIDDLE:
		if mouse_event.pressed and not is_camera_locked:
			_begin_drag(mouse_event.position)
		else:
			_end_drag()
		get_viewport().set_input_as_handled()
		return

	if not mouse_event.pressed:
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
	if is_cinematic_locked:
		_advance_shake(delta)
		_update_camera_offset()
		return
	if _is_menu_open():
		_end_drag()
		return

	if _is_dragging and not Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
		_end_drag()

	if _is_peeking and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_is_peeking = false

	if _ignores_focus_key and not Input.is_action_pressed(&"center_on_hero"):
		_ignores_focus_key = false
	var is_focus_pressed: bool = Input.is_action_pressed(&"center_on_hero") and not _ignores_focus_key
	# Kilitli modda kamera, Space basılı tutulmuş gibi kahramanı sürekli takip eder.
	var holding_focus: bool = not _is_peeking and (is_focus_pressed or is_camera_locked)
	if holding_focus:
		_end_drag()
		# Tuş bırakılınca kamera olduğu yerde serbest kalsın.
		_returning_to_target = false

	var edge_direction: Vector3 = Vector3.ZERO
	if not holding_focus and not _is_dragging and not _is_peeking:
		edge_direction = _get_edge_scroll_direction()
		if edge_direction != Vector3.ZERO:
			_returning_to_target = false

	if (holding_focus or _returning_to_target) and is_instance_valid(target) and not _is_dragging:
		var goal: Vector3 = _clamp_world_to_bounds(target.global_position)
		var follow_weight: float = 1.0 - exp(-follow_speed * delta)
		global_position = global_position.lerp(goal, follow_weight)
		if not holding_focus and _horizontal_distance(global_position, goal) <= FOCUS_ARRIVE_EPSILON:
			global_position = goal
			_returning_to_target = false
	elif edge_direction != Vector3.ZERO:
		global_position += edge_direction * SettingsManager.edge_pan_speed * delta
	else:
		_returning_to_target = false

	global_position = _clamp_world_to_bounds(global_position)

	# Sınırlar oyun sırasında Inspector'dan değişirse de uyulsun.
	_target_distance = _clamp_distance(_target_distance)
	var zoom_weight: float = 1.0 - exp(-zoom_speed * delta)
	_current_distance = lerpf(_current_distance, _target_distance, zoom_weight)
	_advance_shake(delta)
	_update_camera_offset()


## Kilitli ve serbest kamera modu arasında geçiş yapar (Y tuşu ve köşedeki düğme).
func toggle_camera_lock() -> void:
	is_camera_locked = not is_camera_locked
	_end_drag()
	# Serbest moda geçince kamera olduğu yerde kalsın, kahramana kaymaya devam etmesin.
	_returning_to_target = false
	SettingsManager.camera_locked = is_camera_locked
	lock_changed.emit()


## Kamerayı bir kez, yumuşakça kahramana götürür (ışınlanma, kahraman değişmesi).
func focus_hero() -> void:
	_end_drag()
	_returning_to_target = true


## Mini harita çağırır: kamerayı hemen bu noktaya götürür. Serbest kamera orada kalır. Kilitli kamerada
## bu sadece bir bakıştır: sol tık bırakılınca kilit sürer ve kamera kahramana geri kayar.
func peek_at(world_position: Vector3) -> void:
	_end_drag()
	_returning_to_target = false
	_is_peeking = true
	global_position = _clamp_world_to_bounds(Vector3(world_position.x, global_position.y, world_position.z))


## Ekranda görünen zemin, X ve Z olarak (mini haritadaki çerçeve). Eğik kamera aslında yamuk bir alan
## görür; burada ekranın orta satırının genişliği alınır. Kamera ufka bakıyorsa boş döner.
func get_ground_view_rect() -> Rect2:
	var view_size: Vector2 = get_viewport().get_visible_rect().size
	var top: Variant = _screen_to_ground(Vector2(view_size.x * 0.5, 0.0))
	var bottom: Variant = _screen_to_ground(Vector2(view_size.x * 0.5, view_size.y))
	var left: Variant = _screen_to_ground(Vector2(0.0, view_size.y * 0.5))
	var right: Variant = _screen_to_ground(Vector2(view_size.x, view_size.y * 0.5))
	if top == null or bottom == null or left == null or right == null:
		return Rect2()
	return Rect2(left.x, top.z, right.x - left.x, bottom.z - top.z).abs()


## Orta tuş basılınca zemin sürükleme modunu başlatır.
func _begin_drag(mouse_position: Vector2) -> void:
	_is_dragging = true
	_returning_to_target = false
	_drag_last_mouse_pos = mouse_position
	CursorManager.set_camera_pan(true)


## Sürükleme modunu kapatır ve imleci normale döndürür.
func _end_drag() -> void:
	if not _is_dragging:
		return
	_is_dragging = false
	CursorManager.set_camera_pan(false)


## Fare hareketine göre kamerayı zemin düzleminde birebir sürükler.
func _handle_drag_motion(mouse_position: Vector2) -> void:
	var prev_hit: Variant = _screen_to_ground(_drag_last_mouse_pos)
	var curr_hit: Variant = _screen_to_ground(mouse_position)
	_drag_last_mouse_pos = mouse_position
	if prev_hit == null or curr_hit == null:
		return

	var delta_world: Vector3 = (prev_hit as Vector3) - (curr_hit as Vector3)
	delta_world.y = 0.0
	global_position = _clamp_world_to_bounds(global_position + delta_world * drag_sensitivity)


## Fare ekran kenarlarındaysa kameranın kayacağı yatay birim yönü döndürür.
func _get_edge_scroll_direction() -> Vector3:
	if not SettingsManager.edge_pan_enabled or not _window_focused or not _mouse_inside_window or _is_panel_open():
		return Vector3.ZERO

	var viewport: Viewport = get_viewport()
	if viewport == null:
		return Vector3.ZERO

	var view_size: Vector2 = viewport.get_visible_rect().size
	if view_size.x <= 0.0 or view_size.y <= 0.0:
		return Vector3.ZERO

	var mouse_pos: Vector2 = viewport.get_mouse_position()
	if mouse_pos.x < 0.0 or mouse_pos.y < 0.0 or mouse_pos.x > view_size.x or mouse_pos.y > view_size.y:
		return Vector3.ZERO

	var direction: Vector3 = Vector3.ZERO
	if mouse_pos.x <= scroll_edge_margin:
		direction.x -= 1.0
	elif mouse_pos.x >= view_size.x - scroll_edge_margin:
		direction.x += 1.0

	if mouse_pos.y <= scroll_edge_margin:
		direction.z -= 1.0
	elif mouse_pos.y >= view_size.y - scroll_edge_margin:
		direction.z += 1.0

	return direction.normalized() if direction != Vector3.ZERO else Vector3.ZERO


## Ekran noktasından zemin yatay düzlemine (y = global_position.y) ışın kesişimi bulur.
func _screen_to_ground(screen_position: Vector2) -> Variant:
	if _camera == null:
		return null
	var ray_origin: Vector3 = _camera.project_ray_origin(screen_position)
	var ray_dir: Vector3 = _camera.project_ray_normal(screen_position)
	var ground_plane := Plane(Vector3.UP, global_position.y)
	return ground_plane.intersects_ray(ray_origin, ray_dir)


## Karakter ekranı, envanter gibi oyunu örtmeyen bir panel açık mı?
func _is_panel_open() -> bool:
	for node: Node in get_tree().get_nodes_in_group(EDGE_PAN_BLOCKERS):
		if (node as Control).is_visible_in_tree():
			return true
	return false


## Tam ekran bir menü açık mı? (Mini harita kullanır.)
func is_menu_open() -> bool:
	return _is_menu_open()


## Ana menü, duraklatma ya da ölüm ekranı açıkken kameranın kaymasını engeller.
func _is_menu_open() -> bool:
	var tree: SceneTree = get_tree()
	if tree == null:
		return true
	if tree.paused:
		return true

	var main_menu := tree.current_scene as MainMenu
	if main_menu != null:
		var menu_layer := main_menu.get_node_or_null("MenuLayer") as CanvasLayer
		if menu_layer != null and menu_layer.visible:
			return true

	for node: Node in tree.get_nodes_in_group("menus"):
		var canvas := node as CanvasLayer
		if canvas != null and canvas.visible:
			return true
		var control := node as Control
		if control != null and control.visible:
			return true

	return false


## Camera3D'yi açı ve mesafeye göre hedefin arkasına ve üstüne yerleştirir (sarsıntı dahil).
func _update_camera_offset() -> void:
	var pitch: float = deg_to_rad(pitch_degrees)
	var base_pos: Vector3 = Vector3(0.0, sin(pitch), cos(pitch)) * _current_distance
	_camera.position = base_pos + get_shake_offset()
	_camera.rotation = Vector3(-pitch, 0.0, 0.0)


func _advance_shake(delta: float) -> void:
	if _shake_trauma > 0.0:
		_shake_trauma = maxf(_shake_trauma - delta * 2.5, 0.0)
		_shake_time += delta * 46.0


## O anki sarsıntının kaydırması. Sinematik kamera da bunu kullanır.
func get_shake_offset() -> Vector3:
	if _shake_trauma <= 0.001:
		return Vector3.ZERO
	var mag: float = _shake_trauma * _shake_trauma * 0.65
	return Vector3(sin(_shake_time * 1.13), cos(_shake_time * 1.71) * 0.7, sin(_shake_time * 0.89 + 1.4) * 0.5) * mag


func get_camera() -> Camera3D:
	return _camera


func _clamp_distance(value: float) -> float:
	return clampf(value, min_distance, maxf(min_distance, max_distance))


func _clamp_world_to_bounds(world_position: Vector3) -> Vector3:
	if not use_map_bounds:
		return world_position
	var min_x: float = minf(map_bounds_min.x, map_bounds_max.x)
	var max_x: float = maxf(map_bounds_min.x, map_bounds_max.x)
	var min_z: float = minf(map_bounds_min.y, map_bounds_max.y)
	var max_z: float = maxf(map_bounds_min.y, map_bounds_max.y)
	return Vector3(
		clampf(world_position.x, min_x, max_x),
		world_position.y,
		clampf(world_position.z, min_z, max_z)
	)


func _horizontal_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
