class_name CoverBoundSelector
extends BoundSelector
## Weit vom Ziel und ohne bekannte Gegner geht es im Anmarsch auf gerader
## Linie voran. Sonst wählt sie als nächsten Sprung eine Stelle mit mehreren freien Deckungsplätzen,
## die dem Ziel spürbar näher ist, aber nicht weiter als ein Sprung entfernt.
##
## Punktzahl je Deckungsplatz (Mittelpunkt einer Gruppe):
## Fortschritt zum Ziel + Gewicht × Deckungsplätze im Umkreis + Schutz
## + Ausrichtung zur Bedrohung − Abzug, wenn der Platz näher an einem bekannten
## Gegner liegt als [constant DANGER_DISTANCE]. Ohne passende Deckung geht es
## auf gerader Linie ein Stück weiter (auf das Wegnetz gesetzt).

## Kleinster und größter Sprung (m); ohne bekannte Gegner weiter.
const MIN_BOUND: float = 12.0
const MAX_BOUND: float = 45.0
const MAX_BOUND_CALM: float = 70.0
## Abzug je Meter Abstand von der geraden Linie zum Ziel (bleibt auf der Bahn).
const LATERAL_WEIGHT: float = 0.4
## Mindestfortschritt zum Ziel je Sprung (m).
const MIN_PROGRESS: float = 8.0
## Deckungsplätze in diesem Umkreis (m) zählen zu einer Gruppe.
const CLUSTER_RADIUS: float = 8.0
## Gewicht je Deckungsplatz der Gruppe (höchstens [constant CLUSTER_CAP] zählen).
const CLUSTER_WEIGHT: float = 3.0
const CLUSTER_CAP: int = 6
## Gewicht der Ausrichtung zur Bedrohung.
const ALIGNMENT_WEIGHT: float = 4.0
## Näher an einem bekannten Gegner als dies (m) gibt Abzug.
const DANGER_DISTANCE: float = 25.0
const DANGER_PENALTY: float = 30.0
## Sprungweite auf offenem Feld ohne Deckung (m).
const OPEN_BOUND: float = 30.0
## Ohne bekannte Gegner und weiter als dies (m) vom Ziel: Anmarsch auf
## gerader Linie statt von Deckung zu Deckung (Gräben und Hecken kosten
## sonst viel Zeit).
const CAUTIOUS_DISTANCE: float = 150.0
## Ein Anmarsch-Ende muss so weit (m) von Deckungsplätzen entfernt sein …
const POSITION_CLEARANCE: float = 10.0
## … sonst wird der Abschnitt in diesen Schritten verlängert, höchstens um
## [constant TRAVEL_EXTENSION].
const TRAVEL_STEP: float = 5.0
const TRAVEL_EXTENSION: float = 40.0
## Suchradius für Deckung unter Feuer (m).
const NEARBY_COVER_RADIUS: float = 30.0


## Wählt den nächsten Sprung (siehe Klassenbeschreibung).
func next_bound(squad: Squad, goal: Vector3, threats: Array[Vector3]) -> Vector3:
	var here := squad.get_center()
	var remaining := _flat(goal - here).length()
	var max_bound := MAX_BOUND if not threats.is_empty() else MAX_BOUND_CALM
	if remaining <= max_bound:
		return goal
	var line := _flat(goal - here).normalized()
	if not wants_cover(squad, goal, threats):
		var leg := minf(max_bound, remaining - CAUTIOUS_DISTANCE + MIN_BOUND)
		return _travel_point(squad, here, line, leg)
	var threat_direction := _threat_direction(here, goal, threats)
	var covers := _free_covers(squad, here, MIN_BOUND, max_bound)
	var best: CoverPoint = null
	var best_score := -INF
	for cover in covers:
		var progress := remaining - _flat(goal - cover.global_position).length()
		if progress < MIN_PROGRESS:
			continue
		var cluster := 0
		for other in covers:
			if _flat(other.global_position - cover.global_position).length() <= CLUSTER_RADIUS:
				cluster += 1
		var score := progress + CLUSTER_WEIGHT * mini(cluster, CLUSTER_CAP) + cover.protection * 5.0
		score += ALIGNMENT_WEIGHT * cover.get_facing().dot(threat_direction)
		score -= LATERAL_WEIGHT * line.cross(_flat(cover.global_position - here)).length()
		for threat in threats:
			if _flat(threat - cover.global_position).length() < DANGER_DISTANCE:
				score -= DANGER_PENALTY
		if score > best_score:
			best_score = score
			best = cover
	if best:
		return best.global_position
	var step := line * minf(OPEN_BOUND if not threats.is_empty() else max_bound, remaining)
	return FormationStrategy.snap_to_navigation(here + step, squad.get_world_3d().navigation_map)


