class_name HeroStatusTuning
extends Resource
## Kahramana işleyen durum etkilerinin ayarları (issue #160). Sayılar scripts/combat/data/hero_status_tuning.tres
## dosyasındadır, Inspector'dan değişir. Zarın zorluğu burada değil, etkiyi verenin karakter kâğıdındadır.
##
## Ağ notu: hesapta sadece sunucu kullanır.

const PATH: String = "res://scripts/combat/data/hero_status_tuning.tres"

@export_group("Zehir")
@export_range(0.5, 30.0, 0.5, "suffix:s") var poison_seconds: float = 6.0
## Saniyede azami canın bu oranı (0.03 = %3).
@export_range(0.0, 0.5, 0.005) var poison_per_second: float = 0.03
@export_range(0.0, 0.5, 0.005) var strong_poison_per_second: float = 0.05
## Zehir hasarı bu aralıkla işler.
@export_range(0.1, 3.0, 0.1, "suffix:s") var poison_interval: float = 1.0
## Zehirliyken yere düşen kahraman bu kat hızlı kanar.
@export_range(1.0, 1.5, 0.05) var poison_bleeding: float = 1.5
## İksir içince kalan zehrin silinen kısmı.
@export_range(0.0, 1.0, 0.05) var potion_cleanse: float = 0.5

@export_group("Sersemletme")
## Tek sersemletme bundan uzun süremez.
@export_range(0.1, 3.0, 0.1, "suffix:s") var stun_seconds: float = 1.0

@export_group("Yavaşlatma")
@export_range(0.5, 30.0, 0.5, "suffix:s") var slow_seconds: float = 3.0
## Yürüme hızından düşen oran (0.3 = %30).
@export_range(0.0, 0.9, 0.05) var slow_amount: float = 0.3

@export_group("Korku")
@export_range(0.5, 30.0, 0.5, "suffix:s") var fear_seconds: float = 3.0
## Verdiği hasardan düşen oran.
@export_range(0.0, 0.9, 0.05) var fear_damage_loss: float = 0.25

@export_group("Kurtarma")
## Güçlü etkide zar tutarsa süre bu oranda kalır. Basit etkide zar tutarsa hiç işlemez.
@export_range(0.0, 1.0, 0.05) var strong_saved_duration: float = 0.5

static var _tuning: HeroStatusTuning


static func get_tuning() -> HeroStatusTuning:
	if _tuning == null:
		_tuning = load(PATH) as HeroStatusTuning
	return _tuning
