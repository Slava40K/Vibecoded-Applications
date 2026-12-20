class_name EngineeringCommand
extends UnitCommand
## Befehl "Pionierarbeit": Feldstellung bauen ([constant Squad.TASK_BUILD])
## oder Hindernisse räumen ([constant Squad.TASK_CLEAR]). Wirkt nur auf
## Trupps mit Pionieren ([method Squad.can_engineer]).

## Aufgabe ([constant Squad.TASK_BUILD] oder [constant Squad.TASK_CLEAR]).
var task: StringName:
	get:
		return _task

var _task: StringName


## Erzeugt den Befehl für [param p_task].
func _init(p_task: StringName) -> void:
	_task = p_task


## Lässt den Empfänger die Arbeit beginnen.
func execute(receiver: OrderReceiver) -> void:
	receiver.receive_engineering(_task)


## Liefert [code]&"build"[/code] bzw. [code]&"clear"[/code].
func get_order_kind() -> StringName:
	return _task


## Liefert "Feldstellung bauen" bzw. "Hindernisse räumen".
func describe() -> String:
	return "Feldstellung bauen" if _task == Squad.TASK_BUILD else "Hindernisse räumen"
