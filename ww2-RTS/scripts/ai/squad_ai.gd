class_name SquadAI
extends RefCounted
## Steuert einen Gegner-Trupp selbstständig.
##
## Entwurfsmuster: [b]State[/b]. Was der Trupp gerade tut (vorrücken,
## Flagge einnehmen, halten, zurückziehen), entscheidet sein [SquadAIState];
## der nächste Sprung kommt aus einer [BoundSelector]-Strategie. Der
## [EnemyCommander] stimmt mehrere Trupps ab (Feuer und Bewegung).
##
## Die KI schummelt nicht: Sie kennt nur, was ihr Trupp sieht oder kürzlich
## gesehen hat ([SquadKnowledge]), dazu Ort und Stand der Flaggen und
## Feldquartiere (beides zeigt das HUD auch dem Spieler). Welches Ziel der
## Trupp nimmt (eine Flagge oder ein Feldquartier, beides [ObjectiveZone]),
## bestimmt der [EnemyCommander] ([method set_objective]). Schießen und Granaten werfen die Soldaten
## ohnehin selbst; die KI gibt nur Marsch- und Haltungsbefehle wie ein Spieler.

## Sekunden zwischen zwei Entscheidungen.
const DECISION_INTERVAL: float = 1.0
## Ab dieser mittleren Niederhaltung gilt der Trupp als unter Feuer.
const UNDER_FIRE_SUPPRESSION: float = 0.3
## Rückzug, wenn seit dem letzten Sammeln dieser Anteil gefallen ist.
const RETREAT_LOSS_RATIO: float = 0.5
## Mit so wenigen Soldaten greift ein Trupp nicht mehr an (kleine Trupps:
## siehe [method min_attack_strength]).
const MIN_ATTACK_STRENGTH: int = 4
## Anteil der Soldaten, die noch unterwegs sein dürfen, damit ein Sprung
## als beendet gilt (siehe [method is_mostly_settled]).
const STRAGGLER_SHARE: float = 0.25
## Bekannte Gegner näher als dies (m) gelten als Bedrohung für die Haltung.
const COMBAT_RANGE: float = 150.0

## Der gesteuerte Trupp.
var _squad: Squad
## Der Kommandeur (stimmt die Trupps ab).
var _commander: EnemyCommander
## Sammelpunkt für den Rückzug.
var _rally: Vector3
## Strategie für die Sprünge.
var _bounds: BoundSelector
## Aktueller Zustand.
var _state: SquadAIState
## Restzeit bis zur nächsten Entscheidung (s).
var _decide_left: float
## Stärke beim letzten Sammeln (Bezug für Verluste).
var _reference_strength: int
## Stärke bei der letzten Entscheidung (Verluste seitdem = unter Feuer).
var _last_strength: int
## Seitlicher Versatz der eigenen Angriffsbahn (m, rechts positiv).
var _lane_offset: float = 0.0
## Eigenes Ziel (vom [EnemyCommander]): eine Flagge oder ein Feldquartier.
## [code]null[/code] = die erste Flagge des Kommandeurs.
var _objective: ObjectiveZone = null
## Zufallsgenerator.
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


## Erzeugt die KI für [param squad] unter [param commander] mit dem
## Sammelpunkt [param rally] und der Sprung-Strategie [param bounds].
func _init(squad: Squad, commander: EnemyCommander, rally: Vector3, bounds: BoundSelector = null) -> void:
	_squad = squad
	_commander = commander
	_rally = rally
	_bounds = bounds if bounds else CoverBoundSelector.new()
	_rng.randomize()
	_decide_left = _rng.randf_range(0.0, DECISION_INTERVAL)
	_reference_strength = squad.get_alive_strength()
	_last_strength = _reference_strength
	change_state(SquadAIAdvanceState.new())


## Ein Schritt: entscheidet im Takt von [constant DECISION_INTERVAL].
func update(delta: float) -> void:
	if not is_instance_valid(_squad) or _squad.get_alive_strength() == 0:
		return
	_decide_left -= delta
	if _decide_left > 0.0:
		return
	_decide_left = DECISION_INTERVAL
	_state.add_time(DECISION_INTERVAL)
	var next := _state.decide(self)
	_last_strength = _squad.get_alive_strength()
	if next:
		change_state(next)


