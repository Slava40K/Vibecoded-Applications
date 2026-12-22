@abstract
class_name OrderReceiver
extends RefCounted
## Abstrakte Schnittstelle für alles, was Befehle empfangen kann.
##
## Entwurfsmuster: [b]Composite[/b] (Rolle "Component"). Ein einzelner
## Trupp ([SquadOrderAdapter], Blatt), ein einzelner Soldat
## ([SoldierOrderAdapter], Blatt) und eine Gruppe von Empfängern
## ([OrderGroup], Kompositum) werden gleich behandelt. Ein [UnitCommand]
## muss daher nicht wissen, ob es einen Soldaten, einen oder mehrere Trupps steuert.
##
## Gleichzeitig ist diese Klasse der "Receiver" im Muster [b]Command[/b].


## Bewegt den Empfänger zu [param target] mit Blickrichtung [param facing].
## [param use_cover] = Deckung nahe dem Ziel automatisch besetzen.
## [param run] = rennen statt gehen.
@abstract func receive_move(target: Vector3, facing: Vector3, use_cover: bool, run: bool) -> void


## Bleibt sofort stehen ("Halt").
@abstract func receive_stop() -> void


## Gliedert eigenständige (einzeln befehligte) Soldaten wieder in ihren Trupp ein.
@abstract func receive_rejoin() -> void


## Gibt die Haltung [param stance] vor ([constant Stance.AUTOMATIC] = automatisch).
@abstract func receive_stance(stance: int) -> void


## Konzentriert das Feuer auf [param target] ([code]null[/code] = freie Zielwahl).
@abstract func receive_attack(target: Squad) -> void


## Schaltet "Feuer halten" ein oder aus.
@abstract func receive_fire_mode(hold: bool) -> void


## Liefert [code]true[/code], wenn der Empfänger (vollständig) "Feuer halten" hat.
@abstract func is_holding_fire() -> bool


## Liefert die Partei des Empfängers.
@abstract func get_faction() -> Faction.Id


## Liefert den Mittelpunkt des Empfängers in Weltkoordinaten.
@abstract func get_center() -> Vector3


## Liefert die Blickrichtung, die gilt, wenn ein Befehl keine vorgibt.
@abstract func get_default_facing() -> Vector3


## Liefert [code]true[/code], wenn der Empfänger keine ansprechbaren Einheiten enthält.
@abstract func is_empty() -> bool


## Pionierarbeit ([constant Squad.TASK_BUILD] oder [constant Squad.TASK_CLEAR]).
## Nicht abstrakt: Empfänger ohne Pioniere tun nichts.
func receive_engineering(_task: StringName) -> void:
	pass


## Kampf gegen den Panzer [param target] (siehe [AttackTankCommand]).
## Nicht abstrakt: Empfänger, die keine Panzer bekämpfen können, tun nichts.
func receive_attack_tank(_target: Tank) -> void:
	pass


## Dreht den Empfänger auf der Stelle zum Punkt [param point] ("Ausrichten"),
## ohne ihn zu bewegen. Nicht abstrakt: Empfänger, die sich nicht drehen
## können, tun nichts.
func receive_face(_point: Vector3) -> void:
	pass


## Wirft eine Handgranate auf [param point] (je Trupp ein Werfer, jeder
## einzeln befehligte Soldat selbst). Nicht abstrakt: Empfänger ohne
## Granaten tun nichts.
func receive_grenade(_point: Vector3) -> void:
	pass


## Wirft eine Rauchgranate auf [param point] (Regeln wie
## [method receive_grenade]). Nicht abstrakt: Empfänger ohne Rauchgranaten tun nichts.
func receive_smoke(_point: Vector3) -> void:
	pass
