class_name ChargerTuning
extends Resource
## Hücumcu'nun ayarları (issue #160). Sayılar scripts/enemies/behaviors/data/charger_tuning.tres dosyasındadır,
## Inspector'dan değişir. Can, normal vuruş ve zarın zorluğu kâğıdındadır (MinionSheet); kahramanın sersemleme
## süresi HeroStatusTuning'dedir.
##
## Ağ notu: sadece sunucu kullanır.

const PATH: String = "res://scripts/enemies/behaviors/data/charger_tuning.tres"

@export_group("Çizgi")
@export_range(0.5, 10.0, 0.1, "suffix:m") var width: float = 2.0
@export_range(1.0, 30.0, 0.5, "suffix:m") var length: float = 10.0
## Bu sürede dolar. Yön başında kilitlenir.
@export_range(0.1, 5.0, 0.05, "suffix:s") var fill_seconds: float = 1.2
## Hedef bundan yakınsa ya da duvar yüzünden çizgi bundan kısa kalacaksa hücum etmez.
@export_range(0.5, 30.0, 0.5, "suffix:m") var min_length: float = 3.0
## Vuruşun götürdüğü azami can oranı. Zırh ve Ref zarı işlemez.
@export_range(0.0, 1.0, 0.01) var health_fraction: float = 0.1

@export_group("Koşu")
@export_range(0.05, 2.0, 0.05, "suffix:s") var dash_seconds: float = 0.35
## Çarptığı kahramanın bu kadar önünde durur.
@export_range(0.0, 5.0, 0.1, "suffix:m") var stop_distance: float = 1.2
## Ağır zırhlıya ya da duvara çarpınca, ya da kimseye çarpmayınca kendi sersemlemesi.
@export_range(0.0, 10.0, 0.1, "suffix:s") var stagger_seconds: float = 1.5

@export_group("Aralık")
## Bir hücumun başından sıradakinin başına kadar.
@export_range(1.0, 60.0, 0.5, "suffix:s") var interval: float = 6.0
## Hedef ilk kez menzile girdikten sonra ilk hücuma kadar.
@export_range(0.0, 30.0, 0.5, "suffix:s") var first_delay: float = 1.0
## Çizgiye yer bulamazsa (duvar, dibindeki hedef) bu kadar sonra yeniden dener.
@export_range(0.1, 10.0, 0.1, "suffix:s") var retry_seconds: float = 2.0
## Partiye gelen iki işaretin (Zehirci, büyücü, Hücumcu) başlangıcı arasında en az bu kadar.
@export_range(0.0, 10.0, 0.1, "suffix:s") var party_gap: float = 1.5
## Kaç Hücumcu olursa olsun iki hücumun başlangıcı arasında en az bu kadar. Kimse üst üste sersemlemesin.
@export_range(0.0, 20.0, 0.1, "suffix:s") var charge_gap: float = 3.0

static var _tuning: ChargerTuning


static func get_tuning() -> ChargerTuning:
	if _tuning == null:
		_tuning = load(PATH) as ChargerTuning
	return _tuning
