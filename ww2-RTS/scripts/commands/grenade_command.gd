class_name GrenadeCommand
extends UnitCommand
## Befehl "Handgranate": auf einen Punkt werfen (Taste G oder Befehlsleiste,
## dann Linksklick). Je Trupp wirft der nächste geeignete Soldat, jeder
## einzeln befehligte Soldat wirft selbst; wer zu weit weg ist, läuft heran.

## Zielpunkt des Wurfs.
var point: Vector3:
	get:
		return _point

var _point: Vector3


## Erzeugt den Befehl für den Zielpunkt [param p_point].
func _init(p_point: Vector3) -> void:
	_point = p_point


## Lässt den Empfänger werfen.
func execute(receiver: OrderReceiver) -> void:
	receiver.receive_grenade(_point)


## Liefert [code]&"grenade"[/code].
func get_order_kind() -> StringName:
	return &"grenade"


## Ort des Befehls ist der Zielpunkt.
func get_order_position(_receiver: OrderReceiver) -> Vector3:
	return _point


## Liefert z. B. "Handgranate auf (10, 0, -80)".
func describe() -> String:
	return "Handgranate auf %s" % _point.round()
