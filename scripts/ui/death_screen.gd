class_name DeathScreen
extends CanvasLayer
## Oyuncu ölünce "Öldün" yazısını gösterir ve kısa süre sonra haritayı
## baştan başlatır.
##
## Harita ana menüden açıldıysa yeniden başlatmayı menü yapar
## (MainMenu.restart_game). Harita tek başına açıldıysa (F6) sahne
## yeniden yüklenir.
##
## Ağ notu: oyuncunun ölümü sunucuda belirlenir (Health.died); istemcide
## Player net_vitals ile öğrenir ve died yayar. Bu ekran sadece görüntüdür.
## Co-op'ta (ağ bağlantısı varken) harita baştan başlamaz: sunucu kahramanı
## birkaç saniye sonra canlandırır (ArenaMap), ekran Player.revived ile kapanır.

## Ölümü dinlenecek oyuncu.
@export var player: Player

## "Öldün" yazısı göründükten kaç saniye sonra oyun yeniden başlar.
@export_range(0.5, 10.0, 0.1, "suffix:s") var restart_delay: float = 2.0


func _ready() -> void:
	visible = false
	var first_player: Player = player
	player = null
	bind_player(first_player)


## Ölümü dinlenecek oyuncuyu değiştirir (co-op'ta istemci kendi kahramanına bağlar). null olabilir.
func bind_player(new_player: Player) -> void:
	if player != null:
		if player.died.is_connected(_on_player_died):
			player.died.disconnect(_on_player_died)
		if player.revived.is_connected(_on_player_revived):
			player.revived.disconnect(_on_player_revived)
	player = new_player
	visible = false
	if player != null:
		player.died.connect(_on_player_died)
		player.revived.connect(_on_player_revived)


func _on_player_died() -> void:
	visible = true
	if not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		# Co-op: sunucu canlandıracak, harita baştan başlamaz.
		return
	# Bu ekran (harita kapanınca) silinirse bağlantı da kopar, zamanlayıcı boşa çalışır.
	get_tree().create_timer(restart_delay).timeout.connect(_restart_game)


func _on_player_revived() -> void:
	visible = false


func _restart_game() -> void:
	var menu := get_tree().current_scene as MainMenu
	if menu != null:
		menu.restart_game()
	else:
		get_tree().reload_current_scene()
