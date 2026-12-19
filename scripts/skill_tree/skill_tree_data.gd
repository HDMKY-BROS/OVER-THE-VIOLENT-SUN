class_name SkillTreeData
extends Resource
## Bir karakterin yetenek ağacı (issue #84): ortak sınıf kökü + karaktere ait dallar.
## Yeni karakter: yeni bir .tres yap, sınıf kökünü göster, HeroCatalog'da skill_tree'ye ver.

@export var class_root: SkillTreeBranch
@export var branches: Array[SkillTreeBranch] = []
## Seviye 1'de ilk puanı bedava gelen aktif düğüm.
@export var starting_node: StringName = &""


## Sınıf kökü ve dallar, ekrandaki sırayla.
func get_all_branches() -> Array[SkillTreeBranch]:
	var result: Array[SkillTreeBranch] = []
	if class_root != null:
		result.append(class_root)
	result.append_array(branches)
	return result


## Tanınmayan id için null döner.
func find_node(node_id: StringName) -> SkillTreeNode:
	for branch: SkillTreeBranch in get_all_branches():
		for node: SkillTreeNode in branch.nodes:
			if node.id == node_id:
				return node
	return null


func find_branch_of(node: SkillTreeNode) -> SkillTreeBranch:
	for branch: SkillTreeBranch in get_all_branches():
		if branch.nodes.has(node):
			return branch
	return null
