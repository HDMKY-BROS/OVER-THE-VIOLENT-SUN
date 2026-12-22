class_name DiabloHud
extends CanvasLayer
## Kompakt ve ferah Diablo II / IV tarzı karanlık gotik arayüz:
## - Küçük animasyonlu cam Kan (Can) ve Safir (Mana) küreleri (84x84)
## - İnce alt yetenek çubuğu (F iksir + P/Q/W/E/R + tek satır stat/ekipman rozetleri + ince XP barı)
## - Sağ üstte dar görev takipçisi ve keşfedilen hikâye kitabe sayacı
## - Üstte ince Ara Boss / Bölüm Bossu can barı
## - Alt-ortada kompakt hikâye & NPC diyalog penceresi

signal hero_confirmed(hero_id: String)
signal chapter_hero_confirmed(act_number: int, hero_id: String)
signal next_act_requested()
signal story_intro_finished(accepted_quest: bool)
signal dialogue_choice_selected(choice_id: String)

const ORB_SHADER: Shader = preload("res://scenes/shaders/diablo_orb.gdshader")

const COLOR_BG := Color(0.050, 0.045, 0.062, 0.88)
const COLOR_CARD := Color(0.082, 0.075, 0.098, 0.95)
const COLOR_BORDER := Color(0.46, 0.34, 0.19)
const COLOR_GOLD := Color(0.95, 0.74, 0.28)
const COLOR_CRIMSON := Color(0.92, 0.22, 0.18)
const COLOR_TEXT := Color(0.92, 0.89, 0.83)
const COLOR_MUTED := Color(0.64, 0.61, 0.66)

var _player: Player
var _quest_manager: QuestManager
var _boss: Enemy

var _root: Control
var _hero_select_overlay: Control
var _story_intro_overlay: ColorRect
var _story_intro_chapter_label: Label
var _story_intro_heading_label: Label
var _story_intro_body_label: Label
var _story_intro_speaker_label: Label
var _story_intro_dots_label: Label
var _story_intro_next_btn: Button
var _story_intro_card: PanelContainer
var _story_slides: Array[Dictionary] = []
var _story_slide_index: int = 0
var _quest_panel: PanelContainer
var _victory_overlay: Control
var _victory_title_label: Label
var _victory_epilogue_label: Label
var _victory_stats_label: Label
var _victory_next_btn: Button
var _victory_replay_btn: Button
var _chapter_btns: Dictionary = {}
var _hero_select_title: Label
var _hero_select_sub: Label
var current_act: int = 1
var _selected_chapter: int = 1

# Kompakt Kan ve Mana Küreleri
var _hp_orb_mat: ShaderMaterial
var _hp_orb_label: Label
var _mana_orb_mat: ShaderMaterial
var _mana_orb_label: Label

# Kompakt Orta Gotik Çubuk
var _portrait_rect: TextureRect
var _level_label: Label
var _stats_label: Label
var _xp_bar: ProgressBar
var _potion_button: Button
var _potion_count_label: Label
var _evade_button: Button
var _evade_count_label: Label
var _inv_top_btn: Button
var _buff_pill_panel: PanelContainer
var _buff_pill_label: Label
var _massacre_panel: PanelContainer
var _massacre_label: Label
var _talent_points_label: Label
var _talent_buttons: Dictionary = {}
var _gear_labels: Dictionary = {}
var _skill_buttons: Array[Button] = []
var _skill_accent_bars: Array[ColorRect] = []
var _skill_cd_overlays: Array[ColorRect] = []
var _skill_cd_labels: Array[Label] = []
var _skill_mana_labels: Array[Label] = []
var _skill_name_labels: Array[Label] = []
## P yuvasındaki pasif yükü, ör. "3/5". Yükü olmayan kahramanda boş.
var _passive_label: Label
## Pasif tam dolu: P yuvası parlar.
var _passive_ready: bool = false
var _quick_hero_buttons: Dictionary = {}

# Kompakt Görev Takipçisi, Boss Barı, Diyalog ve Banner
var _quest_title_label: Label
var _quest_obj_label: Label
var _quest_prog_label: Label
var _quest_zone_label: Label

var _boss_panel: PanelContainer
var _boss_name_label: Label
var _boss_title_label: Label
var _boss_hp_bar: ProgressBar

var _dialogue_panel: PanelContainer
var _dialogue_speaker_label: Label
var _dialogue_text_label: Label
var _dialogue_close_btn: Button
var _dialogue_choices_row: HBoxContainer
var _dialogue_choice_a_btn: Button
var _dialogue_choice_b_btn: Button
var _choice_a_id: String = ""
var _choice_b_id: String = ""

var _banner_box: VBoxContainer
var _banner_title: Label
var _banner_sub: Label
var _banner_tween: Tween

# Mini-Harita, Envanter & Demirci/Tüccar Panelleri
var _minimap: DiabloMinimap
var _inventory_panel: PanelContainer
var _inv_stats_label: Label
var _inv_equipped_labels: Dictionary = {}
var _inv_slot_buttons: Array[Button] = []
var _inv_sell_all_btn: Button

var _shop_panel: PanelContainer
var _shop_gold_label: Label
var _shop_potion_btn: Button
var _shop_weapon_btn: Button
var _shop_armor_btn: Button
var _shop_gamble_btn: Button
var _shop_sell_btn: Button
var _shop_status_label: Label


func _ready() -> void:
	layer = 10
	_build_ui()


func _unhandled_input(event: InputEvent) -> void:
	if _story_intro_overlay != null and _story_intro_overlay.visible:
		if event.is_action_pressed("ui_accept") or event.is_action_pressed("center_on_hero"):
			get_viewport().set_input_as_handled()
			_on_story_intro_next_pressed()
			return
		if event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			skip_story_intro()
			return
		return
	if _player == null or _player.controls_locked:
		return
	if event.is_action_pressed("toggle_inventory"):
		get_viewport().set_input_as_handled()
		toggle_inventory()
		return
	if event.is_action_pressed("toggle_shop"):
		get_viewport().set_input_as_handled()
		toggle_shop()
		return
	if event.is_action_pressed("toggle_minimap"):
		get_viewport().set_input_as_handled()
		toggle_minimap()
		return
	if event.is_action_pressed("ui_cancel"):
		if _inventory_panel != null and _inventory_panel.visible:
			_inventory_panel.hide()
			get_viewport().set_input_as_handled()
			return
		if _shop_panel != null and _shop_panel.visible:
			_shop_panel.hide()
			get_viewport().set_input_as_handled()
			return
		if _dialogue_panel != null and _dialogue_panel.visible:
			_dialogue_panel.hide()
			get_viewport().set_input_as_handled()
			return


func bind(player: Player, quest_manager: QuestManager) -> void:
	_player = player
	_quest_manager = quest_manager

	if _player != null:
		_player.hero_changed.connect(_on_hero_changed)
		_player.targeting_skill_changed.connect(_on_targeting_changed)
		_player.progression_changed.connect(_on_progression_changed)
		_player.potions_changed.connect(_on_potions_changed)
		_player.equipment_changed.connect(_on_equipment_changed)
		_player.backpack_changed.connect(_on_backpack_changed)
		_player.upgrades_changed.connect(_on_upgrades_changed)
		_player.evade_changed.connect(_on_evade_changed)
		_player.shrine_buff_changed.connect(_on_shrine_buff_changed)
		_player.massacre_changed.connect(_on_massacre_changed)
		_player.talents_changed.connect(_on_talents_changed)
		_player.health.health_changed.connect(_on_health_changed)
		_player.health.shield_changed.connect(_on_shield_changed)
		if _player.abilities != null:
			_player.abilities.mana_changed.connect(_on_mana_changed)
			_player.abilities.cooldowns_changed.connect(_on_cooldowns_changed)
			_player.abilities.passive_stacks_changed.connect(_on_passive_stacks_changed)
			_player.abilities.emit_passive_stacks()

		if _player.arpg_hero_data != null:
			_on_hero_changed(_player.arpg_hero_data)
		_on_health_changed(_player.health.current_health, _player.health.max_health)
		_on_progression_changed(_player.level, _player.xp, _player.xp_to_next, _player.gold)
		_on_potions_changed(_player.potions, Player.MAX_POTIONS)
		_on_equipment_changed(_player.equipped_items)
		_on_backpack_changed(_player.backpack)
		_on_talents_changed(_player.skill_points, _player.talents)
		_on_evade_changed(_player.evade_charges, Player.MAX_EVADE_CHARGES, 0.0)
		if _minimap != null:
			_minimap.bind_player(_player, COLOR_GOLD)

	if _quest_manager != null:
		_quest_manager.quest_updated.connect(_on_quest_updated)
		_quest_manager.dialogue_requested.connect(_on_dialogue_requested)
		_quest_manager.choice_dialogue_requested.connect(show_choice_dialogue)
		_quest_manager.announcement_requested.connect(_on_announcement_requested)
		_quest_manager.campaign_completed.connect(_on_campaign_completed)


func configure_act(act_number: int, skip_hero_select: bool = false) -> void:
	current_act = act_number
	_selected_chapter = act_number
	_refresh_chapter_buttons()
	if skip_hero_select and _hero_select_overlay != null:
		_hero_select_overlay.hide()
	if _minimap != null and _player != null:
		var mm_col: Color = Color(0.38, 0.96, 0.72) if current_act == 2 else (Color(1.0, 0.42, 0.16) if current_act == 3 else COLOR_GOLD)
		_minimap.bind_player(_player, mm_col)
	if _victory_title_label != null:
		if current_act == 3:
			_victory_title_label.text = "SEFER TAMAMLANDI — KÜL DAĞI KURTULDU!"
			var ep: String = _build_trilogy_epilogue()
			_victory_epilogue_label.text = ep
			_victory_next_btn.text = "BÖLÜM I'DEN YENİDEN BAŞLA"
			_victory_replay_btn.text = "BÖLÜM III'Ü TEKRAR OYNA"
		elif current_act == 2:
			_victory_title_label.text = "BÖLÜM II TAMAMLANDI"
			_victory_epilogue_label.text = "Karanlık Orman'ın sisi aralandı, Gizemli Sisköy kurtarıldı, Sis Cadısı Vespera yenildi ve Orman Efendisi Sylvarok'un laneti kırıldı! Sunak ardında açılan lav-altın geçit seni Bölüm III: Kül Dağı'nın Zirvesi'ne çağırıyor!"
			_victory_next_btn.text = "BÖLÜM III: KÜL DAĞI'NA GEÇ →"
			_victory_replay_btn.text = "BÖLÜM II'Yİ TEKRAR OYNA"
		else:
			_victory_title_label.text = "BÖLÜM I TAMAMLANDI"
			_victory_epilogue_label.text = "İzci Lyra kurtarıldı, Hain Şövalye Vaelor devrildi ve Kül Lordu Malakor yenildi! Sunak ardında açılan zümrüt geçit seni Karanlık Orman'daki gizemli Sisköy'e çağırıyor — kahramanın ve eşyalarınla yolculuğa devam et!"
			_victory_next_btn.text = "BÖLÜM II: KARANLIK ORMAN'A GEÇ →"
			_victory_replay_btn.text = "BÖLÜM I'İ TEKRAR OYNA"


func toggle_inventory() -> void:
	if _inventory_panel == null:
		return
	_inventory_panel.visible = not _inventory_panel.visible
	if _inventory_panel.visible:
		_refresh_inventory_panel()


func toggle_shop() -> void:
	if _shop_panel == null:
		return
	_shop_panel.visible = not _shop_panel.visible
	if _shop_panel.visible:
		_refresh_shop_panel()


func open_shop(greeting: String = "") -> void:
	if _shop_panel == null:
		return
	_shop_panel.visible = true
	if not greeting.is_empty() and _shop_status_label != null:
		_shop_status_label.text = greeting
	_refresh_shop_panel()


func toggle_minimap() -> void:
	if _minimap != null:
		_minimap.visible = not _minimap.visible


