class_name ConquestRules
extends Node
## Spielregeln "Flaggen halten": Jede gehaltene Flagge bringt Siegpunkte
## ([member points_per_second] je Flagge). Wer zuerst [member score_to_win]
## Punkte hat, gewinnt die Runde. Wer keine lebenden Soldaten und keinen fahrbereiten
## Panzer mehr hat und auch keine Verstärkung mehr bekommen kann ([method ReinforcementManager.can_recover]),
## verliert sofort.
##
## Entwurfsmuster: [b]Observer[/b] (liest die [CapturePoint]s, meldet
## [signal score_changed] und [signal GameEvents.match_ended]).

## Ein Punktestand hat sich geändert.
signal score_changed(faction: Faction.Id, score: float)
## Die Runde ist entschieden (winner −1 = unentschieden, reason score, elimination oder draw).
signal match_ended(winner: int, reason: StringName)

## Punkte je Sekunde und gehaltener Flagge.
@export var points_per_second: float = 1.0
## Punkte zum Sieg (1000 = knapp 17 Minuten mit einer Flagge, gut acht mit
## zwei; 21.12.2026 auf Wunsch des Nutzers von 500 verdoppelt).
@export var score_to_win: float = 1000.0

## Verstärkungssystem (optional): Wer noch Verstärkung bekommen kann, ist
## ohne lebende Soldaten nicht besiegt.
var reinforcements: ReinforcementManager = null

## Punkte je Partei.
var _scores: Dictionary = { Faction.Id.GERMAN: 0.0, Faction.Id.SOVIET: 0.0 }
## Kein Sieger: Runde läuft noch oder endete unentschieden.
const NO_WINNER: int = -1

## Sieger oder [constant NO_WINNER].
var _winner: int = NO_WINNER
## Ist die Runde vorbei?
var _over: bool = false
## Hatte jede Partei schon einmal Soldaten? (Erst dann zählt "alle gefallen".)
var _seen_soldiers: Dictionary = {}


## Zählt Punkte und prüft das Rundenende.
func _physics_process(delta: float) -> void:
	if _over:
		return
	for node in get_tree().get_nodes_in_group(&"capture_points"):
		var point := node as CapturePoint
		if point and point.get_owner_faction() != CapturePoint.NEUTRAL:
			add_score(point.get_owner_faction(), points_per_second * delta)
	_check_elimination()


## Schreibt [param faction] [param amount] Punkte gut und prüft den Sieg.
func add_score(faction: Faction.Id, amount: float) -> void:
	if _over:
		return
	_scores[faction] = minf(float(_scores[faction]) + amount, score_to_win)
	score_changed.emit(faction, _scores[faction])
	if _scores[faction] >= score_to_win:
		_end(faction, &"score")


## Liefert den Punktestand von [param faction].
func get_score(faction: Faction.Id) -> float:
	return _scores[faction]


## Liefert den Sieger oder [constant NO_WINNER] (Runde läuft oder unentschieden).
func get_winner() -> int:
	return _winner


## Liefert [code]true[/code], wenn die Runde entschieden ist.
func is_over() -> bool:
	return _over


## Eine Partei ohne lebende Soldaten und ohne fahrbereiten Panzer (nachdem
## sie Einheiten hatte) und ohne Aussicht auf Verstärkung verliert.
## Fallen beide zugleich, endet die Runde unentschieden.
func _check_elimination() -> void:
	var alive := { Faction.Id.GERMAN: 0, Faction.Id.SOVIET: 0 }
	for squad in SquadRegistry.get_all():
		alive[squad.get_faction()] += squad.get_alive_strength()
	for node in get_tree().get_nodes_in_group(Tank.GROUP):
		var tank := node as Tank
		if tank and tank.is_alive() and alive.has(tank.get_faction()):
			alive[tank.get_faction()] += 1
	for faction: Faction.Id in alive:
		if alive[faction] > 0:
			_seen_soldiers[faction] = true
	var beaten: Array[Faction.Id] = []
	for faction: Faction.Id in alive:
		if alive[faction] == 0 and _seen_soldiers.has(faction) and not _can_recover(faction):
			beaten.append(faction)
	if beaten.size() >= 2:
		_end(NO_WINNER, &"draw")
	elif beaten.size() == 1:
		_end(Faction.opponent_of(beaten[0]), &"elimination")


## Liefert [code]true[/code], wenn [param faction] noch Verstärkung bekommen kann.
func _can_recover(faction: Faction.Id) -> bool:
	return is_instance_valid(reinforcements) and reinforcements.can_recover(faction)


## Beendet die Runde mit dem Sieger [param winner] ([constant NO_WINNER] =
## unentschieden).
func _end(winner: int, reason: StringName) -> void:
	if _over:
		return
	_over = true
	_winner = winner
	match_ended.emit(winner, reason)
	GameEvents.match_ended.emit(winner, reason)
