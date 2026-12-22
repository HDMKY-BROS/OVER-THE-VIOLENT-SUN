extends Node
## Metin kontrolü (issue #145): bütün feat, ağaç, yetenek (HUD), karakter ekranı ve seviye atlama
## açıklamalarını savaş testi haritasındaki gerçek kahramanla üretir. Eksik kalıp, boş metin ya da doldurulmamış {ad} varsa hata verir.
## Yeni SkillModifier.Effect, FeatData.Behavior ya da yetenek ekleyince çalıştır:
##
##   godot --headless --path . res://scripts/tools/check_tooltips.tscn
##
## "-- --liste" eklenirse bütün metinleri de yazar. Çıkış kodu: 0 sorun yok, 1 hata var.

const MAP_PATH: String = "res://scenes/maps/combat_test_01.tscn"

var _errors: PackedStringArray = []
var _count: int = 0
var _show_list: bool = false


func _ready() -> void:
	_show_list = OS.get_cmdline_user_args().has("--liste")
	_run.call_deferred()


func _run() -> void:
	_check_enums()
	var map: Node = (load(MAP_PATH) as PackedScene).instantiate()
	get_tree().root.add_child(map)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var player := map.get_node("Player") as Player
	for hero: ArpgHeroData in HeroCatalog.get_all_heroes():
		player.apply_hero(hero, true)
		_check_numbers(player)
		for level: int in [1, StatRules.get_rules().max_level]:
			AllyBot.setup_build(player, level)
			_check_hero(player, "%s, seviye %d" % [hero.display_name, level])
	for error: String in _errors:
		printerr("HATA: " + error)
	print("Metin kontrolü: %d açıklama, %d hata" % [_count, _errors.size()])
	get_tree().quit(0 if _errors.is_empty() else 1)


func _check_enums() -> void:
	for effect: SkillModifier.Effect in SkillModifier.Effect.values():
		var effect_name: String = SkillModifier.Effect.find_key(effect)
		if not TooltipText.EFFECTS.has(effect):
			_errors.append("SkillModifier.Effect.%s için TooltipText.EFFECTS'te kalıp yok" % effect_name)
			continue
		for value: float in [0.25, -0.25]:
			_check_text(effect_name, TooltipText._explain(TooltipText.describe_effect(effect, value), {}))


## Kitin tablosundaki her yeteneğin metni olmalı.
func _check_numbers(player: Player) -> void:
	for skill: ArpgSkillData in player.arpg_hero_data.skills:
		var is_passive: bool = skill.target_type == ArpgSkillData.TargetType.PASSIVE
		if not (TooltipText.PASSIVES if is_passive else TooltipText.SKILLS).has(skill.id):
			_errors.append("%s için TooltipText.%s'te metin yok" % [skill.id, "PASSIVES" if is_passive else "SKILLS"])


func _check_hero(player: Player, title: String) -> void:
	_print("\n===== %s =====" % title)
	for feat: FeatData in FeatData.get_all():
		var info: Dictionary = TooltipText.describe_feat(player, feat)
		if (info["main"] as PackedStringArray).is_empty() and feat.pending_text.is_empty():
			_errors.append("%s: etkisi yazmıyor" % feat.display_name)
		_check_text("Feat: " + feat.display_name, TooltipText.to_bbcode(info))
	for branch: SkillTreeBranch in player.stat_block.tree.data.get_all_branches():
		for node: SkillTreeNode in branch.nodes:
			var info: Dictionary = TooltipText.describe_node(player, node)
			if (info["main"] as PackedStringArray).is_empty():
				_errors.append("%s: etkisi yazmıyor" % node.display_name)
			_check_text("%s: %s %d/%d" % [branch.display_name, node.display_name, player.stat_block.tree.get_rank(node), node.max_rank],
				TooltipText.to_bbcode(info))
			if not node.is_active():
				continue
			var details: String = "\n".join(info["more"])
			if not details.contains("Mana: ") or not (info.has("cost") or details.contains("Bekleme: ")):
				_errors.append("%s: mana ya da bekleme yazmıyor" % node.display_name)
			_check_aura(player, node.display_name, details)
			for tier: int in SkillTreeState.TIER_COUNT:
				for choice: int in node.get_upgrades(tier).size():
					_check_text("  %s, %s" % [SkillTreeRules.TIER_NAMES[tier], node.get_upgrades(tier)[choice].display_name],
						TooltipText.describe_upgrade(player, node, tier, choice))


	_check_hud(player)
	_check_sheet(player)
	_check_card(player)


