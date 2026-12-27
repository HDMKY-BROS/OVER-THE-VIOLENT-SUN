class_name CinematicSubtitles
extends CanvasLayer
## Altyazı: alttaki siyah bandın üstünde konuşanın adı ve metin (issue #170).
## Metinler SubtitleTrack kaynağından gelir. Durdurma menüsünde bu düğüm de durur, süre ilerlemez.
##
## Ağ notu: sadece görüntüdür, her bilgisayarda yerelde çalışır.

## Bu satır ekrana geldi.
signal line_shown(line: SubtitleLine)

@export var track: SubtitleTrack
@export_range(0.0, 1.0, 0.05, "suffix:s") var gap: float = 0.15

var _queue: Array[SubtitleLine] = []
var _left: float = 0.0
var _is_in_gap: bool = false
var _pause: float = 0.0

@onready var _box: Control = $Box
@onready var _speaker: Label = $Box/Panel/Lines/Speaker
@onready var _text: Label = $Box/Panel/Lines/Text
@onready var _voice: AudioStreamPlayer = $Voice


func _ready() -> void:
	stop()


## Bu adın bütün satırlarını sırayla oynatır. Oynayan varsa onun yerini alır.
func play(cue: StringName) -> void:
	stop()
	_queue = track.get_lines(cue)
	_show_next()


## Hemen siler (sahne atlandı).
func stop() -> void:
	_queue.clear()
	_left = 0.0
	_is_in_gap = false
	_box.hide()
	_voice.stop()


func is_playing() -> bool:
	return _left > 0.0 or not _queue.is_empty()


func _process(delta: float) -> void:
	if _left <= 0.0:
		return
	_left -= delta
	if _left > 0.0:
		return
	if _is_in_gap or _queue.is_empty():
		_show_next()
		return
	_is_in_gap = true
	_left = gap + _pause
	_box.hide()


func _show_next() -> void:
	_is_in_gap = false
	if _queue.is_empty():
		stop()
		return
	var line: SubtitleLine = _queue.pop_front()
	_speaker.text = line.speaker
	_speaker.add_theme_color_override(&"font_color", line.speaker_color)
	_text.text = line.text
	_left = line.duration
	_pause = line.pause_after
	_box.show()
	if line.voice != null:
		_voice.stream = line.voice
		_voice.volume_db = linear_to_db(maxf(SettingsManager.sfx_volume, 0.0001))
		_voice.play()
		_left = maxf(_left, line.voice.get_length())
	line_shown.emit(line)
