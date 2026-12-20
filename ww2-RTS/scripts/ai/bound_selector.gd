@abstract
class_name BoundSelector
extends RefCounted
## Strategie (GoF [b]Strategy[/b]): wählt den nächsten Sprung eines Trupps
## auf dem Weg zu einem Ziel ("von Deckung zu Deckung").
##
## Konkrete Strategien: [CoverBoundSelector].


## Liefert den nächsten Sammelpunkt für [param squad] auf dem Weg nach
## [param goal]. [param threats] sind die bekannten Gegnerstellen.
@abstract func next_bound(squad: Squad, goal: Vector3, threats: Array[Vector3]) -> Vector3


## Liefert die beste Deckung in der Nähe von [param squad] (Richtung egal),
## um unter Feuer schnell Schutz zu finden; ohne Deckung den eigenen Standort.
@abstract func nearby_cover(squad: Squad, threats: Array[Vector3]) -> Vector3


## Liefert [code]true[/code], wenn am nächsten Sprungziel Deckung bezogen
## werden soll (im reinen Anmarsch nicht: Formation ist schneller).
@abstract func wants_cover(squad: Squad, goal: Vector3, threats: Array[Vector3]) -> bool
