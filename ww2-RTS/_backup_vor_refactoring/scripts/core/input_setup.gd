extends Node
## Registriert beim Start alle Tastenbelegungen des Spiels.
## Belegungen stehen hier im Code statt in project.godot, damit sie
## leicht lesbar und versionierbar sind. Später ersetzbar durch ein Optionsmenü.

const KEY_ACTIONS: Dictionary = {
	"cam_forward": [KEY_W, KEY_UP],
	"cam_back": [KEY_S, KEY_DOWN],
	"cam_left": [KEY_A, KEY_LEFT],
	"cam_right": [KEY_D, KEY_RIGHT],
	"cam_rotate_left": [KEY_Q],
	"cam_rotate_right": [KEY_E],
	"cam_fast": [KEY_SHIFT],
	"toggle_help": [KEY_F1],
	"stance_stand": [KEY_V],
	"stance_crouch": [KEY_C],
	"stance_prone": [KEY_X],
	"select_squad_1": [KEY_1],
	"select_squad_2": [KEY_2],
	"select_squad_3": [KEY_3],
	"select_squad_4": [KEY_4],
}


func _enter_tree() -> void:
	for action: String in KEY_ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key: Key in KEY_ACTIONS[action]:
			var ev := InputEventKey.new()
			# physical_keycode = Position auf der Tastatur, funktioniert auf QWERTZ und QWERTY gleich.
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
