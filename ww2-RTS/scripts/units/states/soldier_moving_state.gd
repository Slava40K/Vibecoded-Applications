class_name SoldierMovingState
extends SoldierState
## Zustand "Unterwegs": Der Soldat läuft per Wegfindung zu einem Ziel.
##
## Bei Ankunft wechselt der Zustand selbst in [SoldierInCoverState] (wenn
## ein Deckungsplatz reserviert war) oder in [SoldierIdleState]. Bleibt der
## Soldat hängen, bezieht er die Deckung nur, wenn er nah genug daran steht
## ([constant COVER_REACH]); sonst gibt er sie frei und steht bereit.

## Größter Abstand in Metern, aus dem ein festhängender Soldat seine Deckung noch bezieht.
const COVER_REACH: float = 1.0

## Zielposition in Weltkoordinaten.
var _destination: Vector3


## Erzeugt den Zustand für [param soldier] mit dem Ziel [param destination].
func _init(soldier: Soldier, destination: Vector3) -> void:
	super(soldier)
	_destination = destination


## Startet den Motor und hört auf dessen Ankunftsmeldung.
func enter() -> void:
	var motor := _soldier.get_motor()
	motor.arrived.connect(_on_arrived)
	motor.stuck.connect(_on_stuck)
	motor.set_destination(_destination)


## Hält den Motor an und meldet sich von ihm ab.
func exit() -> void:
	var motor := _soldier.get_motor()
	if motor.arrived.is_connected(_on_arrived):
		motor.arrived.disconnect(_on_arrived)
	if motor.stuck.is_connected(_on_stuck):
		motor.stuck.disconnect(_on_stuck)
	motor.stop()


## Lässt den Motor die Geschwindigkeit für die aktuelle Haltung berechnen.
func physics_update(delta: float) -> Vector3:
	var stance := _soldier.get_posture().preview(get_automatic_stance())
	return _soldier.get_motor().compute_velocity(delta, _soldier.get_max_speed(stance))


## Beim Laufen steht der Soldat aufrecht (sofern der Spieler nichts vorgibt).
func get_automatic_stance() -> Stance.Id:
	return Stance.Id.STAND


## Der Soldat ist unterwegs.
func is_moving() -> bool:
	return true


## Liefert den Zustandsnamen.
func get_state_name() -> String:
	return "Unterwegs"


## Reaktion auf die Ankunft: Deckung beziehen oder bereitstehen.
## Ist dieser Zustand nicht mehr aktuell (z. B. Soldat inzwischen gefallen),
## passiert nichts.
func _on_arrived() -> void:
	if not _is_current():
		return
	var reservation := _soldier.get_cover_reservation()
	if reservation.get_reserved():
		reservation.occupy()
		_soldier.change_state(SoldierInCoverState.new(_soldier, reservation.get_occupied()))
	else:
		_soldier.change_state(SoldierIdleState.new(_soldier))


## Reaktion auf Festhängen: nah genug am Ziel gilt als angekommen, sonst
## wird die reservierte Deckung freigegeben und der Soldat steht bereit.
func _on_stuck(remaining_distance: float) -> void:
	if not _is_current():
		return
	if remaining_distance <= COVER_REACH:
		_on_arrived()
		return
	_soldier.get_cover_reservation().release()
	_soldier.change_state(SoldierIdleState.new(_soldier))


## Liefert [code]true[/code], wenn dieser Zustand noch der aktuelle eines lebenden Soldaten ist.
func _is_current() -> bool:
	return _soldier.get_state() == self and _soldier.is_alive()
