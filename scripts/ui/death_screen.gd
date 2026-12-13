class_name DeathScreen
extends CanvasLayer
## Oyuncu ölünce "Öldün" yazısını gösterir ve kısa süre sonra haritayı
## baştan başlatır.
##
## Harita ana menüden açıldıysa yeniden başlatmayı menü yapar
## (MainMenu.restart_game). Harita tek başına açıldıysa (F6) sahne
## yeniden yüklenir.
##
## Ağ notu: oyuncunun ölümü sunucuda belirlenir (Health.died). Bu ekran
## sadece görüntüdür. Co-op gelince ölüm haberinin istemcilere iletilmesi
## ve yeniden başlatmayı sunucunun yönetmesi ayrı iş olarak eklenecek.

## Ölümü dinlenecek oyuncu.
@export var player: Player

## "Öldün" yazısı göründükten kaç saniye sonra oyun yeniden başlar.
@export_range(0.5, 10.0, 0.1, "suffix:s") var restart_delay: float = 2.0


func _ready() -> void:
	visible = false
	if player != null:
		player.died.connect(_on_player_died)


func _on_player_died() -> void:
	visible = true
	# Bu ekran (harita kapanınca) silinirse bağlantı da kopar, zamanlayıcı boşa çalışır.
	get_tree().create_timer(restart_delay).timeout.connect(_restart_game)


func _restart_game() -> void:
	var menu := get_tree().current_scene as MainMenu
	if menu != null:
		menu.restart_game()
	else:
		get_tree().reload_current_scene()