## Hasar aurası olan kahramanda (Solarion) her aktif yeteneğin ayrıntısında aura satırı olmalı, diğerlerinde olmamalı.
func _check_aura(player: Player, title: String, details: String) -> void:
	var has_aura: bool = player.arpg_hero_data.aura_type == ArpgHeroData.AuraType.DAMAGE
	if details.contains("Hasar aurası") != has_aura:
		_errors.append("%s: hasar aurası satırı %s" % [title, "yok" if has_aura else "olmamalıydı"])


## Alt HUD: pasif ve takılı yetenekler.
func _check_hud(player: Player) -> void:
	for slot: int in SkillTreeState.SLOT_COUNT:
		var skill: ArpgSkillData = player.abilities.get_skill(slot)
		if skill == null:
			continue
		var info: Dictionary = TooltipText.describe_skill(player, slot)
		if info.is_empty():
			_errors.append("HUD %s: ipucu boş" % skill.display_name)
			continue
		if slot == 0 and player.arpg_hero_data.aura_type != ArpgHeroData.AuraType.NONE and not TooltipText.to_bbcode(info).contains("Aura"):
			_errors.append("HUD %s: kahramanın aurası yazmıyor" % skill.display_name)
		var details: String = "\n".join(info["more"])
		if slot > 0:
			_check_aura(player, "HUD " + skill.display_name, details)
			if not details.contains("Mana: ") or not details.contains("Bekleme: ") or not info.has("synergy"):
				_errors.append("HUD %s: mana, bekleme ya da ağaç bonusu yazmıyor" % skill.display_name)
		_check_text("HUD: " + skill.display_name, TooltipText.to_bbcode(info))


## Karakter ekranı: statlar, savaş satırları, beceriler.
func _check_sheet(player: Player) -> void:
	for stat: StatRules.Stat in StatRules.Stat.values():
		_check_text("C: " + StatRules.STAT_NAMES[stat], TooltipText.to_bbcode(TooltipText.describe_stat(player, stat)))
	for row: StringName in CharacterSheet.COMBAT_ROWS:
		_check_text("C: " + row, TooltipText.to_bbcode(TooltipText.describe_combat_row(player, row)))
	for skill: SkillDefs.Skill in SkillDefs.Skill.values():
		_check_text("C: " + SkillDefs.NAMES[skill], TooltipText.to_bbcode(TooltipText.describe_ability(player, skill)))


## Seviye atlama kartı: her seviye tek tek ve hepsi birden.
func _check_card(player: Player) -> void:
	var top: int = player.stat_block.level
	for from_level: int in range(1, top):
		var text: String = TooltipText.to_bbcode(TooltipText.describe_level_up(player, from_level))
		_check_text("Seviye kartı %d → %d" % [from_level, top], text)
		if not text.contains("ağaç puanı (T)") or not text.contains("Can +"):
			_errors.append("Seviye kartı %d → %d: can ya da ağaç puanı yazmıyor" % [from_level, top])


func _check_text(title: String, text: String) -> void:
	_count += 1
	var plain: String = RegEx.create_from_string("\\[/?(color|font_size)[^\\]]*\\]").sub(text, "", true)
	if plain.strip_edges().is_empty() or plain.begins_with("?") or plain.begins_with("\n"):
		_errors.append("%s: metin boş" % title)
	for leftover: String in ["{", "}", "<", ">", "%s", "%d"]:
		if plain.contains(leftover):
			_errors.append("%s: \"%s\" metinde kalmış: %s" % [title, leftover, plain])
	# Sıfıra bölme gibi bozuk hesaplar ("manan" gibi kelimelere takılmasın).
	if RegEx.create_from_string("(?<!\\p{L})(nan|inf)(?!\\p{L})").search(plain) != null:
		_errors.append("%s: bozuk sayı: %s" % [title, plain])
	_print("%s\n    %s" % [title, plain.replace("\n", "\n    ")])


func _print(text: String) -> void:
	if _show_list:
		print(text)