## İki seçenekli RPG hikâye kararı penceresi açar; oyuncu karar verince dialogue_choice_selected yayılır.
func show_choice_dialogue(
	speaker: String,
	speaker_title: String,
	text: String,
	accent: Color,
	choice_a_id: String,
	choice_a_label: String,
	choice_b_id: String,
	choice_b_label: String
) -> void:
	_choice_a_id = choice_a_id
	_choice_b_id = choice_b_id
	_dialogue_speaker_label.text = "%s — %s" % [speaker, speaker_title]
	_dialogue_speaker_label.add_theme_color_override("font_color", accent)
	_dialogue_text_label.text = text
	_dialogue_choice_a_btn.text = choice_a_label
	_dialogue_choice_b_btn.text = choice_b_label
	_dialogue_choices_row.visible = true
	_dialogue_close_btn.visible = false
	_dialogue_panel.offset_top = -248.0
	_dialogue_panel.visible = true


func _on_dialogue_choice_pressed(is_first: bool) -> void:
	var picked: String = _choice_a_id if is_first else _choice_b_id
	_dialogue_choices_row.visible = false
	_dialogue_close_btn.visible = true
	_dialogue_panel.offset_top = -205.0
	_dialogue_panel.visible = false
	AudioManager.play_sfx("victory_sting", -5.0)
	if not picked.is_empty():
		dialogue_choice_selected.emit(picked)


## Bölüm açılışında 3 sahnelik atmosferik hikâye geçişini ve başlangıç görev brifingini açar.
func show_story_intro(act_number: int) -> void:
	if _story_intro_overlay == null:
		story_intro_finished.emit(true)
		return
	_story_slides = _get_story_slides_for_act(act_number)
	_story_slide_index = 0
	var chap_title: String = "BÖLÜM I — GÜNEŞİN KÜLLERİ"
	var accent: Color = COLOR_GOLD
	if act_number == 2:
		chap_title = "BÖLÜM II — KARANLIK ORMAN & GİZEMLİ SİSKÖY"
		accent = Color(0.42, 0.96, 0.72)
	elif act_number == 3:
		chap_title = "BÖLÜM III — KÜL DAĞI'NIN ZİRVESİ"
		accent = Color(1.0, 0.56, 0.16)

	_story_intro_chapter_label.text = chap_title
	_story_intro_chapter_label.add_theme_color_override("font_color", accent)
	_story_intro_card.add_theme_stylebox_override("panel", _make_panel_style(Color(0.055, 0.048, 0.068, 0.96), accent, 2, 10, 26.0, 20.0))

	_story_intro_overlay.visible = true
	_story_intro_overlay.modulate.a = 0.0
	_render_story_slide()
	var tw: Tween = create_tween()
	tw.tween_property(_story_intro_overlay, "modulate:a", 1.0, 0.35)


## Hikâye girişini hızlıca atlar (başlangıç görevini otomatik kabul ederek oyuna geçirir).
func skip_story_intro() -> void:
	if _story_intro_overlay == null or not _story_intro_overlay.visible:
		return
	_finish_story_intro(true)


func pulse_quest_tracker() -> void:
	if _quest_panel == null:
		return
	var tw: Tween = create_tween()
	tw.tween_property(_quest_panel, "modulate", Color(1.35, 1.25, 0.95, 1.0), 0.25)
	tw.tween_property(_quest_panel, "modulate", Color.WHITE, 0.55)


func bind_boss(boss_enemy: Enemy, boss_name: String, boss_title: String) -> void:
	# Eski boss bağlantısı varsa kopar (ör. Ara Boss Vaelor -> Bölüm Bossu Malakor geçişinde)
	if _boss != null and is_instance_valid(_boss):
		if _boss.health.health_changed.is_connected(_on_boss_health_changed):
			_boss.health.health_changed.disconnect(_on_boss_health_changed)
		if _boss.health.died.is_connected(_on_boss_died):
			_boss.health.died.disconnect(_on_boss_died)

	_boss = boss_enemy
	_boss_name_label.text = boss_name
	_boss_title_label.text = boss_title
	_boss_panel.visible = true
	if _boss != null:
		_boss_hp_bar.max_value = _boss.health.max_health
		_boss_hp_bar.value = _boss.health.current_health
		_boss.health.health_changed.connect(_on_boss_health_changed)
		_boss.health.died.connect(_on_boss_died)


# ==============================================================================
# KOMPAKT UI KURULUMU
# ==============================================================================

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_build_quick_hero_bar()
	_build_boss_bar()
	_build_quest_tracker()
	_build_banner()
	_build_dialogue_box()
	_build_diablo_bottom_bar()
	_build_minimap()
	_build_inventory_panel()
	_build_shop_panel()
	_build_hero_select_overlay()
	_build_story_intro_overlay()
	_build_victory_overlay()


func _build_quick_hero_bar() -> void:
	# Sol üst: ince tek satır [1] [2] [3] + [I:Çanta] [B:Demirci] [M:Harita] [?]
	var hbox := HBoxContainer.new()
	hbox.set_anchors_preset(Control.PRESET_TOP_LEFT)
	hbox.offset_left = 10.0
	hbox.offset_top = 8.0
	hbox.offset_right = 465.0
	hbox.offset_bottom = 32.0
	hbox.add_theme_constant_override("separation", 4)
	_root.add_child(hbox)

	var heroes: Array[ArpgHeroData] = HeroCatalog.get_all_heroes()
	for i: int in heroes.size():
		var h: ArpgHeroData = heroes[i]
		var btn := Button.new()
		btn.text = "%d:%s" % [i + 1, h.display_name]
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(68.0, 22.0)
		btn.add_theme_font_size_override("font_size", 11)
		btn.add_theme_stylebox_override("normal", _make_panel_style(COLOR_BG, COLOR_BORDER, 1, 3, 5.0, 2.0))
		btn.add_theme_stylebox_override("hover", _make_panel_style(COLOR_CARD, h.accent_color, 1, 3, 5.0, 2.0))
		btn.add_theme_color_override("font_color", COLOR_TEXT)
		btn.pressed.connect(_on_quick_hero_pressed.bind(h.id))
		hbox.add_child(btn)
		_quick_hero_buttons[h.id] = btn

	_inv_top_btn = Button.new()
	_inv_top_btn.text = "I:Çanta"
	_inv_top_btn.focus_mode = Control.FOCUS_NONE
	_inv_top_btn.custom_minimum_size = Vector2(62.0, 22.0)
	_inv_top_btn.add_theme_font_size_override("font_size", 11)
	_inv_top_btn.add_theme_stylebox_override("normal", _make_panel_style(COLOR_BG, COLOR_BORDER, 1, 3, 5.0, 2.0))
	_inv_top_btn.add_theme_stylebox_override("hover", _make_panel_style(COLOR_CARD, COLOR_GOLD, 1, 3, 5.0, 2.0))
	_inv_top_btn.add_theme_color_override("font_color", COLOR_GOLD)
	_inv_top_btn.pressed.connect(toggle_inventory)
	hbox.add_child(_inv_top_btn)

	var shop_btn := Button.new()
	shop_btn.text = "B:Demirci"
	shop_btn.focus_mode = Control.FOCUS_NONE
	shop_btn.custom_minimum_size = Vector2(68.0, 22.0)
	shop_btn.add_theme_font_size_override("font_size", 11)
	shop_btn.add_theme_stylebox_override("normal", _make_panel_style(COLOR_BG, COLOR_BORDER, 1, 3, 5.0, 2.0))
	shop_btn.add_theme_stylebox_override("hover", _make_panel_style(COLOR_CARD, Color(1.0, 0.58, 0.24), 1, 3, 5.0, 2.0))
	shop_btn.add_theme_color_override("font_color", Color(1.0, 0.68, 0.34))
	shop_btn.pressed.connect(toggle_shop)
	hbox.add_child(shop_btn)

	var map_btn := Button.new()
	map_btn.text = "M"
	map_btn.tooltip_text = "Mini Haritayı Aç/Kapa (M)"
	map_btn.focus_mode = Control.FOCUS_NONE
	map_btn.custom_minimum_size = Vector2(24.0, 22.0)
	map_btn.add_theme_font_size_override("font_size", 11)
	map_btn.add_theme_stylebox_override("normal", _make_panel_style(COLOR_BG, COLOR_BORDER, 1, 3, 4.0, 2.0))
	map_btn.add_theme_color_override("font_color", Color(0.55, 0.90, 1.0))
	map_btn.pressed.connect(toggle_minimap)
	hbox.add_child(map_btn)

	var help_btn := Button.new()
	help_btn.text = "?"
	help_btn.focus_mode = Control.FOCUS_NONE
	help_btn.custom_minimum_size = Vector2(24.0, 22.0)
	help_btn.add_theme_font_size_override("font_size", 11)
	help_btn.add_theme_stylebox_override("normal", _make_panel_style(COLOR_BG, COLOR_BORDER, 1, 3, 4.0, 2.0))
	help_btn.add_theme_color_override("font_color", COLOR_GOLD)
	help_btn.tooltip_text = "Kontroller:\n• Sol/Sağ Tık: Yürü, Saldır, Etkileş, Varil Kır (Sol Basılı: Akıcı Yürü)\n• Shift: Kaçınma Taklası (i-frame + Varil Kırar!)  |  F: Can İksiri\n• Q / W / E / R: Yetenekler (2x tuş: hızlı kullan)\n• I: Envanter & Yetenek Puanı  |  B: Demirci  |  M: Mini Harita\n• S: Dur  |  A + Sol Tık: Attack-Move  |  1/2/3: Kahraman Değiştir"
	hbox.add_child(help_btn)


func _build_boss_bar() -> void:
	_boss_panel = PanelContainer.new()
	_boss_panel.visible = false
	_boss_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_boss_panel.offset_left = -200.0
	_boss_panel.offset_top = 10.0
	_boss_panel.offset_right = 200.0
	_boss_panel.offset_bottom = 52.0
	_boss_panel.add_theme_stylebox_override("panel", _make_panel_style(COLOR_BG, COLOR_CRIMSON, 1, 5, 10.0, 4.0))
	_root.add_child(_boss_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	_boss_panel.add_child(vb)

	var top := HBoxContainer.new()
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_theme_constant_override("separation", 8)
	vb.add_child(top)

	_boss_name_label = _make_label("KÜL LORDU MALAKOR", 13, COLOR_GOLD)
	top.add_child(_boss_name_label)
	_boss_title_label = _make_label("Şiddetli Güneşin Ejderi", 10, Color(1.0, 0.55, 0.45))
	top.add_child(_boss_title_label)

	_boss_hp_bar = _make_bar(Color(0.84, 0.12, 0.12), Color(0.10, 0.04, 0.05), 11.0)
	vb.add_child(_boss_hp_bar)


func _build_quest_tracker() -> void:
	_quest_panel = PanelContainer.new()
	_quest_panel.name = "QuestTracker"
	_quest_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_quest_panel.offset_left = -245.0
	_quest_panel.offset_top = 8.0
	_quest_panel.offset_right = -10.0
	_quest_panel.offset_bottom = 106.0
	_quest_panel.add_theme_stylebox_override("panel", _make_panel_style(COLOR_BG, COLOR_BORDER, 1, 5, 8.0, 5.0))
	_root.add_child(_quest_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	_quest_panel.add_child(vb)

	_quest_title_label = _make_label("GÖREV I: KAYIP İZCİ", 11, COLOR_GOLD)
	vb.add_child(_quest_title_label)

	_quest_obj_label = _make_label("Kaelen ile konuş veya kuzeye ilerle.", 10, COLOR_TEXT)
	_quest_obj_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_quest_obj_label)

	_quest_prog_label = _make_label("Kaelen'e tıkla [!]", 11, Color(1.0, 0.62, 0.24))
	vb.add_child(_quest_prog_label)

	_quest_zone_label = _make_label("Küllenmiş Kamp", 9, COLOR_MUTED)
	vb.add_child(_quest_zone_label)


func _build_banner() -> void:
	_banner_box = VBoxContainer.new()
	_banner_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner_box.offset_left = -320.0
	_banner_box.offset_top = 64.0
	_banner_box.offset_right = 320.0
	_banner_box.offset_bottom = 126.0
	_banner_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_banner_box.modulate.a = 0.0
	_banner_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_banner_box)

	_banner_title = _make_label("", 24, COLOR_GOLD)
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_title.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.04, 0.96))
	_banner_title.add_theme_constant_override("outline_size", 7)
	_banner_box.add_child(_banner_title)

	_banner_sub = _make_label("", 13, COLOR_TEXT)
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_sub.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.04, 0.96))
	_banner_sub.add_theme_constant_override("outline_size", 5)
	_banner_box.add_child(_banner_sub)


