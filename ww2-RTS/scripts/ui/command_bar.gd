class_name CommandBar
extends PanelContainer
## Befehlsleiste unten rechts: alle Befehle und Haltungen per Mausklick.
##
## Oben steht, was ausgewählt ist (oder welcher Befehl auf ein Ziel wartet),
## darunter die Knöpfe:
##   Bewegen, Rennen, Angreifen: warten auf einen Linksklick in die Welt
##   Stehen, Hocken, Liegen, Auto: Haltung (Auto = Soldaten wählen selbst)
##   Feuer halten: umschalten      Halt: sofort stehen bleiben
##   Eingliedern: eigenständige Soldaten folgen wieder ihrem Trupp (R)
##   Stellung, Räumen: Pionierarbeit (B, N; nur Pioniertrupps)
##
## Entwurfsmuster: Ansicht im [b]Mediator[/b] [PlayerController]: Die Leiste
## erteilt keine Befehle selbst, sondern meldet Wünsche (request_*). Sie hört
## auf [signal PlayerController.selection_changed] und
## [signal PlayerController.pending_order_changed] (Observer).

## Breite eines Knopfes in Pixeln.
const BUTTON_WIDTH: float = 86.0
## Abstand zum Bildschirmrand in Pixeln.
const MARGIN: float = 12.0
## Hinweis, solange ein Befehl auf sein Ziel wartet.
const PENDING_HINTS: Dictionary = {
	&"move": "Bewegen: Ziel mit Linksklick wählen (Rechtsklick oder Esc bricht ab)",
	&"run": "Rennen: Ziel mit Linksklick wählen (Rechtsklick oder Esc bricht ab)",
	&"attack": "Angreifen: entdeckten Feind anklicken (Rechtsklick oder Esc bricht ab)",
}

## Spielersteuerung.
var _controller: PlayerController
## Zeile mit Auswahl oder Hinweis.
var _info: Label
## Knöpfe der Befehle, die auf ein Ziel warten (Befehl -> Knopf).
var _pending_buttons: Dictionary = {}
## Knopf "Feuer halten" (zeigt den aktuellen Zustand).
var _hold_fire_button: Button
## Alle Knöpfe (werden ohne Auswahl gesperrt).
var _all_buttons: Array[Button] = []
## Knöpfe der Pionierarbeit (nur mit einem Pioniertrupp in der Auswahl frei).
var _engineering_buttons: Array[Button] = []


## Erzeugt die Leiste für [param controller].
func _init(controller: PlayerController) -> void:
	_controller = controller
	name = "CommandBar"
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_right = -MARGIN
	offset_bottom = -MARGIN
	_build()


## Abonniert Auswahl und wartende Befehle und zeigt den Anfangszustand.
func _ready() -> void:
	_controller.selection_changed.connect(_refresh)
	_controller.pending_order_changed.connect(_refresh.unbind(1))
	_refresh()


## Hält den Knopf "Feuer halten" aktuell (der Zustand kann sich auch über
## die Taste H oder die Trupp-Leiste ändern).
func _process(_delta: float) -> void:
	var selection := _controller.get_selection()
	_hold_fire_button.set_pressed_no_signal(not selection.is_empty() and selection.as_order_receiver().is_holding_fire())


## Baut Zeilen und Knöpfe auf.
func _build() -> void:
	var rows := VBoxContainer.new()
	add_child(rows)
	_info = Label.new()
	rows.add_child(_info)

	var orders := HBoxContainer.new()
	rows.add_child(orders)
	for spec: Array in [[&"move", "Bewegen", "Ziel per Linksklick (sonst: Rechtsklick)"],
			[&"run", "Rennen", "Ziel per Linksklick (sonst: Doppel-Rechtsklick)"],
			[&"attack", "Angreifen", "Feind per Linksklick (sonst: Rechtsklick auf Feind)"]]:
		var kind: StringName = spec[0]
		var button := _add_button(orders, spec[1], spec[2], func() -> void: _controller.request_pending_order(kind))
		button.toggle_mode = true
		_pending_buttons[kind] = button
	_add_button(orders, "Halt", "Sofort stehen bleiben", _controller.request_stop)
	_hold_fire_button = _add_button(orders, "Feuer halten", "Nicht von selbst schießen (H)", _controller.request_toggle_hold_fire)
	_hold_fire_button.toggle_mode = true

	var stances := HBoxContainer.new()
	rows.add_child(stances)
	for spec: Array in [[Stance.Id.STAND, "Stehen", "Aufrecht (V)"], [Stance.Id.CROUCH, "Hocken", "Geduckt (C)"],
			[Stance.Id.PRONE, "Liegen", "Flach am Boden (X)"], [Stance.AUTOMATIC, "Auto", "Soldaten wählen die Haltung selbst"]]:
		var stance: int = spec[0]
		_add_button(stances, spec[1], spec[2], func() -> void: _controller.request_stance(stance))
	_add_button(stances, "Eingliedern", "Einzeln befehligte Soldaten folgen wieder dem Trupp (R)", _controller.request_rejoin)

	var engineering := HBoxContainer.new()
	rows.add_child(engineering)
	_engineering_buttons.append(_add_button(engineering, "Stellung", "Pioniere: Feldstellung vor dem Trupp bauen (B, höchstens 3)",
		_controller.request_engineering.bind(Squad.TASK_BUILD)))
	_engineering_buttons.append(_add_button(engineering, "Räumen", "Pioniere: Bäume und Zäune im Umkreis von 12 m räumen (N)",
		_controller.request_engineering.bind(Squad.TASK_CLEAR)))


## Legt einen Knopf mit [param text] und Hinweis [param tooltip] in
## [param row] an, der [param action] auslöst, und liefert ihn.
func _add_button(row: HBoxContainer, text: String, tooltip: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tooltip
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(BUTTON_WIDTH, 0)
	button.pressed.connect(action)
	row.add_child(button)
	_all_buttons.append(button)
	return button


## Zeigt Auswahl oder Hinweis, sperrt ohne Auswahl alle Knöpfe und markiert
## den wartenden Befehl.
func _refresh() -> void:
	var selection := _controller.get_selection()
	var pending := _controller.get_pending_order()
	_info.text = PENDING_HINTS.get(pending, "Auswahl: " + selection.describe())
	for button in _all_buttons:
		button.disabled = selection.is_empty()
	var has_pioneers := false
	for squad in selection.get_squads():
		if is_instance_valid(squad) and squad.can_engineer():
			has_pioneers = true
	for button in _engineering_buttons:
		button.disabled = not has_pioneers
	for kind: StringName in _pending_buttons:
		(_pending_buttons[kind] as Button).set_pressed_no_signal(kind == pending)
