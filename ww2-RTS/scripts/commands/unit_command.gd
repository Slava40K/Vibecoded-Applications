@abstract
class_name UnitCommand
extends RefCounted
## Abstrakter Befehl an Einheiten.
##
## Entwurfsmuster: [b]Command[/b]. Ein Befehl ist ein Objekt mit allen
## Angaben, die zur Ausführung nötig sind. Dadurch können Spieler und KI
## (Schritt 4) dieselben Befehle verwenden, Befehle können protokolliert,
## in eine Warteschlange gestellt oder später über das Netzwerk
## verschickt werden. Rollen:
## - Command: diese Klasse und ihre Unterklassen
## - Receiver: [OrderReceiver]
## - Invoker: [CommandInvoker]
## - Client: wer den Befehl erzeugt ([PlayerController], [GameSetup], später die KI)


## Führt den Befehl auf [param receiver] aus.
@abstract func execute(receiver: OrderReceiver) -> void


## Liefert eine kurze, lesbare Beschreibung (für Protokoll und Fehlersuche).
@abstract func describe() -> String


## Liefert [code]false[/code], wenn der Befehl wirkungslos wäre (z. B. Ziel
## inzwischen verschwunden). Der [CommandInvoker] führt ihn dann nicht aus,
## protokolliert und meldet ihn nicht. Standard: immer ausführbar.
func is_executable() -> bool:
	return true


## Liefert die Art des Befehls für [signal GameEvents.order_issued]
## (z. B. [code]&"move"[/code]).
@abstract func get_order_kind() -> StringName


## Liefert den Ort des Befehls für [signal GameEvents.order_issued].
## Standard: Mittelpunkt des Empfängers.
func get_order_position(receiver: OrderReceiver) -> Vector3:
	return receiver.get_center()
