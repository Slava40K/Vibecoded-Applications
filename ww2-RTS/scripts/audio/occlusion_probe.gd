class_name OcclusionProbe
extends RefCounted
## Prüft, ob zwischen einer Klangquelle und dem Ohr Gelände oder Gebäude liegen.
##
## Ein einzelner Strahltest gegen die Kollisionsebene "Welt"
## ([constant PhysicsLayers.WORLD]: Boden, Häuser, Gräben, Sandsäcke).
## Verdeckte Klänge leitet der [AudioFacade] auf den Bus
## [constant AudioBuses.MUFFLED] (Tiefpass), so klingt eine Granate im Haus
## oder hinter einem Hügel dumpf. Bäume und Zäune dämpfen nicht.
##
## Grenze: Das Ohr ([ListenerRig]) schwebt einige Meter über dem Boden; Wände
## verdecken daher vor allem bei nah herangezoomter Kamera.

## Höhe in Metern, um die der Startpunkt angehoben wird, damit der Boden
## unter der Quelle den Strahl nicht sofort trifft.
var source_lift: float = 0.6
## Unterhalb dieser Entfernung in Metern wird nicht geprüft (spart Strahltests).
var min_distance: float = 4.0


## Liefert [code]true[/code], wenn der Weg von [param source] zu [param ear]
## in [param world] durch die Welt-Geometrie verdeckt ist.
func is_occluded(world: World3D, source: Vector3, ear: Vector3) -> bool:
	if world == null or source.distance_to(ear) < min_distance:
		return false
	var query := PhysicsRayQueryParameters3D.create(source + Vector3.UP * source_lift, ear, PhysicsLayers.WORLD)
	return not world.direct_space_state.intersect_ray(query).is_empty()
