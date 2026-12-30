class_name HealthBar
extends ProgressBar
## League of Legends tarzı bölmeli (segmented) üst can + kalkan barı.
##
## Her 100 canda bir koyu bölme çizgisi, aktif kalkan için camgöbeği uzantı
## ve keskin koyu çerçeve çizer. Düşmanlarda barın üstüne aktif durum simgelerini de koyar.
##
## Ağ notu: bar sadece görüntüdür, oyunun doğrusunu etkilemez.

const ICON_SIZE: float = 10.0
const ICON_GAP: float = 3.0
## Simge merkezinin barın üst kenarına uzaklığı.
const ICON_OFFSET_Y: float = -13.0
const COLOR_FROZEN := Color("73ebff")
const COLOR_BURNING := Color("ff6b1f")
const COLOR_MARKED := Color("ff4d4d")
const COLOR_STUNNED := Color("ffd94a")
const COLOR_CHILLED := Color("9ed8ff")
const COLOR_HASTED := Color("ffb833")
const COLOR_SIEGE := Color("ff8a3d")
## Takım liderinin tacı.
const CROWN_SIZE: Vector2 = Vector2(24.0, 18.0)
## Etki veren düşmanın damlası.
const DROP_RADIUS: float = 9.0
const COLOR_ICON_SHADOW := Color(0.03, 0.03, 0.05, 0.85)

## Sinematikte bütün barlar gizlenir (CinematicDirector). Bar her karede kendini açtığı için dışarıdan
## visible ile gizlenemez. İşlemesi durdurulmuş barlara dokunulmaz.
static var is_suppressed: bool = false

@export var health: Health
@export_range(0.0, 5.0, 0.05, "suffix:m") var height: float = 2.35
@export var fill_color: Color = Color(0.88, 0.20, 0.20)
@export var background_color: Color = Color(0.05, 0.06, 0.09, 0.85)

## Aktif etkiler (StatusEffectComponent.Flag toplamı).
var status_flags: int = 0
## Kahramanı kuşatan düşmanların bonusu (Player.net_siege). 0: simge yok.
var siege_bonus: int = 0
## Uyarı veren düşmanın rengi (Enemy.effect_color). Saydam: simge yok.
var effect_color: Color = Color.TRANSPARENT
## Uyarı simgesi damla yerine artı (MinionSheet.is_healer).
var is_healer: bool = false

var _anchor: Node3D
## Barın en son çizildiği değerler. Değişmedikçe yeniden çizilmez: kalabalıkta her karede çizmek FPS'i düşürüyordu.
var _drawn_state: Array[int] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_percentage = false
	_anchor = get_parent() as Node3D
	add_theme_stylebox_override("background", _make_style(background_color, Color(0.02, 0.02, 0.04, 0.95), 1))
	add_theme_stylebox_override("fill", _make_style(fill_color, Color.TRANSPARENT, 0))


func set_status_flags(flags: int) -> void:
	if flags == status_flags:
		return
	status_flags = flags
	# Kalabalıkta liderin tacı diğer barların altında kalmasın.
	z_index = 1 if flags & StatusEffectComponent.Flag.LEADER else 0
	queue_redraw()


func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if is_suppressed or health == null or _anchor == null or camera == null:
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
	# Yer değişince çizim gerekmez. Boy değişince ve bar yeniden görününce Godot kendisi çizer.
	var state: Array[int] = [health.current_health, health.max_health, health.current_shield, status_flags, siege_bonus]
	if state != _drawn_state:
		_drawn_state = state
		queue_redraw()


