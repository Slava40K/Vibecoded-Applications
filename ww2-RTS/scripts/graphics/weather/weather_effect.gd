class_name WeatherEffect
extends Node3D
## Wettereffekt in der Spielwelt (Graphics-Modelling), abstrakte Basis.
##
## Ein Wettereffekt zeigt, was der Himmel allein nicht zeigen kann: fallende
## Tropfen ([RainEffect]), nassen Boden ([GroundWetness]). Er hängt als Kind
## unter dem [WeatherDirector]; der meldet ihn über einen
## [WeatherEffectReceiver] beim Himmel an. Danach bekommt der Effekt jede
## Änderung der Stimmung, auch jeden Zwischenstand einer Überblendung.[br][br]
## Neuer Effekt (Blitz, Schnee, Klang): Unterklasse schreiben und als Kind in
## [code]scenes/environment/weather.tscn[/code] hängen. Die vorhandenen
## Klassen bleiben dabei unverändert.


## Übernimmt die Werte von [param mood]. Unterklassen überschreiben das.
func apply_mood(_mood: SkyMood) -> void:
	push_error("WeatherEffect.apply_mood ist abstrakt und muss überschrieben werden")


## Stellt den Effekt so ein, als herrschte das aktuelle Wetter schon lange.
## [WeatherDirector] ruft das beim Start der Karte auf: Regnet es dann, ist
## der Boden sofort nass. Die Vorgabe tut nichts.
func settle() -> void:
	pass
