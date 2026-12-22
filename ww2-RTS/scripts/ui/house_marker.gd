class_name HouseMarker
extends Control
## Kleines Zeichen über einem Haus, in dem Soldaten eines eigenen Trupps
## stecken: ein Haus-Piktogramm mit der Nummer des Trupps und daneben die
## Zahl seiner Soldaten in diesem Haus.
##
## Ist ein Trupp auf mehrere Häuser verteilt, hängt sein Trupp-Icon über der
## Mitte aller Soldaten, also oft zwischen den Häusern. Diese Zeichen zeigen,
## wo die Soldaten wirklich sind (siehe [HouseMarkerLayer]). Linksklick wählt
## genau diese Soldaten aus, Shift + Linksklick nimmt sie dazu oder heraus.
## Sind alle ausgewählt, leuchtet das Zeichen auf.

## Größe des Zeichens in Pixeln.
const ICON_SIZE: Vector2 = Vector2(40, 22)
## Farbe im Ruhezustand.
const COLOR_IDLE: Color = Color(0.9, 0.88, 0.8, 0.8)
## Farbe, wenn alle Soldaten des Zeichens ausgewählt sind (wie [SquadIcon]).
const COLOR_SELECTED: Color = Color(1.0, 0.9, 0.45, 0.97)
## Schriftgröße der Zahlen.
const FONT_SIZE: int = 12

## Trupp, zu dem die Soldaten gehören.
var _squad: Squad
## Haus, in dem sie stecken.
var _building: Node3D
## Spielersteuerung, an die Klicks gemeldet werden.
var _controller: PlayerController
## Soldaten des Trupps in diesem Haus.
var _soldiers: Array[Soldier] = []
## Sind alle Soldaten ausgewählt?
var _selected: bool = false
## Kurzzeichen des Trupps (z. B. "1").
var _tag: String


## Erzeugt das Zeichen für die Soldaten von [param squad] in [param building].
func _init(squad: Squad, building: Node3D, controller: PlayerController) -> void:
	_squad = squad
	_building = building
	_controller = controller
	custom_minimum_size = ICON_SIZE
	size = ICON_SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	var squad_name := squad.get_display_name()
	_tag = squad_name.left(1) if not squad_name.is_empty() else ""


## Liefert den Trupp.
func get_squad() -> Squad:
	return _squad


## Liefert das Haus.
func get_building() -> Node3D:
	return _building


## Liefert die Soldaten, die das Zeichen zählt und auswählt.
func get_soldiers() -> Array[Soldier]:
	var result: Array[Soldier] = []
	for soldier in _soldiers:
		if is_instance_valid(soldier) and soldier.is_alive():
			result.append(soldier)
	return result


## Liefert die angezeigte Zahl der Soldaten.
func get_count() -> int:
	return get_soldiers().size()


## Übernimmt die Soldaten in diesem Haus und den Namen des Hauses (Tooltip).
func set_soldiers(soldiers: Array[Soldier], house_name: String) -> void:
	var changed := soldiers.size() != _soldiers.size()
	_soldiers = soldiers.duplicate()
	var squad_name := _squad.get_display_name() if is_instance_valid(_squad) else ""
	tooltip_text = "%s: %d (%s)\nKlick: diese Soldaten auswählen, Shift + Klick: dazu/weg" \
		% [house_name, _soldiers.size(), squad_name]
	if changed:
		queue_redraw()


## Setzt den Auswahlzustand und zeichnet neu, wenn er sich ändert.
func set_selected(value: bool) -> void:
	if value != _selected:
		_selected = value
		queue_redraw()


## Liefert [code]true[/code], wenn das Zeichen hervorgehoben ist.
func is_selected() -> bool:
	return _selected


## Prüft, ob alle Soldaten des Zeichens in [param selection] stecken (einzeln
## oder über ihren ganz ausgewählten Trupp).
func covered_by(selection: SelectionModel) -> bool:
	var soldiers := get_soldiers()
	if soldiers.is_empty():
		return false
	if selection.has(_squad):
		return true
	var chosen := selection.get_soldiers()
	for soldier in soldiers:
		if not chosen.has(soldier):
			return false
	return true


## Setzt die Mitte des Zeichens auf den Bildschirmpunkt [param screen_pos].
func place_at(screen_pos: Vector2) -> void:
	position = (screen_pos - size / 2.0).round()


## Zeichnet Haus-Piktogramm mit Truppnummer und daneben die Anzahl.
func _draw() -> void:
	var color := COLOR_SELECTED if _selected else COLOR_IDLE
	var width := 2.0 if _selected else 1.25
	var rect := Rect2(Vector2.ZERO, size).grow(-1.0)
	draw_rect(rect, Color(0.05, 0.05, 0.04, 0.55 if _selected else 0.4))
	draw_rect(rect, color, false, width)
	# Haus: Giebel über einem Rechteck.
	var left := rect.position.x + 3.0
	var right := left + 16.0
	var eave := rect.position.y + 8.5
	var bottom := rect.end.y - 3.0
	var house := PackedVector2Array([Vector2(left, bottom), Vector2(left, eave), Vector2((left + right) / 2.0, rect.position.y + 2.5),
		Vector2(right, eave), Vector2(right, bottom), Vector2(left, bottom)])
	draw_polyline(house, color, width, true)
	var font := ThemeDB.fallback_font
	if not _tag.is_empty():
		var tag_size := font.get_string_size(_tag, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE - 3)
		draw_string(font, Vector2((left + right - tag_size.x) / 2.0, bottom - 1.5), _tag, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE - 3, color)
	var count := str(get_count())
	var spot := Vector2(right + 4.0, rect.get_center().y + FONT_SIZE * 0.36)
	draw_string_outline(font, spot, count, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 3, Color(0, 0, 0, color.a))
	draw_string(font, spot, count, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, color)


## Linksklick wählt genau diese Soldaten (Shift: dazu/weg).
func _gui_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button == null or not button.pressed or button.button_index != MOUSE_BUTTON_LEFT:
		return
	var soldiers := get_soldiers()
	if soldiers.is_empty():
		return
	var selection := _controller.get_selection()
	if button.shift_pressed:
		_toggle_in(selection, soldiers)
	else:
		selection.set_selection([] as Array[Squad], soldiers)
	accept_event()


## Nimmt [param soldiers] zur Auswahl dazu oder, wenn schon alle ausgewählt
## sind, heraus. Ein ganz ausgewählter Trupp wird dafür in Einzelsoldaten
## aufgelöst (wie [method SelectionModel.toggle_soldier]).
func _toggle_in(selection: SelectionModel, soldiers: Array[Soldier]) -> void:
	var squads := selection.get_squads()
	var chosen := selection.get_soldiers()
	var remove := covered_by(selection)
	if squads.has(_squad):
		squads.erase(_squad)
		for member in _squad.attached_soldiers():
			if not chosen.has(member):
				chosen.append(member)
	for soldier in soldiers:
		if remove:
			chosen.erase(soldier)
		elif not chosen.has(soldier):
			chosen.append(soldier)
	selection.set_selection(squads, chosen)