func _draw() -> void:
	if health == null or health.max_health <= 0:
		return

	var total_cap: float = float(health.max_health + health.current_shield)
	var hp_ratio: float = clampf(float(health.current_health) / maxf(total_cap, 1.0), 0.0, 1.0)
	var shield_ratio: float = clampf(float(health.current_shield) / maxf(total_cap, 1.0), 0.0, 1.0)

	# Kalkan varsa can barının sağında parlak açık mavi uzantı çiz
	if shield_ratio > 0.005:
		var sx: float = hp_ratio * size.x
		var sw: float = minf(shield_ratio * size.x, size.x - sx)
		draw_rect(Rect2(sx, 1.0, sw, size.y - 2.0), Color(0.68, 0.95, 1.0, 0.95))

	# LoL tarzı bölme çizgileri (her 100 HP'de bir; yüksek canlı bosslarda 250 HP)
	var step_hp: int = 250 if health.max_health >= 700 else 100
	var tick: int = step_hp
	while tick < health.max_health:
		var x: float = (float(tick) / total_cap) * size.x
		var line_h: float = size.y * 0.65 if (tick % (step_hp * 5) != 0) else size.y
		draw_line(Vector2(x, 1.0), Vector2(x, line_h), Color(0.03, 0.03, 0.05, 0.8), 1.0)
		tick += step_hp

	_draw_status_icons()
	if siege_bonus > 0:
		_draw_siege()
	if status_flags & StatusEffectComponent.Flag.LEADER:
		_draw_crown()
	elif effect_color.a > 0.0:
		if is_healer:
			_draw_plus()
		else:
			_draw_drop()


## Barın solunda: "dikkat, etki verir" damlası (issue #160).
func _draw_drop() -> void:
	var center := Vector2(-DROP_RADIUS - 7.0, size.y * 0.5 + 1.0)
	for layer: Array in [[3.0, COLOR_ICON_SHADOW], [1.5, Color.WHITE], [0.0, effect_color]]:
		var r: float = DROP_RADIUS * 0.7 + layer[0]
		draw_circle(center, r, layer[1])
		draw_colored_polygon(PackedVector2Array([center + Vector2(0.0, -r * 2.1), center + Vector2(r * 0.9, -r * 0.4),
			center + Vector2(-r * 0.9, -r * 0.4)]), layer[1])


## Barın solunda: "önce bunu vur, iyileştirir" artısı (issue #160).
func _draw_plus() -> void:
	var center := Vector2(-DROP_RADIUS - 7.0, size.y * 0.5)
	for layer: Array in [[3.0, COLOR_ICON_SHADOW], [1.5, Color.WHITE], [0.0, effect_color]]:
		var long: float = DROP_RADIUS + layer[0]
		var thin: float = DROP_RADIUS * 0.38 + layer[0]
		draw_rect(Rect2(center - Vector2(long, thin), Vector2(long, thin) * 2.0), layer[1])
		draw_rect(Rect2(center - Vector2(thin, long), Vector2(thin, long) * 2.0), layer[1])


## Barın sağında: ortadaki noktaya bakan üç ok ve bonus, ör. "+4".
func _draw_siege() -> void:
	var center := Vector2(size.x + ICON_SIZE, size.y * 0.5)
	draw_circle(center, ICON_SIZE * 0.5 + 3.5, COLOR_ICON_SHADOW)
	draw_circle(center, 1.5, Color.WHITE)
	for i: int in 3:
		var out: Vector2 = Vector2.UP.rotated(TAU * float(i) / 3.0)
		var side: Vector2 = out.orthogonal() * 3.0
		draw_colored_polygon(PackedVector2Array([center + out * 2.5, center + out * 7.5 + side, center + out * 7.5 - side]), COLOR_SIEGE)
	var text_position := center + Vector2(ICON_SIZE, 5.0)
	draw_string_outline(get_theme_default_font(), text_position, "+%d" % siege_bonus, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 5, COLOR_ICON_SHADOW)
	draw_string(get_theme_default_font(), text_position, "+%d" % siege_bonus, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, COLOR_SIEGE)


## Barın solunda: takım liderinin tacı (issue #147).
func _draw_crown() -> void:
	var center := Vector2(-CROWN_SIZE.x * 0.5 - 5.0, size.y * 0.5 - 2.0)
	var half: Vector2 = CROWN_SIZE * 0.5
	var points := PackedVector2Array()
	for corner: Vector2 in [Vector2(-0.8, 1.0), Vector2(-1.0, -0.6), Vector2(-0.45, 0.15), Vector2(0.0, -1.0),
			Vector2(0.45, 0.15), Vector2(1.0, -0.6), Vector2(0.8, 1.0)]:
		points.append(center + corner * half)
	var outline: PackedVector2Array = points.duplicate()
	outline.append(points[0])
	draw_polyline(outline, COLOR_ICON_SHADOW, 6.0)
	draw_colored_polygon(points, Squad.COLOR)
	draw_polyline(outline, Color.WHITE, 1.0)