func _build_dialogue_box() -> void:
	_dialogue_panel = PanelContainer.new()
	_dialogue_panel.visible = false
	_dialogue_panel.add_to_group(TopDownCamera.EDGE_PAN_BLOCKERS)
	_dialogue_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_dialogue_panel.offset_left = -280.0
	_dialogue_panel.offset_top = -205.0
	_dialogue_panel.offset_right = 280.0
	_dialogue_panel.offset_bottom = -104.0
	_dialogue_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.055, 0.046, 0.070, 0.95), COLOR_GOLD, 1, 6, 10.0, 6.0))
	_root.add_child(_dialogue_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	_dialogue_panel.add_child(vb)

	var top := HBoxContainer.new()
	vb.add_child(top)

	_dialogue_speaker_label = _make_label("Yaşlı Gözcü Kaelen", 12, COLOR_GOLD)
	_dialogue_speaker_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_dialogue_speaker_label)

	_dialogue_close_btn = Button.new()
	_dialogue_close_btn.text = "Devam ✕"
	_dialogue_close_btn.focus_mode = Control.FOCUS_NONE
	_dialogue_close_btn.add_theme_font_size_override("font_size", 10)
	_dialogue_close_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.18, 0.11, 0.07), COLOR_GOLD, 1, 3, 6.0, 2.0))
	_dialogue_close_btn.add_theme_color_override("font_color", Color.WHITE)
	_dialogue_close_btn.pressed.connect(_dialogue_panel.hide)
	top.add_child(_dialogue_close_btn)

	_dialogue_text_label = _make_label("", 11, COLOR_TEXT)
	_dialogue_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_dialogue_text_label)

	_dialogue_choices_row = HBoxContainer.new()
	_dialogue_choices_row.visible = false
	_dialogue_choices_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_dialogue_choices_row.add_theme_constant_override("separation", 10)
	vb.add_child(_dialogue_choices_row)

	_dialogue_choice_a_btn = Button.new()
	_dialogue_choice_a_btn.focus_mode = Control.FOCUS_NONE
	_dialogue_choice_a_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dialogue_choice_a_btn.custom_minimum_size = Vector2(240.0, 32.0)
	_dialogue_choice_a_btn.add_theme_font_size_override("font_size", 10)
	_dialogue_choice_a_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.08, 0.24, 0.20, 0.96), Color(0.42, 0.96, 0.76), 1, 5, 8.0, 4.0))
	_dialogue_choice_a_btn.add_theme_stylebox_override("hover", _make_panel_style(Color(0.14, 0.36, 0.30, 0.98), Color.WHITE, 2, 5, 8.0, 4.0))
	_dialogue_choice_a_btn.add_theme_color_override("font_color", Color.WHITE)
	_dialogue_choice_a_btn.pressed.connect(_on_dialogue_choice_pressed.bind(true))
	_dialogue_choices_row.add_child(_dialogue_choice_a_btn)

	_dialogue_choice_b_btn = Button.new()
	_dialogue_choice_b_btn.focus_mode = Control.FOCUS_NONE
	_dialogue_choice_b_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dialogue_choice_b_btn.custom_minimum_size = Vector2(240.0, 32.0)
	_dialogue_choice_b_btn.add_theme_font_size_override("font_size", 10)
	_dialogue_choice_b_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.28, 0.08, 0.12, 0.96), Color(1.0, 0.40, 0.32), 1, 5, 8.0, 4.0))
	_dialogue_choice_b_btn.add_theme_stylebox_override("hover", _make_panel_style(Color(0.40, 0.12, 0.16, 0.98), Color.WHITE, 2, 5, 8.0, 4.0))
	_dialogue_choice_b_btn.add_theme_color_override("font_color", Color.WHITE)
	_dialogue_choice_b_btn.pressed.connect(_on_dialogue_choice_pressed.bind(false))
	_dialogue_choices_row.add_child(_dialogue_choice_b_btn)


func _build_diablo_bottom_bar() -> void:
	# Kompakt alt düzen (~610x86px — ekranın %90+'ı tamamen oyun dünyasına kalır!)
	var dock := HBoxContainer.new()
	dock.name = "BottomDock"
	dock.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	dock.offset_left = -315.0
	dock.offset_top = -94.0
	dock.offset_right = 315.0
	dock.offset_bottom = -6.0
	dock.alignment = BoxContainer.ALIGNMENT_CENTER
	dock.add_theme_constant_override("separation", 6)
	dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dock)

	# --- 1. KOMPAKT KAN KÜRESİ (84x84) ---
	var hp_orb_wrap := Control.new()
	hp_orb_wrap.custom_minimum_size = Vector2(84.0, 84.0)
	dock.add_child(hp_orb_wrap)

	var hp_orb := ColorRect.new()
	hp_orb.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hp_orb_mat = ShaderMaterial.new()
	_hp_orb_mat.shader = ORB_SHADER
	_hp_orb_mat.set_shader_parameter("liquid_dark", Color(0.28, 0.015, 0.03))
	_hp_orb_mat.set_shader_parameter("liquid_bright", Color(0.92, 0.12, 0.10))
	_hp_orb_mat.set_shader_parameter("foam_color", Color(1.0, 0.52, 0.36))
	_hp_orb_mat.set_shader_parameter("fill_ratio", 1.0)
	hp_orb.material = _hp_orb_mat
	hp_orb_wrap.add_child(hp_orb)

	_hp_orb_label = _make_label("500\n/500", 10, Color.WHITE)
	_hp_orb_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hp_orb_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hp_orb_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hp_orb_label.add_theme_color_override("font_outline_color", Color(0.02, 0.01, 0.02, 0.95))
	_hp_orb_label.add_theme_constant_override("outline_size", 4)
	hp_orb_wrap.add_child(_hp_orb_label)

	# --- 2. KOMPAKT ORTA YETENEK & EKİPMAN ÇUBUĞU (442x80) ---
	var center_panel := PanelContainer.new()
	center_panel.custom_minimum_size = Vector2(442.0, 80.0)
	center_panel.size_flags_vertical = Control.SIZE_SHRINK_END
	center_panel.add_theme_stylebox_override("panel", _make_panel_style(COLOR_BG, COLOR_BORDER, 1, 6, 7.0, 4.0))
	dock.add_child(center_panel)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 4)
	center_panel.add_child(cv)

	# Tek kompakt üst bilgi satırı: Küçük portre + Seviye/Stat + [S] [Z] [T] Ekipman rozetleri
	var meta_row := HBoxContainer.new()
	meta_row.add_theme_constant_override("separation", 6)
	cv.add_child(meta_row)

	var p_frame := PanelContainer.new()
	p_frame.custom_minimum_size = Vector2(22.0, 22.0)
	var ps := _make_panel_style(Color(0.04, 0.04, 0.06), COLOR_GOLD, 1, 3, 1.0, 1.0)
	p_frame.add_theme_stylebox_override("panel", ps)
	meta_row.add_child(p_frame)

	_portrait_rect = TextureRect.new()
	_portrait_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	p_frame.add_child(_portrait_rect)

	_level_label = _make_label("Sv.1 Veyra", 11, COLOR_GOLD)
	meta_row.add_child(_level_label)

	_stats_label = _make_label("Hsr:36 Zrh:10 Altın:0", 10, COLOR_MUTED)
	_stats_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meta_row.add_child(_stats_label)

	for slot_enum: int in [LootItem.SlotType.WEAPON, LootItem.SlotType.ARMOR, LootItem.SlotType.RELIC]:
		var code: String = "[S]" if slot_enum == LootItem.SlotType.WEAPON else ("[Z]" if slot_enum == LootItem.SlotType.ARMOR else "[T]")
		var gl := _make_label(code, 10, COLOR_MUTED)
		gl.mouse_filter = Control.MOUSE_FILTER_STOP
		meta_row.add_child(gl)
		_gear_labels[slot_enum] = gl

	# Tek kompakt yetenek satırı: [F İksir 42x42] + [Shift Kaçınma 42x42] + 5x [P/Q/W/E/R 64x42]
	var action_row := HBoxContainer.new()
	action_row.alignment = BoxContainer.ALIGNMENT_CENTER
	action_row.add_theme_constant_override("separation", 4)
	cv.add_child(action_row)

	_potion_button = Button.new()
	_potion_button.custom_minimum_size = Vector2(44.0, 42.0)
	_potion_button.focus_mode = Control.FOCUS_NONE
	_potion_button.tooltip_text = "Kan İksiri (F): %45 can yeniler."
	_potion_button.add_theme_stylebox_override("normal", _make_panel_style(Color(0.24, 0.05, 0.06, 0.96), COLOR_CRIMSON, 1, 4, 2.0, 2.0))
	_potion_button.add_theme_stylebox_override("hover", _make_panel_style(Color(0.35, 0.08, 0.09, 0.98), Color(1.0, 0.45, 0.4), 1, 4, 2.0, 2.0))
	_potion_button.pressed.connect(_on_potion_pressed)
	action_row.add_child(_potion_button)

	var pot_key := _make_label("F", 9, Color(1.0, 0.55, 0.50))
	pot_key.position = Vector2(3.0, 2.0)
	pot_key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_potion_button.add_child(pot_key)

	_potion_count_label = _make_label("3/5", 10, Color.WHITE)
	_potion_count_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_potion_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_potion_count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_potion_count_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_potion_button.add_child(_potion_count_label)

	_evade_button = Button.new()
	_evade_button.custom_minimum_size = Vector2(44.0, 42.0)
	_evade_button.focus_mode = Control.FOCUS_NONE
	_evade_button.tooltip_text = "Kaçınma Taklası (Shift): İmleç yönüne dokunulmaz takla atar ve varilleri parçalar."
	_evade_button.add_theme_stylebox_override("normal", _make_panel_style(Color(0.08, 0.16, 0.24, 0.96), Color(0.45, 0.85, 1.0), 1, 4, 2.0, 2.0))
	_evade_button.add_theme_stylebox_override("hover", _make_panel_style(Color(0.14, 0.26, 0.36, 0.98), Color.WHITE, 1, 4, 2.0, 2.0))
	_evade_button.pressed.connect(_on_evade_pressed)
	action_row.add_child(_evade_button)

	var ev_key := _make_label("Shft", 8, Color(0.55, 0.92, 1.0))
	ev_key.position = Vector2(3.0, 2.0)
	ev_key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_evade_button.add_child(ev_key)

	_evade_count_label = _make_label("2/2", 10, Color.WHITE)
	_evade_count_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_evade_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_evade_count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_evade_count_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_evade_button.add_child(_evade_count_label)

	var keys: Array[String] = ["P", "Q", "W", "E", "R"]
	for i: int in 5:
		var slot := Button.new()
		slot.custom_minimum_size = Vector2(64.0, 42.0)
		slot.focus_mode = Control.FOCUS_NONE
		slot.add_theme_stylebox_override("normal", _make_panel_style(COLOR_CARD, COLOR_BORDER, 1, 4, 2.0, 2.0))
		slot.add_theme_stylebox_override("hover", _make_panel_style(Color(0.18, 0.12, 0.09, 0.98), COLOR_GOLD, 1, 4, 2.0, 2.0))
		if i > 0:
			slot.pressed.connect(_on_skill_button_pressed.bind(i))
		action_row.add_child(slot)
		_skill_buttons.append(slot)

		var strip := ColorRect.new()
		strip.set_anchors_preset(Control.PRESET_TOP_WIDE)
		strip.offset_left = 2.0
		strip.offset_top = 1.0
		strip.offset_right = -2.0
		strip.offset_bottom = 3.0
		strip.color = COLOR_GOLD
		strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(strip)
		_skill_accent_bars.append(strip)

		var key_lbl := _make_label(keys[i], 10, COLOR_GOLD)
		key_lbl.position = Vector2(4.0, 3.0)
		key_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(key_lbl)

		var mana_lbl := _make_label("", 9, Color(0.55, 0.85, 1.0))
		mana_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		mana_lbl.offset_left = -28.0
		mana_lbl.offset_top = 3.0
		mana_lbl.offset_right = -4.0
		mana_lbl.offset_bottom = 15.0
		mana_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		mana_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(mana_lbl)
		_skill_mana_labels.append(mana_lbl)

		var name_lbl := _make_label("", 9, COLOR_TEXT)
		name_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		name_lbl.offset_left = 2.0
		name_lbl.offset_top = -23.0
		name_lbl.offset_right = -2.0
		name_lbl.offset_bottom = -2.0
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_lbl.clip_text = true
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(name_lbl)
		_skill_name_labels.append(name_lbl)

		var cd_ov := ColorRect.new()
		cd_ov.set_anchors_preset(Control.PRESET_FULL_RECT)
		cd_ov.color = Color(0.02, 0.02, 0.04, 0.74)
		cd_ov.visible = false
		cd_ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(cd_ov)
		_skill_cd_overlays.append(cd_ov)

		var cd_lbl := _make_label("", 15, Color.WHITE)
		cd_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
		cd_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cd_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cd_lbl.visible = false
		cd_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(cd_lbl)
		_skill_cd_labels.append(cd_lbl)

	_passive_label = _make_label("", 10, COLOR_MUTED)
	_passive_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_passive_label.offset_top = 3.0
	_passive_label.offset_right = -4.0
	_passive_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_passive_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_buttons[0].add_child(_passive_label)

	# İnce altın XP çubuğu (4px)
	_xp_bar = _make_bar(COLOR_GOLD, Color(0.10, 0.09, 0.12), 4.0)
	cv.add_child(_xp_bar)

	# --- 3. KOMPAKT SAFİR MANA KÜRESİ (84x84) ---
	var mana_orb_wrap := Control.new()
	mana_orb_wrap.custom_minimum_size = Vector2(84.0, 84.0)
	dock.add_child(mana_orb_wrap)

	var mana_orb := ColorRect.new()
	mana_orb.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mana_orb_mat = ShaderMaterial.new()
	_mana_orb_mat.shader = ORB_SHADER
	_mana_orb_mat.set_shader_parameter("liquid_dark", Color(0.02, 0.08, 0.30))
	_mana_orb_mat.set_shader_parameter("liquid_bright", Color(0.14, 0.48, 0.96))
	_mana_orb_mat.set_shader_parameter("foam_color", Color(0.55, 0.86, 1.0))
	_mana_orb_mat.set_shader_parameter("fill_ratio", 1.0)
	mana_orb.material = _mana_orb_mat
	mana_orb_wrap.add_child(mana_orb)

	_mana_orb_label = _make_label("300\n/300", 10, Color.WHITE)
	_mana_orb_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mana_orb_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mana_orb_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_mana_orb_label.add_theme_color_override("font_outline_color", Color(0.02, 0.01, 0.03, 0.95))
	_mana_orb_label.add_theme_constant_override("outline_size", 4)
	mana_orb_wrap.add_child(_mana_orb_label)

	# Alt barın hemen üstünde kompakt Güçlendirme Sunağı & Katliam (Massacre) rozetleri
	var status_bar := HBoxContainer.new()
	status_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	status_bar.offset_left = -220.0
	status_bar.offset_top = -124.0
	status_bar.offset_right = 220.0
	status_bar.offset_bottom = -98.0
	status_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	status_bar.add_theme_constant_override("separation", 8)
	status_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(status_bar)

	_buff_pill_panel = PanelContainer.new()
	_buff_pill_panel.visible = false
	_buff_pill_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_buff_pill_panel.add_theme_stylebox_override("panel", _make_panel_style(COLOR_BG, COLOR_GOLD, 1, 5, 8.0, 2.0))
	status_bar.add_child(_buff_pill_panel)
	_buff_pill_label = _make_label("", 10, COLOR_GOLD)
	_buff_pill_panel.add_child(_buff_pill_label)

	_massacre_panel = PanelContainer.new()
	_massacre_panel.visible = false
	_massacre_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_massacre_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.24, 0.06, 0.04, 0.92), Color(1.0, 0.56, 0.14), 1, 5, 8.0, 2.0))
	status_bar.add_child(_massacre_panel)
	_massacre_label = _make_label("", 11, Color(1.0, 0.78, 0.24))
	_massacre_panel.add_child(_massacre_label)


