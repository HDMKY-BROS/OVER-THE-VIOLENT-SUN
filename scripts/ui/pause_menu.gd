class_name PauseMenu
extends CanvasLayer
## Esc ile açılan durdurma menüsü (issue #144): Devam, Ayarlar, Ana menüye dön.
##
## Haritadan bağımsızdır: scenes/ui/pause_menu.tscn hangi haritaya eklenirse Esc orada bu menüyü
## açar. Ana menüden açılan bütün haritalar ekler (Sefer bölümleri, Arena, Büyük Harita, Savaş
## Testi). Eklenmeyen haritada (ör. test_map) Esc'i MainMenu yakalar ve ana menüye döner.
##
## Harita, menüyü ilk çocuğu yapmalıdır (move_child(menu, 0)). _unhandled_input sondan başa çalışır,
## böylece Esc'i önce açık ekranlar (V, T, C) ve yetenek hedefleme görür, en son menü.
##
## Ağ notu: oyunu sadece sunucu durdurur (multiplayer.is_server()) ve durumu, menüsü hazır olan
## istemcilere RPC ile bildirir. İstemcinin Esc'i sadece kendi menüsünü açar, oyun sürer. Tek oyunculu
## mod istemcisi olmayan bir host olduğu için aynı kodla durur.

const GROUP: StringName = &"pause_menu"
const MAIN_MENU_PATH: String = "res://scenes/ui/main_menu.tscn"
const COLOR_ACCENT := Color(1.0, 0.62, 0.18)
const COLOR_MUTED := Color(0.62, 0.63, 0.68)
## Menü açıkken de çalışan ekran tuşları. Diğer tuşlar oyuna geçmez.
const SCREEN_ACTIONS: Array[StringName] = [&"ui_cancel", &"character_sheet", &"feat_picker", &"skill_tree"]

var _menu_root: Control
var _title_label: Label
var _note_label: Label
var _main_buttons: VBoxContainer
var _confirm_box: VBoxContainer
var _confirm_note: Label
var _host_paused_label: Label
## Sunucuda: menüsü hazır olan istemciler.
var _ready_peers: Array[int] = []


## Bu bilgisayarda menü açık mı? (İstemcide oyun durmadan da açık olabilir.)
static func is_open(tree: SceneTree) -> bool:
	var menu := tree.get_first_node_in_group(GROUP) as PauseMenu
	return menu != null and menu._menu_root.visible


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(GROUP)
	# Bu gruptaki bir ekran görünürken kamera kaymaz (TopDownCamera._is_menu_open).
	add_to_group(&"menus")
	_build_ui()
	_refresh()
	if multiplayer.is_server():
		multiplayer.peer_disconnected.connect(func(peer_id: int) -> void: _ready_peers.erase(peer_id))
	else:
		_ask_state.call_deferred()


## Bütün çıkış yolları buradan geçer (ana menüye dönüş, bağlantının kopması, haritanın yeniden
## başlaması): durdurma haritayla birlikte biter, ana menü donuk kalmaz.
func _exit_tree() -> void:
	get_tree().paused = false


func open() -> void:
	_menu_root.show()
	_show_confirm(false)
	if multiplayer.is_server():
		_set_paused(true)
	_refresh()


## Devam. İstemcide sadece kendi menüsünü kapatır.
func close() -> void:
	_menu_root.hide()
	if multiplayer.is_server():
		_set_paused(false)
	_refresh()


## Yerelde çalışır: Esc açar, açıkken Esc = Devam.
func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	if _menu_root.visible:
		close()
	else:
		open()


## Yerelde çalışır: menü açıkken tuşlar oyuna geçmez (istemcide oyun sürüyor). Fareyi karartma tutar.
func _unhandled_key_input(event: InputEvent) -> void:
	if not _menu_root.visible:
		return
	for action: StringName in SCREEN_ACTIONS:
		if event.is_action(action):
			return
	get_viewport().set_input_as_handled()


# --- Durdurma (sunucu yetkili) ---

## Sunucuda çalışır.
func _set_paused(value: bool) -> void:
	if not multiplayer.is_server():
		return
	get_tree().paused = value
	for peer_id: int in _ready_peers:
		_client_set_paused.rpc_id(peer_id, value)


func _ask_state() -> void:
	_request_state.rpc_id(1)


