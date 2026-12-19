class_name FootstepMonitor
extends Node
## Löst Schritt- und Kriechgeräusche für Soldaten in Hörweite aus.
##
## Absprache mit "Gameplay-Logic": Statt eines Signals pro Schritt (zu viele
## Ereignisse auf dem Bus) fragt dieser Knoten jedes Bild die Geschwindigkeit
## ab: [method SquadRegistry.get_all] → [method Squad.alive_soldiers] →
## [method CharacterBody3D.get_real_velocity] und [method Soldier.get_stance].
## Er liest nur und verändert nichts an den Soldaten.
##
## Pro Soldat wird der zurückgelegte Weg aufsummiert; nach einer
## Schrittlänge (je Haltung) spielt ein Geräusch. Soldaten außerhalb von
## [member hearing_range] werden übersprungen.

## Hörweite für Schritte in Metern.
@export var hearing_range: float = 60.0
## Mindestgeschwindigkeit in m/s, ab der Schritte zu hören sind.
@export var min_speed: float = 0.3

## Schrittlänge in Metern je Haltung ([enum Stance.Id]: stehen, hocken, liegen).
const STRIDE: Dictionary[int, float] = {
	Stance.Id.STAND: 0.75,
	Stance.Id.CROUCH: 0.55,
	Stance.Id.PRONE: 0.9,
}
## Cue für Gehen und Hocken.
const STEP_ID: StringName = &"foley/footstep"
## Cue für Kriechen.
const CRAWL_ID: StringName = &"foley/crawl"

## Fassade zum Abspielen.
var _service: AudioFacade
## Instanz-ID des Soldaten → seit dem letzten Schritt zurückgelegter Weg.
var _walked: Dictionary[int, float] = {}


## Setzt die Fassade, über die gespielt wird.
func setup(service: AudioFacade) -> void:
	_service = service


## Prüft alle lebenden Soldaten in Hörweite.
func _process(delta: float) -> void:
	if _service == null:
		return
	var ear := _service.get_listener_position()
	var seen: Dictionary[int, float] = {}
	for squad: Squad in SquadRegistry.get_all():
		for soldier: Soldier in squad.alive_soldiers():
			var id := soldier.get_instance_id()
			var walked: float = _walked.get(id, randf() * 0.5)
			if soldier.global_position.distance_to(ear) <= hearing_range:
				walked = _advance(soldier, walked, delta)
			seen[id] = walked
	_walked = seen  # entfernt automatisch gefallene oder gelöschte Soldaten


## Summiert den Weg von [param soldier] auf und spielt bei voller Schrittlänge.
## Liefert den neuen Restweg.
func _advance(soldier: Soldier, walked: float, delta: float) -> float:
	var speed := soldier.get_real_velocity().length()
	if speed < min_speed:
		return walked
	var stance := soldier.get_stance()
	walked += speed * delta
	if walked >= STRIDE[stance]:
		walked -= STRIDE[stance]
		_service.play_at(CRAWL_ID if stance == Stance.Id.PRONE else STEP_ID, soldier.global_position)
	return walked