func _build_minimap() -> void:
	_minimap = DiabloMinimap.new()
	_minimap.name = "Minimap"
	_minimap.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_minimap.offset_left = -142.0
	_minimap.offset_top = -142.0
	_minimap.offset_right = -10.0
	_minimap.offset_bottom = -10.0
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_minimap)


func _build_inventory_panel() -> void:
	_inventory_panel = PanelContainer.new()
	_inventory_panel.name = "InventoryPanel"
	_inventory_panel.visible = false
	_inventory_panel.add_to_group(TopDownCamera.EDGE_PAN_BLOCKERS)
	_inventory_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_inventory_panel.offset_left = 10.0
	_inventory_panel.offset_top = 40.0
	_inventory_panel.offset_right = 325.0
	_inventory_panel.offset_bottom = 525.0
	_inventory_panel.add_theme_stylebox_override("panel", _make_panel_style(COLOR_BG, COLOR_GOLD, 1, 6, 10.0, 8.0))
	_root.add_child(_inventory_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	_inventory_panel.add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)
	hdr.add_child(_make_label("ENVANTER & KARAKTER (I)", 12, COLOR_GOLD))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(sp)
	var xbtn := Button.new()
	xbtn.text = "✕"
	xbtn.focus_mode = Control.FOCUS_NONE
	xbtn.custom_minimum_size = Vector2(22.0, 20.0)
	xbtn.add_theme_font_size_override("font_size", 11)
	xbtn.add_theme_stylebox_override("normal", _make_panel_style(COLOR_CARD, COLOR_BORDER, 1, 3, 2.0, 1.0))
	xbtn.pressed.connect(_inventory_panel.hide)
	hdr.add_child(xbtn)

	_inv_stats_label = _make_label("", 10, COLOR_TEXT)
	_inv_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_inv_stats_label)
	vb.add_child(HSeparator.new())

	vb.add_child(_make_label("KUŞANILAN EKİPMAN", 10, COLOR_GOLD))
	for slot_enum: int in [LootItem.SlotType.WEAPON, LootItem.SlotType.ARMOR, LootItem.SlotType.RELIC]:
		var lbl := _make_label("", 10, COLOR_MUTED)
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(lbl)
		_inv_equipped_labels[slot_enum] = lbl

	vb.add_child(HSeparator.new())
	_talent_points_label = _make_label("USTALIK PUANI: 0", 10, COLOR_GOLD)
	vb.add_child(_talent_points_label)

	var t_grid := GridContainer.new()
	t_grid.columns = 2
	t_grid.add_theme_constant_override("h_separation", 4)
	t_grid.add_theme_constant_override("v_separation", 4)
	vb.add_child(t_grid)

	var talent_defs: Array[Array] = [
		["might", "⚔ Güç (+5 Hsr / +%4 Krt)"],
		["vitality", "❤ Can (+60 Can / +1.5 Zrh)"],
		["agility", "💨 Çevik (+Hız / -Takla)"],
		["wisdom", "✦ Bilge (+35 Mana / +Yen)"],
	]
	for td: Array in talent_defs:
		var tid: String = String(td[0])
		var tb := Button.new()
		tb.text = String(td[1]) + " [0]"
		tb.focus_mode = Control.FOCUS_NONE
		tb.custom_minimum_size = Vector2(142.0, 26.0)
		tb.add_theme_font_size_override("font_size", 9)
		tb.add_theme_stylebox_override("normal", _make_panel_style(COLOR_CARD, COLOR_BORDER, 1, 4, 4.0, 2.0))
		tb.add_theme_stylebox_override("hover", _make_panel_style(Color(0.22, 0.14, 0.08), COLOR_GOLD, 1, 4, 4.0, 2.0))
		tb.add_theme_color_override("font_color", COLOR_TEXT)
		tb.pressed.connect(_on_talent_pressed.bind(tid))
		t_grid.add_child(tb)
		_talent_buttons[tid] = tb

	vb.add_child(HSeparator.new())
	vb.add_child(_make_label("ÇANTA (Sol Tık: Kuşan | Sağ Tık: Sat)", 10, COLOR_GOLD))

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	vb.add_child(grid)

	for i: int in Player.MAX_BACKPACK:
		var slot_btn := Button.new()
		slot_btn.text = "Boş"
		slot_btn.focus_mode = Control.FOCUS_NONE
		slot_btn.custom_minimum_size = Vector2(92.0, 34.0)
		slot_btn.clip_text = true
		slot_btn.add_theme_font_size_override("font_size", 9)
		slot_btn.add_theme_stylebox_override("normal", _make_panel_style(COLOR_CARD, COLOR_BORDER, 1, 4, 4.0, 2.0))
		slot_btn.add_theme_color_override("font_color", COLOR_MUTED)
		slot_btn.gui_input.connect(_on_backpack_slot_input.bind(i))
		grid.add_child(slot_btn)
		_inv_slot_buttons.append(slot_btn)

	_inv_sell_all_btn = Button.new()
	_inv_sell_all_btn.text = "Çantayı Sat (+0 Altın)"
	_inv_sell_all_btn.focus_mode = Control.FOCUS_NONE
	_inv_sell_all_btn.custom_minimum_size = Vector2(0.0, 28.0)
	_inv_sell_all_btn.add_theme_font_size_override("font_size", 11)
	_inv_sell_all_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.24, 0.14, 0.06), COLOR_GOLD, 1, 4, 6.0, 3.0))
	_inv_sell_all_btn.add_theme_color_override("font_color", Color.WHITE)
	_inv_sell_all_btn.pressed.connect(_on_sell_all_pressed)
	vb.add_child(_inv_sell_all_btn)


