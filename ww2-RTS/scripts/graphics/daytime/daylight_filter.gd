class_name DaylightFilter
extends SkyMoodFilter
## Legt die Tageszeit über die Stimmung des Wetters (Graphics-Modelling).
##
## Das Wetter beschreibt Dunst und Aufhelllicht für den hellen Tag. Dieser
## Filter multipliziert die Faktoren eines [Daylight] darauf: mehr Bodendunst
## am Morgen, dunkleres und röteres Aufhelllicht am Abend. Alles andere an der
## Stimmung (Wolken, Wind, Regen) bleibt, wie das Wetter es will.

## Licht der Tageszeit, dessen Faktoren gelten.
var _light: Daylight = Daylight.new()


## Übernimmt die Faktoren von [param light]. Danach ruft der Besitzer
## [method SkyDirector.refresh] auf.
func set_light(light: Daylight) -> void:
	_light = light.copy()


## Liefert eine Kopie von [param mood] mit den Faktoren der Tageszeit.
func filtered(mood: SkyMood) -> SkyMood:
	var result := mood.copy()
	result.exposure = mood.exposure * _light.exposure_scale
	result.sky_energy = mood.sky_energy * _light.sky_energy_scale
	result.haze = mood.haze * _light.haze_scale
	result.ground_haze = mood.ground_haze * _light.ground_haze_scale
	result.fog_density = mood.fog_density * _light.fog_density_scale
	result.fog_color = _tinted(mood.fog_color, _light.fog_tint)
	result.fill_color = _tinted(mood.fill_color, _light.fill_tint)
	return result


## Liefert [param color] mal [param tint], Kanal für Kanal, ohne die Deckkraft
## zu ändern.
func _tinted(color: Color, tint: Color) -> Color:
	return Color(color.r * tint.r, color.g * tint.g, color.b * tint.b, color.a)
