class_name SkillTreeState
extends RefCounted
## Oyuncunun ağaçtaki seçimleri (issue #84): basılan puanlar, kademeler ve Q/W/E/R'ye takılanlar.
## StatBlock.tree'de durur. Ağaç puanı beceri puanından (StatBlock.skill_points) ayrıdır.
##
## Ağ notu: oyunun doğrusudur, sadece sunucuda değişir (çağıran multiplayer.is_server()
## kontrolü yapar). Kahramanın sahibinde gösterim için kopyası vardır (StatSync).

const SLOT_COUNT: int = 5
const TIER_COUNT: int = 3
const NO_CHOICE: int = -1

var data: SkillTreeData
## Düğüm id -> basılan puan. Başlangıç yeteneğinin bedava puanı da içindedir.
var tree_ranks: Dictionary[StringName, int] = {}
## Aktif düğüm id -> [bronz, gümüş, altın] seçimi: 0, 1 ya da NO_CHOICE.
var tree_upgrades: Dictionary[StringName, PackedInt32Array] = {}
## Yuva (1 = Q ... 4 = R) -> düğüm id. Boş: yetenek yok. 0 kullanılmaz (P ağaçtan bağımsız).
var equipped_skills: Array[StringName] = []
## Eşyadan gelen ek puanlar: düğüm id -> puan. Gücü artırır ama sinerjiye ve kademelere
## sayılmaz. Eşya henüz yok, hep boş.
var item_ranks: Dictionary[StringName, int] = {}
## Şartı bozulduğu için puanı geri verilen düğümlerin adları. Sadece uzar, ekran yenilerini gösterir.
var dropped_nodes: PackedStringArray = PackedStringArray()


## Karakterin ağacı yoksa null döner.
static func create_for(tree_data: SkillTreeData) -> SkillTreeState:
	if tree_data == null:
		return null
	var state := SkillTreeState.new()
	state.data = tree_data
	state.reset()
	return state


## Bütün puanları, kademeleri ve takılı yetenekleri geri verir. Başlangıç yeteneği açık kalır.
func reset() -> void:
	tree_ranks.clear()
	tree_upgrades.clear()
	equipped_skills.resize(SLOT_COUNT)
	equipped_skills.fill(&"")
	var start: SkillTreeNode = data.find_node(data.starting_node)
	if start != null:
		tree_ranks[start.id] = 1
		_auto_equip(start)


# --- Puanlar ---

func get_rank(node: SkillTreeNode) -> int:
	return tree_ranks.get(node.id, 0)


## Eşya puanları dahil. Alınmamış düğümü eşya açmaz.
func get_effective_rank(node: SkillTreeNode) -> int:
	var rank: int = get_rank(node)
	return rank + int(item_ranks.get(node.id, 0)) if rank > 0 else 0


func get_points_spent() -> int:
	var spent: int = 0
	for node_id: StringName in tree_ranks:
		spent += tree_ranks[node_id] - _get_free_rank(node_id)
	return spent


func _get_free_rank(node_id: StringName) -> int:
	return 1 if node_id == data.starting_node else 0


## Düğümün tutmayan şartları, oyuncuya gösterilecek yazıyla. Boş: hepsi tamam.
func get_missing(node: SkillTreeNode, block: StatBlock) -> PackedStringArray:
	var missing: PackedStringArray = []
	if node.id == data.starting_node:
		return missing
	if block.level < node.get_required_level():
		missing.append("Seviye %d gerekli" % node.get_required_level())
	for node_id: StringName in node.required_nodes:
		if tree_ranks.get(node_id, 0) <= 0:
			var required: SkillTreeNode = data.find_node(node_id)
			missing.append("%s gerekli" % (required.display_name if required != null else String(node_id)))
	if node.required_stat_value > 0 and block.get_stat(node.required_stat) < node.required_stat_value:
		missing.append("%s %d gerekli, sende %d" % [
			StatRules.STAT_NAMES[node.required_stat], node.required_stat_value, block.get_stat(node.required_stat)])
	if node.exclusive_group != &"":
		for node_id: StringName in tree_ranks:
			var other: SkillTreeNode = data.find_node(node_id)
			if other != null and other != node and other.exclusive_group == node.exclusive_group:
				missing.append("Ya bu ya şu: %s alındı" % other.display_name)
	return missing


