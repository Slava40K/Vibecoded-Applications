class_name EnemyCommander
extends Node
## Führt alle Trupps einer computergesteuerten Partei.
##
## Jeder Trupp hat seine eigene [SquadAI]; der Kommandeur stimmt sie ab:
## - Ziel ist die Flagge ([CapturePoint]).
## - Feuer und Bewegung: Kennt irgendein Trupp Gegner, springt immer nur ein
##   Trupp, während die anderen aus der Deckung Feuerschutz geben
##   ([method may_bound]). Ohne Feindberührung rücken alle zugleich vor.
## - Jeder Trupp bekommt eine eigene Angriffsbahn ([constant LANE_SPACING]
##   seitlich versetzt), damit die Trupps nicht in dieselbe Deckung drängen
##   und die Flagge von zwei Seiten fassen.
## - Die KI startet erst, wenn die Wegfindung fertig ist, und nach
##   [member start_delay] Sekunden.

## Seitlicher Abstand der Angriffsbahnen (m).
const LANE_SPACING: float = 20.0

## Wartezeit nach dem Start der Karte (s).
@export var start_delay: float = 5.0

## Die gesteuerten Trupps.
var _ais: Array[SquadAI] = []
## Das Ziel.
var _objective: CapturePoint
## Läuft die KI schon?
var _running: bool = false


## Legt das Ziel fest.
func set_objective(objective: CapturePoint) -> void:
	_objective = objective


## Übernimmt [param squad] mit dem Rückzugs-Sammelpunkt [param rally].
func add_squad(squad: Squad, rally: Vector3) -> SquadAI:
	var ai := SquadAI.new(squad, self, rally)
	_ais.append(ai)
	return ai


## Liefert das Ziel oder [code]null[/code].
func get_objective() -> CapturePoint:
	return _objective if is_instance_valid(_objective) else null


## Liefert die KIs der Trupps.
func get_squad_ais() -> Array[SquadAI]:
	return _ais


## Startet die KI (nach Wegfindung und Wartezeit).
func start() -> void:
	_assign_lanes()
	if start_delay > 0.0:
		await get_tree().create_timer(start_delay, false).timeout
	_running = true


## Liefert [code]true[/code], wenn [param asker] jetzt springen darf
## (siehe Klassenbeschreibung).
func may_bound(asker: SquadAI) -> bool:
	var contact := false
	for ai in _ais:
		if ai.get_squad().get_alive_strength() > 0 and not ai.threats().is_empty():
			contact = true
			break
	if not contact:
		return true
	for ai in _ais:
		if ai != asker and ai.get_squad().get_alive_strength() > 0 and ai.get_state().is_bounding(ai):
			return false
	return true


## Verteilt die Bahnen gleichmäßig um die Mitte (zwei Trupps: −10 m und +10 m),
## geordnet nach der seitlichen Lage der Sammelpunkte, damit sich die Wege
## der Trupps nicht kreuzen.
func _assign_lanes() -> void:
	var objective := get_objective()
	if objective == null:
		return
	var ordered := _ais.duplicate()
	ordered.sort_custom(func(a: SquadAI, b: SquadAI) -> bool:
		return a.lateral_of(a.get_rally()) < b.lateral_of(b.get_rally()))
	var count := ordered.size()
	for i in count:
		(ordered[i] as SquadAI).set_lane_offset((i - (count - 1) / 2.0) * LANE_SPACING)


## Lässt jede Trupp-KI im Takt entscheiden.
func _physics_process(delta: float) -> void:
	if not _running:
		return
	for ai in _ais:
		ai.update(delta)
