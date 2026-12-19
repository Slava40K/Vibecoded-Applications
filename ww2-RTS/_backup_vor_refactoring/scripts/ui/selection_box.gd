class_name SelectionBox
extends Control
## Zeichnet den Auswahlrahmen beim Ziehen mit der linken Maustaste.

var _rect: Rect2 = Rect2()
var _shown: bool = false


func show_box(rect: Rect2) -> void:
	_rect = rect
	_shown = true
	queue_redraw()


func hide_box() -> void:
	_shown = false
	queue_redraw()


func _draw() -> void:
	if not _shown:
		return
	draw_rect(_rect, Color(0.45, 0.95, 0.45, 0.12), true)
	draw_rect(_rect, Color(0.55, 1.0, 0.55, 0.9), false, 1.5)
