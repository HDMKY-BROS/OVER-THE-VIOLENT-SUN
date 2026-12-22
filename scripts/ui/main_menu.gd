class_name MainMenu
extends Node
## Ana menü. Oyun açılınca ilk bu sahne yüklenir (project.godot > run/main_scene).
##
## Sahne katmanları (scenes/ui/main_menu.tscn):
##   BackgroundLayer: gökyüzü shader'ı, kahraman görseli, sol karartma, köz partikülleri
##   TacticalFrame:   ekran kenarındaki bronz çerçeve (bu dosyada _draw ile çizilir)
##   UILayer:         amblem, başlık, butonlar, sürüm yazısı, ayar/ses butonları
##
## Görselleri değiştirmek için kod gerekmez, Godot editöründe:
##   Kahraman görseli: HeroArtworkRect > Texture
##   Amblem / başlık:  EmblemRect / TitleLogo > Texture
##   Gökyüzü görseli:  SkyAndSunRect > Material > sky_texture ve use_sky_texture
## Bir görsel boş bırakılırsa menü yine çalışır: amblem kodla çizilir, başlık yazıyla
## gösterilir, kahraman görseli yoksa shader'daki parlayan güneş görünür.
##
## "Tek Oyunculu" seçilince harita seçimi (MapSelectPanel) açılır. Seçilen harita World
## düğümünün altına yüklenir ve menü gizlenir.
## Oyun içinde Esc'e basılınca harita kaldırılır ve menü geri gelir. Haritada durdurma menüsü
## (PauseMenu, şimdilik sadece combat_test_01) varsa Esc'i o yakalar.
## Menü sahnesi oyun boyunca kapanmadığı için Esc'i burada dinliyoruz. Böylece
## harita sahnelerine (ör. test_map.tscn) menü kodu eklemek gerekmiyor.
##
## Ağ notu: tek oyunculu mod, istemcisi olmayan bir host olarak başlar.
## Bunun için OfflineMultiplayerPeer kullanılır: ağ bağlantısı açmaz ama
## multiplayer.is_server() true döner, yani sunucu kodu (ör. oyuncu hareketi)
## bu bilgisayarda çalışır. Menünün geri kalanı sadece görüntüdür, her
## bilgisayarda yerelde çalışır.
##
## Co-op (karar kaydı 0005): HOST, ENet sunucusu açar (port COOP_PORT) ve Arena'yı
## yükler. KATIL, IP adresiyle host'a bağlanır; bağlanınca host, açık haritanın
## yolunu _client_load_map RPC'siyle gönderir ve istemci aynı sahneyi yükler.
## Harita düğümünün adı iki tarafta da GAME_NODE_NAME olur, böylece haritanın
## içindeki RPC yolları eşleşir. Host çıkarsa istemci menüye döner.

## Sefer haritası yüklenemezse açılacak yedek harita (varsayılan: Bölüm I Diablo ARPG hikâye haritası).
@export var single_player_scene: PackedScene
const CAMPAIGN_ACT1_PATH: String = "res://scenes/levels/campaign_act1.tscn"
const CAMPAIGN_ACT2_PATH: String = "res://scenes/levels/campaign_act2.tscn"
const CAMPAIGN_ACT3_PATH: String = "res://scenes/levels/campaign_act3.tscn"
## Co-op'ta açılan harita (karar kaydı 0005: co-op önce Arena'da).
const COOP_MAP_PATH: String = "res://scenes/levels/arena_map.tscn"
## Sadece debug build'de görünen düğmeyle açılır: yere düşme ve kaldırma iki oyuncuyla denensin (issue #85).
const COOP_TEST_MAP_PATH: String = "res://scenes/maps/combat_test_01.tscn"
const COOP_PORT: int = 7777
## Host hariç en fazla kaç oyuncu bağlanabilir (toplam 4 oyuncu).
const COOP_MAX_CLIENTS: int = 3
## Haritanın World altındaki adı. Co-op'ta iki tarafta da aynı olmalı (RPC yolları).
const GAME_NODE_NAME: String = "Game"

@export_group("Görünüm")
## Kahraman görselinin fareye tepki olarak en fazla kaç piksel kayacağı.
@export_range(0.0, 16.0, 0.5, "suffix:px") var parallax_strength: float = 9.0
## Parallax'ın fareyi takip hızı. Büyüdükçe daha çabuk tepki verir.
@export_range(1.0, 20.0, 0.5) var parallax_speed: float = 5.0
## Butonun üzerine gelince ya da seçilince sağa kayma miktarı.
@export_range(0.0, 20.0, 1.0, "suffix:px") var button_hover_slide: float = 6.0