## Düğüme neden puan basılamadığı. Boş: basılabilir.
func get_blockers(node: SkillTreeNode, block: StatBlock) -> PackedStringArray:
	var rank: int = get_rank(node)
	if rank >= node.max_rank:
		return ["En fazla puanda"]
	var blockers: PackedStringArray = get_missing(node, block)
	if blockers.is_empty() and rank >= node.get_rank_cap(block.level):
		blockers.append("Sonraki puan seviye %d'de" % (node.get_required_level() + rank))
	if block.get_tree_points_left() <= 0:
		blockers.append("Ağaç puanın yok")
	return blockers


func add_point(node: SkillTreeNode, block: StatBlock) -> bool:
	if node == null or not get_blockers(node, block).is_empty():
		return false
	tree_ranks[node.id] = get_rank(node) + 1
	if tree_ranks[node.id] == 1 and node.is_active():
		_auto_equip(node)
	return true


## Seviye ya da stat düşünce kurala uymayan puanları geri verir. Düğüm düşünce ona bağlı olanlar da düşer.
func drop_invalid(block: StatBlock) -> void:
	# Her adım en az bir puan siler, bu yüzden döngü biter.
	while _drop_one_invalid(block):
		pass
	for node_id: StringName in tree_upgrades.keys():
		_trim_upgrades(node_id)
	for slot: int in range(1, SLOT_COUNT):
		if not tree_ranks.has(equipped_skills[slot]):
			equipped_skills[slot] = &""


func _drop_one_invalid(block: StatBlock) -> bool:
	var ids: Array[StringName] = tree_ranks.keys()
	# En son alınandan başlar.
	ids.reverse()
	for node_id: StringName in ids:
		var node: SkillTreeNode = data.find_node(node_id)
		if node == null:
			_set_rank(node_id, 0)
			return true
		if not get_missing(node, block).is_empty():
			_set_rank(node_id, 0)
			return true
		if tree_ranks[node_id] > node.get_rank_cap(block.level):
			_set_rank(node_id, node.get_rank_cap(block.level))
			return true
	if block.get_tree_points_left() < 0:
		for node_id: StringName in ids:
			if tree_ranks[node_id] > _get_free_rank(node_id):
				_set_rank(node_id, tree_ranks[node_id] - 1)
				return true
	return false


func _set_rank(node_id: StringName, rank: int) -> void:
	var node: SkillTreeNode = data.find_node(node_id)
	var node_name: String = node.display_name if node != null else String(node_id)
	if not dropped_nodes.has(node_name) or dropped_nodes[-1] != node_name:
		dropped_nodes.append(node_name)
	if rank > 0:
		tree_ranks[node_id] = rank
	else:
		tree_ranks.erase(node_id)


# --- Kademeler ---

## Seçilen seçenek: 0, 1 ya da NO_CHOICE.
func get_upgrade_choice(node: SkillTreeNode, tier: int) -> int:
	return tree_upgrades[node.id][tier] if tree_upgrades.has(node.id) else NO_CHOICE


## Kademenin neden seçilemediği. Boş: seçilebilir.
func get_upgrade_blocker(node: SkillTreeNode, tier: int) -> String:
	if get_upgrade_choice(node, tier) != NO_CHOICE:
		return "Seçildi"
	var needed: int = SkillTreeRules.get_rules().upgrade_ranks[tier]
	if get_rank(node) < needed:
		return "%d puan gerekli" % needed
	if tier > 0 and get_upgrade_choice(node, tier - 1) == NO_CHOICE:
		return "Önce %s seç" % SkillTreeRules.TIER_NAMES[tier - 1]
	return ""


func choose_upgrade(node: SkillTreeNode, tier: int, choice: int) -> bool:
	if node == null or not node.is_active() or tier < 0 or tier >= TIER_COUNT:
		return false
	if choice < 0 or choice >= node.get_upgrades(tier).size() or not get_upgrade_blocker(node, tier).is_empty():
		return false
	var choices: PackedInt32Array = tree_upgrades.get(node.id, _empty_choices())
	choices[tier] = choice
	tree_upgrades[node.id] = choices
	return true


func _empty_choices() -> PackedInt32Array:
	return PackedInt32Array([NO_CHOICE, NO_CHOICE, NO_CHOICE])


## Puanı artık yetmeyen kademeleri geri verir.
func _trim_upgrades(node_id: StringName) -> void:
	if not tree_ranks.has(node_id):
		tree_upgrades.erase(node_id)
		return
	var choices: PackedInt32Array = tree_upgrades[node_id]
	for tier: int in TIER_COUNT:
		if tree_ranks[node_id] < SkillTreeRules.get_rules().upgrade_ranks[tier]:
			choices[tier] = NO_CHOICE
	tree_upgrades[node_id] = choices