## Gösterilecek etkiler, soldan sağa. Donmuş düşmanda ayrıca ayaz gösterilmez.
func _get_icon_flags() -> Array[int]:
	var icons: Array[int] = []
	for flag: int in [
		StatusEffectComponent.Flag.FROZEN, StatusEffectComponent.Flag.BURNING, StatusEffectComponent.Flag.MARKED,
		StatusEffectComponent.Flag.STUNNED, StatusEffectComponent.Flag.CHILLED,
		StatusEffectComponent.Flag.HASTED,
	]:
		if status_flags & flag:
			icons.append(flag)
	if status_flags & StatusEffectComponent.Flag.FROZEN:
		icons.erase(StatusEffectComponent.Flag.CHILLED)
	return icons


func _draw_status_icons() -> void:
	var icons: Array[int] = _get_icon_flags()
	var step: float = ICON_SIZE + ICON_GAP
	var center := Vector2((size.x - step * float(icons.size() - 1)) * 0.5, ICON_OFFSET_Y)
	for flag: int in icons:
		draw_circle(center, ICON_SIZE * 0.5 + 1.5, COLOR_ICON_SHADOW)
		_draw_status_icon(flag, center)
		center.x += step


## Donmuş ve yanan düşman komboya hazırdır, bu yüzden simgesinin beyaz dış çizgisi vardır.
func _draw_status_icon(flag: int, center: Vector2) -> void:
	var r: float = ICON_SIZE * 0.5
	match flag:
		StatusEffectComponent.Flag.FROZEN:
			_draw_outlined_shape(center, [Vector2(0.0, -r), Vector2(r * 0.7, 0.0), Vector2(0.0, r), Vector2(-r * 0.7, 0.0)], COLOR_FROZEN)
		StatusEffectComponent.Flag.BURNING:
			_draw_outlined_shape(center, [Vector2(0.0, -r), Vector2(r * 0.8, r * 0.4), Vector2(r * 0.4, r), Vector2(-r * 0.4, r), Vector2(-r * 0.8, r * 0.4)], COLOR_BURNING)
		StatusEffectComponent.Flag.MARKED:
			draw_arc(center, r * 0.65, 0.0, TAU, 16, COLOR_MARKED, 1.5)
			draw_line(center + Vector2(-r, 0.0), center + Vector2(r, 0.0), COLOR_MARKED, 1.5)
			draw_line(center + Vector2(0.0, -r), center + Vector2(0.0, r), COLOR_MARKED, 1.5)
		StatusEffectComponent.Flag.STUNNED:
			var star := PackedVector2Array()
			for i: int in 10:
				star.append(center + Vector2.UP.rotated(TAU * float(i) / 10.0) * (r if i % 2 == 0 else r * 0.45))
			draw_colored_polygon(star, COLOR_STUNNED)
		StatusEffectComponent.Flag.CHILLED:
			draw_circle(center, r * 0.5, COLOR_CHILLED)
		StatusEffectComponent.Flag.HASTED:
			# Yukarı bakan iki ok.
			for y: float in [-0.1, 0.7]:
				draw_polyline(PackedVector2Array([center + Vector2(-r * 0.7, r * y), center + Vector2(0.0, r * (y - 0.7)),
					center + Vector2(r * 0.7, r * y)]), COLOR_HASTED, 2.0)


func _draw_outlined_shape(center: Vector2, offsets: Array[Vector2], color: Color) -> void:
	var points := PackedVector2Array()
	for offset: Vector2 in offsets:
		points.append(center + offset)
	draw_colored_polygon(points, color)
	points.append(points[0])
	draw_polyline(points, Color.WHITE, 1.0)


func _make_style(color: Color, border_col: Color, border_w: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border_col
	style.set_border_width_all(border_w)
	style.set_corner_radius_all(2)
	return style
