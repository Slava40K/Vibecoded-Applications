class_name SoldierIcon
extends Control
## Kleines Icon über einem eigenständigen eigenen Soldaten (siehe
## [method Soldier.set_detached]): ein schmales Rechteck mit Punkt (Zeichen
## für eine Einzelperson) und der Nummer seines Trupps, blass blau wie alle
## Icons des Spielers ([method SquadIcon.side_color]).
##
## Das Trupp-Icon hängt über der Mitte der Soldaten, die Truppbefehlen
## folgen; eigenständige Soldaten wären darunter kaum zu finden. Dieses Icon
## macht sie sichtbar und auswählbar: Linksklick wählt nur diesen Soldaten,
## Shift + Linksklick nimmt ihn dazu oder heraus. Ausgewählt bekommt es eine
## weiße Umrandung.
##
## Liegt unter [constant TEXTURE] eine Grafik (Sache von "Graphics-Modelling"),
## wird sie statt der gezeichneten Form verwendet und nur eingefärbt.

## Optionale Grafik.
const TEXTURE: String = "res://assets/ui/icons/soldier_detached.png"
## Größe des Icons in Pixeln.
const ICON_SIZE: Vector2 = Vector2(26, 20)
## Breite der weißen Umrandung in Pixeln, wenn der Soldat ausgewählt ist.
const OUTLINE_SELECTED: float = 2.0
## Schriftgröße der Truppnummer.
const FONT_SIZE: int = 11

## Dargestellter Soldat.
var _soldier: Soldier
## Spielersteuerung, an die Klicks gemeldet werden.
var _controller: PlayerController
## Ist der Soldat ausgewählt?
var _selected: bool = false
## Kurzzeichen des Trupps (z. B. "1").
var _tag: String
## Optionale Grafik oder [code]null[/code].
var _texture: Texture2D


## Erzeugt das Icon für [param soldier].
func _init(soldier: Soldier, controller: PlayerController) -> void:
	_soldier = soldier
	_controller = controller
	custom_minimum_size = ICON_SIZE
	size = ICON_SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	var squad := soldier.get_squad()
	var squad_name := squad.get_display_name() if squad else ""
	_tag = squad_name.left(1) if not squad_name.is_empty() else ""
	tooltip_text = "Eigenständig (%s)\nKlick: auswählen, Shift + Klick: dazu/weg, R: eingliedern" % squad_name
	if ResourceLoader.exists(TEXTURE):
		_texture = load(TEXTURE)


## Liefert den dargestellten Soldaten.
func get_soldier() -> Soldier:
	return _soldier


## Liefert die Breite der weißen Umrandung (0 = nicht ausgewählt).
func get_outline_width() -> float:
	return OUTLINE_SELECTED if _selected else 0.0


## Setzt den Auswahlzustand und zeichnet neu, wenn er sich ändert.
func set_selected(value: bool) -> void:
	if value != _selected:
		_selected = value
		queue_redraw()


## Setzt die Mitte des Icons auf den Bildschirmpunkt [param screen_pos].
func place_at(screen_pos: Vector2) -> void:
	position = (screen_pos - size / 2.0).round()


## Zeichnet Form oder Grafik in der Farbe der Seite und die Umrandung der Auswahl.
func _draw() -> void:
	var color := SquadIcon.side_color(false)
	var rect := Rect2(Vector2.ZERO, size)
	SquadIcon.draw_selection_outline(self, rect, get_outline_width())
	if _texture:
		draw_texture_rect(_texture, rect, false, color)
		return
	var inner := rect.grow(-2.0)
	draw_rect(inner, Color(0.05, 0.1, 0.15, 0.45))
	draw_rect(inner, color, false, 1.25)
	draw_circle(Vector2(inner.position.x + 7.0, inner.get_center().y), 3.0, color)
	if not _tag.is_empty():
		var font := ThemeDB.fallback_font
		var baseline := Vector2(inner.position.x + 13.0, inner.get_center().y + FONT_SIZE * 0.36)
		draw_string(font, baseline, _tag, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, color)


## Linksklick wählt den Soldaten (Shift: dazu/weg).
func _gui_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button == null or not button.pressed or button.button_index != MOUSE_BUTTON_LEFT:
		return
	if not is_instance_valid(_soldier) or not _soldier.is_alive():
		return
	if button.shift_pressed:
		_controller.get_selection().toggle_soldier(_soldier)
	else:
		_controller.get_selection().select_soldier_only(_soldier)
	accept_event()
