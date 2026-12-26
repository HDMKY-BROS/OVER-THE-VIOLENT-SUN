class_name RetreatTuning
extends Resource
## "Geri çekilen" davranışının ayarları (issue #168). Sayılar scripts/enemies/behaviors/data/retreat_tuning.tres
## dosyasındadır, Inspector'dan değişir.
##
## Ağ notu: sadece sunucu okur.

const PATH: String = "res://scripts/enemies/behaviors/data/retreat_tuning.tres"

## Canı bu oranın altına inince çekilir.
@export_range(0.0, 1.0, 0.05) var health_fraction: float = 0.35
## Bu kadar yakında arkadaşı yoksa çekilmez.
@export_range(1.0, 40.0, 0.5, "suffix:m") var friend_radius: float = 12.0
## En yakın arkadaşa bu kadar yakın olanlar aynı grup sayılır.
@export_range(0.5, 15.0, 0.5, "suffix:m") var group_radius: float = 4.0
## Grubun ortasından, kahramanın tersine bu kadar geriye gider.
@export_range(0.5, 15.0, 0.5, "suffix:m") var distance_behind: float = 4.0
## Yürüme ve bekleme dahil en uzun çekilme.
@export_range(0.5, 15.0, 0.1, "suffix:s") var max_seconds: float = 3.0
## Yerine varınca dönmeden önce bekler.
@export_range(0.0, 10.0, 0.1, "suffix:s") var wait_seconds: float = 0.8
## Bu süre boyunca ilerleyemezse (köşe, kalabalık) çekilmeyi bırakır.
@export_range(0.2, 5.0, 0.1, "suffix:s") var stuck_seconds: float = 0.6
## Çekilirken yürüme hızı çarpanı.
@export_range(0.1, 3.0, 0.05) var speed_multiplier: float = 1.0

static var _tuning: RetreatTuning


static func get_tuning() -> RetreatTuning:
	if _tuning == null:
		_tuning = load(PATH) as RetreatTuning
	return _tuning
