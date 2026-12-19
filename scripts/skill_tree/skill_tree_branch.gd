class_name SkillTreeBranch
extends Resource
## Ağacın bir dalı ya da sınıf kökü (issue #84).
## Sınıf kökü ayrı bir .tres dosyasıdır, aynı sınıfın karakterleri paylaşır.

@export var display_name: String = ""
## Ekrandaki sıra da budur: alçak seviyeden yükseğe.
@export var nodes: Array[SkillTreeNode] = []


## Sinerji alan son aktif: en yüksek seviyede açılan. Dalda tek aktif varsa null.
func get_capstone() -> SkillTreeNode:
	var capstone: SkillTreeNode = null
	var count: int = 0
	for node: SkillTreeNode in nodes:
		if node.is_active():
			count += 1
			if capstone == null or node.get_required_level() >= capstone.get_required_level():
				capstone = node
	return capstone if count > 1 else null
