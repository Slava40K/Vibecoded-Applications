class_name AmbientReceiver
extends SkyMoodReceiver
## Überträgt eine Himmelsstimmung an das Umgebungslicht der Karte
## (Graphics-Modelling).
##
## Das Umgebungslicht kommt zum größeren Teil aus dem gerechneten Himmel. Der
## Rest ist ein festes Aufhelllicht in der Farbe der Stimmung; es ersetzt das
## Licht, das in Wirklichkeit vom sonnenbeschienenen Boden zurückkommt.

## Umgebung, deren Umgebungslicht gesetzt wird.
var _environment: Environment


## Legt den Abnehmer für die Umgebung [param environment] an.
func _init(environment: Environment) -> void:
	_environment = environment


## Schreibt Farbe und Anteil des Aufhelllichts von [param mood] in die
## Umgebung.
func apply(mood: SkyMood) -> void:
	_environment.ambient_light_color = mood.fill_color
	_environment.ambient_light_sky_contribution = 1.0 - clampf(mood.fill_amount, 0.0, 1.0)
