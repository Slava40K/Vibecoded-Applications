@abstract
class_name HitChanceModel
extends RefCounted
## Abstrakte Strategie: berechnet die Trefferchance eines einzelnen Schusses.
##
## Entwurfsmuster: [b]Strategy[/b]. Der [ShotResolver] kennt nur diese
## Schnittstelle; das Rechenmodell (einfach, realistisch, später z. B. mit
## Wetter oder Erfahrung) ist austauschbar.


## Liefert die Wahrscheinlichkeit (0–1), dass ein Schuss von [param shooter]
## [param target] trifft.
@abstract func chance(shooter: Soldier, target: Soldier) -> float
