class_name SelectionBox
extends Control
## Zeichnet den Auswahlrahmen beim Ziehen mit der linken Maustaste.
##
## Reine Ansicht ohne eigene Logik; gesteuert vom [PlayerController].

## Füllfarbe des Rahmens.
const FILL_COLOR: Color = Color(0.45, 0.95, 0.45, 0.12)
## Randfarbe des Rahmens.
const BORDER_COLOR: Color = Color(0.55, 1.0, 0.55, 0.9)
## Randbreite in Pixeln.
const BORDER_WIDTH: float = 1.5

## Aktuelles Rechteck in Bildschirmkoordinaten.
var _rect: Rect2 = Rect2()
## [code]true[/code], solange der Rahmen sichtbar ist.
var _shown: bool = false


## Zeigt den Rahmen mit dem Rechteck [param rect].
func show_box(rect: Rect2) -> void:
	_rect = rect
	_shown = true
	queue_redraw()


## Blendet den Rahmen aus.
func hide_box() -> void:
	_shown = false
	queue_redraw()


## Zeichnet Füllung und Rand.
func _draw() -> void:
	if not _shown:
		return
	draw_rect(_rect, FILL_COLOR, true)
	draw_rect(_rect, BORDER_COLOR, false, BORDER_WIDTH)
