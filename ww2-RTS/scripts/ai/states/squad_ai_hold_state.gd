class_name SquadAIHoldState
extends SquadAIState
## Ziel halten: in Deckung im Radius bleiben und das Feuer erwidern. Geht
## die Flagge verloren oder wird sie umkämpft (bzw. wird das eigene
## Feldquartier bedrängt), wird sie wieder eingenommen.
## Pioniere bauen an der ruhigen Flagge eine Feldstellung.

## Pioniere warten so lange (s) nach dem Einnehmen, bevor sie bauen.
const FORTIFY_DELAY: float = 5.0

## Hat der Trupp an dieser Flagge schon gebaut (höchstens einmal je Halten)?
var _fortified: bool = false


## Siehe Klassenbeschreibung.
func decide(ai: SquadAI) -> SquadAIState:
	if ai.should_retreat():
		return SquadAIRetreatState.new()
	var objective := ai.get_objective()
	if objective == null:
		return null
	ai.update_stance()
	if not objective.is_secure_for(ai.get_squad().get_faction()):
		return SquadAICaptureState.new()
	_try_fortify(ai)
	return null


## Pioniere bauen an einer ruhigen, gehaltenen Flagge eine Feldstellung.
func _try_fortify(ai: SquadAI) -> void:
	var squad := ai.get_squad()
	if not _fortified and squad.get_fortifications_left() > 0 and squad.get_engineering_work() == null \
			and not ai.in_combat() and not ai.is_moving() and get_time() >= FORTIFY_DELAY:
		_fortified = squad.execute_engineering(Squad.TASK_BUILD)


## Liefert den Zustandsnamen.
func get_state_name() -> String:
	return "Flagge halten"
