class_name ShieldbearerTuning
extends Resource
## Kalkanlı'nın ayarları (issue #160). Sayılar scripts/enemies/behaviors/data/shieldbearer_tuning.tres
## dosyasındadır, Inspector'dan değişir. Can ve vuruş kâğıdındadır (MinionSheet).
##
## Ağ notu: hesap sadece sunucuda; istemci sadece yerdeki yayın açısını okur.

const PATH: String = "res://scripts/enemies/behaviors/data/shieldbearer_tuning.tres"

@export_group("Kalkan")
## Önden gelen hasarın engellenen payı (0.7 = %70).
@export_range(0.0, 1.0, 0.05) var front_block: float = 0.7
## Kalkanın koruduğu ön yay.
@export_range(10.0, 360.0, 5.0, "suffix:°") var front_degrees: float = 120.0
## Alanın merkezi Kalkanlı'ya bu kadar yakınsa üstüne düşmüş sayılır, kalkan işlemez.
@export_range(0.0, 5.0, 0.05, "suffix:m") var overhead_radius: float = 0.75
## Donma ya da sersemletme bitince kalkan bu kadar sonra kalkar.
@export_range(0.0, 5.0, 0.1, "suffix:s") var control_open_seconds: float = 0.5

@export_group("Hareket ve vuruş")
## Dönme hızı. Düşük tutulur ki yakındaki kahraman ondan hızlı dolansın.
@export_range(5.0, 720.0, 5.0, "suffix:°/s") var turn_degrees: float = 45.0
## Vurmadan önce kalkanı açıp gerildiği süre. Bu sırada dönmez, yürümez, önden de tam hasar alır.
@export_range(0.0, 3.0, 0.05, "suffix:s") var windup_seconds: float = 0.6
## Hedef gerilirken menzilden çıktıysa yeniden denemeden önceki bekleme.
@export_range(0.0, 5.0, 0.1, "suffix:s") var whiff_seconds: float = 0.8

@export_group("Görüntü")
## "ENGELLENDİ" yazısı aynı Kalkanlı'da en fazla bu aralıkla çıkar.
@export_range(0.0, 10.0, 0.1, "suffix:s") var text_interval: float = 1.5
## Kıvılcım en fazla bu aralıkla çıkar.
@export_range(0.0, 5.0, 0.05, "suffix:s") var spark_interval: float = 0.25

static var _tuning: ShieldbearerTuning


static func get_tuning() -> ShieldbearerTuning:
	if _tuning == null:
		_tuning = load(PATH) as ShieldbearerTuning
	return _tuning
