class_name CombatDebugPanel
extends CanvasLayer
## Savaş test haritaları için debug paneli (issue #75).
##
## Herhangi bir haritaya scenes/debug/combat_debug_panel.tscn sürüklenip bırakılarak eklenir.
## Sadece debug build'de (editörden F5/F6) çalışır; export (release) build'de kendini siler.
## F2 paneli açar/kapar. F3 seçili düşmanı farenin gösterdiği yere doğurur.
## Q, W, E, R, A, S, Space, F1, Y, 1/2/3 tuşları oyunda kullanıldığı için panel onlara dokunmaz.
## Panel düğmeleri klavye odağı almaz (FOCUS_NONE), yoksa Space odaktaki düğmeye basardı.
##
## Haritadan beklediği (yoksa o özellik sessizce kapanır):
## - "players" grubunda bir kahraman (Player).
## - "Enemies" adında bir Node3D: doğan düşmanlar buraya eklenir (yoksa sahne köküne).
## - "TeleportPoints" adında bir düğüm: altındaki her Node3D bir ışınlanma düğmesi olur.
##   Düğme yazısı "label" meta verisinden, yoksa düğüm adından gelir.
## - HordeDirector: "Horde" sekmesi (issue #86), yoksa sekme hiç çıkmaz.
## - CombatTestMap: "Parti" sekmesi (issue #87), başka haritada çıkmaz.
## - "Decor" adında bir düğüm: "Dekoru gizle" onu gizler. Ayrıca "decor" grubundakiler
##   gizlenir, "decor_proxy" grubundakiler (dekorun yerini tutan sade kutular) görünür olur.
##
## Ağ notu: düşman doğurma, silme, dondurma, kahraman değiştirme, can, ölümsüzlük,
## bekleme süreleri, XP, seviye, hazır yapı yükleme, yere düşme ve ışınlanma oyunun doğrusunu değiştirir; bu yüzden sadece
## sunucuda çalışır (multiplayer.is_server()). Tek oyunculu modda bu bilgisayar
## istemcisi olmayan bir host olduğu için hepsi çalışır. Co-op istemcisinde bu
## düğmeler kapalıdır. Oyun hızı, dekor gizleme ve FPS yazısı sadece yereldir.

const ENEMY_SCENE: PackedScene = preload("res://scenes/enemies/enemy.tscn")
## EnemyArchetype.create'in tanıdığı tipler.
const ARCHETYPE_IDS: PackedStringArray = [
	"melee", "runner", "ranged", "golem", "spider", "stalker",
	"miniboss", "miniboss_witch", "miniboss_flame", "boss", "forest_boss", "sun_god_boss",
	"goblin", "goblin_archer",
]
const SPAWN_COUNTS: PackedInt32Array = [1, 5, 20, 50]
const TIME_SCALES: PackedFloat32Array = [0.25, 0.5, 1.0, 2.0]
const XP_MULTIPLIERS: PackedInt32Array = [1, 5, 20]
const LEVEL_TARGETS: PackedInt32Array = [1, 5, 10, 20]
## Toplu doğurmada düşmanlar arası yaklaşık mesafe (sarmal yerleşim).
const SPAWN_SPACING: float = 1.1
const STATS_INTERVAL: float = 0.25
const RAY_LENGTH: float = 1000.0
const BOSS_ID: String = "miniboss"
## Vaelor kahramandan bu kadar uzağa doğar.
const BOSS_SPAWN_DISTANCE: float = 7.0
## Vaelor (tek) bu hayatta kalma dalgasının çarpanlarıyla doğar.
const BOSS_TEST_WAVE: int = 5

## Listenin sonundaki buzlu elitin tipi. Savaş testi dalgalarında elit gelmez, buradan denenir (issue #160).
const FROST_ELITE_ID: String = "goblin_warrior"
## F2'deki zar denemesinin zorluğu.
const EFFECT_TEST_DC: int = 13

## Listedeki tipler: ARCHETYPE_IDS ve haritanın karakter kâğıtlı düşmanları (HordeDirector.minion_sheets).
var archetype_ids: PackedStringArray = ARCHETYPE_IDS.duplicate()

var _panel: PanelContainer
var _tabs: TabContainer
var _stats_label: Label
var _status_label: Label
var _archetype_option: OptionButton
var _spawn_count: int = 1
var _spawn_armed: bool = false
var _arm_button: Button
var _build_option: OptionButton
var _frozen: bool = false
var _immortal: bool = false
var _decor_hidden: bool = false
## Etkiler sekmesi: zar atılsın mı, bütün partiye mi işlesin.
var _effect_uses_save: bool = false
var _effect_hits_party: bool = false
var _stats_timer: float = 0.0
## Sadece sunucuda çalışan düğmeler (co-op istemcisinde kapatılır).
var _server_buttons: Array[BaseButton] = []


