@abstract
class_name FormationStrategy
extends RefCounted
## Abstrakte Strategie zur Berechnung von Formationsplätzen.
##
## Entwurfsmuster: [b]Strategy[/b]. Ein [Squad] kennt nur diese Schnittstelle;
## die konkrete Aufstellung (Linie, Keil, Kolonne …) ist austauschbar,
## ohne den Trupp zu ändern.


## Liefert [param count] Plätze in Weltkoordinaten um [param center],
## ausgerichtet nach [param facing] (waagerecht, normiert). Ist
## [param navigation_map] gültig, werden die Plätze auf die begehbare
## Fläche gezogen.
@abstract func compute_slots(center: Vector3, facing: Vector3, count: int, navigation_map: RID) -> Array[Vector3]


## Zieht [param point] auf die nächste begehbare Stelle von
## [param navigation_map], sofern die Karte gültig ist und schon ein
## Navigationsnetz enthält (sonst bleibt der Punkt unverändert).
static func snap_to_navigation(point: Vector3, navigation_map: RID) -> Vector3:
	if not has_navigation_mesh(navigation_map, point):
		return point
	return NavigationServer3D.map_get_closest_point(navigation_map, point)


## Liefert [code]true[/code], wenn [param navigation_map] synchronisiert ist
## und nahe [param point] begehbare Fläche enthält. Eine synchronisierte,
## aber noch leere Karte (Netz wird noch berechnet) liefert [code]false[/code].
static func has_navigation_mesh(navigation_map: RID, point: Vector3) -> bool:
	if not navigation_map.is_valid() or NavigationServer3D.map_get_iteration_id(navigation_map) == 0:
		return false
	return NavigationServer3D.map_get_closest_point_owner(navigation_map, point).is_valid()
