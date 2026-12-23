class_name FogReceiver
extends SkyMoodReceiver
## Überträgt eine Himmelsstimmung an den Nebel der Umgebung
## (Graphics-Modelling).

## Umgebung, deren Nebel gesetzt wird.
var _environment: Environment


## Legt den Abnehmer für die Umgebung [param environment] an.
func _init(environment: Environment) -> void:
	_environment = environment


## Schreibt Farbe und Dichte des Dunsts von [param mood] in die Umgebung.
func apply(mood: SkyMood) -> void:
	_environment.fog_light_color = mood.fog_color
	_environment.fog_density = mood.fog_density
	_environment.fog_sky_affect = mood.fog_sky_affect
