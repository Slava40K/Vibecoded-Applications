class_name CommandBar
extends PanelContainer
## Befehlsleiste unten rechts: alle Befehle und Haltungen per Mausklick.
##
## Oben steht, was ausgewählt ist (oder welcher Befehl auf ein Ziel wartet),
## davor die Zeichen der ausgewählten Trupps und Panzer
## ([method SquadIcon.texture_for], [method TankButton.texture_for]); darunter
## die Knöpfe. Sie zeigen nur Piktogramme ([CommandIcons]); der Name
## steht im Tooltip:
##   Bewegen, Rennen, Angreifen, Ausrichten, Hand- und Rauchgranate: warten auf einen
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
const COLUMNS: int = 6
## Abstand zum Bildschirmrand in Pixeln.
const MARGIN: float = 12.0
## Sekunden zwischen zwei Aktualisierungen der Häuserzeilen in der Auswahl.
const LOCATION_INTERVAL: float = 0.5
## Größe der Zeichen der Auswahl in Pixeln (Seitenverhältnis 10:7 wie in
## der Trupp-Leiste, kleiner, damit sie neben den Text passen).
const SELECTION_ICON_SIZE: Vector2 = Vector2(30, 21)
## Höchstzahl der Zeichen der Auswahl (mehr lassen dem Text keinen Platz).
const MAX_SELECTION_ICONS: int = 3
## Hinweis, solange ein Befehl auf sein Ziel wartet.
const PENDING_HINTS: Dictionary = {
	&"move": "Bewegen: Ziel mit Linksklick wählen (Rechtsklick oder Esc bricht ab)",
	&"run": "Rennen: Ziel mit Linksklick wählen (Rechtsklick oder Esc bricht ab)",
	&"attack": "Angreifen: entdeckten Feind anklicken (Rechtsklick oder Esc bricht ab)",
	&"face": "Ausrichten: Blickpunkt mit Linksklick wählen (Rechtsklick oder Esc bricht ab)",
	&"grenade": "Handgranate: Zielpunkt mit Linksklick wählen (Rechtsklick oder Esc bricht ab)",
	&"smoke": "Rauchgranate: Zielpunkt mit Linksklick wählen (Rechtsklick oder Esc bricht ab)",
}
## Name jedes Knopfes (Kennung des Piktogramms -> Name im Tooltip).
const BUTTON_NAMES: Dictionary = {
	&"move": "Bewegen", &"run": "Rennen", &"attack": "Angreifen", &"stop": "Halt",
	&"hold_fire": "Feuer halten", &"stand": "Stehen", &"crouch": "Hocken", &"prone": "Liegen",
	&"auto": "Auto", &"rejoin": "Eingliedern", &"build": "Stellung", &"dig": "Graben", &"clear": "Räumen",
	&"face": "Ausrichten", &"grenade": "Handgranate", &"smoke": "Rauchgranate",
}

## Spielersteuerung.
var _controller: PlayerController
## Zeile mit Auswahl oder Hinweis.
var _info: Label
## Zeichen der ausgewählten Trupps und Panzer (links neben [member _info]).
var _selection_icons: HBoxContainer
## Zuletzt angezeigte Panzer-Auswahl (zum Erkennen von Änderungen).
var _shown_tanks: Array[Tank] = []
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
## Sekunden seit der letzten Aktualisierung der Häuserzeilen.
var _since_locations: float = 0.0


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
## die Taste H oder die Trupp-Leiste ändern), zeigt die Panzer-Auswahl
## neu, wenn sie sich geändert hat (der [TankController] entsteht erst mit
## dem ersten Panzer, und zerstörte Panzer fallen ohne Signal heraus), und
## frischt die Häuserzeilen der Auswahl alle [constant LOCATION_INTERVAL]
## Sekunden auf.
func _process(delta: float) -> void:
	var selection := _controller.get_selection()
	_hold_fire_button.set_pressed_no_signal(not selection.is_empty() and selection.as_order_receiver().is_holding_fire())
	if _selected_tanks() != _shown_tanks:
		_refresh()
	_refresh_smoke_button()
	_since_locations += delta
	if _since_locations >= LOCATION_INTERVAL:
		_since_locations = 0.0
		var text := _info_text()
		if text != _info.text:
			_info.text = text


