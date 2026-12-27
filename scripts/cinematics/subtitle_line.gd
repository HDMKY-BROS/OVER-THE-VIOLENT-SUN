class_name SubtitleLine
extends Resource
## Tek altyazı satırı: kim, ne dedi, ne kadar sürer (issue #170). SubtitleTrack içinde sıralanır.

## Aynı ada sahip satırlar art arda oynar (CinematicSubtitles.play).
@export var cue: StringName = &""
@export var speaker: String = ""
@export var speaker_color: Color = Color.WHITE
@export_multiline var text: String = ""
@export_range(0.3, 20.0, 0.1, "suffix:s") var duration: float = 2.5
## Satırdan sonra bu kadar susulur.
@export_range(0.0, 5.0, 0.05, "suffix:s") var pause_after: float = 0.0
## Satır çıkınca sahnenin kodu bu adla haber alır (CinematicSubtitles.line_shown).
@export var event: StringName = &""
## Seslendirme. Boşsa sadece yazı çıkar. Ses süreden uzunsa yazı ses bitene kadar kalır.
@export var voice: AudioStream
