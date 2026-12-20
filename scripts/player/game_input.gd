class_name GameInput
## Oyun içi tuş atamaları. project.godot'a dokunmadan, oyun açılınca
## eksik olan eylemleri (action) ekler. Tuşlar fiziksel konuma göredir,
## yani Türkçe ve İngilizce klavyede aynı yerdedir.
##
## Bir eylem project.godot'ta (Proje Ayarları > Girdi Haritası) zaten
## tanımlıysa ona dokunulmaz. İleride tuşlar oradan değiştirilebilir.

const SKILL_ACTIONS: Array[StringName] = [&"", &"hero_skill_q", &"hero_skill_w", &"hero_skill_e", &"hero_skill_r"]

const DEFAULTS: Dictionary = {
	&"hero_skill_q": [KEY_Q],
	&"hero_skill_w": [KEY_W],
	&"hero_skill_e": [KEY_E],
	&"hero_skill_r": [KEY_R],
	&"hero_stop": [KEY_S],
	&"hero_attack_move": [KEY_A],
	&"camera_focus_hero": [KEY_SPACE, KEY_F1],
	&"character_sheet": [KEY_C],
	&"feat_picker": [KEY_V],
	&"skill_tree": [KEY_T],
	&"revive": [KEY_X],
}


## Eksik eylemleri ekler. Birden çok kez çağrılması sorun değildir.
static func ensure_actions() -> void:
	for action: StringName in DEFAULTS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for key: Key in DEFAULTS[action]:
			var event := InputEventKey.new()
			event.physical_keycode = key
			InputMap.action_add_event(action, event)
