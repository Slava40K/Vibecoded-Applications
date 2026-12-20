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
	for squad in SquadRegistry.get_squads_of(faction):
		if squad.get_knowledge().is_current(soldier, _now):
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
	for other in SquadRegistry.get_all():
		if other.get_faction() == viewer.get_faction():
			continue
		for target in other.alive_soldiers():
			if _sees(viewer, target, knowledge, eye, viewer_peek) and knowledge.report_seen(target, _now):
				GameEvents.enemy_spotted.emit(squad, target, target.global_position)


## Liefert [code]true[/code], wenn [param viewer] das [param target] bei dieser
## Prüfung sieht: bereits entdeckte Ziele werden verfolgt, solange die
## Sichtlinie besteht; neue Ziele werden ausgewürfelt.
func _sees(viewer: Soldier, target: Soldier, knowledge: SquadKnowledge, eye: Vector3, viewer_peek: float) -> bool:
	# Trupptypen: Späher sehen weiter, Getarnte werden später entdeckt. Beides
	# wirkt wie eine kürzere bzw. längere Entfernung (auch auf die Obergrenze).
	var distance := viewer.global_position.distance_to(target.global_position) / _range_factor(viewer, target)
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


## Liefert den Faktor auf die Sichtweite von [param viewer] auf [param target]
## aus den Trupptypen ([member SquadType.spotting] × [member SquadType.concealment]).
static func _range_factor(viewer: Soldier, target: Soldier) -> float:
	var factor := 1.0
	var viewer_type := viewer.get_squad_type()
	if viewer_type:
		factor *= viewer_type.spotting
	var target_type := target.get_squad_type()
	if target_type:
		factor *= target_type.concealment
	return maxf(factor, 0.05)
