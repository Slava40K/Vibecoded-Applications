class_name EdgeScroller
extends RefCounted
## Liefert eine Verschieberichtung, wenn die Maus den Bildschirmrand berührt.

## Viewport, dessen Mausposition ausgewertet wird.
var _viewport: Viewport
## Breite des Randbereichs in Pixeln.
var _margin_px: int


## Erzeugt den Dienst für [param viewport] mit Randbreite [param margin_px].
func _init(viewport: Viewport, margin_px: int) -> void:
	_viewport = viewport
	_margin_px = margin_px


## Liefert die Richtung (x: links/rechts, y: vor/zurück, je -1 bis 1) oder
## [constant Vector2.ZERO], wenn das Fenster keinen Fokus hat oder die Maus
## außerhalb liegt.
func get_input() -> Vector2:
	if not DisplayServer.window_is_focused():
		return Vector2.ZERO
	var rect := _viewport.get_visible_rect()
	var mouse := _viewport.get_mouse_position()
	if not rect.has_point(mouse):
		return Vector2.ZERO
	var direction := Vector2.ZERO
	if mouse.x <= _margin_px:
		direction.x -= 1.0
	elif mouse.x >= rect.size.x - _margin_px:
		direction.x += 1.0
	if mouse.y <= _margin_px:
		direction.y -= 1.0
	elif mouse.y >= rect.size.y - _margin_px:
		direction.y += 1.0
	return direction