# Renkler (tasarım: #14151B, #3D3A42, #FF9D2E, #E68A2E, #7A7880, #8C6B43)
const COLOR_BUTTON_BG := Color(0.078, 0.082, 0.106, 0.85)
const COLOR_BUTTON_BORDER := Color(0.239, 0.227, 0.259)
const COLOR_HIGHLIGHT_BG := Color(0.17, 0.10, 0.06, 0.92)
const COLOR_PRESSED_BG := Color(0.24, 0.14, 0.06, 0.95)
const COLOR_ACCENT := Color(1.0, 0.616, 0.18)
const COLOR_ACCENT_BORDER := Color(0.902, 0.541, 0.18)
const COLOR_TEXT := Color(0.925, 0.902, 0.863)
const COLOR_TEXT_HOVER := Color(1.0, 0.89, 0.74)
const COLOR_TEXT_DISABLED := Color(0.478, 0.471, 0.502)
const COLOR_FRAME := Color(0.549, 0.42, 0.263)
const COLOR_FRAME_ACCENT := Color(0.78, 0.58, 0.32)

## Pasif ("Yakında") butonların opaklığı.
const DISABLED_ALPHA: float = 0.55
## Çerçevenin ekran kenarından uzaklığı ve köşe pahı.
const FRAME_INSET: float = 24.0
const FRAME_CHAMFER: float = 18.0
const HOVER_TWEEN_TIME: float = 0.12
## Açılış animasyonu: her öğe ne kadar aşağıdan, ne kadar sürede ve kaç saniye arayla gelir.
const INTRO_RISE: float = 18.0
const INTRO_TIME: float = 0.45
const INTRO_STAGGER: float = 0.07

const SPEAKER_ICON: Texture2D = preload("res://assets/ui/icons/speaker.svg")
const SPEAKER_OFF_ICON: Texture2D = preload("res://assets/ui/icons/speaker_off.svg")
## "Jenerik" butonuyla açılan ekran (yazıları scripts/ui/credits_list.gd içinde).
const CREDITS_SCENE: PackedScene = preload("res://scenes/ui/credits.tscn")

@onready var _world: Node = $World
@onready var _menu_layer: CanvasLayer = $MenuLayer
@onready var _menu_root: Control = $MenuLayer/Menu
@onready var _hero_artwork: TextureRect = %HeroArtworkRect
@onready var _embers: GPUParticles2D = %EmberParticles
@onready var _frame: Control = %TacticalFrame
@onready var _ui_layer: Control = %UILayer
@onready var _emblem: TextureRect = %EmblemRect
@onready var _title_logo: TextureRect = %TitleLogo
@onready var _title_fallback: Label = %TitleFallback
@onready var _menu_buttons: VBoxContainer = %MenuButtons
@onready var _single_player_button: Button = %SinglePlayerButton
@onready var _host_button: Button = %HostButton
@onready var _join_button: Button = %JoinButton
@onready var _credits_button: Button = %CreditsButton
@onready var _quit_button: Button = %QuitButton
@onready var _left_block: Control = $MenuLayer/Menu/UILayer/LeftBlock
@onready var _version_label: Label = %VersionLabel
@onready var _utility_buttons: HBoxContainer = %UtilityButtons
@onready var _settings_button: Button = %SettingsButton
@onready var _sound_button: Button = %SoundButton

## Şu an açık olan harita ve aktif bölüm numarası. Menüdeyken null.
var _current_game: Node = null
var _current_act: int = 1
## Açık jenerik ekranı. Kapalıyken null.
var _credits_screen: CreditsScreen = null
## Açık KATIL paneli. Kapalıyken null.
var _join_panel: CoopJoinPanel = null
## Açık harita seçimi paneli. Kapalıyken null.
var _map_panel: MapSelectPanel = null
## Açık haritanın sahne yolu. Host, bağlanan istemciye bunu gönderir; restart_game da bunu yükler.
var _current_scene_path: String = ""
## Menünün altında çıkan uyarı (ör. "Host ile bağlantı koptu").
var _notice_label: Label
## Kahraman görselinin parallax'sız konumu (offset_left, offset_top, offset_right, offset_bottom).
var _hero_base_offsets: Vector4
var _parallax_offset: Vector2 = Vector2.ZERO
var _highlight_style: StyleBoxFlat
var _hover_tweens: Dictionary = {}
var _intro_tween: Tween
var _emblem_tween: Tween


