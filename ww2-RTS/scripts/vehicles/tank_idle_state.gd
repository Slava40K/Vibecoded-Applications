class_name TankIdleState
extends TankOrderState
## Kein Befehl: Der Panzer steht und bekämpft, was er sieht (außer bei Feuerverbot).


## Liefert [code]&"idle"[/code].
func get_kind() -> StringName:
	return &"idle"
