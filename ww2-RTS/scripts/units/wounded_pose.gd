class_name WoundedPose
extends RefCounted
## Bewegung eines schwer Verwundeten am Boden (Graphics-Modelling): Er liegt auf
## dem Rücken, wälzt sich von einer Seite auf die andere, zieht die Beine an,
## krümmt sich und hält sich die Wunde.
##
## Rechnet nur Winkel und Punkte aus; [SoldierModel] überträgt sie auf seine
## Gelenke. Der Schmerz kommt in Wellen und lässt nach, je näher der Soldat dem
## Verbluten ist ([member bleeding]). Jeder Soldat bewegt sich in eigenem Takt.

## Stellen im Raum des Oberkörpers, an die sich ein Verwundeter fasst: Bauch,
## linke und rechte Seite, Brust.
const WOUNDS: Array[Vector3] = [
	Vector3(0.0, 0.12, -0.17), Vector3(-0.13, 0.16, -0.14), Vector3(0.13, 0.16, -0.14), Vector3(0.03, 0.34, -0.17)]
## Größte Drehung (rad) um die Körperlängsachse beim Wälzen.
const MAX_ROLL: float = 0.95
## Stärke der Bewegung direkt nach der Verwundung und kurz vor dem Verbluten.
const STRENGTH_FRESH: float = 1.0
const STRENGTH_FADING: float = 0.2
## Halber Abstand (m) der beiden Hände auf der Wunde.
const HAND_SPREAD: float = 0.045

## Anteil der Zeit bis zum Verbluten, der schon verstrichen ist (0 bis 1).
var bleeding: float = 0.0

## Drehung um die Körperlängsachse (0 = auf dem Rücken).
var roll: float = 0.0
## Beugung von Oberschenkeln und Knien (links, rechts).
var thigh: Array[float] = [0.0, 0.0]
var shin: Array[float] = [0.0, 0.0]
## Drehung von Oberkörper und Kopf.
var torso: Vector3 = Vector3.ZERO
var head: Vector3 = Vector3.ZERO
## Ziele der Hände im Raum des Oberkörpers (links, rechts).
var hands: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]

## Stelle der Wunde im Raum des Oberkörpers.
var _wound: Vector3
## Eigener Takt und Startpunkt der Bewegung.
var _rate: float
var _time: float


## Würfelt Wunde und Takt mit [param rng] aus.
func _init(rng: RandomNumberGenerator) -> void:
	_wound = WOUNDS[rng.randi() % WOUNDS.size()]
	_rate = rng.randf_range(0.85, 1.2)
	_time = rng.randf() * 100.0
	advance(0.0)


## Rechnet die Haltung [param delta] Sekunden weiter.
func advance(delta: float) -> void:
	_time += delta * _rate
	var strength := lerpf(STRENGTH_FRESH, STRENGTH_FADING, bleeding)
	# Schmerzwellen: mal krümmt er sich heftig, mal liegt er fast still
	var pain := strength * (0.65 + 0.35 * sin(_time * 0.8))
	roll = MAX_ROLL * pain * sin(_time * 1.1)
	for i in 2:
		var kick := sin(_time * 2.3 + 2.2 * float(i)) + 0.4 * sin(_time * 4.1 + float(i))
		thigh[i] = maxf(0.08, (0.75 - 0.35 * float(i)) * strength + 0.4 * pain * kick)
		shin[i] = -1.8 * thigh[i]   # die Fersen schleifen dabei über den Boden
	torso = Vector3(
			-pain * (0.22 + 0.2 * sin(_time * 1.7)),
			0.18 * pain * sin(_time * 1.4 + 1.0),
			0.16 * pain * sin(_time * 2.0))
	head = Vector3(-0.1 - 0.25 * pain * sin(_time * 1.7), 0.75 * pain * sin(_time * 1.9 + 0.7), 0.0)
	var press := Vector3(0.0, 0.03 * sin(_time * 2.6), 0.0) * pain
	hands[0] = _wound + press + Vector3(-HAND_SPREAD, 0.0, 0.0)
	# Die rechte Hand lässt die Wunde ab und zu los und greift zur Seite
	var reach := smoothstep(0.55, 0.95, sin(_time * 0.7)) * strength
	hands[1] = (_wound + press + Vector3(HAND_SPREAD, 0.03, -0.02)).lerp(Vector3(0.62, 0.42, 0.0), reach)
