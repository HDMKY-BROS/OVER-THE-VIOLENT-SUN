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

## Başkasının (bot, müttefik) vuruşu kendininkinden bu kadar kısık (dB).
const OTHERS_DB: float = -8.0
## Kombo bitirişi bu kadar güçlü (dB).
const FINISHER_DB: float = 1.5
## Takla, savurma sesini bu kadar kısık kullanır (dB).
const ROLL_DB: float = -4.0
## Kaya sahnesindeki goblin bağırışı. Sahne kendi kanalında çaldığı için savaştakinden ayrı (dB).
const SCENE_SHOUT_DB: float = 4.5

const PITCH_JITTER: Vector2 = Vector2(0.94, 1.07)

## "volume": dosyanın kendi seviyesi (dB), play_combat ve play_sfx'e verilen seviyeye eklenir.
## Sayılar ölçülerek seçildi: kahramanın isabeti en önde, goblin sesleri hep onun gerisinde.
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
	"sword_swing": {"files": ["res://assets/audio/sfx/combat/sword_swing_1.wav", "res://assets/audio/sfx/combat/sword_swing_2.wav", "res://assets/audio/sfx/combat/sword_swing_3.wav", "res://assets/audio/sfx/combat/sword_swing_4.wav"], "volume": -2.0, "priority": Priority.LOW},
	"heavy_swing": {"files": ["res://assets/audio/sfx/combat/heavy_swing_1.wav", "res://assets/audio/sfx/combat/heavy_swing_2.wav", "res://assets/audio/sfx/combat/heavy_swing_3.wav"], "volume": -3.0, "priority": Priority.LOW},
	"sword_hit": {"files": ["res://assets/audio/sfx/combat/sword_hit_1.wav", "res://assets/audio/sfx/combat/sword_hit_2.wav", "res://assets/audio/sfx/combat/sword_hit_3.wav", "res://assets/audio/sfx/combat/sword_hit_4.wav"], "volume": 0.5},
	"heavy_hit": {"files": ["res://assets/audio/sfx/combat/heavy_hit_1.wav", "res://assets/audio/sfx/combat/heavy_hit_2.wav", "res://assets/audio/sfx/combat/heavy_hit_3.wav"], "volume": 0.0},
	"arrow_fly": {"files": ["res://assets/audio/sfx/raid/arrow_fly.wav"], "volume": -8.0, "priority": Priority.LOW},
	"arrow_hit": {"files": ["res://assets/audio/sfx/raid/arrow_hit.wav"], "volume": 4.5},
	"miss": {"files": ["res://assets/audio/sfx/combat/miss_1.wav", "res://assets/audio/sfx/combat/miss_2.wav", "res://assets/audio/sfx/combat/miss_3.wav"], "volume": -4.0, "priority": Priority.HIGH, "max": 8},
	"goblin_attack": {"files": ["res://assets/audio/sfx/goblin/goblin_attack_1.wav", "res://assets/audio/sfx/goblin/goblin_attack_2.wav", "res://assets/audio/sfx/goblin/goblin_attack_3.wav"], "volume": -8.0, "priority": Priority.LOW, "max": 3},
	"goblin_hurt": {"files": ["res://assets/audio/sfx/goblin/goblin_hurt_1.wav", "res://assets/audio/sfx/goblin/goblin_hurt_2.wav", "res://assets/audio/sfx/goblin/goblin_hurt_3.wav"], "volume": -9.0, "priority": Priority.LOW, "max": 2},
	"goblin_death": {"files": ["res://assets/audio/sfx/goblin/goblin_death_1.wav", "res://assets/audio/sfx/goblin/goblin_death_2.wav", "res://assets/audio/sfx/goblin/goblin_death_3.wav"], "volume": -5.0},
	"goblin_shout": {"files": ["res://assets/audio/sfx/goblin/goblin_shout_1.wav", "res://assets/audio/sfx/goblin/goblin_shout_2.wav", "res://assets/audio/sfx/goblin/goblin_shout_3.wav"], "volume": -5.5, "priority": Priority.HIGH, "max": 2},
}


static func get_bus(id: String) -> StringName:
	return SOUNDS[id].get("bus", EFFECT_BUS)


static func get_priority(id: String) -> Priority:
	return SOUNDS[id].get("priority", Priority.NORMAL)


static func get_max(id: String) -> int:
	return SOUNDS[id].get("max", DEFAULT_MAX_PER_ID)


static func get_volume(id: String) -> float:
	return SOUNDS[id].get("volume", 0.0)


## Uzaklığın sesten götürdüğü (dB, 0 ya da eksi).
static func get_distance_loss(distance: float) -> float:
	return -maxf(distance - NEAR_DISTANCE, 0.0) * LOSS_PER_METER