## Wechselt den Zustand.
func change_state(next: SquadAIState) -> void:
	if _state:
		_state.exit(self)
	_state = next
	_state.enter(self)


# ================================================================ Lage

## Liefert den Trupp.
func get_squad() -> Squad:
	return _squad


## Liefert den Zustand (für Anzeige und Prüfung).
func get_state() -> SquadAIState:
	return _state


## Liefert das eigene Ziel (Flagge oder Feldquartier) oder [code]null[/code].
func get_objective() -> ObjectiveZone:
	if is_instance_valid(_objective):
		return _objective
	return _commander.get_objective()


## Setzt das eigene Ziel (vom [EnemyCommander]). Bei einem Wechsel rückt
## der Trupp zum neuen Ziel vor (außer er zieht sich gerade zurück).
func set_objective(objective: ObjectiveZone) -> void:
	if objective == _objective:
		return
	var had_one := _objective != null
	_objective = objective
	if had_one and not (_state is SquadAIRetreatState):
		change_state(SquadAIAdvanceState.new())


## Setzt den seitlichen Versatz der Angriffsbahn (vom [EnemyCommander]).
func set_lane_offset(offset: float) -> void:
	_lane_offset = offset


## Liefert das eigene Ziel an der Flagge: um den Bahnversatz quer zur
## Anmarschrichtung verschoben, aber innerhalb des Eroberungsradius.
## Ohne Flagge der eigene Standort.
func get_goal() -> Vector3:
	var objective := get_objective()
	if objective == null:
		return _squad.get_center()
	var offset := clampf(_lane_offset, -objective.radius * 0.4, objective.radius * 0.4)
	return objective.global_position + _side_axis() * offset


## Liefert die seitliche Lage von [param point] zur Flagge entlang der
## Bahnachse (für die Verteilung der Bahnen).
func lateral_of(point: Vector3) -> float:
	var objective := get_objective()
	if objective == null:
		return 0.0
	return (point - objective.global_position).dot(_side_axis())


## Liefert die waagerechte Achse quer zur Anmarschrichtung (von der eigenen
## Seite zur Flagge, also quer zur Feindrichtung des Trupps).
func _side_axis() -> Vector3:
	var forward := _squad.get_enemy_direction()
	forward.y = 0.0
	if forward.length_squared() < 0.01:
		forward = Vector3.FORWARD
	return forward.normalized().cross(Vector3.UP)


## Liefert den Sammelpunkt.
func get_rally() -> Vector3:
	return _rally


## Liefert die Sprung-Strategie.
func get_bound_selector() -> BoundSelector:
	return _bounds


## Liefert den Kommandeur.
func get_commander() -> EnemyCommander:
	return _commander


## Liefert die bekannten Gegnerstellen (gesehen und kürzlich verloren).
func threats() -> Array[Vector3]:
	var now := VisionService.now()
	var knowledge := _squad.get_knowledge()
	var result: Array[Vector3] = []
	for enemy in knowledge.current_contacts(now):
		result.append(enemy.global_position)
	result.append_array(knowledge.last_known_positions(now))
	return result


## Liefert die Entfernung zur nächsten bekannten Gegnerstelle (INF = keine).
func nearest_threat_distance() -> float:
	var here := _squad.get_center()
	var best := INF
	for threat in threats():
		best = minf(best, here.distance_to(threat))
	return best


## Liefert die Richtung zur nächsten Bedrohung, sonst zu [param fallback].
func facing_towards_threat(fallback: Vector3) -> Vector3:
	var here := _squad.get_center()
	var target := fallback
	var best := INF
	for threat in threats():
		var distance := here.distance_to(threat)
		if distance < best:
			best = distance
			target = threat
	var direction := Vector3(target.x - here.x, 0.0, target.z - here.z)
	return direction.normalized() if direction.length_squared() > 0.01 else _squad.get_enemy_direction()


## Liefert [code]true[/code], solange ein Soldat des Trupps unterwegs ist.
func is_moving() -> bool:
	for soldier in _squad.attached_soldiers():
		if soldier.is_moving():
			return true
	return false


