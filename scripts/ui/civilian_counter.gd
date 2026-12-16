class_name CivilianCounter
extends CanvasLayer
## Ekranın üstünde sivil sayacı: "Kurtarılan X/Y · Ölen Z/10" ve görev sonucu (issue #71).
##
## Ağ notu: sadece görüntüdür. Sayıları CivilianManager verir (sunucunun hesabı).

@onready var _count_label: Label = $Panel/CountLabel
@onready var _result_label: Label = $ResultLabel


func _ready() -> void:
	_result_label.visible = false


## Her bilgisayarda çalışır: sayacı ve sonucu yazar. result: CivilianManager.Result.
func show_counts(rescued: int, total: int, dead: int, death_limit: int, result: int) -> void:
	_count_label.text = "Kurtarılan %d/%d · Ölen %d/%d" % [rescued, total, dead, death_limit]
	match result:
		CivilianManager.Result.FAILED:
			_result_label.text = "Görev başarısız"
			_result_label.add_theme_color_override("font_color", Color(0.95, 0.3, 0.25))
			_result_label.visible = true
		CivilianManager.Result.SUCCESS:
			_result_label.text = "Siviller güvende"
			_result_label.add_theme_color_override("font_color", Color(0.55, 0.95, 0.55))
			_result_label.visible = true
		_:
			_result_label.visible = false
