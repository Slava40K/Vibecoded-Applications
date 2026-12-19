class_name StanceCommand
extends UnitCommand
## Befehl "Haltung": stehen, hocken, liegen oder automatisch.

## Vorgegebene Haltung ([enum Stance.Id]) oder [constant Stance.AUTOMATIC].
var stance: int:
	get:
		return _stance

var _stance: int


## Erzeugt den Befehl für die Haltung [param p_stance].
func _init(p_stance: int) -> void:
	_stance = p_stance


## Gibt dem Empfänger die Haltung vor.
func execute(receiver: OrderReceiver) -> void:
	receiver.receive_stance(_stance)


## Liefert [code]&"stance"[/code].
func get_order_kind() -> StringName:
	return &"stance"


## Liefert z. B. "Haltung: hocken".
func describe() -> String:
	return "Haltung: %s" % Stance.display_name(_stance)
