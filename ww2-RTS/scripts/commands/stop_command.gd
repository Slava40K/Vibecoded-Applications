class_name StopCommand
extends UnitCommand
## Befehl "Halt": alle Empfänger bleiben sofort stehen.


## Lässt den Empfänger stehen bleiben.
func execute(receiver: OrderReceiver) -> void:
	receiver.receive_stop()


## Liefert [code]&"stop"[/code].
func get_order_kind() -> StringName:
	return &"stop"


## Liefert "Halt".
func describe() -> String:
	return "Halt"