func _build_shop_panel() -> void:
	_shop_panel = PanelContainer.new()
	_shop_panel.name = "ShopPanel"
	_shop_panel.visible = false
	_shop_panel.add_to_group(TopDownCamera.EDGE_PAN_BLOCKERS)
	_shop_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_shop_panel.offset_left = -310.0
	_shop_panel.offset_top = 114.0
	_shop_panel.offset_right = -10.0
	_shop_panel.offset_bottom = 440.0
	_shop_panel.add_theme_stylebox_override("panel", _make_panel_style(COLOR_BG, Color(1.0, 0.58, 0.24), 1, 6, 10.0, 8.0))
	_root.add_child(_shop_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 7)
	_shop_panel.add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)
	hdr.add_child(_make_label("DEMİRCİ & TÜCCAR (B)", 12, Color(1.0, 0.68, 0.30)))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(sp)
	var xbtn := Button.new()
	xbtn.text = "✕"
	xbtn.focus_mode = Control.FOCUS_NONE
	xbtn.custom_minimum_size = Vector2(22.0, 20.0)
	xbtn.add_theme_font_size_override("font_size", 11)
	xbtn.add_theme_stylebox_override("normal", _make_panel_style(COLOR_CARD, COLOR_BORDER, 1, 3, 2.0, 1.0))
	xbtn.pressed.connect(_shop_panel.hide)
	hdr.add_child(xbtn)

	_shop_gold_label = _make_label("Altın: 0", 12, COLOR_GOLD)
	vb.add_child(_shop_gold_label)
	vb.add_child(HSeparator.new())

	_shop_potion_btn = _make_shop_btn("Kan İksiri (+1) — 40 Altın", Color(0.28, 0.08, 0.09), Color(0.95, 0.30, 0.32))
	_shop_potion_btn.pressed.connect(_on_shop_buy_potion)
	vb.add_child(_shop_potion_btn)

	_shop_weapon_btn = _make_shop_btn("Silahı Bileyle (+6 Hasar) — 100 Altın", Color(0.24, 0.14, 0.06), COLOR_GOLD)
	_shop_weapon_btn.pressed.connect(_on_shop_upgrade_weapon)
	vb.add_child(_shop_weapon_btn)

	_shop_armor_btn = _make_shop_btn("Zırhı Pekiştir (+45 Can/+1.5 Zırh) — 100 Altın", Color(0.08, 0.18, 0.26), Color(0.42, 0.82, 1.0))
	_shop_armor_btn.pressed.connect(_on_shop_upgrade_armor)
	vb.add_child(_shop_armor_btn)

	_shop_gamble_btn = _make_shop_btn("Gizemli Ganimet (Nadir/Efsanevi) — 160 Altın", Color(0.22, 0.08, 0.28), Color(0.84, 0.44, 1.0))
	_shop_gamble_btn.pressed.connect(_on_shop_gamble)
	vb.add_child(_shop_gamble_btn)

	_shop_sell_btn = _make_shop_btn("Çantadaki Tüm Eşyaları Sat (+0 Altın)", COLOR_CARD, COLOR_BORDER)
	_shop_sell_btn.pressed.connect(_on_sell_all_pressed)
	vb.add_child(_shop_sell_btn)

	_shop_status_label = _make_label("Altınını harca, kılıcını bileyle veya şansını dene!", 10, COLOR_MUTED)
	_shop_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_shop_status_label)


func _make_shop_btn(text: String, bg: Color, border: Color) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(0.0, 34.0)
	btn.add_theme_font_size_override("font_size", 11)
	btn.add_theme_stylebox_override("normal", _make_panel_style(bg, border, 1, 5, 8.0, 4.0))
	btn.add_theme_stylebox_override("hover", _make_panel_style(bg.lightened(0.1), Color.WHITE, 1, 5, 8.0, 4.0))
	btn.add_theme_color_override("font_color", Color.WHITE)
	return btn


func _build_hero_select_overlay() -> void:
	_hero_select_overlay = ColorRect.new()
	_hero_select_overlay.name = "HeroSelectOverlay"
	_hero_select_overlay.add_to_group("menus")
	_hero_select_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hero_select_overlay.color = Color(0.025, 0.02, 0.035, 0.88)
	_root.add_child(_hero_select_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hero_select_overlay.add_child(center)

	var outer := VBoxContainer.new()
	outer.alignment = BoxContainer.ALIGNMENT_CENTER
	outer.add_theme_constant_override("separation", 12)
	center.add_child(outer)

	_hero_select_title = _make_label("BÖLÜM I: GÜNEŞİN KÜLLERİ — KAHRAMANINI SEÇ", 24, COLOR_GOLD)
	_hero_select_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outer.add_child(_hero_select_title)

	# Bölüm Seçici (Bölüm I veya doğrudan Bölüm II: Karanlık Orman & Gizemli Sisköy!)
	var chap_row := HBoxContainer.new()
	chap_row.alignment = BoxContainer.ALIGNMENT_CENTER
	chap_row.add_theme_constant_override("separation", 10)
	outer.add_child(chap_row)

	var chap_defs: Array[Array] = [
		[1, "BÖLÜM I: GÜNEŞİN KÜLLERİ"],
		[2, "BÖLÜM II: KARANLIK ORMAN & SİSKÖY"],
		[3, "BÖLÜM III: KÜL DAĞI (Final!)"],
	]
	for cd: Array in chap_defs:
		var act_idx: int = int(cd[0])
		var cb := Button.new()
		cb.text = String(cd[1])
		cb.focus_mode = Control.FOCUS_NONE
		cb.custom_minimum_size = Vector2(248.0, 30.0)
		cb.add_theme_font_size_override("font_size", 11)
		cb.add_theme_color_override("font_color", COLOR_TEXT)
		cb.pressed.connect(_on_chapter_tab_pressed.bind(act_idx))
		chap_row.add_child(cb)
		_chapter_btns[act_idx] = cb

	_hero_select_sub = _make_label("6 bölgeli karanlık yolculuk: Kayıp İzci Lyra'yı kurtar, Hain Şövalye Vaelor'u yen, Kan Mühürlerini kır ve Kül Lordu Malakor'u devir.", 12, COLOR_MUTED)
	_hero_select_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outer.add_child(_hero_select_sub)
	_refresh_chapter_buttons()

	var cards := HBoxContainer.new()
	cards.alignment = BoxContainer.ALIGNMENT_CENTER
	cards.add_theme_constant_override("separation", 8)
	outer.add_child(cards)

	for hero: ArpgHeroData in HeroCatalog.get_all_heroes():
		var card := PanelContainer.new()
		# 5 kart 1152 birime (1280x720 pencere) sığar (issue #111).
		card.custom_minimum_size = Vector2(218.0, 480.0)
		card.add_theme_stylebox_override("panel", _make_panel_style(COLOR_CARD, hero.accent_color, 2, 8, 10.0, 8.0))
		cards.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 5)
		card.add_child(cv)

		var art_frame := PanelContainer.new()
		art_frame.custom_minimum_size = Vector2(0.0, 140.0)
		art_frame.add_theme_stylebox_override("panel", _make_panel_style(Color(0.03, 0.03, 0.05), hero.accent_color, 1, 5, 2.0, 2.0))
		cv.add_child(art_frame)

		var art := TextureRect.new()
		art.set_anchors_preset(Control.PRESET_FULL_RECT)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.texture = _load_portrait(hero.portrait_path)
		art_frame.add_child(art)

		cv.add_child(_make_label(hero.get_class_label(), 11, hero.accent_color))
		cv.add_child(_make_label("%s — %s" % [hero.display_name, hero.title], 18, COLOR_TEXT))

		var desc := _make_label(hero.summary, 11, COLOR_MUTED)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cv.add_child(desc)

		var range_txt: String = "Menzilli" if hero.is_ranged else "Yakın Dövüş"
		var stats := _make_label("Can: %d | Mana: %d | Zırh: %.0f | Hasar: %d (%s)" % [hero.max_health, int(hero.max_mana), hero.armor, hero.attack_damage, range_txt], 11, COLOR_GOLD)
		stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cv.add_child(stats)
		cv.add_child(HSeparator.new())

		for s: ArpgSkillData in hero.skills:
			var sl := _make_label("[%s] %s" % [s.key_label, s.display_name], 11, COLOR_TEXT)
			sl.tooltip_text = s.description
			cv.add_child(sl)

		var sp := Control.new()
		sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
		cv.add_child(sp)

		var btn := Button.new()
		btn.text = "%s İLE BAŞLA" % hero.display_name.to_upper()
		btn.custom_minimum_size = Vector2(0.0, 38.0)
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 13)
		btn.add_theme_color_override("font_color", Color.WHITE)
		btn.add_theme_stylebox_override("normal", _make_panel_style(Color(hero.primary_color.r * 0.65, hero.primary_color.g * 0.65, hero.primary_color.b * 0.65, 0.96), hero.accent_color, 2, 6, 8.0, 4.0))
		btn.add_theme_stylebox_override("hover", _make_panel_style(hero.primary_color, Color.WHITE, 2, 6, 8.0, 4.0))
		btn.pressed.connect(_on_hero_card_picked.bind(hero.id))
		cv.add_child(btn)


func _build_story_intro_overlay() -> void:
	_story_intro_overlay = ColorRect.new()
	_story_intro_overlay.name = "StoryIntroOverlay"
	_story_intro_overlay.visible = false
	_story_intro_overlay.add_to_group("menus")
	_story_intro_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_story_intro_overlay.color = Color(0.018, 0.015, 0.025, 0.93)
	_root.add_child(_story_intro_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_story_intro_overlay.add_child(center)

	_story_intro_card = PanelContainer.new()
	_story_intro_card.custom_minimum_size = Vector2(640.0, 320.0)
	_story_intro_card.add_theme_stylebox_override("panel", _make_panel_style(Color(0.055, 0.048, 0.068, 0.96), COLOR_GOLD, 2, 10, 26.0, 20.0))
	center.add_child(_story_intro_card)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 12)
	_story_intro_card.add_child(vb)

	var top_bar := HBoxContainer.new()
	vb.add_child(top_bar)

	_story_intro_chapter_label = _make_label("BÖLÜM I — GÜNEŞİN KÜLLERİ", 13, COLOR_GOLD)
	_story_intro_chapter_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(_story_intro_chapter_label)

	var skip_btn := Button.new()
	skip_btn.text = "Atla (Esc)"
	skip_btn.focus_mode = Control.FOCUS_NONE
	skip_btn.custom_minimum_size = Vector2(78.0, 24.0)
	skip_btn.add_theme_font_size_override("font_size", 11)
	skip_btn.add_theme_stylebox_override("normal", _make_panel_style(COLOR_BG, COLOR_BORDER, 1, 4, 6.0, 2.0))
	skip_btn.add_theme_color_override("font_color", COLOR_MUTED)
	skip_btn.pressed.connect(skip_story_intro)
	top_bar.add_child(skip_btn)

	vb.add_child(HSeparator.new())

	_story_intro_heading_label = _make_label("", 20, COLOR_TEXT)
	_story_intro_heading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_story_intro_heading_label)

	_story_intro_speaker_label = _make_label("", 12, COLOR_GOLD)
	_story_intro_speaker_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_story_intro_speaker_label)

	_story_intro_body_label = _make_label("", 14, Color(0.90, 0.87, 0.80))
	_story_intro_body_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_story_intro_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_story_intro_body_label.custom_minimum_size = Vector2(560.0, 108.0)
	vb.add_child(_story_intro_body_label)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 18)
	vb.add_child(footer)

	_story_intro_dots_label = _make_label("●  ○  ○", 12, COLOR_GOLD)
	footer.add_child(_story_intro_dots_label)

	_story_intro_next_btn = Button.new()
	_story_intro_next_btn.text = "DEVAM ET →"
	_story_intro_next_btn.focus_mode = Control.FOCUS_NONE
	_story_intro_next_btn.custom_minimum_size = Vector2(260.0, 38.0)
	_story_intro_next_btn.add_theme_font_size_override("font_size", 13)
	_story_intro_next_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.24, 0.14, 0.06), COLOR_GOLD, 2, 6, 12.0, 5.0))
	_story_intro_next_btn.add_theme_stylebox_override("hover", _make_panel_style(Color(0.34, 0.20, 0.08), Color.WHITE, 2, 6, 12.0, 5.0))
	_story_intro_next_btn.add_theme_color_override("font_color", Color.WHITE)
	_story_intro_next_btn.pressed.connect(_on_story_intro_next_pressed)
	footer.add_child(_story_intro_next_btn)


