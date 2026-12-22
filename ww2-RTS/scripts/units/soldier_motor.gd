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
## Waagerechter Abstand in Metern, ab dem eine Wegecke als erreicht gilt.
const CORNER_REACH: float = 0.3
## Unter dieser tatsächlichen Geschwindigkeit (m/s) gilt der Soldat als festhängend.
const STUCK_SPEED: float = 0.2
## Nach so vielen Sekunden Festhängen versucht der Motor, sich zu befreien,
## und meldet nach [constant MAX_RECOVERIES] Versuchen [signal stuck].
const STUCK_TIMEOUT: float = 1.0
## So oft weicht ein festhängender Soldat zurück, bevor er aufgibt.
const MAX_RECOVERIES: int = 2
## So lange (s) läuft ein festhängender Soldat zum vorigen Wegpunkt zurück.
const BACKOFF_DURATION: float = 0.6
## Kommt ein Soldat so lange (s) dem Ziel nicht um [constant PROGRESS_STEP]
## näher, obwohl er sich bewegt (z. B. zwei Soldaten wollen auf denselben
## Punkt und weichen einander ständig aus), gilt er als angekommen, sofern er
## höchstens [constant STALL_ARRIVE_DISTANCE] entfernt ist. Weiter weg greift
## nur die Festhäng-Erkennung (Warteschlange an einer Tür ist kein Fehler).
const STALL_TIMEOUT: float = 6.0
## Kleinste Annäherung (m), die als Fortschritt zählt.
const PROGRESS_STEP: float = 0.5
## Bis zu dieser Restentfernung (m) zählt ein Stillstand als Ankunft.
const STALL_ARRIVE_DISTANCE: float = 3.0
## Ändert sich das Navigationsnetz (z. B. nach einem umgestürzten Baum),
## rechnen höchstens so viele Soldaten je Physikschritt ihren Weg neu; die
## übrigen folgen so lange ihrem bisherigen Weg (siehe [method _may_update_agent]).
const REPATHS_PER_STEP: int = 4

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
## Wurde unter dem Soldaten schon einmal ein Navigationsnetz gefunden? Die
## Prüfung kostet auf der großen Karte rund 1 ms (Suche über alle Polygone);
## einmal bestanden, gilt sie für immer: Ein Neuberechnen (z. B. nach einem
## umgestürzten Baum) ersetzt eine Kachel erst, wenn die neue fertig ist.
var _navigation_seen: bool = false
## Zuletzt vom Agenten übernommener Pfad und der Wegpunkt, auf den der
## Soldat darin gerade zuläuft (siehe [method _steering_point]).
var _path: PackedVector3Array = PackedVector3Array()
var _path_index: int = 0
## [code]true[/code], wenn der Agent einen neuen Pfad hat, den [member _path]
## noch nicht kennt (gemeldet über [signal NavigationAgent3D.path_changed]).
var _path_dirty: bool = true
## [code]false[/code], solange der Agent keinen Pfad hat (dann geht es direkt zum Ziel).
var _agent_has_path: bool = false
## Stand des Navigationsnetzes (Zähler des NavigationServers), den der Agent
## zuletzt gesehen hat; -1 = neues Ziel, der erste Weg wird sofort gerechnet.
var _map_iteration: int = -1
## Bisherige Befreiungsversuche für das aktuelle Ziel.
var _recoveries: int = 0
## Restzeit (s) des laufenden Zurückweichens.
var _backoff_time: float = 0.0
## Kleinste bisher erreichte Restentfernung (m) und Zeit seitdem (s).
var _best_distance: float = INF
var _stall_time: float = 0.0

## Physikschritt, für den [member _repaths_left] gilt.
static var _repath_frame: int = -1
## In diesem Physikschritt noch erlaubte Neuberechnungen nach einer Netzänderung.
static var _repaths_left: int = 0


## Erzeugt den Motor für [param body] mit dem Wegfindungs-Agenten [param agent].
func _init(body: CharacterBody3D, agent: NavigationAgent3D) -> void:
	_body = body
	_agent = agent
	_agent.path_changed.connect(_on_path_changed)