func _ready() -> void:
	if not OS.is_debug_build():
		# Export (release) build: panel hiç görünmez ve hiçbir şey yapmaz.
		set_process(false)
		set_process_input(false)
		queue_free()
		return
	layer = 50
	# Oyun durmuşken de çalışsın (PauseMenu).
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_panel.visible = false
	# Ertelenir: HordeDirector'u harita kendi _ready'sinde, panelden sonra ekler.
	_add_horde_tab.call_deferred()


func _exit_tree() -> void:
	# Oyun hızı küreseldir: harita kapanınca (veya ölünce yeniden yüklenince) normale dön.
	Engine.time_scale = 1.0
	if _spawn_armed:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


## Yerelde çalışır: F2 / F3 ve "tıklayınca doğur" modu.
## _input kullanılır ki kahramanın sağ/sol tık girdisinden önce yakalansın.
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		if key.physical_keycode == KEY_F2:
			_panel.visible = not _panel.visible
			if not _panel.visible:
				_set_spawn_armed(false)
			get_viewport().set_input_as_handled()
			return
		if key.physical_keycode == KEY_F3:
			_spawn_at_mouse(get_viewport().get_mouse_position())
			get_viewport().set_input_as_handled()
			return
		if _spawn_armed and key.physical_keycode == KEY_ESCAPE:
			_set_spawn_armed(false)
			get_viewport().set_input_as_handled()
			return

	if not _spawn_armed:
		return
	var mouse := event as InputEventMouseButton
	if mouse == null or not mouse.pressed:
		return
	if _panel.visible and _panel.get_global_rect().has_point(mouse.position):
		return  # Panelin üstüne tıklama normal düğme tıklamasıdır.
	if mouse.button_index == MOUSE_BUTTON_LEFT:
		_spawn_at_mouse(mouse.position)
		_set_spawn_armed(false)
		get_viewport().set_input_as_handled()
	elif mouse.button_index == MOUSE_BUTTON_RIGHT:
		_set_spawn_armed(false)
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _immortal and multiplayer.is_server():
		# Sunucuda çalışır: kısa süreli dokunulmazlığı sürekli yeniler.
		var player: Player = _get_player()
		if player != null:
			player.health.set_invulnerable(0.3)

	_stats_timer -= delta
	if _stats_timer > 0.0:
		return
	_stats_timer = STATS_INTERVAL
	_stats_label.text = "FPS: %d   Düşman: %d   Hız: %sx" % [
		Engine.get_frames_per_second(), _get_enemies().size(), str(Engine.time_scale)]
	var is_server: bool = multiplayer.is_server()
	for button: BaseButton in _server_buttons:
		button.disabled = not is_server


# --- Arayüz kurulumu ---

func _build_ui() -> void:
	_stats_label = Label.new()
	_stats_label.name = "Stats"
	_stats_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_stats_label.offset_left = -360.0
	_stats_label.offset_right = -12.0
	_stats_label.offset_top = 8.0
	_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_stats_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stats_label.add_theme_color_override(&"font_color", Color(1.0, 0.95, 0.6))
	_stats_label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_stats_label.add_theme_constant_override(&"outline_size", 6)
	add_child(_stats_label)

	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.position = Vector2(12.0, 12.0)
	_panel.custom_minimum_size = Vector2(320.0, 0.0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.07, 0.09, 0.92)
	style.border_color = Color(0.55, 0.42, 0.26)
	style.set_border_width_all(2)
	style.set_content_margin_all(10.0)
	_panel.add_theme_stylebox_override(&"panel", style)
	add_child(_panel)

	var root := VBoxContainer.new()
	root.add_theme_constant_override(&"separation", 4)
	_panel.add_child(root)

	var title := Label.new()
	title.text = "DEBUG PANELİ (F2)"
	title.add_theme_color_override(&"font_color", Color(1.0, 0.62, 0.18))
	root.add_child(title)

	var tabs := TabContainer.new()
	tabs.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
	tabs.get_tab_bar().focus_mode = Control.FOCUS_NONE
	root.add_child(tabs)
	_tabs = tabs
	_build_general_tab(_add_tab(tabs, "Genel"))
	_build_level_tab(_add_tab(tabs, "Seviye"))
	_build_downed_tab(_add_tab(tabs, "Düşme"))
	_build_effects_tab(_add_tab(tabs, "Etkiler"))
	_build_map_tab(_add_tab(tabs, "Harita"))
	# Kısa sekmeye geçince panel de kısalsın.
	tabs.tab_changed.connect(func(_tab: int) -> void: _panel.reset_size.call_deferred())

	_status_label = Label.new()
	_status_label.add_theme_color_override(&"font_color", Color(0.7, 0.72, 0.78))
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.custom_minimum_size = Vector2(300.0, 0.0)
	root.add_child(_status_label)


