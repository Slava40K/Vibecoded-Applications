class_name ConquestRules
extends Node
## Spielregeln "Flagge halten": Wer die Flagge hält, sammelt Punkte. Wer
## zuerst [member score_to_win] Punkte hat, gewinnt die Runde. Wer keine
## lebenden Soldaten mehr hat, verliert sofort.
##
## Entwurfsmuster: [b]Observer[/b] (liest die [CapturePoint]s, meldet
## [signal score_changed] und [signal GameEvents.match_ended]).

## Ein Punktestand hat sich geändert.
signal score_changed(faction: Faction.Id, score: float)
## Die Runde ist entschieden.
signal match_ended(winner: Faction.Id, reason: StringName)

## Punkte je Sekunde und gehaltener Flagge.
@export var points_per_second: float = 1.0
## Punkte zum Sieg (300 = fünf Minuten Halten).
@export var score_to_win: float = 300.0

## Punkte je Partei.
var _scores: Dictionary = { Faction.Id.GERMAN: 0.0, Faction.Id.SOVIET: 0.0 }
## Sieger oder -1, solange die Runde läuft.
var _winner: int = -1
## Hatte jede Partei schon einmal Soldaten? (Erst dann zählt "alle gefallen".)
var _seen_soldiers: Dictionary = {}


## Zählt Punkte und prüft das Rundenende.
func _physics_process(delta: float) -> void:
	if _winner >= 0:
		return
	for node in get_tree().get_nodes_in_group(&"capture_points"):
		var point := node as CapturePoint
		if point and point.get_owner_faction() != CapturePoint.NEUTRAL:
			add_score(point.get_owner_faction(), points_per_second * delta)
	_check_elimination()


## Schreibt [param faction] [param amount] Punkte gut und prüft den Sieg.
func add_score(faction: Faction.Id, amount: float) -> void:
	if _winner >= 0:
		return
	_scores[faction] = minf(float(_scores[faction]) + amount, score_to_win)
	score_changed.emit(faction, _scores[faction])
	if _scores[faction] >= score_to_win:
		_end(faction, &"score")


## Liefert den Punktestand von [param faction].
func get_score(faction: Faction.Id) -> float:
	return _scores[faction]


## Liefert den Sieger oder -1, solange die Runde läuft.
func get_winner() -> int:
	return _winner


## Liefert [code]true[/code], wenn die Runde entschieden ist.
func is_over() -> bool:
	return _winner >= 0


## Eine Partei ohne lebende Soldaten (nachdem sie welche hatte) verliert.
func _check_elimination() -> void:
	var alive := { Faction.Id.GERMAN: 0, Faction.Id.SOVIET: 0 }
	for squad in SquadRegistry.get_all():
		alive[squad.get_faction()] += squad.get_alive_strength()
	for faction: Faction.Id in alive:
		if alive[faction] > 0:
			_seen_soldiers[faction] = true
	for faction: Faction.Id in alive:
		if alive[faction] == 0 and _seen_soldiers.has(faction):
			_end(Faction.opponent_of(faction), &"elimination")
			return


## Beendet die Runde mit dem Sieger [param winner].
func _end(winner: Faction.Id, reason: StringName) -> void:
	if _winner >= 0:
		return
	_winner = winner
	match_ended.emit(winner, reason)
	GameEvents.match_ended.emit(winner, reason)
