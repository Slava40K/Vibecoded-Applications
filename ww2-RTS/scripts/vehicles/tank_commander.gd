class_name TankCommander
extends RefCounted
## Kommandant eines Panzers: nimmt Befehle entgegen und führt sie mit Fahrwerk
## und Zielwahl aus.
##
## Entwurfsmuster: [b]State[/b] (Rolle "Context"). Der aktuelle Befehl ist ein
## [TankOrderState]: [TankIdleState] (kein Befehl), [TankMoveState] (Fahre zu)
## oder [TankAttackState] (Greife an). Ein neuer Befehl ersetzt den alten.

## Der Befehl hat gewechselt ([code]&"idle"[/code], [code]&"move"[/code], [code]&"attack"[/code]).
signal order_changed(kind: StringName)

## Der geführte Panzer.
var _tank: Tank
## Fahrwerk.
var _drive: TankDrive
## Zielwahl mit befohlenem Ziel.
var _focus_selector: FocusTargetSelector
## Aktueller Befehl.
var _state: TankOrderState


## Erzeugt den Kommandanten von [param tank] mit Fahrwerk [param drive] und
## Zielwahl [param focus_selector].
func _init(tank: Tank, drive: TankDrive, focus_selector: FocusTargetSelector) -> void:
	_tank = tank
	_drive = drive
	_focus_selector = focus_selector
	_state = TankIdleState.new(self)
	_drive.arrived.connect(_on_drive_finished.bind(true))
	_drive.blocked.connect(_on_drive_finished.bind(false))


## Befehl: fahre nach [param target]; am Ziel in Richtung [param facing]
## drehen ([constant Vector3.ZERO] = Fahrtrichtung behalten).
func order_move(target: Vector3, facing: Vector3 = Vector3.ZERO) -> void:
	change_state(TankMoveState.new(self, target, facing))


## Befehl: greife [param target] an ([Squad] oder [Tank] des Gegners).
## Andere Ziele werden ignoriert.
func order_attack(target: Node3D) -> void:
	if target is Squad or (target is Tank and target != _tank):
		change_state(TankAttackState.new(self, target))


## Befehl: Halt. Die Fahrt endet, ein Angriffsbefehl ist aufgehoben.
func order_stop() -> void:
	_drive.stop()
	change_state(TankIdleState.new(self))


## Ein Schritt von [param delta] Sekunden (vor dem Fahrwerk aufrufen).
func update(delta: float) -> void:
	_state.update(delta)


## Wechselt zum Befehl [param state].
func change_state(state: TankOrderState) -> void:
	_state.exit()
	_state = state
	_state.enter()
	order_changed.emit(_state.get_kind())


## Liefert die Art des aktuellen Befehls.
func get_order_kind() -> StringName:
	return _state.get_kind()


## Liefert den geführten Panzer.
func get_tank() -> Tank:
	return _tank


## Liefert das Fahrwerk.
func get_drive() -> TankDrive:
	return _drive


## Liefert die Zielwahl mit befohlenem Ziel.
func get_focus_selector() -> FocusTargetSelector:
	return _focus_selector


## Reicht das Ende einer Fahrt an den aktuellen Befehl weiter.
func _on_drive_finished(reached: bool) -> void:
	_state.on_drive_finished(reached)
