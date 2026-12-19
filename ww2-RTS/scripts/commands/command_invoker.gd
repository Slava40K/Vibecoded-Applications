class_name CommandInvoker
extends RefCounted
## Führt [UnitCommand]-Objekte aus, führt ein kurzes Protokoll und meldet
## jeden Befehl über [signal GameEvents.order_issued] (z. B. für Sprachausgabe).
##
## Entwurfsmuster: [b]Command[/b] (Rolle "Invoker"). Alle Befehle laufen über
## diese Stelle; so lassen sich später Warteschlangen (Shift-Befehle),
## Wiederholungen oder Netzwerkübertragung ergänzen, ohne die Aufrufer zu ändern.

## Ein Befehl wurde ausgeführt (Observer).
signal command_executed(command: UnitCommand, receiver: OrderReceiver)

## Höchstzahl gespeicherter Befehle im Protokoll.
const HISTORY_LIMIT: int = 32

## Zuletzt ausgeführte Befehle, ältester zuerst.
var _history: Array[UnitCommand] = []


## Führt [param command] auf [param receiver] aus. Leere Empfänger werden übersprungen.
func execute(command: UnitCommand, receiver: OrderReceiver) -> void:
	if receiver == null or receiver.is_empty() or not command.is_executable():
		return
	command.execute(receiver)
	_remember(command)
	command_executed.emit(command, receiver)
	GameEvents.order_issued.emit(command.get_order_kind(), receiver.get_faction(), command.get_order_position(receiver))


## Liefert eine Kopie des Protokolls.
func get_history() -> Array[UnitCommand]:
	return _history.duplicate()


## Speichert [param command] im Protokoll und kürzt es auf [constant HISTORY_LIMIT].
func _remember(command: UnitCommand) -> void:
	_history.append(command)
	if _history.size() > HISTORY_LIMIT:
		_history.pop_front()
