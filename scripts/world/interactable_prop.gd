class_name InteractableProp
extends StaticBody3D
## Gerçek CC0 3D modellerle etkileşimli karanlık gotik & karanlık orman dünya nesneleri:
## - QUEST_NPC:      Quaternius Cleric (Yaşlı Gözcü Kaelen / Muhtar Oren)
## - NPC_SCOUT:      Quaternius Ranger (İzci Lyra)
## - NPC_SEER:       Quaternius Wizard (Sisköy Kâhini Morwen)
## - NPC_BLACKSMITH: Quaternius Warrior (Demirci Torin)
## - LORE_STONE:     Pedestal.glb + parlayan altın Crystal1.glb kadim hikâye kitabesi
## - CHEST:          Chest_Gold.glb sandık
## - RUNE_SHRINE:    Pedestal.glb + dönen kızıl Crystal1.glb kan mührü sunağı
## - MOON_TOTEM:     Pedestal.glb + ay ışığı totemi (tıklayınca zümrüt-camgöbeği parlar)
## - HEALING_WELL:   Well.glb taş şifa çeşmesi
## - ACT_PORTAL:     Arch.glb + dönen portal_vortex.gdshader bölüm geçiş kapısı

signal interacted(prop: InteractableProp, player: Player)

enum PropType {
	QUEST_NPC,
	NPC_SCOUT,
	NPC_SEER,
	NPC_BLACKSMITH,
	LORE_STONE,
	CHEST,
	RUNE_SHRINE,
	MOON_TOTEM,
	SOLAR_BRAZIER,
	SHRINE_FRENZY,
	SHRINE_PROTECTION,
	SHRINE_GREED,
	HEALING_WELL,
	ACT_PORTAL,
}

const CLERIC_SCENE: PackedScene = preload("res://assets/models/characters/Cleric.gltf")
const RANGER_SCENE: PackedScene = preload("res://assets/models/characters/Ranger.gltf")
const WIZARD_SCENE: PackedScene = preload("res://assets/models/characters/Wizard.gltf")
const WARRIOR_SCENE: PackedScene = preload("res://assets/models/characters/Warrior.gltf")
const CHEST_SCENE: PackedScene = preload("res://assets/models/props/Chest_Gold.glb")
const PEDESTAL_SCENE: PackedScene = preload("res://assets/models/dungeon/Pedestal.glb")
const CRYSTAL_SCENE: PackedScene = preload("res://assets/models/props/Crystal1.glb")
const WELL_SCENE: PackedScene = preload("res://assets/models/props/Well.glb")
const ARCH_SCENE: PackedScene = preload("res://assets/models/dungeon/Arch.glb")
const PORTAL_SHADER: Shader = preload("res://scenes/shaders/portal_vortex.gdshader")

var prop_type: PropType = PropType.CHEST
var prop_id: String = ""
var display_title: String = ""
var is_used: bool = false
var interact_range: float = 3.5
var loot_tier: int = 1

var _label: Label3D
var _marker_label: Label3D
var _glow_node: Node3D
var _light: OmniLight3D
var _model_root: Node3D
var _time: float = 0.0
var _marker_base_y: float = 2.95


func configure(p_type: PropType, p_id: String, p_title: String, p_tier: int = 1) -> void:
	prop_type = p_type
	prop_id = p_id
	display_title = p_title
	loot_tier = p_tier
	if p_type == PropType.ACT_PORTAL:
		interact_range = 4.4


func _ready() -> void:
	add_to_group("interactables")
	_build_visual()


func _process(delta: float) -> void:
	_time += delta
	if _marker_label != null and _marker_label.visible:
		_marker_label.position.y = _marker_base_y + sin(_time * 4.0) * 0.14
	if _glow_node != null:
		if prop_type == PropType.LORE_STONE:
			var spin: float = 0.7 if is_used else 1.4
			_glow_node.rotate_y(delta * spin)
			_glow_node.position.y = 1.95 + sin(_time * 2.6) * 0.08
		elif prop_type == PropType.MOON_TOTEM:
			var spin_m: float = 2.1 if is_used else 0.55
			_glow_node.rotate_y(delta * spin_m)
			_glow_node.position.y = 2.15 + sin(_time * 2.8) * 0.09
		elif prop_type == PropType.ACT_PORTAL:
			pass
		elif not is_used:
			_glow_node.rotate_y(delta * 1.6)
			_glow_node.position.y = 2.15 + sin(_time * 3.0) * 0.1