## Liefert das Ende eines Anmarsch-Abschnitts auf dem Wegnetz. Läge es in
## einer Stellung (nahe Deckungsplätzen, z. B. im Graben), wird der Abschnitt
## verlängert, bis das Ende frei liegt: Sonst stiege der Trupp in den Graben
## und müsste über die Ausgänge wieder heraus.
func _travel_point(squad: Squad, here: Vector3, line: Vector3, leg: float) -> Vector3:
	var map := squad.get_world_3d().navigation_map
	var covers := _free_covers(squad, here, 0.0, leg + TRAVEL_EXTENSION + POSITION_CLEARANCE)
	var length := leg
	while length <= leg + TRAVEL_EXTENSION:
		var point := FormationStrategy.snap_to_navigation(here + line * length, map)
		var clear := true
		for cover in covers:
			if _flat(cover.global_position - point).length() < POSITION_CLEARANCE:
				clear = false
				break
		if clear:
			return point
		length += TRAVEL_STEP
	return FormationStrategy.snap_to_navigation(here + line * leg, map)


## Im Anmarsch (weit vom Ziel, keine bekannten Gegner) keine Deckung.
func wants_cover(squad: Squad, goal: Vector3, threats: Array[Vector3]) -> bool:
	return not threats.is_empty() or _flat(goal - squad.get_center()).length() <= CAUTIOUS_DISTANCE


## Wählt die Gruppe mit den meisten freien Deckungsplätzen im Umkreis von
## [constant NEARBY_COVER_RADIUS], die zur Bedrohung zeigt und nicht näher
## am Gegner liegt; kurze Wege werden bevorzugt.
func nearby_cover(squad: Squad, threats: Array[Vector3]) -> Vector3:
	var here := squad.get_center()
	var threat_direction := _threat_direction(here, here + squad.get_enemy_direction(), threats)
	var covers := _free_covers(squad, here, 0.0, NEARBY_COVER_RADIUS)
	var best_score := -INF
	var best := here
	for cover in covers:
		var cluster := 0
		for other in covers:
			if _flat(other.global_position - cover.global_position).length() <= CLUSTER_RADIUS:
				cluster += 1
		var score := CLUSTER_WEIGHT * mini(cluster, CLUSTER_CAP) + cover.protection * 5.0
		score += ALIGNMENT_WEIGHT * cover.get_facing().dot(threat_direction)
		score -= 0.2 * _flat(cover.global_position - here).length()
		for threat in threats:
			if _flat(threat - cover.global_position).length() < DANGER_DISTANCE:
				score -= DANGER_PENALTY
		if score > best_score:
			best_score = score
			best = cover.global_position
	return best


## Liefert die freien Deckungsplätze im waagerechten Abstand
## [param min_distance] bis [param max_distance] um [param here].
static func _free_covers(squad: Squad, here: Vector3, min_distance: float, max_distance: float) -> Array[CoverPoint]:
	var covers: Array[CoverPoint] = []
	for node in squad.get_tree().get_nodes_in_group(&"cover_points"):
		var cover := node as CoverPoint
		if cover and cover.is_free():
			var distance := _flat(cover.global_position - here).length()
			if distance >= min_distance and distance <= max_distance:
				covers.append(cover)
	return covers


## Liefert die Richtung zur nächsten bekannten Bedrohung, sonst zum Ziel.
static func _threat_direction(here: Vector3, goal: Vector3, threats: Array[Vector3]) -> Vector3:
	var nearest := goal
	var nearest_distance := INF
	for threat in threats:
		var distance := here.distance_to(threat)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = threat
	var direction := _flat(nearest - here)
	return direction.normalized() if direction.length_squared() > 0.01 else Vector3.FORWARD


## Liefert [param v] ohne Höhenanteil.
static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
