class_name TankAI
extends RefCounted
## Führung eines computergesteuerten Panzers (21.12.2026).
##
## Bewusst einfach gehalten: Der Panzer unterstützt die Infanterie an der
## Flagge, die der [EnemyCommander] ihm zuweist ([method EnemyCommander.tank_objective_for]).
## Er fährt bis auf [constant STANDOFF] Meter an die Flagge heran (aus seiner
## Anfahrtsrichtung, damit er nicht in den Sandsackring fährt) und bleibt dort
## stehen. Bekämpfen muss er nichts eigens: Die Waffenstationen des Panzers
## suchen sich ihre Ziele selbst (feindliche Panzer zuerst, dann die nächsten
## bekannten Soldaten, siehe [NearestThreatTargetSelector]). Wechselt die
## Flagge, fährt er zur neuen.
##
## Entwurfsmuster: [b]Mediator[/b]-Teilnehmer wie [SquadAI]: Der
## [EnemyCommander] stimmt Trupps und Panzer ab, die [TankAI] setzt die
## Entscheidung als Befehl an den [TankCommander] des Panzers um.

## Abstand zwischen zwei Entscheidungen in Sekunden.
const DECISION_INTERVAL: float = 4.0
## So weit (m) vor der Flagge hält der Panzer an.
const STANDOFF: float = 30.0
## Spielraum (m): Steht der Panzer näher als [constant STANDOFF] plus dieser
## Wert an der Flagge, fährt er nicht erneut los.
const ARRIVED_SLACK: float = 15.0

## Der geführte Panzer.
var _tank: Tank
## Der Kommandeur der Partei.
var _commander: EnemyCommander
## Aktuelles Ziel (Flagge oder Feldquartier) oder [code]null[/code].
var _objective: ObjectiveZone = null
## Restzeit bis zur nächsten Entscheidung (s).
var _decide_left: float = 0.0


## Erzeugt die Führung für [param tank] unter [param commander].
func _init(tank: Tank, commander: EnemyCommander) -> void:
	_tank = tank
	_commander = commander


## Liefert den geführten Panzer.
func get_tank() -> Tank:
	return _tank


## Liefert das aktuelle Ziel (Flagge oder Feldquartier) oder [code]null[/code].
func get_objective() -> ObjectiveZone:
	return _objective


## Liefert [code]true[/code], solange der Panzer fahrbereit ist.
func is_alive() -> bool:
	return is_instance_valid(_tank) and _tank.is_alive()


## Ein Schritt von [param delta] Sekunden: entscheidet in festen Abständen.
func update(delta: float) -> void:
	if not is_alive():
		return
	_decide_left -= delta
	if _decide_left > 0.0:
		return
	_decide_left = DECISION_INTERVAL
	decide()


## Wählt die Flagge und befiehlt die Fahrt dorthin, wenn nötig.
func decide() -> void:
	if not is_alive():
		return
	var objective := _commander.tank_objective_for(_tank.global_position)
	if objective == null:
		return
	var changed := objective != _objective
	_objective = objective
	var flag := objective.global_position
	var to_flag := Vector3(flag.x - _tank.global_position.x, 0.0, flag.z - _tank.global_position.z)
	var distance := to_flag.length()
	if distance <= STANDOFF + ARRIVED_SLACK:
		return  # schon an der Flagge
	if not changed and _tank.get_commander().get_order_kind() != &"idle":
		return  # noch unterwegs zur selben Flagge
	var direction := to_flag / distance
	_tank.order_move(flag - direction * STANDOFF, direction)
