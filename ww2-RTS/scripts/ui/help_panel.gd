class_name HelpPanel
extends PanelContainer
## Hilfefenster mit der Tastenbelegung; F1 blendet es ein und aus.


## Schaltet die Sichtbarkeit bei der Aktion "toggle_help" um.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_help"):
		visible = not visible
		get_viewport().set_input_as_handled()
