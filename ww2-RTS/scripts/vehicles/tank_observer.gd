class_name TankObserver
extends RefCounted
## Aufklärung eines Panzers: welche Gegner seine Waffen bekämpfen dürfen.
##
## Soldaten: Die Besatzung beobachtet selbst nach den Regeln des Sichtsystems
## ([DetectionModel], [VisionConfig]: Haltung, Bewegung, Deckung, Bewuchs,
## Mündungsfeuer, höchstens 120 m) und führt ihr eigenes Lagebild
## ([SquadKnowledge]). Dazu kommt, was die eigenen Trupps gerade sehen: Die
## Infanterie klärt für den Panzer auf. Nur so nutzt er seine Reichweite von
## rund 300 m aus, denn selbst sieht er nicht weiter als ein Soldat.
##
## Panzer: Gegnerische Panzer in Kampfentfernung gelten als bekannt (groß,
## laut, nicht zu verstecken); ob freie Schussbahn besteht, prüft die
## Waffenstation.

## Abstand der eigenen Beobachtung in Sekunden (wie
## [constant VisionConfig.CHECK_RATE_HZ] je Soldat).
const CHECK_INTERVAL: float = 0.25

## Der beobachtende Panzer.
var _tank: Tank
## Entdeckungsmodell (dasselbe wie beim Sichtsystem der Soldaten).
var _model: DetectionModel = RealisticDetection.new()
## Eigenes Lagebild der Besatzung.
var _knowledge: SquadKnowledge = SquadKnowledge.new()
## Zufallszahlen für die Entdeckungswürfe.
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Restzeit bis zur nächsten Beobachtung (s).
var _check_left: float


## Erzeugt die Aufklärung für [param tank].
func _init(tank: Tank) -> void:
	_tank = tank
	_rng.randomize()
	_check_left = _rng.randf_range(0.0, CHECK_INTERVAL)  # Panzer über die Zeit verteilen


## Ersetzt das Entdeckungsmodell durch [param model].
func set_detection_model(model: DetectionModel) -> void:
	_model = model


## Liefert das eigene Lagebild der Besatzung (ohne die Meldungen der Trupps).
func get_knowledge() -> SquadKnowledge:
	return _knowledge


## Lässt die Zeit um [param delta] Sekunden fortschreiten und beobachtet, wenn
## es wieder so weit ist.
func update(delta: float) -> void:
	_check_left -= delta
	if _check_left > 0.0:
		return
	_check_left = CHECK_INTERVAL
	_scan()


## Liefert alle lebenden gegnerischen Soldaten, die der Panzer selbst oder ein
## Trupp seiner Partei gerade sieht (jeden nur einmal).
func known_soldiers() -> Array[Soldier]:
	var now := VisionService.now()
	var result: Array[Soldier] = _knowledge.current_contacts(now)
	for squad in SquadRegistry.get_squads_of(_tank.get_faction()):
		for soldier in squad.get_knowledge().current_contacts(now):
			if not result.has(soldier):
				result.append(soldier)
	return result


## Liefert alle fahrbereiten gegnerischen Panzer in Kampfentfernung.
func enemy_tanks() -> Array[Tank]:
	var result: Array[Tank] = []
	if not _tank.is_inside_tree():
		return result
	var origin := _tank.global_position
	for node in _tank.get_tree().get_nodes_in_group(Tank.GROUP):
		var other := node as Tank
		if other == null or other == _tank or not other.is_alive() or other.get_faction() == _tank.get_faction():
			continue
		if origin.distance_to(other.global_position) <= TankSpec.ENGAGEMENT_RANGE:
			result.append(other)
	return result


## Prüft alle gegnerischen Soldaten und trägt Entdeckungen ins Lagebild ein.
func _scan() -> void:
	var now := VisionService.now()
	var eye := _tank.get_eye_position()
	var own_radius := _tank.get_bounding_radius()
	var los := _tank.get_line_of_sight()
	for squad in SquadRegistry.get_all():
		if squad.get_faction() == _tank.get_faction():
			continue
		for target in squad.alive_soldiers():
			if _sees(target, eye, own_radius, los, now):
				_knowledge.report_seen(target, now)


## Liefert [code]true[/code], wenn die Besatzung [param target] bei dieser
## Prüfung sieht: bereits entdeckte Ziele werden verfolgt, solange die
## Sichtlinie besteht; neue Ziele werden ausgewürfelt (wie
## [method VisionSystem._sees]).
func _sees(target: Soldier, eye: Vector3, own_radius: float, los: LineOfSight, now: float) -> bool:
	# Tarnung der Trupptypen (Scharfschützen, Aufklärer) wirkt wie im
	# [VisionSystem] als größere Entfernung, auch für die Panzerbesatzung.
	var distance := eye.distance_to(target.global_position) / concealment_of(target)
	var tracking := _knowledge.is_current(target, now)
	var reach := _model.tracking_reach(target) if tracking else _model.max_reach(target)
	if distance > reach:
		return false
	var visibility := los.visibility_between(eye, LineOfSight.eye_of(target), own_radius, LineOfSight.peek_radius_of(target))
	if visibility < VisionConfig.MIN_VISIBILITY:
		return false
	return tracking or _rng.randf() < _model.detection_chance(distance, target, visibility)


## Liefert den Tarnfaktor von [param target] aus seinem Trupptyp
## ([member SquadType.concealment], kleiner = später entdeckt); ohne Typ 1.
static func concealment_of(target: Soldier) -> float:
	var type := target.get_squad_type()
	return maxf(type.concealment, 0.05) if type else 1.0
