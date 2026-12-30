class_name HealerTuning
extends Resource
## İyileştirici'nin ayarları (issue #160). Sayılar scripts/enemies/behaviors/data/healer_tuning.tres
## dosyasındadır, Inspector'dan değişir. Can ve vuruş kâğıdındadır (MinionSheet).
##
## Ağ notu: sadece sunucu kullanır.

const PATH: String = "res://scripts/enemies/behaviors/data/healer_tuning.tres"

## İyileştirilenin azami canının bu kadarı, ışın bitince gelir.
@export_range(0.0, 1.0, 0.01) var heal_fraction: float = 0.15
## Goblin Şefi'nde iyileştirmenin çarpanı. Boss'lar hiç iyileştirilmez.
@export_range(0.0, 1.0, 0.05) var chief_multiplier: float = 0.5
@export_range(0.1, 10.0, 0.1, "suffix:s") var beam_seconds: float = 2.0
## Bir ışının başından sıradakinin başına kadar.
@export_range(1.0, 60.0, 0.5, "suffix:s") var interval: float = 6.0
@export_range(1.0, 30.0, 0.5, "suffix:m") var heal_range: float = 10.0
## Işın sürerken hedef bundan uzaklaşırsa ışın kopar.
@export_range(1.0, 40.0, 0.5, "suffix:m") var break_range: float = 14.0
## Canı bu oranın altındaki goblin iyileştirilir.
@export_range(0.0, 1.0, 0.05) var heal_below: float = 0.85

static var _tuning: HealerTuning


static func get_tuning() -> HealerTuning:
	if _tuning == null:
		_tuning = load(PATH) as HealerTuning
	return _tuning