func set_quest_marker_visible(show_marker: bool) -> void:
	if _marker_label != null:
		_marker_label.visible = show_marker


func interact(player: Player) -> void:
	if player == null or player.health.is_dead():
		return

	match prop_type:
		PropType.QUEST_NPC, PropType.NPC_SCOUT, PropType.NPC_SEER, PropType.NPC_BLACKSMITH:
			AudioManager.play_sfx("ui_click")
			interacted.emit(self, player)
		PropType.ACT_PORTAL:
			AudioManager.play_sfx("victory_sting", -3.0)
			interacted.emit(self, player)
		PropType.LORE_STONE:
			AudioManager.play_sfx("ui_click")
			if not is_used:
				is_used = true
				set_quest_marker_visible(false)
				if _light != null:
					_light.light_energy = 1.1
				if _label != null:
					_label.modulate = Color(0.76, 0.72, 0.62)
				VfxHelper.spawn_burst(get_parent(), global_position + Vector3.UP * 1.4, 1.8, Color(1.0, 0.84, 0.42), 0.45)
				VfxHelper.spawn_sparks(get_parent(), global_position + Vector3.UP * 1.6, Color(1.0, 0.88, 0.48), 8, 2.2)
			interacted.emit(self, player)
		PropType.CHEST:
			if is_used:
				return
			is_used = true
			AudioManager.play_sfx("ui_click")
			if _model_root != null:
				var tw: Tween = create_tween()
				tw.tween_property(_model_root, "scale", _model_root.scale * Vector3(1.15, 0.85, 1.15), 0.15)
				tw.tween_property(_model_root, "scale", _model_root.scale, 0.15)
			if _light != null:
				_light.light_energy = 0.0
			if _label != null:
				_label.visible = false
			VfxHelper.spawn_burst(get_parent(), global_position, 1.8, Color(1.0, 0.78, 0.25), 0.35)
			VfxHelper.spawn_sparks(get_parent(), global_position + Vector3.UP * 0.7, Color(1.0, 0.82, 0.25), 8, 2.2)
			LootDrop.spawn_gold(get_parent(), global_position, 35 + loot_tier * 20)
			LootDrop.spawn_potion(get_parent(), global_position)
			var forced_r: int = LootItem.Rarity.RARE if loot_tier >= 2 else LootItem.Rarity.MAGIC
			LootDrop.spawn_equipment(get_parent(), global_position, LootItem.roll_item(loot_tier, forced_r))
			interacted.emit(self, player)
		PropType.RUNE_SHRINE:
			if is_used:
				return
			is_used = true
			AudioManager.play_sfx("stagger_shatter")
			if _glow_node != null:
				_glow_node.visible = false
			if _light != null:
				_light.light_color = Color(0.35, 0.85, 1.0)
				_light.light_energy = 1.0
			if _label != null:
				_label.text = "Mühür Söndürüldü"
				_label.modulate = Color(0.55, 0.85, 1.0)
			VfxHelper.spawn_pillar(get_parent(), global_position, 2.2, Color(1.0, 0.28, 0.16), 0.65)
			VfxHelper.spawn_sparks(get_parent(), global_position + Vector3.UP * 1.6, Color(1.0, 0.5, 0.2), 12, 3.0)
			interacted.emit(self, player)
		PropType.MOON_TOTEM:
			if is_used:
				return
			is_used = true
			AudioManager.play_sfx("victory_sting", -5.0)
			set_quest_marker_visible(false)
			if _glow_node != null:
				_tint_emissive(_glow_node, Color(0.28, 0.98, 0.80), 4.0)
			if _light != null:
				_light.light_color = Color(0.30, 0.96, 0.80)
				_light.light_energy = 4.2
			if _label != null:
				_label.text = "Ay Işığı Totemi (Yandı)"
				_label.modulate = Color(0.45, 0.98, 0.84)
			VfxHelper.spawn_pillar(get_parent(), global_position, 2.4, Color(0.32, 0.96, 0.82), 0.7)
			VfxHelper.spawn_sparks(get_parent(), global_position + Vector3.UP * 1.7, Color(0.45, 1.0, 0.86), 14, 3.2)
			interacted.emit(self, player)
		PropType.SOLAR_BRAZIER:
			if is_used:
				return
			is_used = true
			AudioManager.play_sfx("stagger_shatter")
			set_quest_marker_visible(false)
			if _glow_node != null:
				_glow_node.visible = false
			if _light != null:
				_light.light_color = Color(0.45, 0.72, 1.0)
				_light.light_energy = 1.1
			if _label != null:
				_label.text = "Güneş Ocağı (Kırıldı)"
				_label.modulate = Color(0.65, 0.80, 0.95)
			VfxHelper.spawn_pillar(get_parent(), global_position, 2.6, Color(1.0, 0.62, 0.14), 0.7)
			VfxHelper.spawn_sparks(get_parent(), global_position + Vector3.UP * 1.8, Color(1.0, 0.78, 0.25), 14, 3.4)
			interacted.emit(self, player)
		PropType.SHRINE_FRENZY, PropType.SHRINE_PROTECTION, PropType.SHRINE_GREED:
			if is_used:
				return
			is_used = true
			AudioManager.play_sfx("victory_sting", -3.0)
			TopDownCamera.shake_active(0.28)
			set_quest_marker_visible(false)
			var buff_key: String = "frenzy" if prop_type == PropType.SHRINE_FRENZY else ("protection" if prop_type == PropType.SHRINE_PROTECTION else "greed")
			var buff_col: Color = Color(1.0, 0.68, 0.14) if prop_type == PropType.SHRINE_FRENZY else (Color(0.32, 0.80, 1.0) if prop_type == PropType.SHRINE_PROTECTION else Color(1.0, 0.88, 0.24))
			player.apply_shrine_buff(buff_key, 20.0 if buff_key == "greed" else 18.0)
			if buff_key == "greed":
				for i: int in 3:
					LootDrop.spawn_gold(get_parent(), global_position, 25 + loot_tier * 12)
			VfxHelper.spawn_pillar(get_parent(), global_position, 2.6, buff_col, 0.7)
			VfxHelper.spawn_sparks(get_parent(), global_position + Vector3.UP * 1.7, buff_col, 14, 3.2)
			if _glow_node != null:
				_glow_node.visible = false
			if _light != null:
				_light.light_energy = 0.45
			if _label != null:
				_label.text = display_title + " (Kullanıldı)"
				_label.modulate = Color(0.55, 0.55, 0.60)
			interacted.emit(self, player)
		PropType.HEALING_WELL:
			if is_used:
				return
			is_used = true
			AudioManager.play_sfx("victory_sting", -4.0)
			player.health.heal(player.health.max_health)
			player.abilities.restore_mana(player.abilities.max_mana)
			player.refill_potions()
			VfxHelper.spawn_pillar(get_parent(), global_position, 2.2, Color(0.95, 0.18, 0.24), 0.55)
			VfxHelper.spawn_floating_text(get_parent(), player.global_position + Vector3.UP * 0.5, "CAN, MANA VE İKSİRLER DOLDU!", Color(1.0, 0.45, 0.45), true)
			if _glow_node != null:
				_glow_node.visible = false
			if _light != null:
				_light.light_energy = 0.4
			if _label != null:
				_label.text = "Şifa Çeşmesi (Kullanıldı)"
				_label.modulate = Color(0.55, 0.55, 0.6)
			interacted.emit(self, player)


