extends Node
## Autoload "InputSetup": registriert beim Start alle Tastenbelegungen.
##
## Entwurfsmuster: [b]Singleton[/b] (Autoload). Die Belegungen stehen im Code
## statt in project.godot, damit sie lesbar und versionierbar sind. Ein
## späteres Optionsmenü kann [constant KEY_ACTIONS] ersetzen.
##
## Es werden physische Tastenpositionen verwendet; dadurch liegen die Tasten
## auf QWERTZ- und QWERTY-Tastaturen an derselben Stelle.

## Aktionsname -> Liste der Tasten, die die Aktion auslösen.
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
	"hold_fire": [KEY_H],
	"toggle_fog_of_war": [KEY_F8],
	"toggle_sandbox": [KEY_F7],
	"next_weather": [KEY_F6],
	"next_daytime": [KEY_F5],
	"cancel_order": [KEY_ESCAPE],
	"rejoin_squad": [KEY_R],
	"face_order": [KEY_T],
	"grenade_order": [KEY_G],
	"smoke_order": [KEY_F],
	"select_squad_1": [KEY_1],
	"select_squad_2": [KEY_2],
	"select_squad_3": [KEY_3],
	"select_squad_4": [KEY_4],
	"select_squad_5": [KEY_5],
	"select_squad_6": [KEY_6],
	"build_fortification": [KEY_B],
	"dig_trench": [KEY_J],
	"clear_obstacles": [KEY_N],
}

## Anzahl der Schnelltasten für die Truppauswahl ("select_squad_1" bis "_6",
## passend zur Höchstzahl der Trupps je Seite).
const SQUAD_HOTKEY_COUNT: int = 6


## Registriert die Belegungen, bevor irgendein anderer Knoten Eingaben liest.
func _enter_tree() -> void:
	for action: String in KEY_ACTIONS:
		_register_action(action, KEY_ACTIONS[action])


## Liefert den Aktionsnamen der Truppauswahl-Taste mit Index [param index] (ab 0).
func squad_hotkey_action(index: int) -> String:
	return "select_squad_%d" % (index + 1)


## Legt [param action] an (falls nötig) und verknüpft sie mit [param keys].
func _register_action(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for key: Key in keys:
		var event := InputEventKey.new()
		event.physical_keycode = key
		InputMap.action_add_event(action, event)
