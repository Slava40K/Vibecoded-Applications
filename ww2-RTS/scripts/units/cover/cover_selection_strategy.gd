@abstract
class_name CoverSelectionStrategy
extends RefCounted
## Abstrakte Strategie zur Auswahl von Deckungsplätzen für einen Trupp.
##
## Entwurfsmuster: [b]Strategy[/b]. Der [Squad] fragt nur "welche Plätze
## nahe diesem Ziel?"; wie bewertet wird (Schutz, Ausrichtung, Entfernung,
## später auch Sichtlinie zum Feind), ist austauschbar.


## Wählt höchstens [param max_count] freie Plätze aus [param candidates]
## nahe [param target] für eine Bedrohung aus Richtung [param threat_direction].
## Liefert die Plätze sortiert vom besten zum schlechtesten.
@abstract func select(candidates: Array[CoverPoint], target: Vector3, threat_direction: Vector3, max_count: int) -> Array[CoverPoint]