func _ready() -> void:
	_ui_layer.theme = _build_theme()
	_setup_menu_buttons()
	_setup_utility_buttons()
	_setup_fallbacks()
	_setup_notice_label()
	_setup_network_signals()

	_hero_base_offsets = Vector4(_hero_artwork.offset_left, _hero_artwork.offset_top,
			_hero_artwork.offset_right, _hero_artwork.offset_bottom)

	_frame.draw.connect(_draw_tactical_frame)
	_frame.resized.connect(_frame.queue_redraw)
	_menu_root.resized.connect(_layout_embers)
	_layout_embers()

	# project.godot'ta sürüm yazılıysa onu göster, yoksa sahnedeki yazı kalır.
	var version: String = ProjectSettings.get_setting("application/config/version", "")
	if not version.is_empty():
		_version_label.text = "v" + version

	_show_menu()


## Esc (ui_cancel) sadece oyun açıkken çalışır ve menüye döndürür.
func _unhandled_input(event: InputEvent) -> void:
	if _current_game == null:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		return_to_menu()


## Fare parallax'ı: kahraman görseli fareye ters yönde birkaç piksel kayar.
func _process(delta: float) -> void:
	var view_size: Vector2 = _menu_root.size
	if view_size.x <= 0.0 or view_size.y <= 0.0:
		return

	var mouse: Vector2 = _menu_root.get_local_mouse_position()
	var normalized: Vector2 = (mouse / view_size - Vector2(0.5, 0.5)) * 2.0
	normalized = normalized.clamp(Vector2(-1.0, -1.0), Vector2(1.0, 1.0))
	var target: Vector2 = -normalized * parallax_strength
	# 1 - exp(-hız * delta): kare hızından bağımsız yumuşak geçiş.
	_parallax_offset = _parallax_offset.lerp(target, 1.0 - exp(-parallax_speed * delta))

	_hero_artwork.offset_left = _hero_base_offsets.x + _parallax_offset.x
	_hero_artwork.offset_right = _hero_base_offsets.z + _parallax_offset.x
	_hero_artwork.offset_top = _hero_base_offsets.y + _parallax_offset.y
	_hero_artwork.offset_bottom = _hero_base_offsets.w + _parallax_offset.y


# --- Buton sinyalleri ---

func _load_act_scene(act_number: int) -> PackedScene:
	var path: String = CAMPAIGN_ACT3_PATH if act_number == 3 else (CAMPAIGN_ACT2_PATH if act_number == 2 else CAMPAIGN_ACT1_PATH)
	var loaded: PackedScene = load(path) as PackedScene
	if loaded != null:
		return loaded
	return single_player_scene


## TEK OYUNCULU: harita seçimi açılır, menü butonları gizlenir.
func _on_single_player_pressed() -> void:
	if _map_panel != null:
		return
	_show_notice("")
	_map_panel = MapSelectPanel.new()
	_map_panel.map_selected.connect(_start_single_player)
	_map_panel.closed.connect(_on_map_panel_closed)
	_left_block.hide()
	_ui_layer.add_child(_map_panel)


## Harita seçiminden GERİ / Esc: menü butonları geri gelir.
func _on_map_panel_closed() -> void:
	_close_map_panel()
	_single_player_button.grab_focus()


func _close_map_panel() -> void:
	if _map_panel == null:
		return
	_ui_layer.remove_child(_map_panel)
	_map_panel.queue_free()
	_map_panel = null
	_left_block.show()


## Seçilen haritayı tek oyunculu açar.
func _start_single_player(scene_path: String) -> void:
	var target_scene: PackedScene = _load_act_scene(1) if scene_path == CAMPAIGN_ACT1_PATH else load(scene_path) as PackedScene
	if target_scene == null:
		push_error("MainMenu: açılacak harita sahnesi boş.")
		return

	# İstemcisi olmayan host: ağ açılmaz, multiplayer.is_server() true döner.
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	CampaignState.clear()
	_current_act = 1

	_close_map_panel()
	_start_game(target_scene)


## Haritayı World altına yükler ve menüyü gizler.
func _start_game(target_scene: PackedScene) -> void:
	_current_scene_path = target_scene.resource_path
	_current_game = target_scene.instantiate()
	_current_game.name = GAME_NODE_NAME
	_world.add_child(_current_game)
	_show_notice("")
	_hide_menu()