func _get_story_slides_for_act(act_number: int) -> Array[Dictionary]:
	match act_number:
		2:
			return [
				{
					"heading": "I. Zümrüt Geçit",
					"speaker": "Hikâye Anlatıcısı",
					"speaker_col": Color(0.55, 0.94, 0.78),
					"body": "Kül Lordu Malakor'un düşüşüyle Kül Sunağı'nın ardında zümrüt bir geçit yarıldı.\nEjderhanın ölüm çığlığı, kuzeydeki Karanlık Orman'da uyuyan kadim bir varlığı kanlı bir öfkeyle uyandırmıştı.",
					"btn": "DEVAM ET →",
				},
				{
					"heading": "II. Unutulmuş Köy: Sisköy",
					"speaker": "Hikâye Anlatıcısı",
					"speaker_col": Color(0.55, 0.94, 0.78),
					"body": "İzci Lyra seninle birlikte geçitten geçti. Zümrüt sisin derinliklerinde kırk yıldır tüm haritalardan silinmiş gizemli bir köy — Sisköy — ve her gece kaybolan köylülerin sırrı seni bekliyor...",
					"btn": "DEVAM ET →",
				},
				{
					"heading": "BAŞLANGIÇ GÖREVİ: GİZEMLİ SİSKÖY'ÜN SIRRI",
					"speaker": "İzci Lyra — Orman Rehberi",
					"speaker_col": Color(0.45, 0.96, 0.72),
					"body": "\"Karanlık Orman'ın ortasındaki kayıp köy Sisköy'e ulaştık! Köy meydanından Batı (Örümcek Değirmeni), Doğu (Cadı Bataklığı) ve Kuzey (Boynuzlu Sunak) yolları ayrılıyor. Önce Muhtar Oren ile konuşup köyün kanlı sırrını çöz!\"",
					"btn": "GÖREVİ KABUL ET VE SİSKÖY'E GİR →",
				},
			]
		3:
			return [
				{
					"heading": "I. Sis Dağıldığında",
					"speaker": "Hikâye Anlatıcısı",
					"speaker_col": Color(1.0, 0.72, 0.30),
					"body": "Orman Efendisi Sylvarok'un laneti kırıldığında Sisköy'ün üstündeki kırk yıllık sis aralandı.\nBulutların ardında lav nehirleriyle yanan Kül Dağı ve tutulan Şiddetli Güneş göründü.",
					"btn": "DEVAM ET →",
				},
				{
					"heading": "II. Şiddetli Güneş'in Tahtı",
					"speaker": "Hikâye Anlatıcısı",
					"speaker_col": Color(1.0, 0.56, 0.22),
					"body": "Malakor da karanlık ormandaki lanet de yalnızca birer haberciden ibaretti.\nZirvede bizzat Güneş Tanrısı Solarius uyanmış durumda. Kâhin Morwen senden önce ileri karakola geçti.",
					"btn": "DEVAM ET →",
				},
				{
					"heading": "FİNAL GÖREVİ: LAV KÖPRÜLERİ VE ZİRVE",
					"speaker": "İzci Lyra & Demirci Korvus",
					"speaker_col": Color(1.0, 0.74, 0.26),
					"body": "\"Kül Dağı'nın uçurumları lav nehirleriyle bölünmüş! Önce DOĞUYA ilerleyip Lav Köprüsü'nden Alev Başkomutanı Ignis'in kalesini düşür, ardından BATIDAKİ Tutulma Zirvesi'ne dön ve son kraterde Solarius ile yüzleş!\"",
					"btn": "GÖREVİ KABUL ET VE ZİRVEYE ÇIK →",
				},
			]
		_:
			return [
				{
					"heading": "I. Şiddetli Güneş'in Laneti",
					"speaker": "Hikâye Anlatıcısı",
					"speaker_col": COLOR_GOLD,
					"body": "Yüzyıllar süren sessizliğin ardından Şiddetli Güneş gökyüzünü yardı.\nKül yağmuru vadileri örttü, katedral çanları kendiliğinden çaldı ve ölüler mezarlarından kalktı.",
					"btn": "DEVAM ET →",
				},
				{
					"heading": "II. Küllenmiş Kamp'taki Son Nöbetçi",
					"speaker": "Hikâye Anlatıcısı",
					"speaker_col": COLOR_GOLD,
					"body": "Kuzeydeki Yıkık Köy'e gönderilen İzci Lyra'dan üç gündür haber yok.\nVadinin son muhafızı Yaşlı Gözcü Kaelen, sönmek üzere olan kamp ateşinin başında son bir kahraman bekliyor...",
					"btn": "DEVAM ET →",
				},
				{
					"heading": "BAŞLANGIÇ GÖREVİ: LANETLİ MEZARLIK",
					"speaker": "Yaşlı Gözcü Kaelen — Son Nöbetçi",
					"speaker_col": Color(1.0, 0.82, 0.30),
					"body": "\"Sonunda bir savaşçı geldi! Kuzeydeki Lanetli Mezarlık ölülerle doldu ve İzci Lyra köprü ötesinde mahsur kaldı. Al şu kan iksirini (F) — mezarlıktaki 10 yaratığı temizle, Kül Köprüsü'nü aç ve Lyra'yı kurtar!\"",
					"btn": "GÖREVİ KABUL ET VE BAŞLA →",
				},
			]


func _render_story_slide() -> void:
	if _story_slide_index < 0 or _story_slide_index >= _story_slides.size():
		return
	var s: Dictionary = _story_slides[_story_slide_index]
	_story_intro_heading_label.text = String(s["heading"])
	_story_intro_speaker_label.text = String(s["speaker"])
	_story_intro_speaker_label.add_theme_color_override("font_color", s["speaker_col"] as Color)
	_story_intro_body_label.text = String(s["body"])
	_story_intro_next_btn.text = String(s["btn"])

	var dots: String = ""
	for i: int in _story_slides.size():
		dots += ("●" if i == _story_slide_index else "○")
		if i < _story_slides.size() - 1:
			dots += "  "
	_story_intro_dots_label.text = dots

	_story_intro_body_label.modulate.a = 0.0
	var tw: Tween = create_tween()
	tw.tween_property(_story_intro_body_label, "modulate:a", 1.0, 0.3)


func _on_story_intro_next_pressed() -> void:
	AudioManager.play_sfx("ui_click", -6.0)
	_story_slide_index += 1
	if _story_slide_index >= _story_slides.size():
		_finish_story_intro(true)
	else:
		_render_story_slide()


func _finish_story_intro(accepted_quest: bool) -> void:
	if _story_intro_overlay == null:
		return
	_story_intro_overlay.visible = false
	story_intro_finished.emit(accepted_quest)
	pulse_quest_tracker()


func _build_victory_overlay() -> void:
	_victory_overlay = ColorRect.new()
	_victory_overlay.name = "VictoryOverlay"
	_victory_overlay.visible = false
	_victory_overlay.add_to_group("menus")
	_victory_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_victory_overlay.color = Color(0.02, 0.015, 0.03, 0.86)
	_root.add_child(_victory_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_victory_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(580.0, 355.0)
	card.add_theme_stylebox_override("panel", _make_panel_style(COLOR_CARD, COLOR_GOLD, 2, 10, 18.0, 16.0))
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	_victory_title_label = _make_label("BÖLÜM I TAMAMLANDI", 28, COLOR_GOLD)
	_victory_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_victory_title_label)

	_victory_epilogue_label = _make_label("İzci Lyra kurtarıldı, Hain Şövalye Vaelor devrildi ve Kül Lordu Malakor yenildi! Sunak ardında açılan zümrüt geçit seni Karanlık Orman'daki gizemli Sisköy'e çağırıyor — kahramanın ve eşyalarınla yolculuğa devam et!", 13, COLOR_TEXT)
	_victory_epilogue_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_victory_epilogue_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_victory_epilogue_label)

	_victory_stats_label = _make_label("", 13, Color(1.0, 0.82, 0.35))
	_victory_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_victory_stats_label)

	_victory_next_btn = Button.new()
	_victory_next_btn.text = "BÖLÜM II: KARANLIK ORMAN'A GEÇ →"
	_victory_next_btn.custom_minimum_size = Vector2(360.0, 42.0)
	_victory_next_btn.focus_mode = Control.FOCUS_NONE
	_victory_next_btn.add_theme_font_size_override("font_size", 14)
	_victory_next_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.08, 0.30, 0.24), Color(0.38, 0.96, 0.72), 2, 6, 12.0, 6.0))
	_victory_next_btn.add_theme_stylebox_override("hover", _make_panel_style(Color(0.12, 0.42, 0.32), Color.WHITE, 2, 6, 12.0, 6.0))
	_victory_next_btn.add_theme_color_override("font_color", Color.WHITE)
	_victory_next_btn.pressed.connect(_on_next_act_pressed)
	vb.add_child(_victory_next_btn)

	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 12)
	vb.add_child(btns)

	_victory_replay_btn = Button.new()
	_victory_replay_btn.text = "BÖLÜM I'İ TEKRAR OYNA"
	_victory_replay_btn.custom_minimum_size = Vector2(200.0, 36.0)
	_victory_replay_btn.focus_mode = Control.FOCUS_NONE
	_victory_replay_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.24, 0.14, 0.06), COLOR_GOLD, 2, 6, 8.0, 4.0))
	_victory_replay_btn.add_theme_color_override("font_color", Color.WHITE)
	_victory_replay_btn.pressed.connect(_on_replay_pressed)
	btns.add_child(_victory_replay_btn)

	var cont := Button.new()
	cont.text = "GANİMET TOPLAMAYA DEVAM"
	cont.custom_minimum_size = Vector2(210.0, 36.0)
	cont.focus_mode = Control.FOCUS_NONE
	cont.add_theme_stylebox_override("normal", _make_panel_style(COLOR_BG, COLOR_BORDER, 1, 6, 8.0, 4.0))
	cont.add_theme_color_override("font_color", COLOR_TEXT)
	cont.pressed.connect(_victory_overlay.hide)
	btns.add_child(cont)


# ==============================================================================
# SİNYAL İŞLEYİCİLERİ
# ==============================================================================

func _on_chapter_tab_pressed(act_idx: int) -> void:
	_selected_chapter = act_idx
	_refresh_chapter_buttons()


func _refresh_chapter_buttons() -> void:
	for act_idx: int in _chapter_btns:
		var b: Button = _chapter_btns[act_idx]
		var sel: bool = (act_idx == _selected_chapter)
		var active_border: Color = Color(0.38, 0.96, 0.72) if act_idx == 2 else (Color(1.0, 0.36, 0.16) if act_idx == 3 else COLOR_GOLD)
		var active_bg: Color = Color(0.08, 0.24, 0.20, 0.96) if act_idx == 2 else (Color(0.30, 0.09, 0.05, 0.96) if act_idx == 3 else Color(0.24, 0.14, 0.06, 0.96))
		b.add_theme_stylebox_override("normal", _make_panel_style(active_bg if sel else COLOR_BG, active_border if sel else COLOR_BORDER, 2 if sel else 1, 5, 8.0, 4.0))
		b.add_theme_stylebox_override("hover", _make_panel_style((active_bg if sel else COLOR_BG).lightened(0.08), Color.WHITE, 2, 5, 8.0, 4.0))
		b.add_theme_color_override("font_color", Color.WHITE if sel else COLOR_MUTED)
	if _hero_select_title != null and _hero_select_sub != null:
		if _selected_chapter == 3:
			_hero_select_title.text = "BÖLÜM III: KÜL DAĞI'NIN ZİRVESİ — KAHRAMANINI SEÇ"
			_hero_select_sub.text = "Seviye 5 Efsanevi başlangıç ekipmanıyla volkanik zirveye tırman: Alev Başkomutanı Ignis'i devir ve Güneş Tanrısı Solarius ile yüzleş!"
		elif _selected_chapter == 2:
			_hero_select_title.text = "BÖLÜM II: KARANLIK ORMAN & GİZEMLİ SİSKÖY — KAHRAMANINI SEÇ"
			_hero_select_sub.text = "Seviye 3 başlangıç ekipmanıyla Karanlık Orman'a gir: Gizemli Sisköy'ün sırrını çöz, Sis Cadısı Vespera'yı devir ve Orman Efendisi Sylvarok'u arındır!"
		else:
			_hero_select_title.text = "BÖLÜM I: GÜNEŞİN KÜLLERİ — KAHRAMANINI SEÇ"
			_hero_select_sub.text = "6 bölgeli karanlık yolculuk: Kayıp İzci Lyra'yı kurtar, Hain Şövalye Vaelor'u yen, Kan Mühürlerini kır ve Kül Lordu Malakor'u devir."


