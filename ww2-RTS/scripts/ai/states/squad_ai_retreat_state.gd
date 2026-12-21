class_name SquadAIRetreatState
extends SquadAIState
## Rückzug nach hohen Verlusten: zum Sammelpunkt rennen, dort sammeln und
## nach [constant REGROUP_TIME] Sekunden wieder vorrücken, sofern der Trupp
## noch stark genug ist. Sonst bleibt er am Sammelpunkt in Deckung.

## Sammelzeit am Sammelpunkt (s).
const REGROUP_TIME: float = 40.0

## Nach so vielen Sekunden gilt der Trupp als angekommen, wenn fast alle da sind.
const RUN_TIMEOUT: float = 20.0

## Restzeit des Sammelns (s); läuft erst nach der Ankunft.
var _regroup_left: float = REGROUP_TIME
## Ist der Trupp am Sammelpunkt angekommen?
var _arrived: bool = false


## Beim Betreten zum Sammelpunkt rennen (aufrecht, schneller).
func enter(ai: SquadAI) -> void:
	ai.get_squad().execute_stance(Stance.AUTOMATIC)
	var objective := ai.get_objective()
	var facing := ai.facing_towards_threat(objective.global_position if objective else ai.get_rally())
	ai.order_move(ai.get_rally(), facing, true)


## Siehe Klassenbeschreibung.
func decide(ai: SquadAI) -> SquadAIState:
	if not _arrived:
		_arrived = not ai.is_moving() or (get_time() >= RUN_TIMEOUT and ai.is_mostly_settled())
		if _arrived:
			ai.update_stance()
		return null
	_regroup_left -= SquadAI.DECISION_INTERVAL
	if _regroup_left > 0.0 or not ai.can_attack():
		return null
	ai.regroup()
	return SquadAIAdvanceState.new()


## Liefert den Zustandsnamen.
func get_state_name() -> String:
	return "Rückzug"