## Sunucuda çalışır: istemcinin menüsü hazır. Oyun durmuşken bağlandıysa doğru durumu görsün.
@rpc("any_peer", "call_remote", "reliable")
func _request_state() -> void:
	if not multiplayer.is_server():
		return
	var peer_id: int = multiplayer.get_remote_sender_id()
	if not peer_id in _ready_peers:
		_ready_peers.append(peer_id)
	_client_set_paused.rpc_id(peer_id, get_tree().paused)


## İstemcide çalışır, sadece sunucu çağırabilir.
@rpc("authority", "call_remote", "reliable")
func _client_set_paused(value: bool) -> void:
	get_tree().paused = value
	_refresh()


# --- Düğmeler ---

func _on_exit_confirmed() -> void:
	var menu := get_tree().current_scene as MainMenu
	if menu != null:
		menu.return_to_menu()
	else:
		# Harita tek başına açılmış (F6).
		get_tree().change_scene_to_file(MAIN_MENU_PATH)


func _show_confirm(value: bool) -> void:
	_main_buttons.visible = not value
	_confirm_box.visible = value
	_confirm_note.visible = multiplayer.is_server() and not _ready_peers.is_empty()


func _refresh() -> void:
	var is_paused: bool = get_tree().paused
	var is_client: bool = not multiplayer.is_server()
	_title_label.text = "Oyun durdu" if is_paused else "Menü"
	_note_label.visible = is_client or not _ready_peers.is_empty()
	if not is_client:
		_note_label.text = "Oyun bütün oyuncularda durdu."
	else:
		_note_label.text = "Host oyunu durdurdu." if is_paused else "Oyun durmuyor."
	_host_paused_label.visible = is_client and is_paused
	# Kamera bu katmanın görünürlüğüne bakar, bu yüzden boşken gizlenir.
	visible = _menu_root.visible or _host_paused_label.visible


# --- Arayüz kurulumu ---

func _build_ui() -> void:
	_menu_root = Control.new()
	_menu_root.name = "Menu"
	_menu_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_root.hide()
	add_child(_menu_root)

	# Fare tıklamaları oyuna geçmesin. Hafif: durmuşken ekran görüntüsü alınabilsin.
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.35)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 320.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.07, 0.09, 0.97)
	style.border_color = Color(0.55, 0.42, 0.26)
	style.set_border_width_all(2)
	style.set_content_margin_all(18.0)
	panel.add_theme_stylebox_override(&"panel", style)
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 12)
	panel.add_child(box)
	_title_label = _add_label(box, 24, COLOR_ACCENT)
	_note_label = _add_label(box, 15, COLOR_MUTED)

	_main_buttons = _add_box(box)
	_add_button(_main_buttons, "Devam (Esc)", close)
	_add_button(_main_buttons, "Ayarlar", func() -> void: SettingsMenu.open(get_tree()))
	_add_button(_main_buttons, "Ana menüye dön", _show_confirm.bind(true))

	_confirm_box = _add_box(box)
	_add_label(_confirm_box, 18, Color.WHITE).text = "Emin misin?"
	_confirm_note = _add_label(_confirm_box, 15, COLOR_MUTED)
	_confirm_note.text = "Bağlı oyuncular da oyundan çıkar."
	_add_button(_confirm_box, "Evet, ana menüye dön", _on_exit_confirmed)
	_add_button(_confirm_box, "Vazgeç", _show_confirm.bind(false))

	_host_paused_label = Label.new()
	_host_paused_label.name = "HostPausedLabel"
	_host_paused_label.text = "Host oyunu durdurdu"
	_host_paused_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_host_paused_label.offset_top = 150.0
	_host_paused_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_host_paused_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host_paused_label.add_theme_font_size_override(&"font_size", 30)
	_host_paused_label.add_theme_color_override(&"font_color", COLOR_ACCENT)
	_host_paused_label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_host_paused_label.add_theme_constant_override(&"outline_size", 8)
	add_child(_host_paused_label)


func _add_box(parent: Control) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 10)
	parent.add_child(box)
	return box


func _add_label(parent: Control, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	parent.add_child(label)
	return label


## Odak almaz (FOCUS_NONE), yoksa Space odaktaki düğmeye basardı.
func _add_button(parent: Control, text: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = 40.0
	button.pressed.connect(callback)
	parent.add_child(button)