func _on_hero_card_picked(hero_id: String) -> void:
	_hero_select_overlay.hide()
	chapter_hero_confirmed.emit(_selected_chapter, hero_id)
	if _selected_chapter == current_act:
		hero_confirmed.emit(hero_id)


func _on_next_act_pressed() -> void:
	_victory_overlay.hide()
	next_act_requested.emit()


func _on_quick_hero_pressed(hero_id: String) -> void:
	if _player != null and not _player.controls_locked:
		_player._send_switch_hero_order(hero_id)


func _on_skill_button_pressed(slot_index: int) -> void:
	if _player != null:
		_player.trigger_skill_slot(slot_index)


func _on_potion_pressed() -> void:
	if _player != null and not _player.controls_locked:
		_player._send_use_potion_order()


func _on_evade_pressed() -> void:
	if _player != null and not _player.controls_locked:
		_player._request_evade.rpc_id(1, Vector3.INF)


func _on_talent_pressed(talent_id: String) -> void:
	if _player != null:
		_player.spend_talent_point(talent_id)


func _on_evade_changed(charges: int, max_c: int, _ratio: float) -> void:
	if _evade_count_label != null:
		_evade_count_label.text = "%d/%d" % [charges, max_c]
	if _evade_button != null:
		_evade_button.modulate.a = 1.0 if charges > 0 else 0.48


func _on_shrine_buff_changed(buff_label: String, remaining: float, accent: Color) -> void:
	if _buff_pill_panel == null:
		return
	if buff_label.is_empty() or remaining <= 0.0:
		_buff_pill_panel.visible = false
		return
	_buff_pill_panel.visible = true
	_buff_pill_label.text = "%s  %.1fs" % [buff_label, remaining]
	_buff_pill_label.add_theme_color_override("font_color", accent)


func _on_massacre_changed(streak: int, time_left: float, _max_t: float) -> void:
	if _massacre_panel == null:
		return
	if streak < 2 or time_left <= 0.0:
		_massacre_panel.visible = false
		return
	_massacre_panel.visible = true
	_massacre_label.text = "🔥 KATLİAM x%d  (%.1fs)" % [streak, time_left]


func _on_talents_changed(points: int, t_dict: Dictionary) -> void:
	if _inv_top_btn != null:
		_inv_top_btn.text = "I:Çanta (+%d)" % points if points > 0 else "I:Çanta"
		_inv_top_btn.add_theme_color_override("font_color", Color(0.45, 1.0, 0.65) if points > 0 else COLOR_GOLD)
	if _talent_points_label != null:
		_talent_points_label.text = "USTALIK PUANI: %d (Tıkla & Geliştir!)" % points if points > 0 else "USTALIK PUANI: 0 (Seviye atlayınca +1)"
	var labels: Dictionary = {
		"might": "⚔ Güç (+5 Hsr)",
		"vitality": "❤ Can (+60 Can)",
		"agility": "💨 Çevik (+Hız)",
		"wisdom": "✦ Bilge (+35 Mn)",
	}
	for tid: String in _talent_buttons:
		var btn: Button = _talent_buttons[tid]
		var rank: int = int(t_dict.get(tid, 0))
		btn.text = "%s [%d]" % [String(labels.get(tid, tid)), rank]
		btn.disabled = (points <= 0)
		btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.14, 0.22, 0.12) if points > 0 else COLOR_CARD, COLOR_GOLD if points > 0 else COLOR_BORDER, 1, 4, 4.0, 2.0))


func _on_replay_pressed() -> void:
	var menu := get_tree().current_scene as MainMenu
	if menu != null:
		menu.restart_game()
	else:
		get_tree().reload_current_scene()


func _on_hero_changed(hero: ArpgHeroData) -> void:
	if _portrait_rect != null:
		_portrait_rect.texture = _load_portrait(hero.portrait_path)
	_refresh_meta()

	for i: int in mini(hero.skills.size(), 5):
		var s: ArpgSkillData = hero.skills[i]
		_skill_name_labels[i].text = s.display_name
		_skill_mana_labels[i].text = "" if s.mana_cost <= 0.0 else "%d" % int(s.mana_cost)
		if i < _skill_accent_bars.size():
			_skill_accent_bars[i].color = s.accent_color
		var cd_txt: String = "Pasif" if s.cooldown <= 0.0 else "Bekleme: %.1f sn | Mana: %d" % [s.cooldown, int(s.mana_cost)]
		_skill_buttons[i].tooltip_text = "%s (%s)\n%s\n%s" % [s.display_name, s.key_label, cd_txt, s.description]

	for hid: String in _quick_hero_buttons:
		var btn: Button = _quick_hero_buttons[hid]
		var sel: bool = (hid == hero.id)
		btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.22, 0.13, 0.08, 0.96) if sel else COLOR_BG, hero.accent_color if sel else COLOR_BORDER, 1, 3, 5.0, 2.0))


## P yuvasındaki sayaç: 0 soluk, arada altın, tam dolu kahramanın vurgu rengi. Yükü olmayan kahramanda boş.
func _on_passive_stacks_changed(stacks: int, max_stacks: int) -> void:
	_passive_ready = max_stacks > 0 and stacks >= max_stacks
	_passive_label.text = "%d/%d" % [stacks, max_stacks] if max_stacks > 0 else ""
	var color: Color = COLOR_MUTED if stacks == 0 else COLOR_GOLD
	if _passive_ready:
		color = _player.arpg_hero_data.accent_color
	_passive_label.add_theme_color_override("font_color", color)
	_refresh_passive_slot_style()


## Pasif tam doluyken P yuvasını parlatır.
func _refresh_passive_slot_style() -> void:
	var style: StyleBoxFlat = _make_panel_style(COLOR_CARD, COLOR_BORDER, 1, 4, 2.0, 2.0)
	if _passive_ready:
		style = _make_panel_style(Color(0.28, 0.16, 0.08, 0.98), _player.arpg_hero_data.accent_color, 2, 4, 2.0, 2.0)
	_skill_buttons[0].add_theme_stylebox_override("normal", style)


func _on_targeting_changed(slot_index: int) -> void:
	_refresh_passive_slot_style()
	# P yuvası (0) hedeflenmez, kendi vurgusunu korur.
	for i: int in range(1, _skill_buttons.size()):
		var aim: bool = (i == slot_index)
		_skill_buttons[i].add_theme_stylebox_override("normal", _make_panel_style(Color(0.28, 0.16, 0.08, 0.98) if aim else COLOR_CARD, COLOR_GOLD if aim else COLOR_BORDER, 2 if aim else 1, 4, 2.0, 2.0))


func _on_health_changed(current_hp: int, max_hp: int) -> void:
	if _hp_orb_mat != null and max_hp > 0:
		_hp_orb_mat.set_shader_parameter("fill_ratio", clampf(float(current_hp) / float(max_hp), 0.0, 1.0))
	_refresh_hp_orb_text()


func _on_shield_changed(_current_shield: int) -> void:
	_refresh_hp_orb_text()


func _refresh_hp_orb_text() -> void:
	if _player == null or _hp_orb_label == null:
		return
	var s: int = _player.health.current_shield
	if s > 0:
		_hp_orb_label.text = "%d\n+%d" % [_player.health.current_health, s]
	else:
		_hp_orb_label.text = "%d\n/%d" % [_player.health.current_health, _player.health.max_health]


func _on_mana_changed(current_mana: float, max_mana: float) -> void:
	if _mana_orb_mat != null and max_mana > 0.0:
		_mana_orb_mat.set_shader_parameter("fill_ratio", clampf(current_mana / max_mana, 0.0, 1.0))
	_mana_orb_label.text = "%d\n/%d" % [int(current_mana), int(max_mana)]


func _on_cooldowns_changed(cooldowns: Array[float], _max_cds: Array[float]) -> void:
	for i: int in mini(cooldowns.size(), 5):
		var cd: float = cooldowns[i]
		var on_cd: bool = cd > 0.05
		_skill_cd_overlays[i].visible = on_cd
		_skill_cd_labels[i].visible = on_cd
		if on_cd:
			_skill_cd_labels[i].text = "%.1f" % cd if cd < 10.0 else "%d" % ceili(cd)


func _on_potions_changed(curr: int, max_p: int) -> void:
	_potion_count_label.text = "%d/%d" % [curr, max_p]
	_potion_button.modulate.a = 1.0 if curr > 0 else 0.48
	_refresh_shop_panel()


func _on_progression_changed(_lvl: int, current_xp: int, next_xp: int, _total_gold: int) -> void:
	_xp_bar.max_value = maxi(next_xp, 1)
	_xp_bar.value = current_xp
	_refresh_meta()
	_refresh_inventory_panel()
	_refresh_shop_panel()


func _on_backpack_changed(_bp: Array[LootItem]) -> void:
	_refresh_inventory_panel()
	_refresh_shop_panel()


func _on_upgrades_changed(_w_lvl: int, _a_lvl: int) -> void:
	_refresh_meta()
	_refresh_inventory_panel()
	_refresh_shop_panel()


func _on_backpack_slot_input(event: InputEvent, index: int) -> void:
	if _player == null or index < 0 or index >= _player.backpack.size():
		return
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed:
		return
	if mb.button_index == MOUSE_BUTTON_LEFT:
		_player.equip_from_backpack(index)
	elif mb.button_index == MOUSE_BUTTON_RIGHT:
		var gained: int = _player.sell_backpack_item(index)
		if gained > 0 and _shop_status_label != null:
			_shop_status_label.text = "Eşya satıldı: +%d Altın!" % gained


func _on_sell_all_pressed() -> void:
	if _player == null:
		return
	var gained: int = _player.sell_all_backpack()
	if _shop_status_label != null:
		_shop_status_label.text = "Çanta temizlendi: +%d Altın!" % gained if gained > 0 else "Çantada satılacak eşya yok."


func _on_shop_buy_potion() -> void:
	if _player == null:
		return
	if _player.buy_potion():
		_shop_status_label.text = "+1 Kan İksiri alındı! (%d/%d)" % [_player.potions, Player.MAX_POTIONS]
	else:
		_shop_status_label.text = "İksir dolu veya yeterli altın yok (40 Altın)."


func _on_shop_upgrade_weapon() -> void:
	if _player == null:
		return
	if _player.buy_weapon_upgrade():
		_shop_status_label.text = "Silah bileylendi! (Sv.+%d, Toplam Hasar: %d)" % [_player.weapon_upgrade_level, _player._attack.damage]
	else:
		_shop_status_label.text = "Yetersiz altın! Gerekli: %d Altın." % _player.get_weapon_upgrade_cost()


func _on_shop_upgrade_armor() -> void:
	if _player == null:
		return
	if _player.buy_armor_upgrade():
		_shop_status_label.text = "Zırh pekiştirildi! (Sv.+%d, Maks Can: %d)" % [_player.armor_upgrade_level, _player.health.max_health]
	else:
		_shop_status_label.text = "Yetersiz altın! Gerekli: %d Altın." % _player.get_armor_upgrade_cost()


func _on_shop_gamble() -> void:
	if _player == null:
		return
	var tier: int = maxi(current_act, 1)
	var item: LootItem = _player.gamble_mystery_item(tier)
	if item != null:
		_shop_status_label.text = "Çıkan: [%s] %s (%s)" % [item.get_rarity_label(), item.item_name, item.get_stats_summary()]
	else:
		_shop_status_label.text = "Yetersiz altın! Gerekli: %d Altın." % Player.GAMBLE_SHOP_COST


