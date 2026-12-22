class_name SmokeGrenadeCommand
extends GrenadeCommand
## Befehl "Rauchgranate": eine Rauchwolke auf einen Punkt legen (Taste F oder
## Befehlsleiste, dann Linksklick). Wer wirft, regelt der Empfänger wie bei
## [GrenadeCommand].


## Lässt den Empfänger eine Rauchgranate werfen.
func execute(receiver: OrderReceiver) -> void:
	receiver.receive_smoke(point)


## Liefert [code]&"smoke"[/code].
func get_order_kind() -> StringName:
	return &"smoke"


## Liefert z. B. "Rauchgranate auf (10, 0, -80)".
func describe() -> String:
	return "Rauchgranate auf %s" % point.round()
