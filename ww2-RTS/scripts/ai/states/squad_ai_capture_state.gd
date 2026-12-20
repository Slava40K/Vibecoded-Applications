class_name SquadAICaptureState
extends SquadAIState
## Flagge einnehmen: in den Eroberungsradius gehen (Deckungsplätze dort
## werden automatisch besetzt) und bleiben, bis die Flagge der eigenen Partei
## gehört und nicht umkämpft ist.

## Nach so vielen Sekunden wird der Marschbefehl erneuert, falls noch Soldaten
## außerhalb des Radius sind.
const REORDER_INTERVAL: float = 15.0

## Restzeit bis zum erneuten Befehl (s).
var _reorder_left: float = 0.0


## Beim Betreten in die Flagge marschieren.
func enter(ai: SquadAI) -> void:
	_order(ai)


## Siehe Klassenbeschreibung.
func decide(ai: SquadAI) -> SquadAIState:
	if ai.should_retreat():
		return SquadAIRetreatState.new()
	var objective := ai.get_objective()
	if objective == null:
		return null
	var faction := ai.get_squad().get_faction()
	if objective.get_owner_faction() == faction and not objective.is_contested():
		return SquadAIHoldState.new()
	ai.update_stance()
	_reorder_left -= SquadAI.DECISION_INTERVAL
	if _reorder_left <= 0.0 and not ai.is_moving() and _outside_count(ai, objective) > 0:
		_order(ai)
	return null


## Marschbefehl in den Radius der Flagge.
func _order(ai: SquadAI) -> void:
	var objective := ai.get_objective()
	if objective == null:
		return
	_reorder_left = REORDER_INTERVAL
	ai.order_move(ai.get_goal(), ai.facing_towards_threat(objective.global_position), ai.in_combat())


## Zählt die Soldaten außerhalb des Radius.
static func _outside_count(ai: SquadAI, objective: CapturePoint) -> int:
	var count := 0
	for soldier in ai.get_squad().attached_soldiers():
		if not objective.contains(soldier.global_position):
			count += 1
	return count


## Liefert den Zustandsnamen.
func get_state_name() -> String:
	return "Flagge einnehmen"
