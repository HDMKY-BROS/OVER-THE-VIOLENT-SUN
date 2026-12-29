class_name ChiefTuning
extends Resource
## Goblin Şefi 2 ve 3'ün numaralarının ayarları (issue #147). Sayılar scripts/enemies/behaviors/data/chief_tuning.tres
## dosyasındadır, Inspector'dan değişir. Can, hasar ve hız kademenin kâğıdındadır (MinionSheet).
##
## Ağ notu: hesapta sadece sunucu kullanır. İstemci sadece halkayı çizmek için haste_radius'u okur.

const PATH: String = "res://scripts/enemies/behaviors/data/chief_tuning.tres"

@export_group("Hızlandırma (Şef 2 ve 3)")
@export_range(0.0, 30.0, 0.5, "suffix:m") var haste_radius: float = 8.0
## Yürüme ve saldırı hızına eklenen oran (0.2 = +%20). Birden çok Şef olsa da bir kez işler.
@export_range(0.0, 2.0, 0.05) var haste_bonus: float = 0.2

@export_group("Yere daire (Şef 3)")
## Dairenin çapı.
@export_range(1.0, 20.0, 0.5, "suffix:m") var slam_diameter: float = 6.0
@export_range(0.1, 5.0, 0.05, "suffix:s") var slam_fill_seconds: float = 1.3
## Bir işaretin başından sıradakinin başına kadar.
@export_range(1.0, 60.0, 0.5, "suffix:s") var slam_interval: float = 8.0
## Azami canın oranı. Ref kurtarması başarılıysa yarısı.
@export_range(0.0, 1.0, 0.01) var slam_health_fraction: float = 0.35
## Hedef bundan uzaktaysa daire koymaz.
@export_range(1.0, 30.0, 0.5, "suffix:m") var slam_range: float = 8.0
## Hedef ilk kez slam_range'e girdikten sonra ilk daireye kadar.
@export_range(0.0, 30.0, 0.5, "suffix:s") var slam_first_delay: float = 3.0
## Birden çok Şef 3 varken partiye gelen iki dairenin başlangıcı arasında en az bu kadar. Tek Şef'i etkilemez.
@export_range(0.0, 10.0, 0.1, "suffix:s") var slam_party_gap: float = 1.5

static var _tuning: ChiefTuning


static func get_tuning() -> ChiefTuning:
	if _tuning == null:
		_tuning = load(PATH) as ChiefTuning
	return _tuning
