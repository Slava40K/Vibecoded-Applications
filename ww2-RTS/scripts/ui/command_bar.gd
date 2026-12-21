class_name CommandBar
extends PanelContainer
## Befehlsleiste unten rechts: alle Befehle und Haltungen per Mausklick.
##
## Oben steht, was ausgewählt ist (oder welcher Befehl auf ein Ziel wartet),
## darunter die Knöpfe. Sie zeigen nur Piktogramme ([CommandIcons]); der Name
## steht im Tooltip:
##   Bewegen, Rennen, Angreifen, Ausrichten, Handgranate: warten auf einen
##     Linksklick in die Welt
##   Stehen, Hocken, Liegen, Auto: Haltung (Auto = Soldaten wählen selbst)
##   Feuer halten: umschalten      Halt: sofort stehen bleiben
##   Eingliedern: eigenständige Soldaten folgen wieder ihrem Trupp (R)
##   Stellung, Räumen: Pionierarbeit (B, N; nur Pioniertrupps)
##
## Entwurfsmuster: Ansicht im [b]Mediator[/b] [PlayerController]: Die Leiste
## erteilt keine Befehle selbst, sondern meldet Wünsche (request_*). Sie hört
## auf [signal PlayerController.selection_changed] und
## [signal PlayerController.pending_order_changed] (Observer).

## Kantenlänge eines Knopfes in Pixeln (Knöpfe zeigen nur ein Piktogramm).
const BUTTON_SIZE: float = 44.0
## Abstand zwischen den Knöpfen in Pixeln.
const SPACING: int = 4
## Knöpfe je Zeile (bestimmt die Breite der Leiste).
const COLUMNS: int = 5
## Abstand zum Bildschirmrand in Pixeln.
const MARGIN: float = 12.0
## Hinweis, solange ein Befehl auf sein Ziel wartet.
const PENDING_HINTS: Dictionary = {
	&"move": "Bewegen: Ziel mit Linksklick wählen (Rechtsklick oder Esc bricht ab)",
	&"run": "Rennen: Ziel mit Linksklick wählen (Rechtsklick oder Esc bricht ab)",
	&"attack": "Angreifen: entdeckten Feind anklicken (Rechtsklick oder Esc bricht ab)",
	&"face": "Ausrichten: Blickpunkt mit Linksklick wählen (Rechtsklick oder Esc bricht ab)",
	&"grenade": "Handgranate: Zielpunkt mit Linksklick wählen (Rechtsklick oder Esc bricht ab)",
}
## Name jedes Knopfes (Kennung des Piktogramms -> Name im Tooltip).
const BUTTON_NAMES: Dictionary = {
	&"move": "Bewegen", &"run": "Rennen", &"attack": "Angreifen", &"stop": "Halt",
	&"hold_fire": "Feuer halten", &"stand": "Stehen", &"crouch": "Hocken", &"prone": "Liegen",
	&"auto": "Auto", &"rejoin": "Eingliedern", &"build": "Stellung", &"clear": "Räumen",
	&"face": "Ausrichten", &"grenade": "Handgranate",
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
## Knöpfe nach Kennung (Kennung des Piktogramms -> Knopf).
var _buttons_by_id: Dictionary = {}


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


## Baut Zeilen und Knöpfe auf. Jeder Knopf zeigt nur sein Piktogramm
## ([CommandIcons]); Name, Taste und Erklärung stehen im Tooltip.
func _build() -> void:
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override(&"separation", SPACING)
	add_child(rows)
	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size.x = COLUMNS * BUTTON_SIZE + (COLUMNS - 1) * SPACING
	_info.add_theme_font_size_override(&"font_size", 13)
	rows.add_child(_info)

	var orders := _add_row(rows)
	for spec: Array in [[&"move", "Ziel per Linksklick (sonst: Rechtsklick)"],
			[&"run", "Ziel per Linksklick (sonst: Doppel-Rechtsklick)"],
			[&"attack", "Feind per Linksklick (sonst: Rechtsklick auf Feind)"]]:
		var kind: StringName = spec[0]
		var button := _add_button(orders, kind, spec[1], func() -> void: _controller.request_pending_order(kind))
		button.toggle_mode = true
		_pending_buttons[kind] = button
	_add_button(orders, &"stop", "Sofort stehen bleiben", _controller.request_stop)
	_hold_fire_button = _add_button(orders, &"hold_fire", "Nicht von selbst schießen (H)", _controller.request_toggle_hold_fire)
	_hold_fire_button.toggle_mode = true

	var stances := _add_row(rows)
	for spec: Array in [[&"stand", Stance.Id.STAND, "Aufrecht (V)"], [&"crouch", Stance.Id.CROUCH, "Geduckt (C)"],
			[&"prone", Stance.Id.PRONE, "Flach am Boden (X)"], [&"auto", Stance.AUTOMATIC, "Soldaten wählen die Haltung selbst"]]:
		var stance: int = spec[1]
		_add_button(stances, spec[0], spec[2], func() -> void: _controller.request_stance(stance))
	_add_button(stances, &"rejoin", "Einzeln befehligte Soldaten folgen wieder dem Trupp (R)", _controller.request_rejoin)

	var engineering := _add_row(rows)
	for spec: Array in [[&"face", "Auf der Stelle zum Punkt drehen, ohne zu gehen (T; sonst: Strg + Rechtsklick)"],
			[&"grenade", "Auf den Punkt werfen (G): je Trupp der nächste Soldat mit Granate,\nEinzelne werfen selbst; wer zu weit weg ist, läuft heran"]]:
		var kind: StringName = spec[0]
		var button := _add_button(engineering, kind, spec[1], func() -> void: _controller.request_pending_order(kind))
		button.toggle_mode = true
		_pending_buttons[kind] = button
	_engineering_buttons.append(_add_button(engineering, &"build", "Pioniere: Feldstellung vor dem Trupp bauen (B, höchstens 3)",
		_controller.request_engineering.bind(Squad.TASK_BUILD)))
	_engineering_buttons.append(_add_button(engineering, &"clear", "Pioniere: Bäume und Zäune im Umkreis von 12 m räumen (N)",
		_controller.request_engineering.bind(Squad.TASK_CLEAR)))


## Legt eine Knopfzeile in [param rows] an und liefert sie.
func _add_row(rows: VBoxContainer) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", SPACING)
	rows.add_child(row)
	return row


## Legt in [param row] einen quadratischen Knopf mit dem Piktogramm
## [param id] an, der [param action] auslöst, und liefert ihn. Der Tooltip
## nennt den Namen des Befehls und darunter [param tooltip].
func _add_button(row: HBoxContainer, id: StringName, tooltip: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = String(id)
	button.icon = CommandIcons.texture(id)
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	button.tooltip_text = "%s\n%s" % [BUTTON_NAMES[id], tooltip]
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(BUTTON_SIZE, BUTTON_SIZE)
	button.pressed.connect(action)
	row.add_child(button)
	_all_buttons.append(button)
	_buttons_by_id[id] = button
	return button


## Liefert den Knopf mit der Kennung [param id] (z. B. [code]&"move"[/code],
## siehe [constant BUTTON_NAMES]) oder [code]null[/code].
func get_button(id: StringName) -> Button:
	return _buttons_by_id.get(id)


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
