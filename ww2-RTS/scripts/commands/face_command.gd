class_name FaceCommand
extends UnitCommand
## Befehl "Ausrichten": auf der Stelle zu einem Punkt drehen, ohne zu gehen
## (Strg + Rechtsklick, Taste T oder Befehlsleiste).

## Punkt, zu dem sich die Soldaten drehen.
var point: Vector3:
	get:
		return _point

var _point: Vector3


## Erzeugt den Befehl für den Punkt [param p_point].
func _init(p_point: Vector3) -> void:
	_point = p_point


## Dreht den Empfänger zum Punkt.
func execute(receiver: OrderReceiver) -> void:
	receiver.receive_face(_point)


## Liefert [code]&"face"[/code].
func get_order_kind() -> StringName:
	return &"face"


## Ort des Befehls ist der Blickpunkt.
func get_order_position(_receiver: OrderReceiver) -> Vector3:
	return _point


## Liefert z. B. "Ausrichten auf (10, 0, -80)".
func describe() -> String:
	return "Ausrichten auf %s" % _point.round()
