@abstract
class_name SoldierState
extends RefCounted
## Abstrakte Basis für einen Verhaltenszustand eines Soldaten.
##
## Entwurfsmuster: [b]State[/b]. Der [Soldier] (Kontext) delegiert alles
## zustandsabhängige Verhalten an sein aktuelles Zustandsobjekt: die
## gewünschte Bewegung, die automatische Haltung und ob er läuft. Neue
## Zustände (z. B. [SoldierDeadState]) werden
## als weitere Unterklassen ergänzt, ohne den Soldaten zu ändern
## (Offen-Geschlossen-Prinzip).
##
## Lebenszyklus: [method enter] beim Betreten, [method physics_update] in
## jedem Physikschritt, [method exit] beim Verlassen.

## Der Soldat, zu dem dieser Zustand gehört (Kontext).
var _soldier: Soldier


## Erzeugt den Zustand für [param soldier].
func _init(soldier: Soldier) -> void:
	_soldier = soldier


## Wird beim Betreten des Zustands aufgerufen. Standard: nichts tun.
func enter() -> void:
	pass


## Wird beim Verlassen des Zustands aufgerufen. Standard: nichts tun.
func exit() -> void:
	pass


## Liefert die gewünschte waagerechte Geschwindigkeit für diesen Physikschritt.
@abstract func physics_update(delta: float) -> Vector3


## Liefert die Haltung, die der Soldat in diesem Zustand von selbst einnimmt.
@abstract func get_automatic_stance() -> Stance.Id


## Liefert [code]true[/code], wenn der Soldat in diesem Zustand unterwegs ist.
func is_moving() -> bool:
	return false


## Liefert [code]true[/code], wenn der Soldat in diesem Zustand schießen darf.
## Standard: ja. In Bewegung entscheidet zusätzlich die Waffe, ob und wie
## genau geschossen wird ([constant Weapons.MOVING_FIRE]). Schwer Verwundete und Gefallene: nein.
func can_engage() -> bool:
	return true


## Liefert einen kurzen Namen für Fehlersuche und Anzeige.
@abstract func get_state_name() -> String