# --- Q / W / E / R ---

func can_equip(node: SkillTreeNode, slot: int) -> bool:
	if node == null or not node.is_active() or get_rank(node) <= 0 or slot < 1 or slot >= SLOT_COUNT:
		return false
	return node.is_ultimate() == (slot == SkillTreeNode.SkillKey.R)


## Yeteneği tuşa takar. Tuş doluysa iki yetenek yer değiştirir.
func equip(node: SkillTreeNode, slot: int) -> bool:
	if not can_equip(node, slot) or equipped_skills[slot] == node.id:
		return false
	var old_slot: int = equipped_skills.find(node.id)
	if old_slot > 0:
		equipped_skills[old_slot] = equipped_skills[slot]
	equipped_skills[slot] = node.id
	return true


## Yeni açılan yeteneği kendi tuşuna, doluysa ilk boş tuşa takar.
func _auto_equip(node: SkillTreeNode) -> void:
	if equipped_skills.has(node.id):
		return
	var slots: Array[int] = [node.default_key]
	slots.append_array([1, 2, 3, 4])
	for slot: int in slots:
		if equipped_skills[slot] == &"" and can_equip(node, slot):
			equipped_skills[slot] = node.id
			return


func get_equipped(slot: int) -> SkillTreeNode:
	return data.find_node(equipped_skills[slot]) if equipped_skills[slot] != &"" else null


# --- Etkiler ---

## Pasiflerin kahramana verdiği toplam, ör. Effect.HEALTH.
func sum_hero(effect: SkillModifier.Effect) -> float:
	var total: float = 0.0
	for branch: SkillTreeBranch in data.get_all_branches():
		total += _sum_passives(branch, effect)
	return total


## Bir aktife işleyen toplam: sınıf kökü + kendi dalının pasifleri + seçilen kademeler.
func sum_skill(node: SkillTreeNode, effect: SkillModifier.Effect) -> float:
	var branch: SkillTreeBranch = data.find_branch_of(node)
	var total: float = _sum_passives(branch, effect)
	if data.class_root != null and branch != data.class_root:
		total += _sum_passives(data.class_root, effect)
	for tier: int in TIER_COUNT:
		var choice: int = get_upgrade_choice(node, tier)
		if choice != NO_CHOICE:
			total += _sum_modifiers(node.get_upgrades(tier)[choice].modifiers, effect)
	return total


## Puan basılmış arınma düğümünün temizlediği etkiler. Boş: arınma yok.
func get_cleanses() -> Array[HeroStatusEffects.Kind]:
	for node_id: StringName in tree_ranks:
		var node: SkillTreeNode = data.find_node(node_id)
		if node != null and tree_ranks[node_id] > 0 and not node.cleanses.is_empty():
			return node.cleanses
	return []


func _sum_passives(branch: SkillTreeBranch, effect: SkillModifier.Effect) -> float:
	var total: float = 0.0
	for node: SkillTreeNode in branch.nodes:
		if not node.is_active():
			total += _sum_modifiers(node.modifiers, effect) * float(get_effective_rank(node))
	return total


func _sum_modifiers(modifiers: Array[SkillModifier], effect: SkillModifier.Effect) -> float:
	var total: float = 0.0
	for modifier: SkillModifier in modifiers:
		if modifier.effect == effect:
			total += modifier.value
	return total


## Oran türündeki etkinin çarpanı.
func get_skill_multiplier(node: SkillTreeNode, effect: SkillModifier.Effect) -> float:
	return maxf(1.0 + sum_skill(node, effect), SkillTreeRules.get_rules().min_multiplier)


## Dalın son aktifine, dalın diğer aktiflerindeki puanlardan gelen bonus (0.5 = +%50).
## Eşyadan gelen puanlar bilerek sayılmaz (get_rank).
func get_synergy(node: SkillTreeNode) -> float:
	var branch: SkillTreeBranch = data.find_branch_of(node)
	if branch.get_capstone() != node:
		return 0.0
	var points: int = 0
	for other: SkillTreeNode in branch.nodes:
		if other.is_active() and other != node:
			points += get_rank(other)
	return float(points) * SkillTreeRules.get_rules().synergy_per_rank


## Yetenek gücünün çarpanı: puan × sinerji × pasif ve kademeler.
func get_power_multiplier(node: SkillTreeNode) -> float:
	var extra_ranks: int = maxi(get_effective_rank(node) - 1, 0)
	return (1.0 + float(extra_ranks) * SkillTreeRules.get_rules().damage_per_rank) \
		* (1.0 + get_synergy(node)) * get_skill_multiplier(node, SkillModifier.Effect.DAMAGE)


