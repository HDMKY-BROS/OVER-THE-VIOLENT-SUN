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
## Ölüm kuralları MissionState'te olan haritada (issue #85) auto_restart kapalıdır ve yazıyı
## show_message verir.

## Ölümü dinlenecek oyuncu.
@export var player: Player

## "Öldün" yazısı göründükten kaç saniye sonra oyun yeniden başlar.
@export_range(0.5, 10.0, 0.1, "suffix:s") var restart_delay: float = 2.0

## false: harita baştan başlamaz, ölen izler (MissionState).
var auto_restart: bool = true
var _detail_label: Label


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


## Ölüm yazısını değiştirir. Yazı üstte, karartma hafif olur ki ölen oyuncu savaşı izleyebilsin.
func show_message(title: String, detail: String) -> void:
	var title_label := $DeathLabel as Label
	if _detail_label == null:
		($Dim as ColorRect).color.a = 0.25
		title_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		title_label.offset_top = 90.0
		_detail_label = Label.new()
		_detail_label.set_anchors_preset(Control.PRESET_FULL_RECT)
		_detail_label.offset_top = 195.0
		_detail_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_detail_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_detail_label.add_theme_font_size_override(&"font_size", 20)
		_detail_label.add_theme_color_override(&"font_outline_color", Color.BLACK)
		_detail_label.add_theme_constant_override(&"outline_size", 6)
		add_child(_detail_label)
	title_label.text = title
	_detail_label.text = detail


func _on_player_died() -> void:
	visible = true
	if not auto_restart:
		return
	if not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		# Co-op: sunucu canlandıracak, harita baştan başlamaz.
		return
	# Bu ekran (harita kapanınca) silinirse bağlantı da kopar, zamanlayıcı boşa çalışır.
	# false: oyun durmuşken (PauseMenu) süre ilerlemez.
	get_tree().create_timer(restart_delay, false).timeout.connect(_restart_game)


func _on_player_revived() -> void:
	visible = false


func _restart_game() -> void:
	var menu := get_tree().current_scene as MainMenu
	if menu != null:
		menu.restart_game()
	else:
		get_tree().reload_current_scene()
