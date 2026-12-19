class_name AttackCommand
extends UnitCommand
## Befehl "Feuer konzentrieren": alle Schützen bevorzugen den Zieltrupp,
## sobald sie einen seiner Soldaten sehen. Hebt "Feuer halten" auf.

## Zieltrupp, schwach gehalten (der Befehl hält den Trupp nicht am Leben).
var _target_ref: WeakRef


## Erzeugt den Befehl gegen den Trupp [param target].
func _init(target: Squad) -> void:
	_target_ref = weakref(target)


## Liefert den Zieltrupp oder [code]null[/code], wenn er nicht mehr existiert.
func get_target() -> Squad:
	var target: Squad = _target_ref.get_ref()
	return target


## Nur ausführbar, solange der Zieltrupp existiert und noch jemand lebt.
func is_executable() -> bool:
	var target := get_target()
	return target != null and target.get_alive_strength() > 0


## Gibt dem Empfänger den Zieltrupp vor.
func execute(receiver: OrderReceiver) -> void:
	var target := get_target()
	if target:
		receiver.receive_attack(target)


## Liefert [code]&"attack"[/code].
func get_order_kind() -> StringName:
	return &"attack"


## Ort des Befehls ist der Mittelpunkt des Zieltrupps.
func get_order_position(receiver: OrderReceiver) -> Vector3:
	var target := get_target()
	return target.get_center() if target else receiver.get_center()


## Liefert z. B. "Feuer auf Feind 1".
func describe() -> String:
	var target := get_target()
	return "Feuer auf %s" % (target.get_display_name() if target else "?")
