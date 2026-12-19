@abstract
class_name SoundPropagation
extends RefCounted
## Abstrakte Schallausbreitung: wie Entfernung Verzögerung und Klangschicht beeinflusst.
##
## Entwurfsmuster: [b]Strategy[/b]. Der [AudioService] fragt nur diese
## Schnittstelle; ob Schall verzögert ankommt und wann vom nahen auf den
## fernen Klang übergeblendet wird, entscheidet die eingesetzte Unterklasse
## ([AcousticPropagation] realistisch, [InstantPropagation] ohne Effekte).
##
## Godot dämpft Lautstärke und Höhen mit der Entfernung bereits selbst im
## [AudioStreamPlayer3D]; diese Strategie ergänzt das, was Godot nicht kann.

## Lautstärke in Dezibel, die als "stumm" gilt.
const SILENT_DB: float = -80.0


## Liefert die Laufzeit des Schalls in Sekunden für [param distance] Meter.
@abstract func get_delay(distance: float) -> float


## Liefert die Zusatzlautstärke in Dezibel für die nahe Klangschicht
## (scharfer Knall) bei [param distance] Metern. [constant SILENT_DB] = nicht abspielen.
@abstract func get_near_gain_db(distance: float) -> float


## Liefert die Zusatzlautstärke in Dezibel für die ferne Klangschicht
## (dumpfes Rollen) bei [param distance] Metern. [constant SILENT_DB] = nicht abspielen.
@abstract func get_far_gain_db(distance: float) -> float


## Wandelt einen linearen Faktor 0..1 in Dezibel um; 0 ergibt [constant SILENT_DB].
static func gain_to_db(gain: float) -> float:
	return linear_to_db(gain) if gain > 0.001 else SILENT_DB
