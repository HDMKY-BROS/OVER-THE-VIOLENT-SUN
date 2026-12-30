class_name SquadTuning
extends Resource
## Goblin takımlarının ve kaotik dalgaların ayarları (issue #147). Sayılar scripts/enemies/data/squad_tuning.tres
## dosyasındadır, Inspector'dan değişir.
##
## Ağ notu: sadece sunucu okur.

const PATH: String = "res://scripts/enemies/data/squad_tuning.tres"

@export_group("Takım (Koordineli)")
## Lider dahil bir takımın en fazla kişisi.
@export_range(2, 20) var squad_size: int = 6
## Takım, en yakın kahramana yürüyüş yoluyla bu kadar kala toplanır.
@export_range(3.0, 20.0, 0.5, "suffix:m") var gather_distance: float = 10.0
## Herkes gelmiş olsa da ilk gelenden sonra en az bu kadar hazırlanır, oyuncu görsün.
@export_range(0.0, 10.0, 0.1, "suffix:s") var gather_min_seconds: float = 1.5
## İlk gelenden sonra en fazla bu kadar bekler.
@export_range(0.0, 20.0, 0.1, "suffix:s") var gather_max_seconds: float = 4.0
## Takımdan birine bir kahraman bu kadar yaklaşırsa takım beklemez.
@export_range(0.0, 15.0, 0.5, "suffix:m") var alert_distance: float = 5.0
## Lider ölünce takım bu kadar süre saldırmaz.
@export_range(0.0, 10.0, 0.1, "suffix:s") var scatter_seconds: float = 2.5
## Dağılırken kahramandan bu kadar uzağa açılır.
@export_range(0.0, 15.0, 0.5, "suffix:m") var scatter_distance: float = 5.0

@export_group("Kaotik")
## Hedefini en az ve en çok bu kadar sürede bir yeniden seçer.
@export_range(0.5, 20.0, 0.1, "suffix:s") var chaos_min_seconds: float = 2.0
@export_range(0.5, 20.0, 0.1, "suffix:s") var chaos_max_seconds: float = 3.5
## Seçerken bu ihtimalle kendi kuralı yerine, yakındaki kahramanlardan rastgele birine gider.
@export_range(0.0, 1.0, 0.05) var chaos_chance: float = 0.5
## En yakın kahramandan en fazla bu kadar uzaktaki kahraman "yakındaki" sayılır.
@export_range(0.0, 15.0, 0.5, "suffix:m") var chaos_reach: float = 2.5

static var _tuning: SquadTuning


static func get_tuning() -> SquadTuning:
	if _tuning == null:
		_tuning = load(PATH) as SquadTuning
	return _tuning
