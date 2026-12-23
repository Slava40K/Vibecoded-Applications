class_name WeatherEffectReceiver
extends SkyMoodReceiver
## Reicht die Stimmung des Himmels an einen Wettereffekt weiter
## (Graphics-Modelling).
##
## Entwurfsmuster: [b]Adapter[/b]. [SkyDirector] kennt nur [SkyMoodReceiver]
## (ohne Knoten), ein [WeatherEffect] ist ein Knoten der Spielwelt. Diese
## Klasse übersetzt zwischen beiden. Ist der Effekt schon aus der Szene
## entfernt, geschieht nichts.

## Effekt, der die Stimmung bekommt.
var _effect: WeatherEffect


## Legt den Abnehmer für [param effect] an.
func _init(effect: WeatherEffect) -> void:
	_effect = effect


## Gibt [param mood] an den Effekt weiter.
func apply(mood: SkyMood) -> void:
	if is_instance_valid(_effect):
		_effect.apply_mood(mood)
