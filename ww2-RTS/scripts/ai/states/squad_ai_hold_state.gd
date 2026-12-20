class_name SquadAIHoldState
extends SquadAIState
## Flagge halten: in Deckung im Radius bleiben und das Feuer erwidern. Geht
## die Flagge verloren oder wird sie umkämpft, wird sie wieder eingenommen.

## Siehe Klassenbeschreibung.
func decide(ai: SquadAI) -> SquadAIState:
	if ai.should_retreat():
		return SquadAIRetreatState.new()
	var objective := ai.get_objective()
	if objective == null:
		return null
	ai.update_stance()
	if objective.get_owner_faction() != ai.get_squad().get_faction() or objective.is_contested():
		return SquadAICaptureState.new()
	return null


## Liefert den Zustandsnamen.
func get_state_name() -> String:
	return "Flagge halten"
