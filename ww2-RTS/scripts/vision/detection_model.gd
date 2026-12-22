@abstract
class_name DetectionModel
extends RefCounted
## Abstrakte Strategie: wie weit und wie sicher ein Soldat entdeckt wird.
##
## Entwurfsmuster: [b]Strategy[/b]. Der [VisionSystem] fragt nur diese
## Schnittstelle ab; später lassen sich z. B. Nebel oder Nacht als eigenes
## Modell einsetzen, ohne den Ablauf der Sichtprüfung zu ändern.


## Liefert die größte Entfernung, auf die [param target] überhaupt entdeckt
## werden kann (vor der Sichtlinienprüfung, ohne Bewuchs). Dient als Vorfilter,
## damit nur nötige Strahlen geworfen werden.
@abstract func max_reach(target: Soldier) -> float


## Liefert die Wahrscheinlichkeit (0–1), dass [param target] in [param distance]
## Metern bei einer Prüfung entdeckt wird. [param visibility] ist die Restsicht
## der Sichtlinie (1 = frei, kleiner = durch Bäume oder Zäune gedämpft).
@abstract func detection_chance(distance: float, target: Soldier, visibility: float) -> float


## Liefert die Entfernung, bis zu der ein bereits entdecktes [param target]
## weiter verfolgt wird, solange die Sichtlinie besteht.
@abstract func tracking_reach(target: Soldier) -> float


## Liefert eine Obergrenze (m) für [method max_reach] und
## [method tracking_reach] über alle Ziele. Das [VisionSystem] überspringt
## damit weiter entfernte Ziele, ohne sie einzeln zu befragen. Vorgabe: keine
## Grenze (jedes Ziel wird befragt).
func reach_limit() -> float:
	return INF
