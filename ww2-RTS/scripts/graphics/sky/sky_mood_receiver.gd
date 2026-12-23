class_name SkyMoodReceiver
extends RefCounted
## Abnehmer einer Himmelsstimmung (Graphics-Modelling), abstrakte Basis.
##
## Entwurfsmuster: [b]Observer[/b]. [SkyDirector] kennt nur diese
## Schnittstelle und ruft bei jeder Änderung der Stimmung [method apply] an
## allen angemeldeten Abnehmern auf. Jede Unterklasse überträgt die Werte an
## genau eine Stelle: [SkyShaderReceiver] an den Himmel-Shader,
## [CloudShadowReceiver] an die Wolkenschatten am Boden, [FogReceiver] an den
## Nebel, [AmbientReceiver] an das Aufhelllicht, [ExposureReceiver] an die
## Belichtung. Was das Wetter später noch beeinflussen soll (Regen, Klang, Sicht),
## kommt als weitere Unterklasse dazu und wird mit
## [method SkyDirector.add_receiver] angemeldet; die vorhandenen Klassen
## bleiben dabei unverändert.


## Überträgt die Werte von [param mood]. Unterklassen überschreiben das.
func apply(_mood: SkyMood) -> void:
	push_error("SkyMoodReceiver.apply ist abstrakt und muss überschrieben werden")
