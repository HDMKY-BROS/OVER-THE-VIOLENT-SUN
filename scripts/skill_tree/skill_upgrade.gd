class_name SkillUpgrade
extends Resource
## Aktif yeteneğin bir kademe seçeneği (issue #84), ör. bronz: "3 hedefe seker".

@export var display_name: String = ""
@export_multiline var description: String = ""
@export var modifiers: Array[SkillModifier] = []
