@abstract
class_name TankOrderState
extends RefCounted
## Abstrakter Zustand des Kommandanten eines Panzers: der Befehl, den die
## Besatzung gerade ausführt.
##
## Entwurfsmuster: [b]State[/b] wie bei den Soldaten ([SoldierState]). Der
## Kontext ist der [TankCommander]; konkrete Zustände sind [TankIdleState],
## [TankMoveState] und [TankAttackState].

## Der Kommandant, dem der Zustand gehört.
var _commander: TankCommander


## Erzeugt den Zustand für [param commander].
func _init(commander: TankCommander) -> void:
	_commander = commander


## Wird beim Betreten des Zustands aufgerufen.
func enter() -> void:
	pass


## Wird beim Verlassen des Zustands aufgerufen.
func exit() -> void:
	pass


## Ein Schritt von [param delta] Sekunden.
func update(_delta: float) -> void:
	pass


## Die Fahrt ist zu Ende ([param reached] = Ziel erreicht, sonst aufgegeben).
func on_drive_finished(_reached: bool) -> void:
	pass


## Liefert die Art des Befehls ([code]&"idle"[/code], [code]&"move"[/code],
## [code]&"attack"[/code]).
@abstract func get_kind() -> StringName
