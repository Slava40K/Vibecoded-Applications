class_name SquadIcon
extends Control
## Icon über einem Trupp: eigener Trupp als Rechteck, Feind als Raute, jeweils
## mit dem Zeichen seines Trupptyps (angelehnt an militärische Kartenzeichen;
## der Schützentrupp trägt das Kreuz der Infanterie).
##
## Die Farbe zeigt immer die Seite: eigene Trupps blass blau, Feinde blass rot
## ([method side_color]). Ein ausgewählter eigener Trupp bekommt zusätzlich eine
## kräftige weiße Umrandung ([method draw_selection_outline]), sind nur einzelne
## seiner Soldaten ausgewählt, eine dünne.
## Ein Linksklick auf ein eigenes Icon wählt den Trupp (Shift: dazu/weg), ein
## Rechtsklick auf ein Feind-Icon konzentriert das Feuer der Auswahl darauf.
##
## Jeder Trupptyp hat ein eigenes Zeichen (Sache von "Graphics-Modelling"):
## res://assets/ui/icons/squad_<typ>_friendly.png bzw. _hostile.png
## ([constant TEXTURE_PATTERN]). Fehlt es, gilt das allgemeine Zeichen
## ([constant TEXTURE_FRIENDLY] / [constant TEXTURE_HOSTILE]), sonst wird die
## Form gezeichnet und mit dem Kürzel des Typs beschriftet
## ([constant TYPE_MARKS]). Grafiken werden nur eingefärbt.

## Grafik je Trupptyp: Platzhalter sind Typkennung und "friendly"/"hostile".
const TEXTURE_PATTERN: String = "res://assets/ui/icons/squad_%s_%s.png"
## Allgemeine Grafik für eigene Trupps.
const TEXTURE_FRIENDLY: String = "res://assets/ui/icons/squad_friendly.png"
## Allgemeine Grafik für feindliche Trupps.
const TEXTURE_HOSTILE: String = "res://assets/ui/icons/squad_hostile.png"
## Kürzel je Trupptyp für die gezeichnete Form (Schützentrupp ohne Kürzel).
const TYPE_MARKS: Dictionary = {
	&"assault": "St", &"mg": "MG", &"at": "PzA", &"sniper": "Sf",
	&"pioneer": "Pi", &"elite": "E", &"recon": "A", &"medic": "+",
}
## Größe des Icons in Pixeln.
const ICON_SIZE: Vector2 = Vector2(40, 28)
## Farbe aller Icons des Spielers (blass blau).
const COLOR_FRIENDLY: Color = Color(0.6, 0.78, 1.0, 0.95)
## Farbe aller Icons des Gegners (blass rot).
const COLOR_HOSTILE: Color = Color(1.0, 0.6, 0.58, 0.95)
## Farbe der Umrandung bei Auswahl.
const COLOR_OUTLINE: Color = Color(1.0, 1.0, 1.0, 1.0)
## Dunkler Saum um die Umrandung, damit sie auch auf hellem Boden auffällt.
const COLOR_OUTLINE_SHADOW: Color = Color(0.0, 0.0, 0.0, 0.65)
## Breite der Umrandung in Pixeln, wenn die ganze Einheit ausgewählt ist.
const OUTLINE_FULL: float = 3.0
## Breite der Umrandung in Pixeln, wenn einzelne Soldaten ausgewählt sind.
const OUTLINE_PARTIAL: float = 1.0

## Auswahlzustände des Icons.
enum Highlight { NONE, PARTIAL, FULL }

## Dargestellter Trupp.
var _squad: Squad
## Spielersteuerung, an die Klicks gemeldet werden.
var _controller: PlayerController
## Feindlicher Trupp (Raute) statt eigener (Rechteck)?
var _hostile: bool
## Aktueller Auswahlzustand.
var _highlight: Highlight = Highlight.NONE
## Optionale Grafik oder [code]null[/code].
var _texture: Texture2D


## Erzeugt das Icon für [param squad]; [param hostile] = feindlicher Trupp.
func _init(squad: Squad, controller: PlayerController, hostile: bool) -> void:
	_squad = squad
	_controller = controller
	_hostile = hostile
	custom_minimum_size = ICON_SIZE
	size = ICON_SIZE
	mouse_filter = Control.MOUSE_FILTER_PASS
	tooltip_text = squad.get_display_name()
	_texture = texture_for(squad.get_type_id(), hostile)