func _add_horde_tab() -> void:
	var director: HordeDirector = _get_horde_director()
	if director == null:
		return
	for id: String in director.minion_sheets:
		archetype_ids.append(id)
		_archetype_option.add_item(id)
	if archetype_ids.has(FROST_ELITE_ID):
		_archetype_option.add_item("Buzlu elit (Goblin Savaşçı)")
	var scroll := ScrollContainer.new()
	scroll.name = "Horde"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(scroll)
	var tab := HordeTab.new()
	tab.setup(self, director)
	scroll.add_child(tab)
	# current_scene değil: harita ana menüden açılınca current_scene MainMenu'dür.
	var map := director.get_parent() as CombatTestMap
	if map != null:
		var party := PartyTab.new()
		party.name = "Parti"
		party.setup(self, map)
		_tabs.add_child(party)
	# Sekme adları yan yana sığsın.
	_panel.custom_minimum_size.x = HordeTab.PANEL_WIDTH + (150.0 if map != null else 0.0)


func _get_horde_director() -> HordeDirector:
	return get_tree().get_first_node_in_group(HordeDirector.GROUP) as HordeDirector


func _add_tab(tabs: TabContainer, text: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = text
	box.add_theme_constant_override(&"separation", 4)
	tabs.add_child(box)
	return box


func _build_general_tab(box: VBoxContainer) -> void:
	# Düşman doğurma
	_add_header(box, "Düşman")
	_archetype_option = OptionButton.new()
	_archetype_option.focus_mode = Control.FOCUS_NONE
	for id: String in archetype_ids:
		_archetype_option.add_item(id)
	box.add_child(_archetype_option)

	var count_row := _add_row(box)
	var count_group := ButtonGroup.new()
	for count: int in SPAWN_COUNTS:
		var b: Button = _add_button(count_row, "x%d" % count, _on_count_selected.bind(count))
		b.toggle_mode = true
		b.button_group = count_group
		b.button_pressed = count == _spawn_count

	var spawn_row := _add_row(box)
	_arm_button = _add_button(spawn_row, "Tıkla, doğur", _on_arm_pressed, true)
	_arm_button.tooltip_text = "Sonraki sol tıkta doğurur. Sağ tık / Esc iptal. Kısayol: F3 (fare nerdeyse)."
	_add_button(spawn_row, "Hepsini sil", _clear_enemies, true)
	_add_button(spawn_row, "Dondur", _on_freeze_toggled, true, true)
	var boss_row := _add_row(box)
	_add_button(boss_row, "Vaelor (tek)", _spawn_boss_alone, true).tooltip_text = "Diğer düşmanları siler, yanına sadece Vaelor'u çağırır."
	_add_button(boss_row, "Çizgi dene", _test_telegraph.bind(Telegraph.Shape.LINE), true).tooltip_text = "Vaelor'dan sana doğru çizgi işareti. Dolunca içindekine vurur."
	_add_button(boss_row, "Daire dene", _test_telegraph.bind(Telegraph.Shape.CIRCLE), true).tooltip_text = "Vaelor'un çevresine daire işareti. Dolunca içindekine vurur."

	# Kahraman
	_add_header(box, "Kahraman")
	var hero_row := _add_row(box)
	for hero: ArpgHeroData in HeroCatalog.get_all_heroes():
		_add_button(hero_row, hero.display_name, _switch_hero.bind(hero.id), true)
	var hero_row2 := _add_row(box)
	var immortal: Button = _add_button(hero_row2, "Ölümsüz", _on_immortal_toggled, true, true)
	immortal.tooltip_text = "Gelen vuruşlar \"KAÇINDI!\" olarak görünür."
	_add_button(hero_row2, "Bekleme sıfırla", _reset_cooldowns, true).tooltip_text = "Yetenek bekleme sürelerini sıfırlar ve manayı doldurur."
	_add_button(hero_row2, "Can doldur", _heal_full, true)
	_add_button(box, "Statlar ve beceriler (C)", _toggle_character_sheet, true).tooltip_text = "Irk, geçmiş ve puan dağılımı burada değişir."


## Oyun hızı, ışınlanma ve görünüm.
func _build_map_tab(box: VBoxContainer) -> void:
	# Oyun hızı (yerel)
	_add_header(box, "Oyun hızı")
	var speed_row := _add_row(box)
	var speed_group := ButtonGroup.new()
	for s: float in TIME_SCALES:
		var b: Button = _add_button(speed_row, "%sx" % str(s), _set_time_scale.bind(s))
		b.toggle_mode = true
		b.button_group = speed_group
		b.button_pressed = is_equal_approx(s, 1.0)

	# Işınlanma
	var points: Node = _find_scene_node(&"TeleportPoints")
	if points != null and points.get_child_count() > 0:
		_add_header(box, "Işınlan")
		var grid := GridContainer.new()
		grid.columns = 2
		box.add_child(grid)
		for child: Node in points.get_children():
			var point := child as Node3D
			if point == null:
				continue
			var text: String = str(point.get_meta(&"label", point.name))
			var b: Button = _add_button(grid, text, _teleport_to.bind(point), true)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	# Görünüm (yerel)
	_add_header(box, "Görünüm")
	_add_button(box, "Dekoru gizle", _on_decor_toggled, false, true)


## Seviye, XP ve hazır yapı düğmeleri (issue #82).
func _build_level_tab(box: VBoxContainer) -> void:
	_add_header(box, "XP çarpanı")
	var xp_row := _add_row(box)
	var xp_group := ButtonGroup.new()
	for multiplier: int in XP_MULTIPLIERS:
		var b: Button = _add_button(xp_row, "%dx" % multiplier, _set_xp_multiplier.bind(multiplier), true)
		b.toggle_mode = true
		b.button_group = xp_group
		b.button_pressed = multiplier == 1

	_add_header(box, "Seviye")
	var level_row := _add_row(box)
	_add_button(level_row, "Seviye +1", _add_level, true)
	for target: int in LEVEL_TARGETS:
		_add_button(level_row, str(target), _set_level.bind(target), true).tooltip_text = "Doğrudan seviye %d yapar." % target
	var points_row := _add_row(box)
	_add_button(points_row, "Puanları sıfırla", _reset_points, true).tooltip_text = "Stat, seviye ve beceri puanlarını, feat'leri ve ağacı geri verir."
	_add_button(points_row, "Statlar (C)", _toggle_character_sheet, true)
	_add_button(points_row, "Feat'ler (V)", _toggle_feat_picker, true)
	_add_button(points_row, "Ağaç (T)", _toggle_skill_tree, true)

	_add_header(box, "Hazır yapı")
	_build_option = OptionButton.new()
	_build_option.focus_mode = Control.FOCUS_NONE
	for slot: int in range(1, BuildStorage.SLOT_COUNT + 1):
		_build_option.add_item(BuildStorage.describe(slot))
	box.add_child(_build_option)
	var build_row := _add_row(box)
	_add_button(build_row, "Yükle", _load_build, true)
	_add_button(build_row, "Kaydet", _save_build, true).tooltip_text = "Seçili kayıt yerinin üstüne yazar."


## Yere düşme testleri (issue #85).
func _build_downed_tab(box: VBoxContainer) -> void:
	_add_header(box, "Kendini düşür")
	var row := _add_row(box)
	_add_button(row, "0'a (Aciz)", _set_own_points.bind(0), true)
	_add_button(row, "-5'e", _set_own_points.bind(-5), true).tooltip_text = "Can çekişiyor. 1 puan = %d can." % StatRules.get_rules().health_per_downed_point
	_add_button(box, "Yara'ları sıfırla", _reset_wounds, true).tooltip_text = "İkinci Nefes hakkını da geri verir."

	_add_header(box, "İkinci Nefes")
	var mode_row := _add_row(box)
	var mode_group := ButtonGroup.new()
	var modes: PackedStringArray = ["Yalnızken", "Açık", "Kapalı"]
	for mode: int in modes.size():
		var b: Button = _add_button(mode_row, modes[mode], _set_second_wind_mode.bind(mode), true)
		b.toggle_mode = true
		b.button_group = mode_group
		b.button_pressed = mode == DownedState.second_wind_mode

	_add_header(box, "Hayatta kalma bonusu")
	_add_button(box, "+1 dakika", _add_survival_step, true)

	_add_header(box, "Ölüm ve görev")
	var death_row := _add_row(box)
	var death_group := ButtonGroup.new()
	for mode: int in GameRules.DEATH_MODE_NAMES.size():
		var b: Button = _add_button(death_row, GameRules.DEATH_MODE_NAMES[mode], _set_death_mode.bind(mode), true)
		b.toggle_mode = true
		b.button_group = death_group
		b.button_pressed = mode == GameRules.death_mode
	_add_button(box, "Görevi bitir", _finish_mission, true).tooltip_text = "Düşmanlar silinir, herkes başlangıca döner. Hardcore'da ölen yeni karakter seçer."


## Kahramana işleyen durum etkileri (issue #160).
func _build_effects_tab(box: VBoxContainer) -> void:
	_add_header(box, "Etki ver")
	var poison_row := _add_row(box)
	_add_button(poison_row, "Zehir", _apply_effect.bind(HeroStatusEffects.Kind.POISON, false), true)
	_add_button(poison_row, "Güçlü zehir", _apply_effect.bind(HeroStatusEffects.Kind.POISON, true), true)
	var other_row := _add_row(box)
	_add_button(other_row, "Sersemlet", _apply_effect.bind(HeroStatusEffects.Kind.STUN, false), true)
	_add_button(other_row, "Yavaşlat", _apply_effect.bind(HeroStatusEffects.Kind.SLOW, false), true)
	_add_button(other_row, "Korkut", _apply_effect.bind(HeroStatusEffects.Kind.FEAR, false), true)
	_add_button(box, "Etkileri sil", _clear_effects, true)

	_add_header(box, "Nasıl")
	var how_row := _add_row(box)
	_add_button(how_row, "Zar at (DC %d)" % EFFECT_TEST_DC, func(pressed: bool) -> void: _effect_uses_save = pressed, true, true).tooltip_text = "Açıkken Fort (korkuda Will) zarı atılır. Kapalıyken etki hep işler."
	_add_button(how_row, "Bütün partiye", func(pressed: bool) -> void: _effect_hits_party = pressed, true, true).tooltip_text = "Diğer oyunculara ve botlara da işler."


func _add_header(parent: Control, text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override(&"font_color", Color(0.85, 0.78, 0.62))
	parent.add_child(label)


func _add_row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	parent.add_child(row)
	return row


## toggle true ise düğme aç/kapa olur ve callback(pressed: bool) çağrılır,
## değilse her tıkta callback() çağrılır.
func _add_button(parent: Control, text: String, callback: Callable, server_only: bool = false, toggle: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	if toggle:
		b.toggle_mode = true
		b.toggled.connect(callback)
	else:
		b.pressed.connect(callback)
	parent.add_child(b)
	if server_only:
		_server_buttons.append(b)
	return b


func _show_status(text: String) -> void:
	if _status_label != null:
		_status_label.text = text


# --- Düşmanlar (sunucu) ---

func _on_count_selected(count: int) -> void:
	_spawn_count = count


func _on_arm_pressed() -> void:
	_set_spawn_armed(not _spawn_armed)


func _set_spawn_armed(value: bool) -> void:
	_spawn_armed = value
	Input.set_default_cursor_shape(Input.CURSOR_CROSS if value else Input.CURSOR_ARROW)
	if _arm_button != null:
		_arm_button.text = "İptal (sağ tık)" if value else "Tıkla, doğur"


## Yerelde fare noktasını bulur, doğurmayı sunucu yapar.
func _spawn_at_mouse(screen_position: Vector2) -> void:
	var point: Variant = _get_world_point(screen_position)
	if point == null:
		_show_status("Fare zemini göstermiyor.")
		return
	var index: int = maxi(_archetype_option.selected, 0)
	# Tiplerden sonraki tek satır buzlu elit.
	if index >= archetype_ids.size():
		spawn_enemies(FROST_ELITE_ID, _spawn_count, point as Vector3, "frost")
	else:
		spawn_enemies(archetype_ids[index], _spawn_count, point as Vector3)


## Sunucuda çalışır: verilen tipte count düşmanı center çevresine sarmal şeklinde doğurur.
## Her nokta navmesh üstündeki en yakın yere çekilir (duvarın içinde doğmasınlar).
## affix: boş değilse elit doğar (ör. "frost").
func spawn_enemies(archetype_id: String, count: int, center: Vector3, affix: String = "") -> void:
	if not multiplayer.is_server():
		_show_status("Düşman doğurmak sadece host'ta çalışır.")
		return
	var container: Node = _get_enemies_container()
	if container == null:
		return
	var nav_map: RID = get_viewport().world_3d.navigation_map
	var director: HordeDirector = _get_horde_director()
	for i: int in count:
		var radius: float = SPAWN_SPACING * sqrt(float(i))
		var angle: float = float(i) * 2.39996  # altın açı
		var pos: Vector3 = center + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		pos = HordeSpawner.get_ground_point(nav_map, pos)
		var enemy := ENEMY_SCENE.instantiate() as Enemy
		# Horde ayarları (seviye, çarpanlar) buradan doğanlara da uygulanır.
		enemy.configure_archetype(director.create_archetype(archetype_id) if director != null else EnemyArchetype.create(archetype_id, 1))
		enemy.net_archetype = "%s|1" % archetype_id  # Co-op istemcisi aynı türü kurar.
		if not affix.is_empty():
			enemy.is_elite = true
			enemy.elite_affix = affix
			enemy.net_archetype += "|" + affix
		# Konum add_child'dan önce verilir: düşman _ready'de kendi yerini hedef alır (HordeSpawner gibi).
		if container is Node3D:
			enemy.position = (container as Node3D).to_local(pos)
		container.add_child(enemy, true)
		if not (container is Node3D):
			enemy.global_position = pos
		if _frozen:
			_set_enemy_frozen(enemy, true)
	_show_status("%d x %s doğdu." % [count, archetype_id])


## Sunucuda çalışır: kuklalar hariç tüm düşmanları siler.
func _clear_enemies() -> void:
	if not multiplayer.is_server():
		return
	var director: HordeDirector = _get_horde_director()
	if director != null:
		director.clear_queue()
	var removed: int = 0
	for enemy: Enemy in _get_enemies():
		enemy.queue_free()
		removed += 1
	_show_status("%d düşman silindi." % removed)


## Sunucuda çalışır: sahada sadece Vaelor kalsın (issue #159).
func _spawn_boss_alone() -> void:
	var player: Player = _get_player()
	if player == null or not multiplayer.is_server():
		return
	if SurvivalRun.is_active_in(get_tree()):
		_show_status("Hayatta kalma denemesi sürerken tek başına çağrılmaz.")
		return
	var director: HordeDirector = _get_horde_director()
	if director != null:
		director.set_running(false)  # Otomatik dalga araya girmesin.
	_clear_enemies()
	spawn_enemies(BOSS_ID, 1, player.global_position + Vector3.FORWARD * BOSS_SPAWN_DISTANCE)
	if director == null:
		return
	# Dövüş bu dalgaya göre dengelendi, kahraman seviyesiyle büyümez (issue #159).
	var wave: SurvivalWave = (load(SurvivalCurve.PATH) as SurvivalCurve).get_wave(BOSS_TEST_WAVE, director.get_player_count())
	for enemy: Enemy in _get_enemies():
		enemy.set_meta(HordeDirector.SURVIVAL_META, wave)
	director.apply_settings()
	_show_status("Vaelor, hayatta kalmanın %d. dalgasındaki gücünde (%d kişi). Kahraman seviyesi 4 uygundur." % [BOSS_TEST_WAVE, director.get_player_count()])


## Sunucuda çalışır: Vaelor'un işaretini elle koyar. Ölçüler boss dosyasından (BossProfile) gelir.
func _test_telegraph(shape: Telegraph.Shape) -> void:
	var player: Player = _get_player()
	var director: HordeDirector = _get_horde_director()
	if player == null or director == null or not multiplayer.is_server():
		return
	for enemy: Enemy in _get_enemies():
		if not director.boss_profiles.has(enemy.archetype_id):
			continue
		var profile: BossProfile = director.boss_profiles[enemy.archetype_id]
		var is_line: bool = shape == Telegraph.Shape.LINE
		var size: Vector2 = Vector2(profile.charge_width, profile.charge_length) if is_line else Vector2.ONE * profile.ring_radius * 2.0
		enemy.add_telegraph(shape, enemy.global_position, player.global_position - enemy.global_position, size,
			profile.charge_fill_seconds if is_line else profile.ring_fill_seconds, profile.telegraph_health_fraction)
		_show_status("%s işareti kondu." % ("Çizgi" if is_line else "Daire"))
		return
	_show_status("Önce Vaelor'u çağır.")


func _on_freeze_toggled(pressed: bool) -> void:
	_frozen = pressed
	for enemy: Enemy in _get_enemies():
		_set_enemy_frozen(enemy, pressed)
	_show_status("Düşmanlar donduruldu." if pressed else "Düşmanlar çözüldü.")


## Sunucuda çalışır: dondurulan düşmanın işlemesi durur (yürümez, saldırmaz),
## ama vurulabilir ve ölebilir.
func _set_enemy_frozen(enemy: Enemy, frozen: bool) -> void:
	if not multiplayer.is_server():
		return
	enemy.process_mode = Node.PROCESS_MODE_DISABLED if frozen else Node.PROCESS_MODE_INHERIT
	if frozen:
		enemy.velocity = Vector3.ZERO


# --- Kahraman (sunucu) ---

## Sunucuda çalışır: kahramanı HeroCatalog'daki başka bir kahramanla değiştirir
## (1/2/3 tuşlarıyla aynı yol: Player.apply_hero).
func _switch_hero(hero_id: String) -> void:
	var player: Player = _get_player()
	if player == null or not multiplayer.is_server():
		return
	if _warn_if_hero_locked():
		return
	player.apply_hero(HeroCatalog.get_by_id(hero_id), true)
	_show_status("Kahraman: %s" % hero_id)


## Hayatta kalma denemesinde kahraman değişmez (1-5 tuşları gibi, issue #146). Kilitliyse söyler ve true döner.
func _warn_if_hero_locked() -> bool:
	var is_locked: bool = SurvivalRun.is_active_in(get_tree())
	if is_locked:
		_show_status("Deneme sürerken kahraman değişmez. Önce hayatta kalma modunu durdur.")
	return is_locked


func _on_immortal_toggled(pressed: bool) -> void:
	_immortal = pressed
	_show_status("Ölümsüzlük açık." if pressed else "Ölümsüzlük kapalı.")


## Sunucuda çalışır: yetenek bekleme sürelerini sıfırlar, manayı doldurur.
func _reset_cooldowns() -> void:
	var player: Player = _get_player()
	if player == null or player.abilities == null or not multiplayer.is_server():
		return
	var abilities: HeroAbilityController = player.abilities
	abilities.reset_cooldowns()
	abilities.cooldowns_changed.emit(abilities.cooldowns.duplicate(), abilities.max_cooldowns.duplicate())
	abilities.restore_mana(abilities.max_mana)
	_show_status("Bekleme süreleri sıfırlandı, mana doldu.")


## Sunucuda çalışır: kahramanı tam cana getirir (ölüyse çalışmaz).
func _heal_full() -> void:
	var player: Player = _get_player()
	if player == null or not multiplayer.is_server():
		return
	player.health.heal(player.health.max_health)
	_show_status("Can dolduruldu.")


# --- Durum etkileri (sunucu, issue #160) ---

## Etkileri açık kahramanlar: host'unki, istenirse bütün parti.
func _get_effect_targets() -> Array[HeroStatusEffects]:
	var result: Array[HeroStatusEffects] = []
	for node: Node in get_tree().get_nodes_in_group(HeroStatusEffects.GROUP):
		var effects := node as HeroStatusEffects
		if _effect_hits_party or effects.get_player() == _get_player():
			result.append(effects)
	if result.is_empty():
		_show_status("Durum etkileri bu haritada kapalı.")
	return result


func _apply_effect(kind: HeroStatusEffects.Kind, is_strong: bool) -> void:
	if not multiplayer.is_server():
		return
	for effects: HeroStatusEffects in _get_effect_targets():
		var hero: Player = effects.get_player()
		if not effects.can_receive():
			_show_status("%s şu an etki almıyor (ölümsüz, kaçınıyor, yerde ya da ölü)." % hero.arpg_hero_data.display_name)
			continue
		var has_hit: bool = HeroStatusEffects.try_apply(hero, kind, is_strong, EFFECT_TEST_DC if _effect_uses_save else 0, [])
		_show_status("%s, %s: %s" % [HeroStatusEffects.NAMES[kind], hero.arpg_hero_data.display_name, "%s (tutma ihtimali %%%d)" % [
			"işledi" if has_hit else "direndi", roundi((1.0 - effects.get_save_chance(kind, EFFECT_TEST_DC)) * 100.0)] if _effect_uses_save else "işledi"])


func _clear_effects() -> void:
	if not multiplayer.is_server():
		return
	for effects: HeroStatusEffects in _get_effect_targets():
		effects.clear()
	_show_status("Etkiler silindi.")


# --- Yere düşme (sunucu, issue #85) ---

## Yere düşme sistemi açık, yaşayan kahraman. Yoksa durumu yazar ve null döner.
func _get_downed_player() -> Player:
	var player: Player = _get_stat_player()
	if player != null and player.downed == null:
		_show_status("Yere düşme sistemi bu haritada kapalı.")
		return null
	return player


func _set_own_points(points: int) -> void:
	var player: Player = _get_downed_player()
	if player != null:
		player.health.set_health(points * StatRules.get_rules().health_per_downed_point)
		_show_status("Can %d puana indirildi." % points)


func _reset_wounds() -> void:
	var player: Player = _get_downed_player()
	if player != null:
		player.downed.reset_wounds()
		_show_status("Yara'lar ve İkinci Nefes sıfırlandı.")


func _set_second_wind_mode(mode: int) -> void:
	if multiplayer.is_server():
		DownedState.second_wind_mode = mode as DownedState.SecondWindMode


func _add_survival_step() -> void:
	var player: Player = _get_downed_player()
	if player != null:
		player.downed.add_survival_step()
		_show_status("Hayatta kalma: %d dakika." % player.downed.survival_steps)


func _set_death_mode(mode: int) -> void:
	if multiplayer.is_server():
		GameRules.death_mode = mode as GameRules.DeathMode
		_show_status("Ölüm kuralı: %s." % GameRules.DEATH_MODE_NAMES[mode])


func _finish_mission() -> void:
	var mission := get_tree().get_first_node_in_group(MissionState.GROUP) as MissionState
	if mission == null or not multiplayer.is_server():
		_show_status("Bu haritada görev sistemi yok.")
		return
	mission.finish_mission()
	_show_status("Görev bitti.")


# --- Seviye ve hazır yapı (sunucu, issue #82) ---

## Stat sistemi açık kahraman. Yoksa durumu yazar ve null döner.
func _get_stat_player() -> Player:
	var player: Player = _get_player()
	if player == null or not multiplayer.is_server():
		_show_status("Yaşayan kahraman yok.")
		return null
	if player.stat_block == null:
		_show_status("Stat sistemi bu haritada kapalı.")
		return null
	return player


func _set_xp_multiplier(multiplier: int) -> void:
	var player: Player = _get_player()
	if player == null or not multiplayer.is_server():
		return
	player.debug_xp_multiplier = float(multiplier)
	_show_status("XP çarpanı: %dx" % multiplier)


func _add_level() -> void:
	var player: Player = _get_stat_player()
	if player != null:
		_set_level(player.level + 1)


func _set_level(new_level: int) -> void:
	var player: Player = _get_stat_player()
	if player == null:
		return
	if player.set_level(new_level):
		_show_status("Seviye %d. Puanları C ve T ile dağıt." % player.level)
	else:
		_show_status("Kahraman ölüyken seviye değişmez.")


func _reset_points() -> void:
	var player: Player = _get_stat_player()
	if player == null:
		return
	player.stat_block.reset_points()
	player.refresh_stats()
	_show_status("Bütün puanlar, feat'ler ve ağaç geri verildi.")


func _save_build() -> void:
	var player: Player = _get_stat_player()
	if player == null:
		return
	var slot: int = _build_option.selected + 1
	var error: String = BuildStorage.save_build(slot, player.arpg_hero_data.id, player.stat_block)
	_build_option.set_item_text(_build_option.selected, BuildStorage.describe(slot))
	_show_status(error if not error.is_empty() else "Kaydedildi: %s" % ProjectSettings.globalize_path(BuildStorage.get_file_path(slot)))


func _load_build() -> void:
	var player: Player = _get_stat_player()
	if player == null:
		return
	var slot: int = _build_option.selected + 1
	var build: Dictionary = BuildStorage.load_build(slot)
	# Dosya oyun açıkken dışarıdan konmuş olabilir: adı yenile.
	_build_option.set_item_text(_build_option.selected, BuildStorage.describe(slot))
	if build.has("error"):
		_show_status(build["error"])
	elif build["hero"].id != player.arpg_hero_data.id and _warn_if_hero_locked():
		return
	elif player.apply_build(build["hero"], build["block"]):
		var block: StatBlock = build["block"]
		var dropped: PackedStringArray = block.dropped_feats.duplicate()
		if block.tree != null:
			dropped.append_array(block.tree.dropped_nodes)
		_show_status("Yüklendi: %s%s" % [BuildStorage.describe(slot),
			"\nAtlanan: %s" % ", ".join(dropped) if not dropped.is_empty() else ""])
	else:
		_show_status("Kahraman ölüyken yapı yüklenmez.")


## Yerelde çalışır: karakter ekranını açar/kapar (haritada yoksa söyler).
func _toggle_character_sheet() -> void:
	var sheet := get_tree().get_first_node_in_group(CharacterSheet.GROUP) as CharacterSheet
	if sheet == null:
		_show_status("Bu haritada karakter ekranı yok.")
		return
	sheet.toggle()


## Yerelde çalışır: feat ekranını açar/kapar (haritada yoksa söyler).
func _toggle_feat_picker() -> void:
	var picker := get_tree().get_first_node_in_group(FeatPicker.GROUP) as FeatPicker
	if picker == null:
		_show_status("Bu haritada feat ekranı yok.")
		return
	picker.toggle()


## Yerelde çalışır: yetenek ağacını açar/kapar (haritada yoksa söyler).
func _toggle_skill_tree() -> void:
	var screen := get_tree().get_first_node_in_group(SkillTreeScreen.GROUP) as SkillTreeScreen
	if screen == null:
		_show_status("Bu haritada yetenek ağacı yok.")
		return
	screen.toggle()


## Sunucuda çalışır: kahramanı işaretçinin yerine taşır.
func _teleport_to(point: Node3D) -> void:
	var player: Player = _get_player()
	if player == null or not is_instance_valid(point) or not multiplayer.is_server():
		return
	player.global_position = point.global_position
	player.sync_navigation_after_dash(point.global_position)
	# MobaCamera bir Node3D'dir (kamera onun çocuğu): sahnede ara, kahramana odaklat.
	var scene: Node = get_tree().current_scene
	if scene != null:
		for node: Node in scene.find_children("*", "Node3D", true, false):
			if node is MobaCamera:
				(node as MobaCamera).focus_hero()
				break
	_show_status("Işınlandı: %s" % str(point.get_meta(&"label", point.name)))


# --- Yerel ayarlar ---

func _set_time_scale(value: float) -> void:
	Engine.time_scale = value


## Yerelde çalışır: dekoru gizler, oyun geometrisi (collision, rampa, duvar) kalır.
func _on_decor_toggled(pressed: bool) -> void:
	_decor_hidden = pressed
	var decor := _find_scene_node(&"Decor") as Node3D
	if decor != null:
		decor.visible = not pressed
	for node: Node in get_tree().get_nodes_in_group(&"decor"):
		if node is Node3D:
			(node as Node3D).visible = not pressed
	for node: Node in get_tree().get_nodes_in_group(&"decor_proxy"):
		if node is Node3D:
			(node as Node3D).visible = pressed


# --- Yardımcılar ---

## Bu bilgisayarın kendi kahramanı ("players" grubunda, girdisi bizde olan).
func _get_player() -> Player:
	for node: Node in get_tree().get_nodes_in_group(&"players"):
		var player := node as Player
		if player != null and player.is_locally_controlled():
			return player
	return null


## Yaşayan düşmanlar (eğitim kuklaları sayılmaz).
func _get_enemies() -> Array[Enemy]:
	var result: Array[Enemy] = []
	for node: Node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy == null or enemy is TrainingDummy or enemy.is_queued_for_deletion() or enemy.health.is_dead():
			continue
		result.append(enemy)
	return result


func _get_enemies_container() -> Node:
	var container: Node = _find_scene_node(&"Enemies")
	if container != null:
		return container
	return get_tree().current_scene


func _find_scene_node(node_name: StringName) -> Node:
	var scene: Node = get_tree().current_scene
	if scene == null:
		return null
	if scene.name == node_name:
		return scene
	return scene.find_child(String(node_name), true, false)


## Ekran noktasının dünyadaki karşılığı: önce fizik ışını, yoksa y = 0 düzlemi. Bulamazsa null.
func _get_world_point(screen_position: Vector2) -> Variant:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return null
	var from: Vector3 = camera.project_ray_origin(screen_position)
	var dir: Vector3 = camera.project_ray_normal(screen_position)
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * RAY_LENGTH)
	var hit: Dictionary = camera.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		return hit["position"]
	return Plane(Vector3.UP, 0.0).intersects_ray(from, dir)
