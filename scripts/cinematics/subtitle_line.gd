class_name SubtitleLine
extends Resource
## Tek altyazı satırı: kim, ne dedi, ne kadar sürer (issue #170). SubtitleTrack içinde sıralanır.

## Aynı ada sahip satırlar art arda oynar (CinematicSubtitles.play).
@export var cue: StringName = &""
@export var speaker: String = ""
@export var speaker_color: Color = Color.WHITE
@export_multiline var text: String = ""
@export_range(0.3, 20.0, 0.1, "suffix:s") var duration: float = 2.5
## Seslendirme. Boşsa sadece yazı çıkar. Ses süreden uzunsa yazı ses bitene kadar kalır.
@export var voice: AudioStream