## Setzt ein neues Ziel und beginnt die Fahrt.
func set_destination(destination: Vector3) -> void:
	_destination = destination
	_active = true
	_stuck_time = 0.0
	_best_distance = INF
	_stall_time = 0.0
	_recoveries = 0
	_backoff_time = 0.0
	_path = PackedVector3Array()
	_path_dirty = true
	_map_iteration = -1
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
	var steer := _steering_point()
	if _backoff_time > 0.0:
		_backoff_time -= delta
		direction = _backoff_point() - _body.global_position
		direction.y = 0.0
		direction = direction.normalized()
	elif _on_last_leg() and (distance < DIRECT_APPROACH_DISTANCE or _flat_distance(steer) <= CORNER_REACH):
		direction = to_target / distance
		speed = minf(speed, distance * 3.0 + 0.3)  # weich abbremsen
	else:
		direction = steer - _body.global_position
		direction.y = 0.0
		direction = direction.normalized()

	if _update_stall(delta, distance) and distance <= STALL_ARRIVE_DISTANCE:
		_finish()
		return Vector3.ZERO
	if _update_stuck(delta):
		if _recoveries < MAX_RECOVERIES:
			_start_backoff()
		else:
			stop()
			stuck.emit(distance)
			return Vector3.ZERO
	return direction * speed


## Liefert den Wegpunkt, auf den der Soldat gerade zuläuft. Der Agent liefert
## nur den Pfad; abgehakt werden die Wegpunkte hier, und zwar waagerecht:
## Der Agent misst räumlich, das Netz liegt aber bis zu 0,7 m über dem Boden.
## Mit großer Schaltweite kürzt der Soldat Ecken ab und läuft an engen Stellen
## (Grabenrampe, Tür) gegen die Mauerecke; mit kleiner bliebe er unter einem
## hochliegenden Wegpunkt stehen. Ein Wegpunkt gilt als erreicht, wenn er
## waagerecht näher als [constant CORNER_REACH] ist oder der Soldat schon über
## ihn hinaus ist (gemessen in Richtung des Wegstücks, das zu ihm führt).
## Der Pfad wird nur vom Agenten geholt, wenn dieser einen neuen gemeldet hat,
## statt ihn in jedem Physikschritt zu kopieren und Punkt für Punkt zu vergleichen.
func _steering_point() -> Vector3:
	if _may_update_agent():
		_agent.get_next_path_position()  # hält den Pfad des Agenten aktuell
	if _path_dirty:
		_path_dirty = false
		var path := _agent.get_current_navigation_path()
		_agent_has_path = not path.is_empty()
		if _agent_has_path and path != _path:
			_path = path
			_path_index = mini(1, path.size() - 1)
	if not _agent_has_path:
		return _destination
	while _path_index < _path.size() - 1 and _is_waypoint_reached(_path_index):
		_path_index += 1
	return _path[_path_index]


## Der Agent hat einen neuen Pfad berechnet.
func _on_path_changed() -> void:
	_path_dirty = true


## Darf der Agent in diesem Physikschritt seinen Pfad auffrischen?
##
## Nach jeder Änderung des Navigationsnetzes rechnet ein Agent seinen Weg beim
## nächsten Auffrischen neu. Auf der großen Karte kostet das rund 2 ms je
## Soldat; täten es alle Laufenden im selben Schritt, stünde das Bild für
## über 100 ms. Deshalb kommen nach einer Netzänderung nur
## [constant REPATHS_PER_STEP] Soldaten je Schritt an die Reihe. Wer wartet,
## läuft auf seinem bisherigen Weg weiter (höchstens einige Zehntelsekunden).
## Ein neues Ziel wird immer sofort gerechnet.
func _may_update_agent() -> bool:
	var iteration := NavigationServer3D.map_get_iteration_id(_agent.get_navigation_map())
	if iteration != _map_iteration and _map_iteration != -1 and not _take_repath_slot():
		return false
	_map_iteration = iteration
	return true


