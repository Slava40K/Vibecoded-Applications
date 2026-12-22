class_name ConquestRules
extends Node
## Spielregeln: Wie eine Runde endet.
##
## - [b]Feldquartier:[/b] Wer das Feldquartier ([FieldHQ]) des Gegners
##   einnimmt, gewinnt sofort (Grund [code]hq_captured[/code]). Fallen beide
##   Feldquartiere im selben Bild, endet die Runde unentschieden
##   ([code]hq_draw[/code]). Auf einer Karte mit Feldquartieren ist das die
##   einzige Siegbedingung (Auftrag vom 22.12.2026): Wer alle Einheiten
##   verliert, sammelt weiter Punkte und kann neue Trupps anfordern, solange
##   sein Feldquartier steht.
## - [b]Vernichtung[/b] (nur auf Karten ohne Feldquartier, die sonst nie
##   enden würden): Wer keine lebenden Soldaten und keinen fahrbereiten
##   Panzer mehr hat und auch keine Verstärkung mehr bekommen kann
##   ([method ReinforcementManager.can_recover]), verliert sofort
##   ([code]elimination[/code]); trifft es beide zugleich, ist es
##   unentschieden ([code]draw[/code]).
##
## Siegpunkte gibt es nicht mehr (Entscheidung des Nutzers, 22.12.2026):
## Flaggen bringen nur noch Punkte für Verstärkung ([ReinforcementManager],
## [ScoreIncomeRule]).
##
## Entwurfsmuster: [b]Observer[/b] (hört auf [signal FieldHQ.captured], meldet
## [signal match_ended] und [signal GameEvents.match_ended]).

## Die Runde ist entschieden (winner −1 = unentschieden, reason hq_captured,
## elimination, draw oder hq_draw).
signal match_ended(winner: int, reason: StringName)

## Kein Sieger: Runde läuft noch oder endete unentschieden.
const NO_WINNER: int = -1
## Gründe für das Rundenende.
const REASON_HQ_CAPTURED: StringName = &"hq_captured"
const REASON_HQ_DRAW: StringName = &"hq_draw"
const REASON_ELIMINATION: StringName = &"elimination"
const REASON_DRAW: StringName = &"draw"

## Verstärkungssystem (optional): Wer noch Verstärkung bekommen kann, ist
## ohne lebende Soldaten nicht besiegt.
var reinforcements: ReinforcementManager = null

## Die Feldquartiere, deren Einnahme die Runde entscheidet.
var _headquarters: Array[FieldHQ] = []
## Parteien, die in diesem Bild ein Feldquartier eingenommen haben.
var _hq_winners: Array[int] = []
## Sieger oder [constant NO_WINNER].
var _winner: int = NO_WINNER
## Ist die Runde vorbei?
var _over: bool = false
## Hatte jede Partei schon einmal Soldaten? (Erst dann zählt "alle gefallen".)
var _seen_soldiers: Dictionary = {}


## Prüft das Rundenende durch Vernichtung, aber nur auf Karten ohne
## Feldquartier: Sonst entscheidet allein dessen Einnahme.
func _physics_process(_delta: float) -> void:
	if _over or has_headquarters():
		return
	_check_elimination()


## Meldet [param hq] bei den Regeln an: Seine Einnahme beendet die Runde.
func add_headquarters(hq: FieldHQ) -> void:
	if hq == null or _headquarters.has(hq):
		return
	_headquarters.append(hq)
	hq.captured.connect(_on_hq_captured)


## Liefert die angemeldeten Feldquartiere.
func get_headquarters() -> Array[FieldHQ]:
	return _headquarters


## Liefert [code]true[/code], wenn die Karte Feldquartiere hat.
func has_headquarters() -> bool:
	return not _headquarters.is_empty()


## Liefert den Sieger oder [constant NO_WINNER] (Runde läuft oder unentschieden).
func get_winner() -> int:
	return _winner


## Liefert [code]true[/code], wenn die Runde entschieden ist.
func is_over() -> bool:
	return _over


## Ein Feldquartier ist gefallen. Entschieden wird erst am Ende des Bildes
## ([method _resolve_hq_captures]), damit zwei Feldquartiere, die im selben
## Bild fallen, als Unentschieden zählen und nicht die Reihenfolge der Knoten
## den Sieger bestimmt.
func _on_hq_captured(by_faction: Faction.Id) -> void:
	if _over:
		return
	if not _hq_winners.has(by_faction):
		_hq_winners.append(by_faction)
	if _hq_winners.size() == 1:
		_resolve_hq_captures.call_deferred()


## Beendet die Runde nach den in diesem Bild gefallenen Feldquartieren.
func _resolve_hq_captures() -> void:
	var winners := _hq_winners.duplicate()
	_hq_winners.clear()
	if _over or winners.is_empty():
		return
	if winners.size() >= 2:
		_end(NO_WINNER, REASON_HQ_DRAW)
	else:
		_end(winners[0], REASON_HQ_CAPTURED)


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
		_end(NO_WINNER, REASON_DRAW)
	elif beaten.size() == 1:
		_end(Faction.opponent_of(beaten[0]), REASON_ELIMINATION)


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