## Baut Zeilen und Knöpfe auf. Jeder Knopf zeigt nur sein Piktogramm
## ([CommandIcons]); Name, Taste und Erklärung stehen im Tooltip.
func _build() -> void:
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override(&"separation", SPACING)
	add_child(rows)
	# Zeichen und Text der Auswahl teilen sich eine Zeile, damit die Leiste
	# nicht höher wird (darüber liegt das Verstärkungsmenü).
	var info_row := _add_row(rows)
	info_row.custom_minimum_size.x = COLUMNS * BUTTON_SIZE + (COLUMNS - 1) * SPACING
	_selection_icons = HBoxContainer.new()
	_selection_icons.name = "SelectionIcons"
	_selection_icons.add_theme_constant_override(&"separation", 2)
	_selection_icons.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info_row.add_child(_selection_icons)
	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_info.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_info.add_theme_font_size_override(&"font_size", 13)
	info_row.add_child(_info)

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
			[&"grenade", "Auf den Punkt werfen (G): je Trupp der nächste Soldat mit Granate,\nEinzelne werfen selbst; wer zu weit weg ist, läuft heran"],
			[&"smoke", "Rauchwolke auf den Punkt legen (F): sperrt rund 40 s die Sicht, nur Sanitätstrupp"]]:
		var kind: StringName = spec[0]
		var button := _add_button(engineering, kind, spec[1], func() -> void: _controller.request_pending_order(kind))
		button.toggle_mode = true
		_pending_buttons[kind] = button
	_engineering_buttons.append(_add_button(engineering, &"build", "Pioniere: Sandsack-Stellung vor dem Trupp bauen (B, 20 s)",
		_controller.request_engineering.bind(Squad.TASK_BUILD)))
	_engineering_buttons.append(_add_button(engineering, &"dig", "Pioniere: Schützengraben für den Trupp ausheben (J, 40 s, nur auf offenem Gelände)\nStellung und Graben zusammen höchstens 3",
		_controller.request_engineering.bind(Squad.TASK_DIG)))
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
	var tanks := _selected_tanks()
	_shown_tanks = tanks
	_info.text = _info_text()
	_show_selection_icons(selection, tanks)
	for button in _all_buttons:
		button.disabled = selection.is_empty()
	var has_pioneers := false
	for squad in selection.get_squads():
		if is_instance_valid(squad) and squad.can_engineer():
			has_pioneers = true
	for button in _engineering_buttons:
		button.disabled = not has_pioneers
	_refresh_smoke_button()
	for kind: StringName in _pending_buttons:
		(_pending_buttons[kind] as Button).set_pressed_no_signal(kind == pending)


## Gibt den Knopf „Rauchgranate“ nur frei, solange jemand in der Auswahl noch
## eine Rauchgranate hat (der Vorrat ändert sich ohne Signal).
func _refresh_smoke_button() -> void:
	var selection := _controller.get_selection()
	var available := selection.get_soldiers().any(func(soldier: Soldier) -> bool:
		return soldier.is_alive() and soldier.get_grenadier().get_smoke_count() > 0)
	for squad in selection.get_squads():
		available = available or (is_instance_valid(squad) and squad.has_smoke())
	get_button(&"smoke").disabled = not available


## Liefert den Text über den Knöpfen: Hinweis zum wartenden Befehl oder die
## Auswahl (Trupps, Soldaten und Panzer), darunter eine Zeile je Haus, in dem ausgewählte Soldaten stecken
## (z. B. „Haus Nord bei B: 3“, siehe [method BuildingLocator.location_lines]).
func _info_text() -> String:
	var selection := _controller.get_selection()
	var pending := _controller.get_pending_order()
	if PENDING_HINTS.has(pending):
		return PENDING_HINTS[pending]
	var soldiers: Array[Soldier] = []
	for squad in selection.get_squads():
		soldiers.append_array(squad.attached_soldiers())
	for soldier in selection.get_soldiers():
		if not soldiers.has(soldier):
			soldiers.append(soldier)
	var lines := PackedStringArray(["Auswahl: " + _describe(selection, _selected_tanks())])
	lines.append_array(BuildingLocator.location_lines(soldiers))
	return "\n".join(lines)


## Liefert die ausgewählten Panzer des Spielers (leer, solange es keinen
## [TankController] gibt).
func _selected_tanks() -> Array[Tank]:
	var tanks: TankController = null
	if is_inside_tree():
		tanks = get_tree().get_first_node_in_group(TankController.GROUP) as TankController
	return tanks.get_selection().get_tanks() if tanks else ([] as Array[Tank])


## Beschreibt die Auswahl aus Trupps/Soldaten ([param selection]) und
## Panzern ([param tanks]), z. B. "Schützentrupp 1 + Panzer IV".
func _describe(selection: SelectionModel, tanks: Array[Tank]) -> String:
	var parts: PackedStringArray = []
	if not selection.is_empty():
		parts.append(selection.describe())
	if tanks.size() == 1:
		parts.append(TankButton.short_name_of(tanks[0]))
	elif tanks.size() > 1:
		parts.append("%d Panzer" % tanks.size())
	return " + ".join(parts) if not parts.is_empty() else selection.describe()


## Zeigt die Zeichen der ausgewählten Trupps und Panzer (höchstens
## [constant MAX_SELECTION_ICONS]); ohne Auswahl bleibt die Zeile leer.
func _show_selection_icons(selection: SelectionModel, tanks: Array[Tank]) -> void:
	for child in _selection_icons.get_children():
		_selection_icons.remove_child(child)
		child.queue_free()
	var textures: Array[Texture2D] = []
	for squad in selection.get_squads():
		if is_instance_valid(squad):
			textures.append(SquadIcon.texture_for(squad.get_type_id(), false))
	for tank in tanks:
		textures.append(TankButton.texture_for(TankButton.type_id_of(tank), false))
	for texture in textures.slice(0, MAX_SELECTION_ICONS):
		if texture == null:
			continue
		var rect := TextureRect.new()
		rect.texture = texture
		rect.modulate = SquadIcon.side_color(false)
		rect.custom_minimum_size = SELECTION_ICON_SIZE
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_selection_icons.add_child(rect)
	_selection_icons.visible = _selection_icons.get_child_count() > 0


## Liefert die Zeichen, die gerade für die Auswahl gezeigt werden.
func get_selection_textures() -> Array[Texture2D]:
	var result: Array[Texture2D] = []
	for child in _selection_icons.get_children():
		result.append((child as TextureRect).texture)
	return result
