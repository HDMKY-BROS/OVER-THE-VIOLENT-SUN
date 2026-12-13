class_name HealthBar
extends ProgressBar
## Karakterin başının üstünde duran can barı.
##
## Oyuncu ya da düşman sahnesine alt düğüm olarak eklenir. Her karede
## üst düğümün (3D) yerini ekrana çevirip barı oraya taşır ve canı
## bağlı Health bileşeninden okur.
##
## Ağ notu: bar sadece görüntüdür, oyunun doğrusunu etkilemez. Her
## bilgisayar kendi barını yerelde çizer. Bu yüzden is_server() kontrolü yoktur.

## Canı okunacak bileşen (genelde kardeş düğüm "Health").
@export var health: Health

## Barın karakterin ayaklarından ne kadar yukarıda duracağı.
@export_range(0.0, 5.0, 0.05, "suffix:m") var height: float = 2.2

## Dolu kısmın rengi.
@export var fill_color: Color = Color(0.85, 0.15, 0.15)

## Boş kısmın rengi.
@export var background_color: Color = Color(0.0, 0.0, 0.0, 0.6)

var _anchor: Node3D


func _ready() -> void:
	# Bar fareyi yutmasın, yoksa düşmana sağ tıklama karaktere ulaşmaz.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_percentage = false
	_anchor = get_parent() as Node3D
	add_theme_stylebox_override("background", _make_style(background_color))
	add_theme_stylebox_override("fill", _make_style(fill_color))


func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if health == null or _anchor == null or camera == null:
		visible = false
		return

	max_value = health.max_health
	value = health.current_health

	var world_position: Vector3 = _anchor.global_position + Vector3.UP * height
	if camera.is_position_behind(world_position):
		visible = false
		return
	visible = true
	position = camera.unproject_position(world_position) - size * 0.5


func _make_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(2)
	return style
