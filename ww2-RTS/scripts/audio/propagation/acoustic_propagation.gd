class_name AcousticPropagation
extends SoundPropagation
## Realistische Schallausbreitung für ein Schlachtfeld mit großen Reichweiten.
##
## - Schall braucht Zeit: 343 m/s, ein Schuss in 400 m ist erst nach
##   über einer Sekunde zu hören (typisch für Men of War / Gates of Hell).
## - Nahe Schüsse knallen scharf, ferne rollen dumpf. Zwischen
##   [member far_blend_start] und [member near_fade_end] werden beide
##   Schichten gleichleistungs-übergeblendet.

## Schallgeschwindigkeit in m/s (Luft bei etwa 20 °C).
var speed_of_sound: float = 343.0
## Ab dieser Entfernung in Metern wird die Verzögerung hörbar angewendet.
## Darunter wäre sie kürzer als ein Bild und nur störend.
var delay_threshold: float = 25.0
## Ab dieser Entfernung in Metern setzt die ferne Schicht ein.
var far_blend_start: float = 40.0
## Ab dieser Entfernung in Metern ist die nahe Schicht vollständig ausgeblendet.
var near_fade_end: float = 220.0


## Laufzeit = Entfernung / Schallgeschwindigkeit, unterhalb der Schwelle 0.
func get_delay(distance: float) -> float:
	return distance / speed_of_sound if distance > delay_threshold else 0.0


## Nahe Schicht: voll bis [member far_blend_start], dann Kosinus-Ausblendung.
func get_near_gain_db(distance: float) -> float:
	return gain_to_db(cos(_blend(distance) * PI * 0.5))


## Ferne Schicht: Sinus-Einblendung ab [member far_blend_start].
func get_far_gain_db(distance: float) -> float:
	return gain_to_db(sin(_blend(distance) * PI * 0.5))


## Fortschritt der Überblendung von 0 (nah) bis 1 (fern).
func _blend(distance: float) -> float:
	return clampf(inverse_lerp(far_blend_start, near_fade_end, distance), 0.0, 1.0)