## Bekleme süresinin çarpanı: puan uzatır, ustalık ve kademeler kısaltır.
func get_cooldown_multiplier(node: SkillTreeNode) -> float:
	var extra_ranks: int = maxi(get_effective_rank(node) - 1, 0)
	return (1.0 + float(extra_ranks) * SkillTreeRules.get_rules().cooldown_per_rank) \
		* get_skill_multiplier(node, SkillModifier.Effect.COOLDOWN)


## Yeteneğin ağaçla değişmiş kopyası. Kahramanın asıl verisine dokunmaz.
func create_tuned_skill(node: SkillTreeNode, base: ArpgSkillData, slot: int) -> ArpgSkillData:
	var skill := base.duplicate() as ArpgSkillData
	skill.key_label = SkillTreeNode.SkillKey.find_key(slot)
	skill.cooldown *= get_cooldown_multiplier(node)
	skill.mana_cost *= get_skill_multiplier(node, SkillModifier.Effect.MANA_COST)
	skill.cast_range *= get_skill_multiplier(node, SkillModifier.Effect.RANGE)
	skill.radius *= get_skill_multiplier(node, SkillModifier.Effect.RADIUS)
	return skill


# --- Kayıt (BuildStorage) ve co-op (StatSync) ---

func to_dictionary() -> Dictionary:
	var ranks: Dictionary = {}
	for node_id: StringName in tree_ranks:
		ranks[String(node_id)] = tree_ranks[node_id]
	var upgrades: Dictionary = {}
	for node_id: StringName in tree_upgrades:
		upgrades[String(node_id)] = Array(tree_upgrades[node_id])
	var equipped: Array[String] = []
	for node_id: StringName in equipped_skills:
		equipped.append(String(node_id))
	return {"ranks": ranks, "upgrades": upgrades, "equipped": equipped}


## İstemcide çalışır: sunucunun to_dictionary'sini aynen kopyalar. Kural kontrolü ve kendiliğinden
## takma yoktur, yoksa istemci sunucuda boş olan bir yuvayı dolu gösterebilirdi.
func copy_from(saved: Dictionary) -> void:
	tree_ranks.clear()
	for node_id: String in saved["ranks"]:
		tree_ranks[StringName(node_id)] = saved["ranks"][node_id]
	tree_upgrades.clear()
	for node_id: String in saved["upgrades"]:
		tree_upgrades[StringName(node_id)] = PackedInt32Array(saved["upgrades"][node_id])
	for slot: int in SLOT_COUNT:
		equipped_skills[slot] = StringName(saved["equipped"][slot])


## Kayıttan yükler. Dosya elle değiştirilmiş olabilir: kurala uymayan her şey atlanır.
func load_dictionary(saved: Dictionary, block: StatBlock) -> void:
	reset()
	var ranks: Variant = saved.get("ranks")
	if ranks is Dictionary:
		for key: Variant in ranks:
			var node: SkillTreeNode = data.find_node(StringName(str(key)))
			var rank: int = _to_int(ranks[key])
			if node != null and rank > 0:
				tree_ranks[node.id] = mini(rank, node.max_rank)
			elif node == null:
				dropped_nodes.append(str(key))
	drop_invalid(block)

	var upgrades: Variant = saved.get("upgrades")
	if upgrades is Dictionary:
		for key: Variant in upgrades:
			var choices: Variant = upgrades[key]
			if choices is Array:
				for tier: int in mini((choices as Array).size(), TIER_COUNT):
					choose_upgrade(data.find_node(StringName(str(key))), tier, _to_int(choices[tier]))

	var equipped: Variant = saved.get("equipped")
	if equipped is Array:
		equipped_skills.fill(&"")
		for slot: int in range(1, mini((equipped as Array).size(), SLOT_COUNT)):
			equip(data.find_node(StringName(str(equipped[slot]))), slot)
	# Takılı olmayan yetenek boş tuşa yerleşir.
	for node_id: StringName in tree_ranks:
		var node: SkillTreeNode = data.find_node(node_id)
		if node.is_active():
			_auto_equip(node)


## JSON'da sayılar float gelir. Tam sayı değilse -1 döner.
static func _to_int(value: Variant) -> int:
	if not (value is float or value is int):
		return -1
	var number := float(value)
	return int(number) if number == floorf(number) and absf(number) <= 1000.0 else -1
