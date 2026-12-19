class_name RejoinCommand
extends UnitCommand
## Befehl "Eingliedern": eigenständige (einzeln befehligte) Soldaten folgen
## wieder den Befehlen ihres Trupps.


## Gliedert die Soldaten des Empfängers wieder ein.
func execute(receiver: OrderReceiver) -> void:
	receiver.receive_rejoin()


## Liefert [code]&"rejoin"[/code].
func get_order_kind() -> StringName:
	return &"rejoin"


## Liefert "Eingliedern".
func describe() -> String:
	return "Eingliedern"