## Bölüm I <-> II <-> III arası kesintisiz geçiş yapar (kahraman durumu CampaignState üzerinden taşınır).
func transition_to_act(act_number: int) -> void:
	var target_scene: PackedScene = _load_act_scene(act_number)
	if target_scene == null:
		return
	AudioManager.stop_music()
	if _current_game != null:
		_world.remove_child(_current_game)
		_current_game.queue_free()
		_current_game = null
	_current_act = act_number
	if act_number == 1:
		CampaignState.clear()
	_current_scene_path = target_scene.resource_path
	_current_game = target_scene.instantiate()
	_current_game.name = GAME_NODE_NAME
	_world.add_child(_current_game)


func _on_quit_pressed() -> void:
	get_tree().quit()


## Jenerik: menü butonları gizlenir, yerlerine jenerik paneli açılır.
func _on_credits_pressed() -> void:
	if _credits_screen != null:
		return
	_credits_screen = CREDITS_SCENE.instantiate() as CreditsScreen
	_credits_screen.closed.connect(_on_credits_closed)
	_left_block.hide()
	_ui_layer.add_child(_credits_screen)


## Jenerikten GERİ / Esc: panel kaldırılır, menü butonları geri gelir.
func _on_credits_closed() -> void:
	if _credits_screen == null:
		return
	_ui_layer.remove_child(_credits_screen)
	_credits_screen.queue_free()
	_credits_screen = null
	_left_block.show()
	_credits_button.grab_focus()


## Ses butonu: tüm oyunun sesini (Master bus) kapatır / açar.
func _on_sound_pressed() -> void:
	var bus: int = AudioServer.get_bus_index("Master")
	AudioServer.set_bus_mute(bus, not AudioServer.is_bus_mute(bus))
	_update_sound_button()


# --- Co-op bağlantısı (karar kaydı 0005) ---

## HOST: ENet sunucusu açılır ve Arena yüklenir. Bu bilgisayar sunucudur.
func _on_host_pressed() -> void:
	_host_map(COOP_MAP_PATH)


func _host_map(map_path: String) -> void:
	var target_scene := load(map_path) as PackedScene
	if target_scene == null:
		push_error("MainMenu: co-op haritası yüklenemedi: " + map_path)
		return
	var peer := ENetMultiplayerPeer.new()
	var error: Error = peer.create_server(COOP_PORT, COOP_MAX_CLIENTS)
	if error != OK:
		_show_notice("Host açılamadı. %d portu başka bir program tarafından kullanılıyor olabilir." % COOP_PORT)
		return
	multiplayer.multiplayer_peer = peer
	CampaignState.clear()
	_current_act = 1
	_start_game(target_scene)


## KATIL: IP paneli açılır, menü butonları gizlenir.
func _on_join_pressed() -> void:
	if _join_panel != null:
		return
	_show_notice("")
	_join_panel = CoopJoinPanel.new()
	_join_panel.join_requested.connect(_on_join_requested)
	_join_panel.closed.connect(_on_join_closed)
	_left_block.hide()
	_ui_layer.add_child(_join_panel)


## Paneldeki BAĞLAN: istemci olarak host'a bağlanmayı dener.
## Sonuç connected_to_server ya da connection_failed sinyaliyle gelir.
func _on_join_requested(address: String) -> void:
	var peer := ENetMultiplayerPeer.new()
	var error: Error = peer.create_client(address, COOP_PORT)
	if error != OK:
		_join_panel.set_status("Bağlantı başlatılamadı. Adresi kontrol et.", true)
		return
	multiplayer.multiplayer_peer = peer
	_join_panel.set_busy(true)
	_join_panel.set_status("%s adresine bağlanılıyor..." % address)


## Paneldeki GERİ / Esc: süren bağlantı iptal edilir, menü butonları geri gelir.
func _on_join_closed() -> void:
	_close_network()
	_close_join_panel()
	_join_button.grab_focus()


func _close_join_panel() -> void:
	if _join_panel == null:
		return
	_ui_layer.remove_child(_join_panel)
	_join_panel.queue_free()
	_join_panel = null
	_left_block.show()


## Ağ bağlantısını kapatır, tek oyunculu duruma (istemcisi olmayan host) döner.
func _close_network() -> void:
	var peer: MultiplayerPeer = multiplayer.multiplayer_peer
	if peer != null and not peer is OfflineMultiplayerPeer:
		peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()


func _setup_network_signals() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


