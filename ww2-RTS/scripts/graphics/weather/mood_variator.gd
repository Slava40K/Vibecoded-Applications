class_name MoodVariator
extends Resource
## Wandelt eine Himmelsstimmung leicht ab (Graphics-Modelling), damit dieselbe
## Wetterlage nie zweimal genau gleich aussieht.
##
## Jeder Wert streut um die Vorgabe der Stimmung: mal etwas mehr Wolken, mal
## ein anderer Wind, mal etwas mehr Dunst. Die Streuung ist so klein, dass die
## Wetterlage erkennbar bleibt („aufgelockert" wird nicht „bedeckt"). Trockene
## Stimmungen bleiben trocken, in Regenstimmungen regnet es immer.[br][br]
## Alle Streuungen sind Exporte; mit lauter Nullen kommt die Stimmung
## unverändert zurück.

## Kleinste Regenstärke, die eine Regenstimmung nach dem Abwandeln behält.
const MIN_RAIN: float = 0.05

## Streuung der Bedeckung nach oben und unten (Anteil des Himmels).
@export_range(0.0, 0.5) var coverage_spread: float = 0.07
## Streuung der Wolkendichte nach oben und unten.
@export_range(0.0, 0.5) var density_spread: float = 0.08
## Streuung der ausgefransten Wolkenränder nach oben und unten.
@export_range(0.0, 0.5) var erosion_spread: float = 0.1
## Streuung der Wolkenhöhe nach oben und unten in Metern.
@export_range(0.0, 1000.0) var cloud_base_spread: float = 150.0
## Streuung der Schleierwolken nach oben und unten.
@export_range(0.0, 0.5) var cirrus_spread: float = 0.15
## Streuung des Dunsts in der Luft als Anteil des Werts (0,2 = ±20 %).
@export_range(0.0, 0.9) var haze_spread: float = 0.2
## Streuung des Dunsts über dem Gelände als Anteil des Werts.
@export_range(0.0, 0.9) var fog_spread: float = 0.15
## Größte Drehung des Winds in Grad nach beiden Seiten (180 = der Wind kann
## aus jeder Richtung kommen).
@export_range(0.0, 180.0) var wind_turn_degrees: float = 180.0
## Streuung der Windstärke als Anteil des Werts.
@export_range(0.0, 0.9) var wind_speed_spread: float = 0.3
## Streuung der Regenstärke als Anteil des Werts.
@export_range(0.0, 0.9) var rain_spread: float = 0.25


## Liefert eine mit [param rng] leicht abgewandelte Kopie von [param mood].
## [param mood] selbst bleibt unverändert.
func varied(mood: SkyMood, rng: RandomNumberGenerator) -> SkyMood:
	var result := mood.copy()
	result.cloud_coverage = clampf(mood.cloud_coverage + _around(rng, coverage_spread), 0.0, 1.0)
	result.cloud_density = clampf(mood.cloud_density + _around(rng, density_spread), 0.0, 1.0)
	result.cloud_erosion = clampf(mood.cloud_erosion + _around(rng, erosion_spread), 0.0, 1.0)
	result.cloud_base = clampf(mood.cloud_base + _around(rng, cloud_base_spread), 300.0, 6000.0)
	result.cirrus_amount = clampf(mood.cirrus_amount + _around(rng, cirrus_spread), 0.0, 1.0)
	result.haze = mood.haze * (1.0 + _around(rng, haze_spread))
	result.ground_haze = mood.ground_haze * (1.0 + _around(rng, haze_spread))
	result.fog_density = mood.fog_density * (1.0 + _around(rng, fog_spread))
	result.wind = mood.wind.rotated(deg_to_rad(_around(rng, wind_turn_degrees))) \
			* (1.0 + _around(rng, wind_speed_spread))
	if mood.rain > 0.0:
		result.rain = clampf(mood.rain * (1.0 + _around(rng, rain_spread)), MIN_RAIN, 1.0)
	return result


## Würfelt mit [param rng] einen Wert zwischen −[param spread] und
## +[param spread].
func _around(rng: RandomNumberGenerator, spread: float) -> float:
	return rng.randf_range(-spread, spread)