func _refresh_inventory_panel() -> void:
	if _player == null or _inventory_panel == null or _player.arpg_hero_data == null:
		return
	_inv_stats_label.text = "%s (Sv.%d)  |  Altın: %d\nCan: %d/%d  |  Mana: %d/%d\nHasar: %d (Ocak +%d)  |  Zırh: %.1f (Ocak +%d)  |  Hız: %.1f" % [
		_player.arpg_hero_data.display_name, _player.level, _player.gold,
		_player.health.current_health, _player.health.max_health,
		int(_player.abilities.current_mana), int(_player.abilities.max_mana),
		_player._attack.damage, _player.weapon_upgrade_level,
		_player.health.armor, _player.armor_upgrade_level, _player.move_speed
	]
	for slot_enum: int in _inv_equipped_labels:
		var lbl: Label = _inv_equipped_labels[slot_enum]
		var it: LootItem = _player.equipped_items.get(slot_enum, null) as LootItem
		var title: String = "Silah" if slot_enum == LootItem.SlotType.WEAPON else ("Zırh" if slot_enum == LootItem.SlotType.ARMOR else "Tılsım")
		if it == null:
			lbl.text = "• %s: Boş" % title
			lbl.add_theme_color_override("font_color", COLOR_MUTED)
		else:
			lbl.text = "• %s: [%s] %s (%s)" % [title, it.get_rarity_label(), it.item_name, it.get_stats_summary()]
			lbl.add_theme_color_override("font_color", it.get_rarity_color())

	var total_val: int = 0
	for i: int in _inv_slot_buttons.size():
		var btn: Button = _inv_slot_buttons[i]
		if i < _player.backpack.size():
			var it: LootItem = _player.backpack[i]
			total_val += it.get_sell_value()
			var code: String = "[S]" if it.slot == LootItem.SlotType.WEAPON else ("[Z]" if it.slot == LootItem.SlotType.ARMOR else "[T]")
			btn.text = "%s %s" % [code, it.item_name]
			btn.tooltip_text = "[%s] %s\n%s\nSatış: %d Altın\nSol Tık: Kuşan | Sağ Tık: Sat" % [it.get_rarity_label(), it.item_name, it.get_stats_summary(), it.get_sell_value()]
			btn.add_theme_stylebox_override("normal", _make_panel_style(COLOR_CARD, it.get_rarity_color(), 1, 4, 4.0, 2.0))
			btn.add_theme_color_override("font_color", it.get_rarity_color())
		else:
			btn.text = "—"
			btn.tooltip_text = "Boş çanta yuvası"
			btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.04, 0.04, 0.05, 0.7), COLOR_BORDER, 1, 4, 4.0, 2.0))
			btn.add_theme_color_override("font_color", COLOR_MUTED)

	if _inv_sell_all_btn != null:
		_inv_sell_all_btn.text = "Çantayı Sat (+%d Altın)" % total_val
		_inv_sell_all_btn.disabled = (total_val <= 0)


func _refresh_shop_panel() -> void:
	if _player == null or _shop_panel == null:
		return
	_shop_gold_label.text = "Mevcut Altın: %d  |  İksir: %d/%d" % [_player.gold, _player.potions, Player.MAX_POTIONS]
	_shop_potion_btn.text = "Kan İksiri (+1) — %d Altın" % Player.POTION_SHOP_COST
	_shop_potion_btn.disabled = (_player.gold < Player.POTION_SHOP_COST or _player.potions >= Player.MAX_POTIONS)
	var w_cost: int = _player.get_weapon_upgrade_cost()
	_shop_weapon_btn.text = "Silahı Bileyle (Sv.+%d → +6 Hsr) — %d Altın" % [_player.weapon_upgrade_level + 1, w_cost]
	_shop_weapon_btn.disabled = (_player.gold < w_cost)
	var a_cost: int = _player.get_armor_upgrade_cost()
	_shop_armor_btn.text = "Zırhı Pekiştir (Sv.+%d → +45 Can) — %d Altın" % [_player.armor_upgrade_level + 1, a_cost]
	_shop_armor_btn.disabled = (_player.gold < a_cost)
	_shop_gamble_btn.text = "Gizemli Ganimet (Nadir/Efsanevi) — %d Altın" % Player.GAMBLE_SHOP_COST
	_shop_gamble_btn.disabled = (_player.gold < Player.GAMBLE_SHOP_COST)
	var bp_val: int = 0
	for it: LootItem in _player.backpack:
		bp_val += it.get_sell_value()
	_shop_sell_btn.text = "Çantadaki Eşyaları Sat (+%d Altın)" % bp_val
	_shop_sell_btn.disabled = (bp_val <= 0)


func _refresh_meta() -> void:
	if _player == null or _player.arpg_hero_data == null:
		return
	_level_label.text = "Sv.%d %s" % [_player.level, _player.arpg_hero_data.display_name]
	_stats_label.text = "Hsr:%d Zrh:%.0f Altın:%d" % [
		_player._attack.damage, _player.health.armor, _player.gold
	]


func _on_equipment_changed(equipped: Dictionary) -> void:
	for slot_enum: int in _gear_labels:
		var lbl: Label = _gear_labels[slot_enum]
		var item: LootItem = equipped.get(slot_enum, null) as LootItem
		var code: String = "[S]" if slot_enum == LootItem.SlotType.WEAPON else ("[Z]" if slot_enum == LootItem.SlotType.ARMOR else "[T]")
		var slot_title: String = "Silah" if slot_enum == LootItem.SlotType.WEAPON else ("Zırh" if slot_enum == LootItem.SlotType.ARMOR else "Tılsım")
		if item == null:
			lbl.text = code
			lbl.add_theme_color_override("font_color", COLOR_MUTED)
			lbl.tooltip_text = "%s: Boş" % slot_title
		else:
			lbl.text = code + "★"
			lbl.add_theme_color_override("font_color", item.get_rarity_color())
			lbl.tooltip_text = "[%s] %s\n%s" % [item.get_rarity_label(), item.item_name, item.get_stats_summary()]
	_refresh_inventory_panel()


func _on_quest_updated(title: String, objective: String, progress_text: String, zone_hint: String) -> void:
	_quest_title_label.text = title
	_quest_obj_label.text = objective
	_quest_prog_label.text = progress_text
	_quest_zone_label.text = zone_hint


func _on_dialogue_requested(speaker: String, speaker_title: String, text: String, accent: Color) -> void:
	_dialogue_choices_row.visible = false
	_dialogue_close_btn.visible = true
	_dialogue_panel.offset_top = -205.0
	_dialogue_speaker_label.text = "%s — %s" % [speaker, speaker_title]
	_dialogue_speaker_label.add_theme_color_override("font_color", accent)
	_dialogue_text_label.text = text
	_dialogue_panel.visible = true


func _on_announcement_requested(title: String, subtitle: String, color: Color) -> void:
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner_title.text = title
	_banner_title.add_theme_color_override("font_color", color)
	_banner_sub.text = subtitle
	_banner_box.modulate.a = 0.0
	_banner_tween = create_tween()
	_banner_tween.tween_property(_banner_box, "modulate:a", 1.0, 0.3)
	_banner_tween.tween_interval(2.4)
	_banner_tween.tween_property(_banner_box, "modulate:a", 0.0, 0.6)


func _on_boss_health_changed(curr: int, max_hp: int) -> void:
	_boss_hp_bar.max_value = max_hp
	_boss_hp_bar.value = curr


func _on_boss_died() -> void:
	_boss_panel.visible = false


func _on_campaign_completed(total_kills: int, legendaries_found: int, elapsed_sec: float, lore_found: int) -> void:
	var mins: int = int(elapsed_sec / 60.0)
	var secs: int = int(elapsed_sec) % 60
	var lvl: int = _player.level if _player != null else 1
	var g: int = _player.gold if _player != null else 0
	if _victory_epilogue_label != null:
		if current_act == 3:
			_victory_epilogue_label.text = _build_trilogy_epilogue()
		elif current_act == 2:
			if CampaignState.story_flags.get("sided_vespera", false):
				_victory_epilogue_label.text = "Karanlık Orman'ın sisi aralandı! Hain Muhtar Oren ifşa edilip devrildi, Sis Cadısı Vespera ile kurduğun ittifak Sisköy'ü kurtardı ve Orman Efendisi Sylvarok arındırıldı! Sunak ardındaki ateş geçidi seni Bölüm III: Kül Dağı'na çağırıyor!"
			else:
				_victory_epilogue_label.text = "Karanlık Orman'ın sisi aralandı, Sis Cadısı Vespera susturuldu ve Orman Efendisi Sylvarok'un laneti kırıldı! Sunak ardındaki ateş geçidi seni Bölüm III: Kül Dağı'nın Zirvesi'ne çağırıyor!"
		elif current_act == 1:
			if CampaignState.story_flags.get("vaelor_spared", false):
				_victory_epilogue_label.text = "İzci Lyra kurtarıldı, Vaelor'un ruhu arındırıldı ve Kül Lordu Malakor yenildi! Vaelor'un son sözleri hâlâ aklında: Güneş'i zincirleyenler kimdi? Zümrüt geçit seni Karanlık Orman'daki gizemli Sisköy'e çağırıyor!"
			elif CampaignState.story_flags.get("vaelor_absorbed", false):
				_victory_epilogue_label.text = "İzci Lyra kurtarıldı, Vaelor'un karanlık alevi kılıcına işlendi ve Kül Lordu Malakor yenildi! Sunak ardındaki zümrüt geçit seni Karanlık Orman'daki gizemli Sisköy'e çağırıyor!"
	_victory_stats_label.text = "Seviye: %d | Öldürülen: %d | Altın: %d\nEfsanevi: %d | Kitabe: %d/4 | Süre: %02d:%02d" % [
		lvl, total_kills, g, legendaries_found, lore_found, mins, secs
	]
	get_tree().create_timer(3.2).timeout.connect(func() -> void:
		if is_instance_valid(_victory_overlay):
			_victory_overlay.visible = true
	)


func _build_trilogy_epilogue() -> String:
	var parts: Array[String] = []
	if CampaignState.story_flags.get("solar_heir", false):
		parts.append("Tutulma Kıvılcımını içine çekip Güneş Tanrısı Solarius'un tahtına oturdun — gökyüzünde artık senin iradenle yanan yeni bir güneş doğuyor.")
	else:
		parts.append("Tutulma Aynasını parçalayıp Solarius'u zincirlerinden kurtardın; yüz yıllık karanlık dağıldı ve vadilere ilk kez yumuşak bir şafak doğdu.")
	if CampaignState.story_flags.get("vaelor_spared", false):
		parts.append("Vaelor'un arınmış ruhu katedralde huzur buldu.")
	elif CampaignState.story_flags.get("vaelor_absorbed", false):
		parts.append("Vaelor'un karanlık alevi hâlâ kılıcında fısıldıyor.")
	if CampaignState.story_flags.get("sided_vespera", false):
		parts.append("Hain Muhtar Oren ifşa edilip devrildi; Sisköy, Cadı Vespera'nın korumasıyla özgürlüğüne kavuştu.")
	elif CampaignState.story_flags.get("killed_vespera", false):
		parts.append("Sisköy kurtuldu ama Muhtar Oren'in gizli yemini köyde hâlâ bir gölge gibi yaşıyor.")
	return " ".join(parts)


# ==============================================================================
# YARDIMCILAR
# ==============================================================================

func _load_portrait(path: String) -> Texture2D:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	return lbl


func _make_bar(fill_color: Color, bg_color: Color, min_height: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0.0, min_height)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = bg_color
	bg.set_corner_radius_all(2)
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.set_corner_radius_all(2)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	return bar


func _make_panel_style(bg: Color, border: Color, border_width: int, chamfer: int, pad_x: float = 8.0, pad_y: float = 5.0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(chamfer)
	style.corner_detail = 1
	style.content_margin_left = pad_x
	style.content_margin_right = pad_x
	style.content_margin_top = pad_y
	style.content_margin_bottom = pad_y
	return style
