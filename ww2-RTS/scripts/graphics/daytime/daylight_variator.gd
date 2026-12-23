class_name DaylightVariator
extends Resource
## Wandelt das Licht einer Tageszeit leicht ab (Graphics-Modelling), damit die
## Sonne nicht bei jedem Start an genau derselben Stelle steht.
##
## Die Streuung ist so klein, dass die Tageszeit erkennbar bleibt: Der Abend
## bleibt ein Abend mit tiefer Sonne, nur fallen die Schatten mal etwas mehr
## nach Osten und mal etwas mehr nach Süden. Mit lauter Nullen kommt das Licht
## unverändert zurück.

## Tiefster Sonnenstand in Grad, den ein abgewandeltes Licht behält. Darunter
## liegt das Gelände fast ganz im Schatten.
const MIN_ELEVATION: float = 3.0

## Größte Drehung der Sonne um den Horizont in Grad nach beiden Seiten.
@export_range(0.0, 90.0) var azimuth_spread: float = 10.0
## Streuung der Sonnenhöhe als Anteil des Werts (0,12 = ±12 %).
@export_range(0.0, 0.9) var elevation_spread: float = 0.12
## Streuung der Stärke des Sonnenlichts als Anteil des Werts.
@export_range(0.0, 0.9) var energy_spread: float = 0.05


## Liefert eine mit [param rng] leicht abgewandelte Kopie von [param light].
## [param light] selbst bleibt unverändert.
func varied(light: Daylight, rng: RandomNumberGenerator) -> Daylight:
	var result := light.copy()
	result.sun_azimuth = fposmod(light.sun_azimuth + _around(rng, azimuth_spread), 360.0)
	result.sun_elevation = clampf(light.sun_elevation * (1.0 + _around(rng, elevation_spread)),
			minf(MIN_ELEVATION, light.sun_elevation), SunLight.MAX_ELEVATION)
	result.sun_energy = light.sun_energy * (1.0 + _around(rng, energy_spread))
	return result


## Würfelt mit [param rng] einen Wert zwischen −[param spread] und
## +[param spread].
func _around(rng: RandomNumberGenerator, spread: float) -> float:
	return rng.randf_range(-spread, spread)
