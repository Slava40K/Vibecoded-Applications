class_name ExposureReceiver
extends SkyMoodReceiver
## Überträgt eine Himmelsstimmung an die Belichtung des Bilds
## (Graphics-Modelling).
##
## Wie das Auge sich an wenig Licht gewöhnt, hellt eine Belichtung über 1 das
## ganze Bild auf. Die Tageszeit nutzt das bei tiefer Sonne, damit das Gefecht
## am Morgen und am Abend lesbar bleibt. Der Wert der Stimmung ist ein Faktor
## auf die Belichtung, die in der Umgebung eingestellt ist.

## Umgebung, deren Belichtung gesetzt wird.
var _environment: Environment
## Belichtung der Umgebung, wie sie auf der Platte steht (Faktor 1).
var _base: float


## Legt den Abnehmer für die Umgebung [param environment] an und merkt sich
## deren Belichtung als Ausgangswert.
func _init(environment: Environment) -> void:
	_environment = environment
	_base = environment.tonemap_exposure


## Schreibt die Belichtung von [param mood] in die Umgebung.
func apply(mood: SkyMood) -> void:
	_environment.tonemap_exposure = _base * maxf(mood.exposure, 0.0)
