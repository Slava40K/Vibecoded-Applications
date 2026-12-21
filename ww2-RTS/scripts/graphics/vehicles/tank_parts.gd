class_name TankParts
extends RefCounted
## Fertige Bauteile eines Panzers (Graphics-Modelling): das Ergebnis eines
## [TankMeshBuilder], zwischengespeichert in der [TankMeshLibrary] und von allen
## Panzern desselben Typs, derselben Ausführung und desselben Zustands geteilt.
##
## Jedes Teil liegt in seinem eigenen Koordinatensystem, damit [TankVisual] es
## drehen kann: die Wanne im Panzer, der Turm um den Drehkranz, Blende und Rohr
## um den Schildzapfen, die Kette um ihre eigene Mitte (x = 0).

## Bauplan des Typs.
var blueprint: TankBlueprint
## Ausführung (Anbauteile, Abnutzung) und Zustand, für die gebaut wurde.
var variant: int = 0
var wrecked: bool = false
## Wanne mit Laufwerk und Anbauteilen.
var hull: ArrayMesh
## Turm ohne Kanone, Ursprung in der Mitte des Drehkranzes.
var turret: ArrayMesh
## Blende und Rohrwiege, Ursprung am Schildzapfen.
var mantlet: ArrayMesh
## Rohr, Ursprung am Schildzapfen; läuft beim Schuss entlang +Z zurück.
var barrel: ArrayMesh
## Kette in mehreren Phasen (um Bruchteile eines Glieds verschoben), Mitte bei x = 0.
var track_phases: Array[ArrayMesh] = []
## Tatsächliche Gliedlänge der Kette in Metern (ein Durchlauf aller Phasen).
var track_pitch: float = 0.15
## Abgeworfene Kette eines Wracks (nur das untere Trum) oder [code]null[/code].
var track_broken: ArrayMesh
## Drehung des Turms und Rohrstellung in der Ruhelage (Wracks: verdreht, Rohr gesenkt).
var rest_turret_yaw: float = 0.0
var rest_gun_elevation: float = 0.0
## Mündung des Bug-MGs in der Wanne (im Panzer) und des achsparallelen MGs
## neben der Kanone (am Schildzapfen, bewegt sich mit Turm und Rohr).
var bow_mg_muzzle: Vector3 = Vector3.ZERO
var coax_muzzle: Vector3 = Vector3.ZERO
## Zahl der Dreiecke von Wanne, Turm, Blende, Rohr und beiden Ketten zusammen.
var triangle_count: int = 0
