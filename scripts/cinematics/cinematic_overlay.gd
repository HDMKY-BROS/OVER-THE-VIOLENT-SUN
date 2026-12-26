class_name CinematicOverlay
extends CanvasLayer
## Sinematiğin ekran katmanı: üst ve alt siyah bant, "Geç" yazısı ve kararma (issue #169).
## Oyun arayüzünün üstünde, durdurma menüsünün (katman 30) altındadır.
##
## Ağ notu: sadece görüntüdür, CinematicDirector her bilgisayarda yerelde kullanır.

## Bir bandın yüksekliği, ekran yüksekliğine oranı.
@export_range(0.0, 0.3, 0.01) var bar_ratio: float = 0.09
@export_range(0.0, 3.0, 0.05, "suffix:s") var bar_time: float = 0.5

var _bar_tween: Tween
var _fade_tween: Tween

@onready var _top_bar: ColorRect = $TopBar
@onready var _bottom_bar: ColorRect = $BottomBar
@onready var _skip_box: Control = $SkipBox
@onready var _skip_progress: ProgressBar = $SkipBox/Progress
@onready var _fade: ColorRect = $Fade


func _ready() -> void:
	_set_bars(0.0)
	_skip_box.hide()
	_fade.color.a = 0.0


func show_bars(can_skip: bool) -> void:
	_skip_box.visible = can_skip
	set_skip_progress(0.0)
	_move_bars(bar_ratio, bar_time)


## instant: ekran karanlıkken ya da sahne yarıda kesilince bant kaymadan kaybolur.
func hide_bars(instant: bool) -> void:
	_skip_box.hide()
	_move_bars(0.0, 0.0 if instant else bar_time)


## 0: basılmıyor, 1: atlanıyor.
func set_skip_progress(value: float) -> void:
	_skip_progress.value = value


func fade_to(alpha: float, time: float) -> void:
	if _fade_tween != null:
		_fade_tween.kill()
	if time <= 0.0:
		_fade.color.a = alpha
		return
	_fade_tween = create_tween()
	_fade_tween.tween_property(_fade, ^"color:a", alpha, time)


func _move_bars(ratio: float, time: float) -> void:
	if _bar_tween != null:
		_bar_tween.kill()
	if time <= 0.0:
		_set_bars(ratio)
		return
	_bar_tween = create_tween()
	_bar_tween.tween_method(_set_bars, _top_bar.anchor_bottom, ratio, time).set_trans(Tween.TRANS_SINE)


func _set_bars(ratio: float) -> void:
	_top_bar.anchor_bottom = ratio
	_bottom_bar.anchor_top = 1.0 - ratio
