class_name DebugTools
extends Node
## Vorübergehende Testwerkzeuge, bis es echten Beschuss gibt.
##
##   Strg + Linksklick auf Baum oder Zaun: umwerfen
##
## Die Hilfe (F1) liegt seit dem Refactoring im [HelpPanel].

## Strahltests von der Maus in die Welt.
var _raycaster: ScreenRaycaster


## Erzeugt den Strahldienst.
func _ready() -> void:
	_raycaster = ScreenRaycaster.new(get_viewport())


## Strg + Linksklick wirft das getroffene zerstörbare Objekt um.
func _unhandled_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button and button.pressed and button.button_index == MOUSE_BUTTON_LEFT and button.ctrl_pressed:
		_knock_down_at(button.position)


## Wirft das zerstörbare Objekt unter [param screen_pos] in Blickrichtung um.
func _knock_down_at(screen_pos: Vector2) -> void:
	var hit := _raycaster.cast(screen_pos, PhysicsLayers.ALL, 2000.0)
	if hit.is_hit and hit.collider is Destructible:
		(hit.collider as Destructible).knock_down(hit.direction)
