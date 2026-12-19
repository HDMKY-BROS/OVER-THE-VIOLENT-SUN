class_name BackgroundData
extends Resource
## Geçmiş verisi (issue #81): seçilen beceriler sınıf becerisi sayılır.
## Yeni geçmiş = scripts/stats/data/backgrounds/ altına yeni bir .tres.

const FOLDER: String = "res://scripts/stats/data/backgrounds/"

@export var id: StringName = &""
@export var display_name: String = ""
@export var class_skills: Array[SkillDefs.Skill] = []
