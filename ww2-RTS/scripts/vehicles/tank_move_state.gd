class_name TankMoveState
extends TankOrderState
## Befehl "Fahre zu": Der Panzer fährt zum Ziel und dreht sich dort in die
## befohlene Richtung. Unterwegs kämpft er weiter (mit schlechterer Trefferchance).

## Zielpunkt und Blickrichtung am Ziel ([constant Vector3.ZERO] = Fahrtrichtung).
var _target: Vector3
var _facing: Vector3


## Erzeugt den Zustand: Fahrt nach [param target] mit Blickrichtung [param facing].
func _init(commander: TankCommander, target: Vector3, facing: Vector3) -> void:
	super(commander)
	_target = target
	_facing = facing


## Startet die Fahrt.
func enter() -> void:
	_commander.get_drive().drive_to(_target, _facing)


## Am Ziel oder vor einem unüberwindbaren Hindernis ist der Befehl erledigt.
func on_drive_finished(_reached: bool) -> void:
	_commander.change_state(TankIdleState.new(_commander))


## Liefert [code]&"move"[/code].
func get_kind() -> StringName:
	return &"move"
