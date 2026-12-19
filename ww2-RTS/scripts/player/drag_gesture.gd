class_name DragGesture
extends RefCounted
## Verfolgt eine Maustasten-Geste vom Drücken bis zum Loslassen und
## unterscheidet Klick und Ziehen.
##
## Wird für die linke Taste (Auswahlrahmen) und die rechte Taste
## (Blickrichtung) gleichermaßen verwendet (Wiederverwendung statt Kopie).

## Ab dieser Mausbewegung in Pixeln gilt die Geste als Ziehen.
const DRAG_THRESHOLD_PX: float = 6.0

## [code]true[/code], solange die Taste gedrückt ist.
var _active: bool = false
## Bildschirmposition beim Drücken.
var _start: Vector2


## Beginnt die Geste an [param screen_pos].
func begin(screen_pos: Vector2) -> void:
	_active = true
	_start = screen_pos


## Bricht die Geste ab.
func cancel() -> void:
	_active = false


## Beendet die Geste. Liefert [code]false[/code], wenn keine aktiv war.
func end() -> bool:
	var was_active := _active
	_active = false
	return was_active


## Liefert [code]true[/code], solange die Taste gedrückt ist.
func is_active() -> bool:
	return _active


## Liefert die Startposition auf dem Bildschirm.
func get_start() -> Vector2:
	return _start


## Liefert [code]true[/code], wenn [param screen_pos] weit genug vom Start entfernt ist.
func is_drag(screen_pos: Vector2) -> bool:
	return screen_pos.distance_to(_start) >= DRAG_THRESHOLD_PX


## Liefert das (positive) Rechteck vom Start bis [param screen_pos].
func rect_to(screen_pos: Vector2) -> Rect2:
	return Rect2(_start, screen_pos - _start).abs()