## Vergibt einen der [constant REPATHS_PER_STEP] Plätze dieses Physikschritts;
## [code]false[/code], wenn alle vergeben sind.
static func _take_repath_slot() -> bool:
	var frame := Engine.get_physics_frames()
	if frame != _repath_frame:
		_repath_frame = frame
		_repaths_left = REPATHS_PER_STEP
	if _repaths_left <= 0:
		return false
	_repaths_left -= 1
	return true


## Befreiungsversuch: Der Soldat läuft kurz zum vorigen Wegpunkt zurück und
## setzt dann neu an. So löst er sich z. B. von einer Türlaibung, an der er
## schräg anstößt.
func _start_backoff() -> void:
	_recoveries += 1
	_stuck_time = 0.0
	_backoff_time = BACKOFF_DURATION


## Liefert den Punkt, zu dem der Soldat beim Zurückweichen läuft: den vorigen
## Wegpunkt, sonst einen Punkt von der Wand weg.
func _backoff_point() -> Vector3:
	if _path_index >= 1 and _path_index < _path.size():
		var back := _path[_path_index - 1]
		if _flat_distance(back) > 0.1:
			return back
	return _body.global_position + _body.get_wall_normal()


## Liefert [code]true[/code], wenn der Wegpunkt [param index] erreicht ist (siehe [method _steering_point]).
func _is_waypoint_reached(index: int) -> bool:
	var point := _path[index]
	if _flat_distance(point) <= CORNER_REACH:
		return true
	if index < 1:
		return false
	var before := _path[index - 1]
	var incoming := Vector2(point.x - before.x, point.z - before.z)
	if incoming.length_squared() < 0.0001:
		return true  # doppelter Wegpunkt
	var from_point := Vector2(_body.global_position.x - point.x, _body.global_position.z - point.z)
	return from_point.dot(incoming) > 0.0


## Liefert [code]true[/code], wenn der Soldat schon auf dem letzten Wegstück
## ist. Erst dann darf er geradewegs aufs Ziel zulaufen: Ein Ziel kann nah,
## aber hinter einer Wand liegen (Fensterplatz im Haus, Soldat draußen). Das
## Ziel selbst darf knapp neben dem Netz liegen (Deckungsplatz an der Wand).
func _on_last_leg() -> bool:
	return _path.is_empty() or _path_index >= _path.size() - 1


## Liefert den waagerechten Abstand des Körpers zu [param point] in Metern.
func _flat_distance(point: Vector3) -> float:
	return Vector2(point.x - _body.global_position.x, point.z - _body.global_position.z).length()


## Liefert [code]true[/code], sobald die Wegfindung ein Netz berechnet hat.
## Bis dahin wartet der Soldat (der Befehl bleibt erhalten). Das Ergebnis
## wird gemerkt, damit die teure Prüfung nicht in jedem Physikschritt läuft.
func _is_navigation_available() -> bool:
	if not _navigation_seen:
		_navigation_seen = FormationStrategy.has_navigation_mesh(_agent.get_navigation_map(), _body.global_position)
	return _navigation_seen


## Zählt die Zeit, in der sich der Körper kaum bewegt. Liefert
## [code]true[/code], wenn [constant STUCK_TIMEOUT] überschritten ist.
func _update_stuck(delta: float) -> bool:
	if _body.get_real_velocity().length() < STUCK_SPEED:
		_stuck_time += delta
	else:
		_stuck_time = 0.0
	return _stuck_time > STUCK_TIMEOUT


## Zählt die Zeit ohne Annäherung ans Ziel. Liefert [code]true[/code], wenn
## [constant STALL_TIMEOUT] überschritten ist.
func _update_stall(delta: float, distance: float) -> bool:
	if distance < _best_distance - PROGRESS_STEP:
		_best_distance = distance
		_stall_time = 0.0
		return false
	_stall_time += delta
	return _stall_time > STALL_TIMEOUT


## Beendet die Fahrt und meldet die Ankunft.
func _finish() -> void:
	stop()
	arrived.emit()
