class_name SfxLibrary
extends RefCounted
## Oyunun ses listesi ve sesle ilgili bütün sayılar (issue #177). Çalan AudioManager'dır.
##
## Yeni ses eklemek için SOUNDS'a satır ekle. "files" birden çoksa art arda aynısı çalmaz.
## Kanallar default_bus_layout.tres'tedir. Sınırlayıcı sadece Efekt kanalındadır.

const MASTER_BUS: StringName = &"Master"
const MUSIC_BUS: StringName = &"Muzik"
const EFFECT_BUS: StringName = &"Efekt"
const VOICE_BUS: StringName = &"InsanSesi"
const UI_BUS: StringName = &"Arayuz"
## Kaya düşmesi, kapı ve kervan: sınırlayıcıdan geçmez, efekt ayarına uyar.
const CINEMATIC_BUS: StringName = &"Sinematik"
## Ayarlardaki "Efekt Sesi" bunların hepsini yönetir.
const SFX_BUSES: Array[StringName] = [EFFECT_BUS, VOICE_BUS, UI_BUS, CINEMATIC_BUS]

## Sınır dolunca küçük olan elenir. ALWAYS hiç elenmez, kesilmez ve sınıra sayılmaz.
enum Priority { LOW, NORMAL, HIGH, ALWAYS }

## Aynı anda çalan en çok ses (ALWAYS hariç).
const MAX_VOICES: int = 24
## Sesin kendi "max" değeri yoksa aynı kimlikten en çok bu kadar.
const DEFAULT_MAX_PER_ID: int = 4

## Uzaklık, kahramana ya da ekranın ortasına olan yatay mesafenin küçüğüdür.
## Buraya kadar tam duyulur (m).
const NEAR_DISTANCE: float = 9.0
## Tam duyulan yerden sonra metre başına kısılma (dB).
const LOSS_PER_METER: float = 0.9
## Bundan uzaktaki ses hiç çalmaz (m).
const FAR_DISTANCE: float = 36.0
## ALWAYS olan ses uzakta en fazla bu kadar kısılır (dB).
const ALWAYS_MAX_LOSS: float = 10.0

const PITCH_JITTER: Vector2 = Vector2(0.94, 1.07)

const SOUNDS: Dictionary[String, Dictionary] = {
	"melee_hit": {"files": ["res://assets/audio/sfx/melee_hit.wav"], "max": 5},
	"swing": {"files": ["res://assets/audio/sfx/swing.wav"], "priority": Priority.LOW},
	"slam": {"files": ["res://assets/audio/sfx/slam.wav"], "priority": Priority.HIGH},
	"telegraph": {"files": ["res://assets/audio/sfx/slam.wav"], "priority": Priority.ALWAYS},
	"stagger_shatter": {"files": ["res://assets/audio/sfx/stagger_shatter.wav"], "priority": Priority.HIGH},
	"player_hurt": {"files": ["res://assets/audio/sfx/player_hurt.wav"], "priority": Priority.ALWAYS},
	"minion_die": {"files": ["res://assets/audio/sfx/minion_die.wav"]},
	"victory_sting": {"files": ["res://assets/audio/sfx/victory_sting.wav"], "bus": UI_BUS, "priority": Priority.HIGH},
	"ui_click": {"files": ["res://assets/audio/sfx/ui_click.wav"], "bus": UI_BUS, "priority": Priority.HIGH},
	"explosion": {"files": ["res://assets/audio/sfx/explosion.mp3"], "priority": Priority.HIGH},
	"fuse": {"files": ["res://assets/audio/sfx/fuse.ogg"]},
	"goblin_shout_1": {"files": ["res://assets/audio/sfx/goblin_shout_1.wav"]},
	"goblin_shout_2": {"files": ["res://assets/audio/sfx/goblin_shout_2.wav"]},
	"goblin_shout_3": {"files": ["res://assets/audio/sfx/goblin_shout_3.wav"]},
	"goblin_shout_4": {"files": ["res://assets/audio/sfx/goblin_shout_4.wav"]},
}


static func get_bus(id: String) -> StringName:
	return SOUNDS[id].get("bus", EFFECT_BUS)


static func get_priority(id: String) -> Priority:
	return SOUNDS[id].get("priority", Priority.NORMAL)


static func get_max(id: String) -> int:
	return SOUNDS[id].get("max", DEFAULT_MAX_PER_ID)


## Uzaklığın sesten götürdüğü (dB, 0 ya da eksi).
static func get_distance_loss(distance: float) -> float:
	return -maxf(distance - NEAR_DISTANCE, 0.0) * LOSS_PER_METER