func _build_visual() -> void:
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 2.0 if prop_type == PropType.ACT_PORTAL else 1.05
	shape.height = 3.8 if prop_type == PropType.ACT_PORTAL else 2.2
	col.shape = shape
	col.position = Vector3(0.0, shape.height * 0.5, 0.0)
	add_child(col)

	var label_color: Color = Color(0.95, 0.88, 0.72)
	var label_y: float = 2.45
	var label_text: String = display_title

	match prop_type:
		PropType.QUEST_NPC:
			label_color = Color(1.0, 0.84, 0.30)
			label_y = 2.55
			_marker_base_y = 2.95
			var npc_rig := StylizedRig.new()
			add_child(npc_rig)
			npc_rig.bind_glb_model(
				CLERIC_SCENE,
				2.05,
				Color(0.85, 0.78, 0.72),
				["Idle_Weapon", "Idle"],
				["Walk"],
				["Staff_Attack"],
				["Spell1"],
				-24.0
			)
			_light = OmniLight3D.new()
			_light.light_color = Color(1.0, 0.70, 0.28)
			_light.light_energy = 2.6
			_light.omni_range = 9.5
			_light.position = Vector3(0.0, 2.2, 0.6)
			add_child(_light)
			_build_marker("!", Color(1.0, 0.84, 0.18), 72)

		PropType.NPC_SCOUT:
			label_color = Color(0.55, 0.94, 0.72)
			label_y = 2.45
			_marker_base_y = 2.90
			var scout_rig := StylizedRig.new()
			add_child(scout_rig)
			scout_rig.bind_glb_model(
				RANGER_SCENE,
				1.94,
				Color(0.80, 0.86, 0.76),
				["Idle", "Idle_Weapon"],
				["Run_Holding"],
				["Bow_Shoot"],
				["Bow_Draw"],
				14.0
			)
			_light = OmniLight3D.new()
			_light.light_color = Color(0.95, 0.74, 0.34)
			_light.light_energy = 2.4
			_light.omni_range = 9.5
			_light.position = Vector3(0.0, 2.1, 0.7)
			add_child(_light)
			_build_marker("!", Color(0.45, 0.95, 0.65), 72)

		PropType.NPC_SEER:
			label_color = Color(0.76, 0.56, 1.0)
			label_y = 2.60
			_marker_base_y = 3.00
			var seer_rig := StylizedRig.new()
			add_child(seer_rig)
			seer_rig.bind_glb_model(
				WIZARD_SCENE,
				2.08,
				Color(0.74, 0.62, 0.94),
				["Idle_Weapon", "Idle"],
				["Walk"],
				["Staff_Attack"],
				["Spell1"],
				18.0
			)
			_light = OmniLight3D.new()
			_light.light_color = Color(0.68, 0.42, 1.0)
			_light.light_energy = 2.6
			_light.omni_range = 10.0
			_light.position = Vector3(0.0, 2.2, 0.6)
			add_child(_light)
			_build_marker("!", Color(0.78, 0.54, 1.0), 72)

		PropType.NPC_BLACKSMITH:
			label_color = Color(1.0, 0.66, 0.32)
			label_y = 2.55
			_marker_base_y = 2.95
			var smith_rig := StylizedRig.new()
			add_child(smith_rig)
			smith_rig.bind_glb_model(
				WARRIOR_SCENE,
				2.08,
				Color(0.84, 0.66, 0.56),
				["Idle_Weapon", "Idle"],
				["Walk"],
				["Sword_Attack"],
				["Sword_Attack2"],
				-22.0
			)
			_light = OmniLight3D.new()
			_light.light_color = Color(1.0, 0.52, 0.20)
			_light.light_energy = 2.6
			_light.omni_range = 9.5
			_light.position = Vector3(0.0, 2.1, 0.7)
			add_child(_light)
			_build_marker("!", Color(1.0, 0.68, 0.24), 68)

		PropType.LORE_STONE:
			label_color = Color(1.0, 0.88, 0.52)
			label_y = 2.70
			label_text = "📜 " + display_title
			_marker_base_y = 3.10
			_spawn_glb(PEDESTAL_SCENE, Vector3.ONE * 0.70, Vector3.ZERO)
			_glow_node = _spawn_glb(CRYSTAL_SCENE, Vector3.ONE * 1.05, Vector3(0.0, 1.95, 0.0))
			_tint_emissive(_glow_node, Color(1.0, 0.80, 0.34), 2.5)
			_light = OmniLight3D.new()
			_light.light_color = Color(1.0, 0.80, 0.38)
			_light.light_energy = 2.2
			_light.omni_range = 8.5
			_light.position = Vector3(0.0, 2.0, 0.0)
			add_child(_light)
			_build_marker("✦", Color(1.0, 0.88, 0.42), 54)

		PropType.CHEST:
			label_color = Color(1.0, 0.82, 0.35)
			label_y = 1.65
			_model_root = _spawn_glb(CHEST_SCENE, Vector3.ONE * 1.15, Vector3.ZERO)
			_light = OmniLight3D.new()
			_light.light_color = Color(1.0, 0.78, 0.28)
			_light.light_energy = 1.8
			_light.omni_range = 6.5
			_light.position = Vector3(0.0, 1.2, 0.0)
			add_child(_light)

		PropType.RUNE_SHRINE:
			label_color = Color(1.0, 0.35, 0.28)
			label_y = 3.15
			_spawn_glb(PEDESTAL_SCENE, Vector3.ONE * 0.82, Vector3.ZERO)
			_glow_node = _spawn_glb(CRYSTAL_SCENE, Vector3.ONE * 1.45, Vector3(0.0, 2.15, 0.0))
			_tint_emissive(_glow_node, Color(1.0, 0.16, 0.10), 3.4)

			_light = OmniLight3D.new()
			_light.light_color = Color(1.0, 0.20, 0.14)
			_light.light_energy = 3.6
			_light.omni_range = 11.5
			_light.position = Vector3(0.0, 2.3, 0.0)
			add_child(_light)

		PropType.MOON_TOTEM:
			label_color = Color(0.55, 0.88, 1.0)
			label_y = 3.15
			_marker_base_y = 3.55
			_spawn_glb(PEDESTAL_SCENE, Vector3.ONE * 0.82, Vector3.ZERO)
			_glow_node = _spawn_glb(CRYSTAL_SCENE, Vector3.ONE * 1.40, Vector3(0.0, 2.15, 0.0))
			_tint_emissive(_glow_node, Color(0.28, 0.42, 0.65), 1.3)

			_light = OmniLight3D.new()
			_light.light_color = Color(0.40, 0.62, 0.92)
			_light.light_energy = 1.8
			_light.omni_range = 10.0
			_light.position = Vector3(0.0, 2.3, 0.0)
			add_child(_light)
			_build_marker("☾", Color(0.52, 0.92, 1.0), 58)

		PropType.SOLAR_BRAZIER:
			label_color = Color(1.0, 0.72, 0.24)
			label_y = 3.15
			_marker_base_y = 3.55
			_spawn_glb(PEDESTAL_SCENE, Vector3.ONE * 0.85, Vector3.ZERO)
			_glow_node = _spawn_glb(CRYSTAL_SCENE, Vector3.ONE * 1.55, Vector3(0.0, 2.20, 0.0))
			_tint_emissive(_glow_node, Color(1.0, 0.60, 0.12), 4.0)

			_light = OmniLight3D.new()
			_light.light_color = Color(1.0, 0.56, 0.14)
			_light.light_energy = 3.8
			_light.omni_range = 12.0
			_light.position = Vector3(0.0, 2.4, 0.0)
			add_child(_light)
			_build_marker("☀", Color(1.0, 0.78, 0.22), 58)

		PropType.SHRINE_FRENZY, PropType.SHRINE_PROTECTION, PropType.SHRINE_GREED:
			var sc_col: Color = Color(1.0, 0.68, 0.14) if prop_type == PropType.SHRINE_FRENZY else (Color(0.32, 0.84, 1.0) if prop_type == PropType.SHRINE_PROTECTION else Color(1.0, 0.90, 0.24))
			var sc_sym: String = "⚡" if prop_type == PropType.SHRINE_FRENZY else ("🛡" if prop_type == PropType.SHRINE_PROTECTION else "💰")
			label_color = sc_col
			label_y = 3.0
			_marker_base_y = 3.42
			_spawn_glb(PEDESTAL_SCENE, Vector3.ONE * 0.74, Vector3.ZERO)
			_glow_node = _spawn_glb(CRYSTAL_SCENE, Vector3.ONE * 1.32, Vector3(0.0, 2.1, 0.0))
			_tint_emissive(_glow_node, sc_col, 3.6)

			_light = OmniLight3D.new()
			_light.light_color = sc_col
			_light.light_energy = 3.2
			_light.omni_range = 10.5
			_light.position = Vector3(0.0, 2.2, 0.0)
			add_child(_light)
			_build_marker(sc_sym, sc_col, 56)

		PropType.HEALING_WELL:
			label_color = Color(1.0, 0.42, 0.45)
			label_y = 2.7
			_spawn_glb(WELL_SCENE, Vector3.ONE * 2.1, Vector3(0.0, 0.45, 0.0))
			_glow_node = _spawn_glb(CRYSTAL_SCENE, Vector3.ONE * 0.9, Vector3(0.0, 2.15, 0.0))
			_tint_emissive(_glow_node, Color(0.95, 0.14, 0.22), 3.0)

			_light = OmniLight3D.new()
			_light.light_color = Color(1.0, 0.24, 0.30)
			_light.light_energy = 2.8
			_light.omni_range = 10.5
			_light.position = Vector3(0.0, 1.8, 0.0)
			add_child(_light)

		PropType.ACT_PORTAL:
			var is_volcanic: bool = (prop_id == "act3_portal")
			var core_col: Color = Color(1.0, 0.52, 0.14, 1.0) if is_volcanic else Color(0.24, 0.98, 0.72, 1.0)
			var rim_col: Color = Color(0.86, 0.12, 0.10, 1.0) if is_volcanic else Color(0.45, 0.16, 0.88, 1.0)
			label_color = Color(1.0, 0.74, 0.28) if is_volcanic else Color(0.42, 0.98, 0.76)
			label_y = 4.6
			label_text = "🌀 " + display_title
			_marker_base_y = 5.1
			_spawn_glb(ARCH_SCENE, Vector3(1.45, 1.25, 1.35), Vector3.ZERO)
			var vortex := MeshInstance3D.new()
			var plane := PlaneMesh.new()
			plane.size = Vector2(4.2, 4.2)
			plane.orientation = PlaneMesh.FACE_Z
			var pmat := ShaderMaterial.new()
			pmat.shader = PORTAL_SHADER
			pmat.set_shader_parameter("core_color", core_col)
			pmat.set_shader_parameter("rim_color", rim_col)
			vortex.mesh = plane
			vortex.material_override = pmat
			vortex.position = Vector3(0.0, 2.35, 0.1)
			vortex.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(vortex)
			_glow_node = vortex

			_light = OmniLight3D.new()
			_light.light_color = Color(1.0, 0.52, 0.16) if is_volcanic else Color(0.32, 0.96, 0.74)
			_light.light_energy = 4.2
			_light.omni_range = 15.0
			_light.position = Vector3(0.0, 2.5, 1.0)
			add_child(_light)
			_build_marker("➤", label_color, 64)

	_label = Label3D.new()
	_label.text = label_text
	_label.modulate = label_color
	_label.outline_modulate = Color(0.03, 0.02, 0.04, 0.95)
	_label.outline_size = 9
	_label.font_size = 28
	_label.pixel_size = 0.0085
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.position = Vector3(0.0, label_y, 0.0)
	add_child(_label)


func _build_marker(symbol: String, color: Color, f_size: int) -> void:
	_marker_label = Label3D.new()
	_marker_label.text = symbol
	_marker_label.modulate = color
	_marker_label.outline_modulate = Color(0.08, 0.04, 0.02, 0.95)
	_marker_label.outline_size = 12
	_marker_label.font_size = f_size
	_marker_label.pixel_size = 0.013
	_marker_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_marker_label.no_depth_test = true
	_marker_label.position = Vector3(0.0, _marker_base_y, 0.0)
	add_child(_marker_label)


func _spawn_glb(sc: PackedScene, sc_vec: Vector3, pos: Vector3) -> Node3D:
	var inst := sc.instantiate() as Node3D
	inst.scale = sc_vec
	inst.position = pos
	add_child(inst)
	return inst


func _tint_emissive(node: Node, col: Color, energy: float) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = energy
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			(n as MeshInstance3D).material_override = mat
		for c: Node in n.get_children():
			stack.append(c)