## Liefert [code]true[/code], wenn fast der ganze Trupp angekommen ist
## (höchstens [constant STRAGGLER_SHARE] noch unterwegs). Einzelne Soldaten,
## die an einem engen Platz hängen, halten den Trupp so nicht ewig auf.
func is_mostly_settled() -> bool:
	var members := _squad.attached_soldiers()
	if members.is_empty():
		return true
	var moving := 0
	for soldier in members:
		if soldier.is_moving():
			moving += 1
	return float(moving) / members.size() <= STRAGGLER_SHARE


## Liefert [code]true[/code], wenn der Trupp unter Feuer liegt: hohe mittlere
## Niederhaltung oder Verluste seit der letzten Entscheidung.
func is_under_fire() -> bool:
	var members := _squad.alive_soldiers()
	if members.is_empty():
		return false
	var total := 0.0
	for soldier in members:
		total += soldier.get_suppression()
	return total / members.size() >= UNDER_FIRE_SUPPRESSION or _squad.get_alive_strength() < _last_strength


## Liefert [code]true[/code], wenn der Trupp sich zurückziehen sollte.
func should_retreat() -> bool:
	var alive := _squad.get_alive_strength()
	return alive < _reference_strength * (1.0 - RETREAT_LOSS_RATIO) or alive < min_attack_strength()


## Liefert [code]true[/code], wenn der Trupp noch angreifen kann.
func can_attack() -> bool:
	return _squad.get_alive_strength() >= min_attack_strength()


## Liefert die Mindeststärke zum Angreifen: [constant MIN_ATTACK_STRENGTH],
## bei kleinen Trupps (Scharfschützen, Panzerabwehr) die halbe Sollstärke.
func min_attack_strength() -> int:
	return mini(MIN_ATTACK_STRENGTH, ceili(_squad.get_total_strength() * 0.5))


## Merkt sich die jetzige Stärke als Bezug für künftige Verluste (nach dem Sammeln).
func regroup() -> void:
	_reference_strength = _squad.get_alive_strength()


## Liefert [code]true[/code], wenn ein bekannter Gegner nahe genug für Gefechtshaltung ist.
func in_combat() -> bool:
	return nearest_threat_distance() <= COMBAT_RANGE


# ================================================================ Befehle

## Marschbefehl wie ein Spieler: nach [param target], Blick [param facing],
## mit Deckungssuche ([param use_cover]), [param run] = rennen. Gehend im Gefecht geduckt
## (kleineres Ziel, später entdeckt), sonst aufrecht.
func order_move(target: Vector3, facing: Vector3, run: bool = false, use_cover: bool = true) -> void:
	_squad.execute_move(target, facing, use_cover, run)
	# Nach dem Befehl setzen: execute_move stellt bei Deckung auf automatisch.
	_squad.execute_stance(Stance.Id.CROUCH if in_combat() and not run else Stance.AUTOMATIC)


## Haltung je Soldat, wie ein umsichtiger Spieler sie vorgeben würde:
## In Deckung wählen die Soldaten selbst (Deckungshaltung, niedergehalten
## flach). Wer im Gefecht ohne Deckung stehen bleibt, geht in die Hocke,
## unter Feuer flach auf den Boden. Unterwegs gilt die Haltung des
## Marschbefehls ([method order_move]).
func update_stance() -> void:
	var combat := in_combat()
	var lowered := Stance.Id.PRONE if is_under_fire() else Stance.Id.CROUCH
	for soldier in _squad.attached_soldiers():
		if soldier.is_moving():
			continue  # Haltung beim Marsch legt der Marschbefehl fest
		var exposed := combat and soldier.get_current_cover() == null
		soldier.set_stance_override(lowered if exposed else Stance.AUTOMATIC)


## Liefert den Anteil der Soldaten (0..1), die einen Deckungsplatz halten.
func cover_share() -> float:
	var members := _squad.attached_soldiers()
	if members.is_empty():
		return 1.0
	var covered := 0
	for soldier in members:
		if soldier.get_current_cover():
			covered += 1
	return float(covered) / members.size()


## Unter Feuer: Deckung in der Nähe beziehen (Richtung egal) und das Feuer erwidern.
func take_nearby_cover() -> void:
	var spot := _bounds.nearby_cover(_squad, threats())
	order_move(spot, facing_towards_threat(get_goal()), true)
