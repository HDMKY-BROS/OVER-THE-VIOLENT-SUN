class_name SubtitleTrack
extends Resource
## Bir sahnenin bütün altyazıları (issue #170). Metinler kodda değil bu kaynak dosyasındadır.

@export var lines: Array[SubtitleLine] = []


func get_lines(cue: StringName) -> Array[SubtitleLine]:
	return lines.filter(func(line: SubtitleLine) -> bool: return line.cue == cue)
