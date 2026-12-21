class_name AttackTankCommand
extends UnitCommand
## Befehl "Greife diesen Panzer an" für Panzer.
##
## Ergänzt [AttackCommand] (Ziel: Trupp). Nur Panzer können Panzer bekämpfen,
## deshalb wirkt der Befehl nur auf eine [TankOrderGroup] oder einen
## [TankOrderAdapter]; andere Empfänger ignorieren ihn.

## Zielpanzer, schwach gehalten.
var _target_ref: WeakRef


## Erzeugt den Befehl gegen den Panzer [param target].
func _init(target: Tank) -> void:
	_target_ref = weakref(target)


## Liefert den Zielpanzer oder [code]null[/code], wenn er nicht mehr existiert.
func get_target() -> Tank:
	var target: Tank = _target_ref.get_ref()
	return target


## Nur ausführbar, solange der Zielpanzer fahrbereit ist.
func is_executable() -> bool:
	var target := get_target()
	return target != null and target.is_alive()


## Gibt dem Empfänger den Zielpanzer vor.
func execute(receiver: OrderReceiver) -> void:
	var target := get_target()
	if target == null:
		return
	if receiver is TankOrderGroup:
		(receiver as TankOrderGroup).receive_attack_tank(target)
	elif receiver is TankOrderAdapter:
		(receiver as TankOrderAdapter).receive_attack_tank(target)


## Liefert [code]&"attack"[/code].
func get_order_kind() -> StringName:
	return &"attack"


## Ort des Befehls ist der Zielpanzer.
func get_order_position(receiver: OrderReceiver) -> Vector3:
	var target := get_target()
	return target.global_position if target else receiver.get_center()


## Liefert z. B. "Feuer auf T-34/76".
func describe() -> String:
	var target := get_target()
	return "Feuer auf %s" % (target.get_blueprint().display_name if target else "?")