## Liefert die Grafik für den Trupptyp [param type_id] (eigen oder feindlich)
## oder [code]null[/code], wenn es keine gibt.
static func texture_for(type_id: StringName, hostile: bool) -> Texture2D:
	var side := "hostile" if hostile else "friendly"
	for path: String in [TEXTURE_PATTERN % [type_id, side], TEXTURE_HOSTILE if hostile else TEXTURE_FRIENDLY]:
		if ResourceLoader.exists(path):
			return load(path)
	return null


## Liefert die Farbe der Seite: blass rot für Feinde, sonst blass blau. Gilt
## für alle Icons von Einheiten (Trupps, Panzer, einzelne Soldaten, HUD).
static func side_color(hostile: bool) -> Color:
	return COLOR_HOSTILE if hostile else COLOR_FRIENDLY


## Zeichnet auf [param canvas] die weiße Umrandung der Auswahl mit dunklem Saum
## außen um [param rect]; [param width] = Breite der weißen Linie in Pixeln,
## 0 = keine.
static func draw_selection_outline(canvas: CanvasItem, rect: Rect2, width: float) -> void:
	if width <= 0.0:
		return
	var frame := rect.grow(width / 2.0)
	canvas.draw_rect(frame, COLOR_OUTLINE_SHADOW, false, width + 3.0)
	canvas.draw_rect(frame, COLOR_OUTLINE, false, width)


## Liefert den dargestellten Trupp.
func get_squad() -> Squad:
	return _squad


## Setzt den Auswahlzustand und zeichnet neu, wenn er sich ändert.
func set_highlight(value: Highlight) -> void:
	if value != _highlight:
		_highlight = value
		queue_redraw()


## Setzt die Mitte des Icons auf den Bildschirmpunkt [param screen_pos].
func place_at(screen_pos: Vector2) -> void:
	position = (screen_pos - size / 2.0).round()


## Zeichnet Form oder Grafik in der Farbe der Seite und die Umrandung der Auswahl.
func _draw() -> void:
	var color := side_color(_hostile)
	var rect := Rect2(Vector2.ZERO, size)
	draw_selection_outline(self, rect, get_outline_width())
	if _texture:
		draw_texture_rect(_texture, rect, false, color)
		return
	var width := 1.5
	var inner := rect.grow(-3.0)
	var outline: PackedVector2Array
	if _hostile:
		var c := inner.get_center()
		var half := inner.size / 2.0
		outline = [c + Vector2(0, -half.y), c + Vector2(half.x, 0), c + Vector2(0, half.y), c + Vector2(-half.x, 0)]
	else:
		outline = [inner.position, Vector2(inner.end.x, inner.position.y), inner.end, Vector2(inner.position.x, inner.end.y)]
	draw_colored_polygon(outline, Color(color, color.a * 0.25))
	outline.append(outline[0])
	draw_polyline(outline, color, width, true)
	# Kreuz der Infanterie: Diagonalen des Rechtecks bzw. der inneren Raute.
	var cross := inner if not _hostile else inner.grow_individual(-inner.size.x * 0.25, -inner.size.y * 0.25, -inner.size.x * 0.25, -inner.size.y * 0.25)
	draw_line(cross.position, cross.end, color, width, true)
	draw_line(Vector2(cross.end.x, cross.position.y), Vector2(cross.position.x, cross.end.y), color, width, true)
	var mark: String = TYPE_MARKS.get(_squad.get_type_id() if is_instance_valid(_squad) else &"rifle", "")
	if mark != "":
		var font := ThemeDB.fallback_font
		var text_size := font.get_string_size(mark, HORIZONTAL_ALIGNMENT_CENTER, -1, 11)
		var spot := rect.get_center() + Vector2(-text_size.x / 2.0, text_size.y / 3.0)
		draw_string_outline(font, spot, mark, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 3, Color(0, 0, 0, color.a))
		draw_string(font, spot, mark, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, color)


## Liefert die Breite der weißen Umrandung zum Auswahlzustand (0 = keine).
func get_outline_width() -> float:
	match _highlight:
		Highlight.FULL:
			return OUTLINE_FULL
		Highlight.PARTIAL:
			return OUTLINE_PARTIAL
	return 0.0


## Klicks: eigener Trupp wählen, Feind angreifen.
func _gui_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button == null or not button.pressed or not is_instance_valid(_squad):
		return
	if not _hostile and button.button_index == MOUSE_BUTTON_LEFT:
		if button.shift_pressed:
			_controller.get_selection().toggle(_squad)
		else:
			_controller.get_selection().select_only(_squad)
		accept_event()
	elif _hostile and button.button_index == MOUSE_BUTTON_RIGHT and not _controller.get_selection().is_empty():
		_controller.request_attack(_squad)
		accept_event()
