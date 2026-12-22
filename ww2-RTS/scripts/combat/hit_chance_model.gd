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


## Liefert die Wahrscheinlichkeit (0–1), dass ein Schuss von [param shooter]
## den Panzer [param target] trifft. Nicht abstrakt: Modelle ohne eigene
## Regel nehmen nur Grundgenauigkeit und Entfernung.
func chance_against_tank(shooter: Soldier, target: Tank) -> float:
	var weapon := shooter.get_weapon()
	var distance := shooter.global_position.distance_to(target.global_position)
	return clampf(weapon.accuracy * RealisticHitChance.distance_factor(distance, weapon), 0.0, 1.0)
