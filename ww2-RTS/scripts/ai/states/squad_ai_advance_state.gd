class_name SquadAIAdvanceState
extends SquadAIState
## Vorrücken zur Flagge von Deckung zu Deckung.
##
## Ablauf: Sprung zum nächsten Sammelpunkt ([BoundSelector]), dort sichern
## (Feuerschutz für den anderen Trupp), dann der nächste Sprung, sobald der
## [EnemyCommander] ihn erlaubt (im Gefecht springt immer nur ein Trupp).
## Gerät der Trupp unterwegs unter Feuer, sucht er sofort Deckung in der Nähe
## und erwidert das Feuer, bevor er weiterspringt.

## Sicherungszeit nach einem Sprung ohne bekannte Gegner (s).
const OVERWATCH_CALM: float = 1.0
## Sicherungszeit im Gefecht (s): kürzeste und längste.
const OVERWATCH_COMBAT_MIN: float = 6.0
const OVERWATCH_COMBAT_MAX: float = 10.0
## Pause nach dem Deckungsuchen unter Feuer (s).
const PINNED_PAUSE: float = 8.0
## Sprünge bis zu dieser Länge (m) werden im Gefecht gerannt.
const RUN_BOUND_LENGTH: float = 35.0
## Unter Feuer wird Deckung gesucht, wenn weniger als dieser Anteil des
## Trupps in Deckung ist.
const MIN_COVER_SHARE: float = 0.5
## Ein Sprung gilt nach so vielen Sekunden als beendet, wenn fast alle
## angekommen sind ([method SquadAI.is_mostly_settled]), spätestens nach
## [constant BOUND_TIMEOUT].
const STRAGGLER_WAIT: float = 10.0
const BOUND_TIMEOUT: float = 45.0
## Ab diesem Abstand zur Flagge (m über den Radius hinaus) wird eingenommen.
const CAPTURE_APPROACH: float = 25.0

## Restzeit der Sicherung bzw. Pause (s).
var _wait_left: float = 0.0
## Läuft gerade ein Sprung?
var _bounding: bool = false
## Wurde seit dem letzten Sprung schon Deckung in der Nähe gesucht?
var _sought_cover: bool = false
## Dauer des laufenden Sprungs (s).
var _bound_time: float = 0.0


## Beim Betreten sofort losspringen (keine Wartezeit).
func enter(ai: SquadAI) -> void:
	_wait_left = 0.0
	ai.update_stance()


## Siehe Klassenbeschreibung.
func decide(ai: SquadAI) -> SquadAIState:
	if ai.should_retreat():
		return SquadAIRetreatState.new()
	var objective := ai.get_objective()
	if objective == null:
		return null
	var here := ai.get_squad().get_center()
	if Vector2(here.x - objective.global_position.x, here.z - objective.global_position.z).length() <= objective.radius + CAPTURE_APPROACH:
		return SquadAICaptureState.new()
	ai.update_stance()
	if _bounding:
		_bound_time += SquadAI.DECISION_INTERVAL
	if ai.is_moving() and not _stragglers_only(ai):
		if _bounding and ai.is_under_fire():
			# Unter Feuer im Sprung: sofort Deckung in der Nähe, Feuer erwidern.
			_take_cover(ai)
		return null
	if _bounding:
		_bounding = false
		_wait_left = randf_range(OVERWATCH_COMBAT_MIN, OVERWATCH_COMBAT_MAX) if ai.in_combat() else OVERWATCH_CALM
	_wait_left -= SquadAI.DECISION_INTERVAL
	if ai.is_under_fire() and ai.cover_share() < MIN_COVER_SHARE and not _sought_cover:
		# Beim Sichern auf offenem Feld unter Feuer: in Deckung gehen.
		_take_cover(ai)
		return null
	if _wait_left > 0.0 or not ai.get_commander().may_bound(ai):
		return null
	var goal := ai.get_goal()
	var threats := ai.threats()
	var selector := ai.get_bound_selector()
	var bound := selector.next_bound(ai.get_squad(), goal, threats)
	var run := ai.in_combat() and here.distance_to(bound) <= RUN_BOUND_LENGTH
	ai.order_move(bound, ai.facing_towards_threat(goal), run, selector.wants_cover(ai.get_squad(), goal, threats))
	_bounding = true
	_bound_time = 0.0
	_sought_cover = false
	return null


## Liefert [code]true[/code], wenn nur noch Nachzügler unterwegs sind und der
## Sprung lange genug läuft (siehe [constant STRAGGLER_WAIT]).
func _stragglers_only(ai: SquadAI) -> bool:
	if not _bounding:
		return false
	return _bound_time >= BOUND_TIMEOUT or (_bound_time >= STRAGGLER_WAIT and ai.is_mostly_settled())


## Bezieht Deckung in der Nähe und pausiert danach [constant PINNED_PAUSE].
## Bis zum nächsten Sprung nur einmal (sonst pendelt der Trupp, wenn es
## keine bessere Deckung gibt).
func _take_cover(ai: SquadAI) -> void:
	ai.take_nearby_cover()
	_bounding = false
	_sought_cover = true
	_wait_left = PINNED_PAUSE


## Liefert [code]true[/code], solange ein Sprung läuft.
func is_bounding(_ai: SquadAI) -> bool:
	return _bounding


## Liefert den Zustandsnamen.
func get_state_name() -> String:
	return "Vorrücken"
