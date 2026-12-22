class_name VisionSystem
extends Node
## Autoload "VisionService": prüft gestaffelt, welche Gegner jeder Soldat
## sieht, und trägt Entdeckungen in das Lagebild seines Trupps ein.
##
## Entwurfsmuster: [b]Singleton[/b] (Autoload) für den einen Prüfablauf,
## [b]Strategy[/b] für das Entdeckungsmodell ([DetectionModel]) und
## [b]Observer[/b]: neue Sichtungen meldet er über
## [signal GameEvents.enemy_spotted].
##
## Leistung: Nicht jeder Soldat prüft jeden Frame. Alle lebenden Soldaten
## stehen in einer Runde; pro Physikschritt kommt nur der Anteil dran, der
## [constant VisionConfig.CHECK_RATE_HZ] Prüfungen je Soldat und Sekunde
## ergibt. Ein Strahl wird nur geworfen, wenn das Ziel nach Entfernung
## überhaupt entdeckbar wäre.
##
## Die Spielzeit [method now] zählt Physikschritte statt Echtzeit, damit
## Pausen und beschleunigte Tests richtig rechnen.

## Entdeckungsmodell (austauschbar).
var _model: DetectionModel = RealisticDetection.new()
## Sichtlinien-Dienst, entsteht beim ersten Physikschritt.
var _los: LineOfSight
## Zufallszahlen für die Entdeckungswürfe.
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Spielzeit in Sekunden.
var _now: float = 0.0
## Soldaten der laufenden Prüfrunde.
var _round: Array[Soldier] = []
## Nächster Soldat in [member _round].
var _index: int = 0
## Angesammelte, noch nicht ausgeführte Prüfungen (Bruchteile).
var _budget: float = 0.0


## Startet den Zufallsgenerator.
func _ready() -> void:
	_rng.randomize()


## Liefert die Spielzeit in Sekunden (Grundlage aller Kontakte).
func now() -> float:
	return _now


## Ersetzt das Entdeckungsmodell durch [param model].
func set_detection_model(model: DetectionModel) -> void:
	_model = model


## Liefert [code]true[/code], wenn ein Trupp der Partei [param faction] den
## Soldaten [param soldier] gerade sieht (Grundlage für den Nebel des Krieges).
func is_known_to_faction(soldier: Soldier, faction: Faction.Id) -> bool:
	return is_known_in(soldier, knowledge_of_faction(faction))


## Liefert die Lagebilder aller Trupps der Partei [param faction]. Wer im
## selben Bild viele Soldaten prüft (Nebel des Krieges, Trupp-Icons), holt sie
## einmal und fragt dann [method is_known_in], statt die Trupps für jeden
## Soldaten neu zusammenzusuchen.
func knowledge_of_faction(faction: Faction.Id) -> Array[SquadKnowledge]:
	var result: Array[SquadKnowledge] = []
	for squad in SquadRegistry.get_squads_of(faction):
		result.append(squad.get_knowledge())
	return result


## Liefert [code]true[/code], wenn eines der Lagebilder [param knowledge]
## (aus [method knowledge_of_faction]) den Soldaten [param soldier] gerade sieht.
func is_known_in(soldier: Soldier, knowledge: Array[SquadKnowledge]) -> bool:
	for view in knowledge:
		if view.is_current(soldier, _now):
			return true
	return false


## Führt die für diesen Schritt fälligen Prüfungen aus.
func _physics_process(delta: float) -> void:
	_now += delta
	if _los == null:
		_los = LineOfSight.new(get_viewport().find_world_3d().direct_space_state)
	if _index >= _round.size():
		_start_round()
	_budget += _round.size() * VisionConfig.CHECK_RATE_HZ * delta
	while _budget >= 1.0 and _index < _round.size():
		_budget -= 1.0
		var viewer: Soldier = _round[_index]
		_index += 1
		if is_instance_valid(viewer) and viewer.is_alive():
			_scan(viewer)


## Stellt eine neue Runde aus allen lebenden Soldaten zusammen.
func _start_round() -> void:
	_round.clear()
	for squad in SquadRegistry.get_all():
		_round.append_array(squad.alive_soldiers())
	_index = 0
	if _round.is_empty():
		_budget = 0.0


## Prüft alle Gegner von [param viewer] und trägt Entdeckungen ein.
func _scan(viewer: Soldier) -> void:
	var squad := viewer.get_squad()
	if squad == null:
		return
	var knowledge := squad.get_knowledge()
	var eye := LineOfSight.eye_of(viewer)
	var viewer_peek := LineOfSight.peek_radius_of(viewer)
	var here := viewer.global_position
	# Weiter als diese Grenze (mal Faktor der Trupptypen) reicht keine Sicht:
	# Solche Ziele kosten nur einen Entfernungsvergleich.
	var limit := _model.reach_limit()
	var viewer_type := viewer.get_squad_type()
	for other in SquadRegistry.get_all():
		if other.get_faction() == viewer.get_faction():
			continue
		# Alle Soldaten eines Trupps haben denselben Trupptyp, der Faktor gilt
		# also für den ganzen Trupp.
		var factor := _type_factor(viewer_type, other.get_squad_type())
		var cutoff := limit * factor
		for target in other.alive_soldiers():
			if here.distance_to(target.global_position) > cutoff:
				continue
			if _sees(viewer, target, knowledge, eye, viewer_peek, factor) and knowledge.report_seen(target, _now):
				GameEvents.enemy_spotted.emit(squad, target, target.global_position)


## Liefert [code]true[/code], wenn [param viewer] das [param target] bei dieser
## Prüfung sieht: bereits entdeckte Ziele werden verfolgt, solange die
## Sichtlinie besteht; neue Ziele werden ausgewürfelt.
func _sees(viewer: Soldier, target: Soldier, knowledge: SquadKnowledge, eye: Vector3, viewer_peek: float, factor: float) -> bool:
	# Trupptypen: Späher sehen weiter, Getarnte werden später entdeckt. Beides
	# wirkt wie eine kürzere bzw. längere Entfernung (auch auf die Obergrenze).
	var distance := viewer.global_position.distance_to(target.global_position) / factor
	var tracking := knowledge.is_current(target, _now)
	var reach := _model.tracking_reach(target) if tracking else _model.max_reach(target)
	if distance > reach:
		return false
	# Auge zu Auge: Wer sehen kann, kann auch gesehen werden (z. B. Kopf über der Brustwehr).
	var visibility := _los.visibility_between(eye, LineOfSight.eye_of(target),
			viewer_peek, LineOfSight.peek_radius_of(target))
	if visibility < VisionConfig.MIN_VISIBILITY:
		return false
	return tracking or _rng.randf() < _model.detection_chance(distance, target, visibility)


## Liefert den Faktor auf die Sichtweite eines Soldaten vom Trupptyp
## [param viewer_type] auf einen vom Trupptyp [param target_type]
## ([member SquadType.spotting] × [member SquadType.concealment]; ohne Typ 1).
static func _type_factor(viewer_type: SquadType, target_type: SquadType) -> float:
	var factor := 1.0
	if viewer_type:
		factor *= viewer_type.spotting
	if target_type:
		factor *= target_type.concealment
	return maxf(factor, 0.05)
