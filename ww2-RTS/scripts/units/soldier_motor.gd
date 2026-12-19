class_name SoldierMotor
extends RefCounted
## Bewegungsantrieb eines Soldaten: berechnet aus Ziel und Wegfindung die
## gewünschte Geschwindigkeit.
##
## Einzelverantwortung (SRP): Der Motor kennt nur Ziel, Pfad und
## Festhänge-Erkennung. Haltung, Drehung und Physik bleiben beim [Soldier].
## Der Motor meldet die Ankunft über [signal arrived] (Observer); die
## Zustandslogik ([SoldierMovingState]) entscheidet, was danach passiert.

## Das Ziel ist erreicht.
signal arrived
## Der Soldat kommt nicht weiter (z. B. Ziel knapp außerhalb der begehbaren
## Fläche oder ein Hindernis, das die Wegfindung nicht kennt). Übergibt die
## Restentfernung zum Ziel in Metern.
signal stuck(remaining_distance: float)

## Restentfernung in Metern, ab der das Ziel als erreicht gilt.
const ARRIVE_DISTANCE: float = 0.2
## Ab dieser Restentfernung läuft der Soldat direkt aufs Ziel statt dem Pfad zu folgen.
const DIRECT_APPROACH_DISTANCE: float = 1.5
## Unter dieser tatsächlichen Geschwindigkeit (m/s) gilt der Soldat als festhängend.
const STUCK_SPEED: float = 0.2
## Nach so vielen Sekunden Festhängen meldet der Motor [signal stuck].
const STUCK_TIMEOUT: float = 1.0

## Wegfindungs-Agent des Soldaten (Kindknoten des Soldaten).
var _agent: NavigationAgent3D
## Körper, dessen Position und tatsächliche Geschwindigkeit ausgewertet werden.
var _body: CharacterBody3D
## Aktuelles Ziel in Weltkoordinaten.
var _destination: Vector3
## [code]true[/code], solange ein Ziel angesteuert wird.
var _active: bool = false
## Bisherige Dauer des Festhängens in Sekunden.
var _stuck_time: float = 0.0


## Erzeugt den Motor für [param body] mit dem Wegfindungs-Agenten [param agent].
func _init(body: CharacterBody3D, agent: NavigationAgent3D) -> void:
	_body = body
	_agent = agent


## Setzt ein neues Ziel und beginnt die Fahrt.
func set_destination(destination: Vector3) -> void:
	_destination = destination
	_active = true
	_stuck_time = 0.0
	_agent.target_position = destination


## Liefert das zuletzt gesetzte Ziel.
func get_destination() -> Vector3:
	return _destination


## Bricht die Fahrt ohne Ankunftsmeldung ab.
func stop() -> void:
	_active = false
	_stuck_time = 0.0


## Liefert [code]true[/code], solange ein Ziel angesteuert wird.
func is_active() -> bool:
	return _active


## Berechnet die gewünschte waagerechte Geschwindigkeit für diesen
## Physikschritt. [param max_speed] ist die erlaubte Geschwindigkeit in m/s.
## Bei Ankunft wird [signal arrived] gesendet und [constant Vector3.ZERO] geliefert.
func compute_velocity(delta: float, max_speed: float) -> Vector3:
	if not _active:
		return Vector3.ZERO

	var to_target := _destination - _body.global_position
	to_target.y = 0.0
	var distance := to_target.length()
	if distance <= ARRIVE_DISTANCE:
		_finish()
		return Vector3.ZERO

	# Solange das Navigationsnetz noch berechnet wird, warten.
	if not _is_navigation_available():
		return Vector3.ZERO

	var direction: Vector3
	var speed := max_speed
	if distance < DIRECT_APPROACH_DISTANCE or _agent.is_navigation_finished():
		direction = to_target / distance
		speed = minf(speed, distance * 3.0 + 0.3)  # weich abbremsen
	else:
		direction = _agent.get_next_path_position() - _body.global_position
		direction.y = 0.0
		direction = direction.normalized()

	if _update_stuck(delta):
		stop()
		stuck.emit(distance)
		return Vector3.ZERO
	return direction * speed


## Liefert [code]true[/code], sobald die Wegfindung ein Netz berechnet hat.
## Bis dahin wartet der Soldat (der Befehl bleibt erhalten).
func _is_navigation_available() -> bool:
	return FormationStrategy.has_navigation_mesh(_agent.get_navigation_map(), _body.global_position)


## Zählt die Zeit, in der sich der Körper kaum bewegt. Liefert
## [code]true[/code], wenn [constant STUCK_TIMEOUT] überschritten ist.
func _update_stuck(delta: float) -> bool:
	if _body.get_real_velocity().length() < STUCK_SPEED:
		_stuck_time += delta
	else:
		_stuck_time = 0.0
	return _stuck_time > STUCK_TIMEOUT


## Beendet die Fahrt und meldet die Ankunft.
func _finish() -> void:
	stop()
	arrived.emit()
