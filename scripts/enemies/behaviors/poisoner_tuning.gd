class_name PoisonerTuning
extends Resource
## Zehirci'nin zehir dairesinin ayarları (issue #160). Sayılar scripts/enemies/behaviors/data/poisoner_tuning.tres
## dosyasındadır (Alan büyücüsününkiler area_mage_tuning.tres'te), Inspector'dan değişir. Can, vuruş ve zarın zorluğu kâğıdındadır (MinionSheet); zehrin gücü
## HeroStatusTuning'dedir.
##
## Ağ notu: sadece sunucu kullanır.

const PATH: String = "res://scripts/enemies/behaviors/data/poisoner_tuning.tres"

## Dairenin çapı.
@export_range(1.0, 20.0, 0.5, "suffix:m") var diameter: float = 4.0
## Bu sürede dolar ve patlar.
@export_range(0.1, 5.0, 0.05, "suffix:s") var fill_seconds: float = 1.0
## Hedef bundan uzaktaysa daire koymaz.
@export_range(1.0, 30.0, 0.5, "suffix:m") var cast_range: float = 8.0
## Bir dairenin başından sıradakinin başına kadar.
@export_range(1.0, 60.0, 0.5, "suffix:s") var interval: float = 6.0
## Hedef ilk kez cast_range'e girdikten sonra ilk daireye kadar.
@export_range(0.0, 30.0, 0.5, "suffix:s") var first_delay: float = 1.5
## Partiye gelen iki işaretin (Zehirci, büyücü, Hücumcu) başlangıcı arasında en az bu kadar.
@export_range(0.0, 10.0, 0.1, "suffix:s") var party_gap: float = 1.5
## Patlamanın götürdüğü azami can oranı. Zırh ve Ref zarı işlemez.
@export_range(0.0, 1.0, 0.01) var health_fraction: float = 0.04


## Dolarken ölürse daire yine patlar: şişe çoktan atılmıştır (issue #189). Sersemletme ve dondurma yine keser.
@export var outlives_caster: bool = false


@export_group("Birikinti (issue #189)")
## Patlayan daire yerde bu kadar süre zehirli birikinti bırakır, aynı çapta. 0: bırakmaz.
@export_range(0.0, 20.0, 0.5, "suffix:s") var puddle_seconds: float = 0.0
## Birikintide duran kahraman bu aralıkla yeniden Fort zarı atar.
@export_range(0.5, 10.0, 0.5, "suffix:s") var puddle_roll_interval: float = 2.0
## Hedefin yürüyerek çıkabileceği yön bundan azsa daire koymaz (ESCAPE_DIRECTIONS yöne bakılır).
@export_range(0, 16) var min_escapes: int = 3

static var _tuning: PoisonerTuning


static func get_tuning() -> PoisonerTuning:
	if _tuning == null:
		_tuning = load(PATH) as PoisonerTuning
	return _tuning