## Sunucuda: yeni oyuncuya açık haritayı söyler.
func _on_peer_connected(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	if _current_game == null or _current_scene_path.is_empty():
		return
	print("Co-op: oyuncu bağlandı (", peer_id, ")")
	_client_load_map.rpc_id(peer_id, _current_scene_path)


## Sunucuda: oyuncu ayrıldı. Kahramanının silinmesi oyuncu eşitleme işinde (0005, adım 3).
func _on_peer_disconnected(peer_id: int) -> void:
	if multiplayer.is_server():
		print("Co-op: oyuncu ayrıldı (", peer_id, ")")


## İstemcide: bağlantı kuruldu, host haritayı gönderecek.
func _on_connected_to_server() -> void:
	if _join_panel != null:
		_join_panel.set_status("Bağlandı. Harita bekleniyor...")


## İstemcide: host'a ulaşılamadı.
func _on_connection_failed() -> void:
	_close_network()
	if _join_panel != null:
		_join_panel.set_busy(false)
		_join_panel.set_status("Bağlanılamadı. IP doğru mu, host oyunu açtı mı?", true)


## İstemcide: host oyunu kapattı ya da bağlantı koptu. Menüye dönülür.
func _on_server_disconnected() -> void:
	# Sinyal ağ işlenirken gelir; bağlantıyı o iş bittikten sonra kapat.
	call_deferred("_after_server_disconnected")


func _after_server_disconnected() -> void:
	if _current_game != null:
		return_to_menu()
	else:
		_close_network()
	if _join_panel != null:
		_join_panel.set_busy(false)
		_join_panel.set_status("Host ile bağlantı koptu.", true)
	else:
		_show_notice("Host ile bağlantı koptu.")


## İstemcide çalışır, sadece sunucu (peer 1) çağırabilir: host'un açık haritasını yükler.
@rpc("authority", "call_remote", "reliable")
func _client_load_map(scene_path: String) -> void:
	if multiplayer.is_server():
		return
	if scene_path != COOP_MAP_PATH and scene_path != COOP_TEST_MAP_PATH:
		push_warning("MainMenu: host bilinmeyen bir harita istedi: " + scene_path)
		return
	var target_scene := load(scene_path) as PackedScene
	if target_scene == null or _current_game != null:
		return
	_close_join_panel()
	CampaignState.clear()
	_current_act = 1
	_start_game(target_scene)


# --- Menü göster / gizle ---

## Açık haritayı kaldırır ve menüyü geri getirir. PauseMenu da çağırır.
func return_to_menu() -> void:
	AudioManager.stop_music()
	if _current_game != null:
		_current_game.queue_free()
		_current_game = null

	_current_scene_path = ""
	_close_network()
	_show_menu()


## Açık haritayı silip baştan yükler. Oyuncu ölünce DeathScreen çağırır.
func restart_game() -> void:
	if _current_game == null:
		return
	# Bölüm değil açık harita yüklenir: büyük haritada ölen oyuncu sefere düşmesin.
	var target_scene := load(_current_scene_path) as PackedScene
	if target_scene == null:
		return
	if _current_act == 1:
		CampaignState.clear()
	# Önce ağaçtan çıkar ki eski ve yeni harita bir kare bile üst üste binmesin.
	_world.remove_child(_current_game)
	_current_game.queue_free()
	_current_game = target_scene.instantiate()
	_current_game.name = GAME_NODE_NAME
	_world.add_child(_current_game)


func _show_menu() -> void:
	_menu_layer.show()
	_embers.emitting = true
	set_process(true)
	# Klavyeyle de seçilebilsin (Enter / boşluk / ok tuşları).
	_single_player_button.grab_focus()
	_play_intro()


func _hide_menu() -> void:
	# Gizli bir buton odakta kalıp oyun içi tuşları yutmasın.
	get_viewport().gui_release_focus()
	_menu_layer.hide()
	_embers.emitting = false
	set_process(false)
	if _emblem_tween != null and _emblem_tween.is_valid():
		_emblem_tween.pause()


# --- Kurulum ---

func _setup_menu_buttons() -> void:
	if OS.is_debug_build():
		_add_test_host_button()
	_single_player_button.pressed.connect(_on_single_player_pressed)
	_host_button.pressed.connect(_on_host_pressed)
	_join_button.pressed.connect(_on_join_pressed)
	_credits_button.pressed.connect(_on_credits_pressed)
	_quit_button.pressed.connect(_on_quit_pressed)

	for button: Button in [_single_player_button, _host_button, _join_button, _credits_button, _quit_button]:
		if button.disabled:
			# "Yakında" butonları: soluk, klavyeyle seçilemez, hover efekti yok.
			button.modulate.a = DISABLED_ALPHA
			button.focus_mode = Control.FOCUS_NONE
			continue
		# Fareyle üstüne gelmek de seçmek sayılır; böylece aynı anda tek buton parlar.
		button.mouse_entered.connect(button.grab_focus)
		button.focus_entered.connect(_set_button_highlight.bind(button, true))
		button.focus_exited.connect(_set_button_highlight.bind(button, false))


## Sadece debug build: savaş test haritasını co-op açan küçük düğme, HOST'un altında.
func _add_test_host_button() -> void:
	var button := Button.new()
	button.name = "TestHostButton"
	button.text = "HOST (savaş testi)"
	button.add_theme_font_size_override(&"font_size", 14)
	button.pressed.connect(_host_map.bind(COOP_TEST_MAP_PATH))
	var host_slot: Node = _host_button.get_parent()
	host_slot.add_sibling(button)


## Ekranın üstünde ortada duran uyarı yazısı. Boşken görünmez.
func _setup_notice_label() -> void:
	_notice_label = Label.new()
	_notice_label.name = "NoticeLabel"
	_notice_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_notice_label.offset_left = -360.0
	_notice_label.offset_right = 360.0
	_notice_label.offset_top = 40.0
	_notice_label.offset_bottom = 72.0
	_notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice_label.add_theme_color_override("font_color", COLOR_ACCENT)
	_notice_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_notice_label.add_theme_constant_override("outline_size", 6)
	_notice_label.add_theme_font_size_override("font_size", 20)
	_notice_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_layer.add_child(_notice_label)


func _show_notice(text: String) -> void:
	_notice_label.text = text


func _setup_utility_buttons() -> void:
	_sound_button.pressed.connect(_on_sound_pressed)
	_update_sound_button()
	_settings_button.pressed.connect(func() -> void: SettingsMenu.open(get_tree()))


## Görseller boşsa yedek görünüm: amblem kodla çizilir, başlık yazıyla gösterilir.
func _setup_fallbacks() -> void:
	var has_title_image: bool = _title_logo.texture != null
	_title_logo.visible = has_title_image
	_title_fallback.visible = not has_title_image

	if _emblem.texture == null:
		_emblem.draw.connect(_draw_emblem_fallback)


func _update_sound_button() -> void:
	var muted: bool = AudioServer.is_bus_mute(AudioServer.get_bus_index("Master"))
	_sound_button.icon = SPEAKER_OFF_ICON if muted else SPEAKER_ICON
	_sound_button.tooltip_text = "Sesi aç" if muted else "Sesi kapat"


## Köz partikülleri ekranın altına yayılsın; pencere boyutu değişince yeniden ayarlanır.
func _layout_embers() -> void:
	var view_size: Vector2 = _menu_root.size
	_embers.position = Vector2(view_size.x * 0.5, view_size.y + 8.0)
	var particle_material := _embers.process_material as ParticleProcessMaterial
	if particle_material != null:
		particle_material.emission_box_extents = Vector3(view_size.x * 0.5, 4.0, 1.0)
	# Partiküller ekrandayken kesilmesin diye görünürlük alanı tüm ekranı kapsar.
	_embers.visibility_rect = Rect2(-view_size.x * 0.5 - 50.0, -view_size.y - 50.0,
			view_size.x + 100.0, view_size.y + 100.0)


# --- Stiller ---

func _build_theme() -> Theme:
	var theme := Theme.new()

	# Büyük menü butonları
	var normal: StyleBoxFlat = _make_button_style(COLOR_BUTTON_BG, COLOR_BUTTON_BORDER, 1, 8, 20.0)
	_highlight_style = _make_button_style(COLOR_HIGHLIGHT_BG, COLOR_ACCENT_BORDER, 4, 8, 20.0)
	_highlight_style.shadow_color = Color(COLOR_ACCENT, 0.22)
	_highlight_style.shadow_size = 10
	var pressed: StyleBoxFlat = _make_button_style(COLOR_PRESSED_BG, COLOR_ACCENT, 4, 8, 20.0)
	pressed.shadow_color = Color(COLOR_ACCENT, 0.3)
	pressed.shadow_size = 12

	theme.set_stylebox("normal", "Button", normal)
	theme.set_stylebox("hover", "Button", _highlight_style)
	theme.set_stylebox("pressed", "Button", pressed)
	theme.set_stylebox("disabled", "Button", normal)
	# Seçili butonun görünümünü _set_button_highlight veriyor, ayrı odak çerçevesi istemiyoruz.
	theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	theme.set_font_size("font_size", "Button", 20)
	theme.set_color("font_color", "Button", COLOR_TEXT)
	theme.set_color("font_hover_color", "Button", COLOR_TEXT_HOVER)
	theme.set_color("font_focus_color", "Button", COLOR_TEXT_HOVER)
	theme.set_color("font_pressed_color", "Button", Color.WHITE)
	theme.set_color("font_hover_pressed_color", "Button", Color.WHITE)
	theme.set_color("font_disabled_color", "Button", COLOR_TEXT_DISABLED)
	theme.set_color("icon_normal_color", "Button", COLOR_TEXT)
	theme.set_color("icon_hover_color", "Button", COLOR_ACCENT)
	theme.set_color("icon_focus_color", "Button", COLOR_ACCENT)
	theme.set_color("icon_pressed_color", "Button", COLOR_ACCENT)
	theme.set_color("icon_disabled_color", "Button", COLOR_TEXT_DISABLED)

	# Sağ alttaki kare ikon butonları (ayarlar, ses)
	theme.set_type_variation("UtilityButton", "Button")
	var utility_normal: StyleBoxFlat = _make_button_style(COLOR_BUTTON_BG, COLOR_BUTTON_BORDER, 1, 6, 8.0)
	var utility_hover: StyleBoxFlat = _make_button_style(COLOR_HIGHLIGHT_BG, COLOR_ACCENT_BORDER, 1, 6, 8.0)
	utility_hover.shadow_color = Color(COLOR_ACCENT, 0.2)
	utility_hover.shadow_size = 8
	var utility_pressed: StyleBoxFlat = _make_button_style(COLOR_PRESSED_BG, COLOR_ACCENT, 1, 6, 8.0)
	theme.set_stylebox("normal", "UtilityButton", utility_normal)
	theme.set_stylebox("hover", "UtilityButton", utility_hover)
	theme.set_stylebox("pressed", "UtilityButton", utility_pressed)
	theme.set_stylebox("disabled", "UtilityButton", utility_normal)
	theme.set_stylebox("focus", "UtilityButton", StyleBoxEmpty.new())

	return theme


## Pahlı köşeli buton kutusu. corner_detail = 1 yuvarlak köşe yerine düz pah çizer.
func _make_button_style(bg: Color, border: Color, left_border: int, chamfer: int, side_margin: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(1)
	style.border_width_left = left_border
	style.set_corner_radius_all(chamfer)
	style.corner_detail = 1
	style.anti_aliasing = true
	style.content_margin_left = side_margin
	style.content_margin_right = side_margin
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	return style


# --- Animasyonlar ---

## Seçili butonu parlatır ve sağa kaydırır; seçim kalkınca geri getirir.
func _set_button_highlight(button: Button, highlighted: bool) -> void:
	if highlighted:
		button.add_theme_stylebox_override("normal", _highlight_style)
	else:
		button.remove_theme_stylebox_override("normal")

	var old_tween: Tween = _hover_tweens.get(button)
	if old_tween != null and old_tween.is_valid():
		old_tween.kill()

	# Buton kendi "slot" düğümünün içinde durduğu için kaydırma kutu düzenini bozmaz.
	var target_x: float = button_hover_slide if highlighted else 0.0
	var tween: Tween = create_tween()
	tween.tween_property(button, "position:x", target_x, HOVER_TWEEN_TIME) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_hover_tweens[button] = tween


## Açılış: amblem, başlık, butonlar ve alt öğeler sırayla belirip hafifçe yukarı kayar.
func _play_intro() -> void:
	if _intro_tween != null and _intro_tween.is_valid():
		_intro_tween.kill()

	var items: Array[Control] = [_emblem, _title_logo if _title_logo.visible else _title_fallback]
	for slot: Node in _menu_buttons.get_children():
		items.append(slot as Control)
	items.append(_version_label)
	items.append(_utility_buttons)

	# Önce hepsini gizle ki yerleşim beklenirken bir kare görünüp kaybolmasınlar.
	for item: Control in items:
		item.modulate.a = 0.0

	# Kutular (VBoxContainer) yerleşimi bitirsin, sonra gerçek konumlardan oynat.
	await get_tree().process_frame
	if not _menu_layer.visible:
		return

	_intro_tween = create_tween().set_parallel(true)
	for i: int in items.size():
		var item: Control = items[i]
		var end_y: float = item.position.y
		item.position.y = end_y + INTRO_RISE
		var delay: float = i * INTRO_STAGGER
		_intro_tween.tween_property(item, "modulate:a", 1.0, INTRO_TIME).set_delay(delay)
		_intro_tween.tween_property(item, "position:y", end_y, INTRO_TIME).set_delay(delay) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	_start_emblem_breathing()


## Amblem yavaşça büyüyüp küçülür ve parlar (nefes alma).
func _start_emblem_breathing() -> void:
	if _emblem_tween != null and _emblem_tween.is_valid():
		_emblem_tween.play()
		return

	_emblem.pivot_offset = _emblem.size * 0.5
	_emblem_tween = create_tween().set_loops()
	_emblem_tween.tween_property(_emblem, "scale", Vector2.ONE * 1.035, 2.2) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_emblem_tween.parallel().tween_property(_emblem, "self_modulate", Color(1.18, 1.08, 0.95), 2.2) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_emblem_tween.tween_property(_emblem, "scale", Vector2.ONE, 2.2) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_emblem_tween.parallel().tween_property(_emblem, "self_modulate", Color.WHITE, 2.2) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


# --- Çizimler ---

## Ekran kenarından FRAME_INSET içeride, köşeleri pahlı ince bronz çerçeve.
func _draw_tactical_frame() -> void:
	var rect := Rect2(Vector2.ZERO, _frame.size).grow(-FRAME_INSET)
	if rect.size.x <= FRAME_CHAMFER * 2.0 or rect.size.y <= FRAME_CHAMFER * 2.0:
		return

	var a: Vector2 = rect.position
	var b: Vector2 = rect.end
	var c: float = FRAME_CHAMFER
	var outline := PackedVector2Array([
		Vector2(a.x + c, a.y), Vector2(b.x - c, a.y), Vector2(b.x, a.y + c),
		Vector2(b.x, b.y - c), Vector2(b.x - c, b.y), Vector2(a.x + c, b.y),
		Vector2(a.x, b.y - c), Vector2(a.x, a.y + c), Vector2(a.x + c, a.y),
	])
	_frame.draw_polyline(outline, COLOR_FRAME, 1.0, true)

	# Köşe vurguları: pahın üstünde parlak çizgi ve içeride ince bir köşebent.
	var corners: Array[Array] = [
		[a, Vector2(1.0, 1.0)],
		[Vector2(b.x, a.y), Vector2(-1.0, 1.0)],
		[b, Vector2(-1.0, -1.0)],
		[Vector2(a.x, b.y), Vector2(1.0, -1.0)],
	]
	for corner: Array in corners:
		var point: Vector2 = corner[0]
		var dir: Vector2 = corner[1]
		_frame.draw_line(point + Vector2(0.0, c * dir.y), point + Vector2(c * dir.x, 0.0),
				COLOR_FRAME_ACCENT, 2.0, true)
		var inner: Vector2 = point + dir * 6.0
		var bracket := PackedVector2Array([
			inner + Vector2(0.0, (c + 46.0) * dir.y),
			inner + Vector2(0.0, c * dir.y),
			inner + Vector2(c * dir.x, 0.0),
			inner + Vector2((c + 46.0) * dir.x, 0.0),
		])
		_frame.draw_polyline(bracket, Color(COLOR_FRAME, 0.55), 1.0, true)


## Amblem görseli yoksa: kapkara çekirdekli, ışınlı basit bir tutulma güneşi çizer.
func _draw_emblem_fallback() -> void:
	var center: Vector2 = _emblem.size * 0.5
	var radius: float = minf(_emblem.size.x, _emblem.size.y) * 0.24

	_emblem.draw_circle(center, radius * 1.9, Color(COLOR_ACCENT, 0.08))
	_emblem.draw_circle(center, radius * 1.45, Color(COLOR_ACCENT, 0.14))
	for i: int in 16:
		var dir: Vector2 = Vector2.from_angle(TAU * i / 16.0)
		var length: float = radius * (1.9 if i % 2 == 0 else 1.5)
		var side: Vector2 = dir.orthogonal() * radius * 0.16
		var ray := PackedVector2Array([
			center + dir * radius * 0.95 + side,
			center + dir * length,
			center + dir * radius * 0.95 - side,
		])
		_emblem.draw_colored_polygon(ray, COLOR_ACCENT)
	_emblem.draw_circle(center, radius, Color(0.02, 0.0, 0.0))
	_emblem.draw_arc(center, radius, 0.0, TAU, 64, Color(1.0, 0.8, 0.4), 3.0, true)
