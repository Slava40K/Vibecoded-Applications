class_name GrenadeEscape
extends RefCounted
## Findet für einen Soldaten den Fluchtpunkt vor einer gelandeten Granate.
##
## Reihenfolge:
## 1. Ist der Soldat schon sicher (außerhalb des Splitterradius oder hinter
##    fester Deckung und außerhalb des Todesradius), bleibt er und duckt sich.
## 2. Sonst der nächste freie Deckungsplatz, der sicher ist und rechtzeitig
##    erreicht wird.
## 3. Sonst ein Punkt vom Granatenort weg aus dem Splitterradius heraus.
## 4. Reicht die Zeit nicht einmal aus dem Todesradius heraus, wirft er sich hin.
##
## Ergebnis als [Dictionary]: [code]{"action": STAY|MOVE|DIVE, "destination", "cover"}[/code].

## Was der Soldat tun soll.
enum Action { STAY, MOVE, DIVE }

## Suchradius für Deckungsplätze (m).
const SEARCH_RADIUS: float = 15.0
## Höchstzahl geprüfter Deckungsplätze (die nächsten zuerst).
const MAX_COVER_CHECKS: int = 16
## Sicherheitsabstand über den Splitterradius hinaus beim Weglaufen (m).
const FLEE_MARGIN: float = 1.5
## Mindestabstand (m) über den Todesradius hinaus, damit Deckung allein reicht.
const COVER_MIN_MARGIN: float = 1.0
## Zeitreserve (s): Ein Ziel muss vor der Explosion abzüglich dessen erreicht sein.
const TIME_RESERVE: float = 0.2
## Höhe der geprüften Körpermitte (geduckt) über dem Boden (m).
const BODY_CHECK_HEIGHT: float = 0.8

## Physikraum für die Deckungsprüfung.
var _space: PhysicsDirectSpaceState3D


## Erzeugt den Dienst für den Physikraum [param space].
func _init(space: PhysicsDirectSpaceState3D) -> void:
	_space = space


## Liefert die Fluchtentscheidung für [param soldier] vor der Granate bei
## [param point] vom Typ [param data], die in [param time_left] Sekunden explodiert.
func find(soldier: Soldier, point: Vector3, data: GrenadeData, time_left: float) -> Dictionary:
	var here := soldier.global_position
	if is_safe(here, point, data):
		return {"action": Action.STAY}
	var reach := Soldier.RUN_SPEED * soldier.get_speed_factor() * maxf(time_left - TIME_RESERVE, 0.0)
	var cover := _nearest_safe_cover(soldier, point, data, reach)
	if cover:
		return {"action": Action.MOVE, "destination": cover.global_position, "cover": cover}
	var away := Vector3(here.x - point.x, 0.0, here.z - point.z)
	var distance := away.length()
	away = away / distance if distance > 0.05 else soldier.global_basis.z
	var needed := data.wound_radius + FLEE_MARGIN - distance
	if data.kill_radius - distance > reach:
		return {"action": Action.DIVE}
	var destination := here + away * minf(needed, maxf(reach, 1.0))
	destination = FormationStrategy.snap_to_navigation(destination, soldier.get_world_3d().navigation_map)
	return {"action": Action.MOVE, "destination": destination, "cover": null}


## Liefert [code]true[/code], wenn [param spot] vor der Granate bei [param point] sicher ist.
func is_safe(spot: Vector3, point: Vector3, data: GrenadeData) -> bool:
	var distance := Vector2(spot.x - point.x, spot.z - point.z).length()
	if distance >= data.wound_radius:
		return true
	if distance < data.kill_radius + COVER_MIN_MARGIN:
		return false
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.3, spot + Vector3.UP * BODY_CHECK_HEIGHT, PhysicsLayers.WORLD)
	return not _space.intersect_ray(query).is_empty()


## Liefert den nächsten freien, sicheren und rechtzeitig erreichbaren Deckungsplatz.
func _nearest_safe_cover(soldier: Soldier, point: Vector3, data: GrenadeData, reach: float) -> CoverPoint:
	var here := soldier.global_position
	var near: Array[CoverPoint] = []
	for node in soldier.get_tree().get_nodes_in_group(&"cover_points"):
		var cover := node as CoverPoint
		if cover and (cover.is_free() or cover.is_held_by(soldier)) and here.distance_to(cover.global_position) <= minf(SEARCH_RADIUS, reach):
			near.append(cover)
	near.sort_custom(func(a: CoverPoint, b: CoverPoint) -> bool:
		return here.distance_squared_to(a.global_position) < here.distance_squared_to(b.global_position))
	for cover: CoverPoint in near.slice(0, MAX_COVER_CHECKS):
		if is_safe(cover.global_position, point, data):
			return cover
	return null
