class_name SkyMoodFilter
extends RefCounted
## Wandelt eine Himmelsstimmung ab, bevor der Himmel sie zeigt
## (Graphics-Modelling), abstrakte Basis.
##
## Das Wetter liefert dem [SkyDirector] eine Stimmung. Ein Filter legt etwas
## darüber, das vom Wetter unabhängig ist: Die Tageszeit ([DaylightFilter])
## färbt Dunst und Aufhelllicht, egal ob es gerade heiter ist oder regnet.
## So muss das Wetter die Tageszeit nicht kennen und die Tageszeit nicht das
## Wetter.[br][br]
## Entwurfsmuster: [b]Decorator[/b] auf der Stimmung. [SkyDirector] reicht
## jede Stimmung der Reihe nach durch alle mit
## [method SkyDirector.add_filter] angemeldeten Filter und gibt erst das
## Ergebnis an die [SkyMoodReceiver]. Ändert ein Filter seine eigenen Werte,
## ruft sein Besitzer [method SkyDirector.refresh] auf.


## Liefert die abgewandelte Fassung von [param mood]. [param mood] selbst
## bleibt unverändert. Unterklassen überschreiben das.
func filtered(mood: SkyMood) -> SkyMood:
	push_error("SkyMoodFilter.filtered ist abstrakt und muss überschrieben werden")
	return mood
