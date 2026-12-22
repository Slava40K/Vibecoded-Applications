class_name AtGunParts
extends RefCounted
## Die fertigen Bauteile einer Panzerabwehrkanone (Graphics-Modelling), wie
## sie das [AtGunVisual] zusammensetzt. Alle Geschütze eines Typs teilen sich
## diese Meshes (Muster [b]Flyweight[/b], siehe [AtGunMeshLibrary]).

## Bauplan des Typs.
var blueprint: AtGunBlueprint
## Unterlafette mit Rädern, Achse und Holmen (im Geschütz, bewegt sich nicht).
var carriage: ArrayMesh
## Oberlafette mit Schild und Zieleinrichtung (um den Drehpunkt, schwenkt zur Seite).
var upper: ArrayMesh
## Rohrwiege (um den Schildzapfen, hebt und senkt sich).
var cradle: ArrayMesh
## Rohr mit Bodenstück und Mündungsbremse (um den Schildzapfen, läuft beim Schuss zurück).
var barrel: ArrayMesh
## Dreiecke aller Bauteile zusammen.
var triangle_count: int = 0
