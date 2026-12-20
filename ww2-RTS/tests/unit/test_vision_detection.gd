extends "res://tests/framework/test_case.gd"
## Unit-Tests für RealisticDetection und VisionConfig (Block A, Sichtsystem).
##
## Vorgabe (docs/ARCHITEKTUR.md, „Sicht“): Reichweite = Haltung des Ziels × 1,25 wenn es
## läuft × 0,6 in Deckung × Restsicht der Linie, höchstens MAX_SIGHT_RANGE. Bis 30 % der
## Reichweite wird sicher entdeckt, danach sinkt die Chance je Prüfung linear auf 10 % an
## der Grenze. Mündungsfeuer verrät 4 s lang bis FIRING_REVEAL_RANGE (× Restsicht).
## Verfolgen bis zum 1,5-Fachen der Reichweite.
##
## Die Entfernungen werden vom Nutzer oft neu abgestimmt (zuletzt 19.12.2026: 120 m Sicht,
## stehend 85, hockend 40, liegend 17 m). Deshalb sind sie nur in
## test_config_contract_values fest eingetragen; alle anderen Tests rechnen aus VisionConfig.
##
## Die Soldaten stehen ohne Trupp und ohne Physik in einem leeren Knoten (Attrappen-Welt).

var root: Node3D
var model: RealisticDetection


func before_each() -> void:
	root = Node3D.new()
	add_child(root)
	model = RealisticDetection.new()


func after_each() -> void:
	root.free()


## Soldat ohne Trupp, eingefroren (kein Physikschritt), in der Haltung [param stance].
func _soldier(stance: Stance.Id = Stance.Id.STAND) -> Soldier:
	var s := FactionFactory.for_faction(Faction.Id.SOVIET).create_soldier(SoldierRole.Id.RIFLEMAN, null)
	root.add_child(s)
	s.set_physics_process(false)
	s.set_stance_override(stance)
	return s


func _moving(s: Soldier) -> Soldier:
	s.change_state(SoldierMovingState.new(s, Vector3(50, 0, 0)))
	return s


func _in_cover(s: Soldier) -> Soldier:
	var cover := CoverPoint.new()
	root.add_child(cover)
	s.get_cover_reservation().reserve(cover)
	s.get_cover_reservation().occupy()
	return s


## Grundreichweite der Haltung (offenes Gelände, unbewegt).
func _r(stance: Stance.Id) -> float:
	return VisionConfig.DETECTION_RANGE[stance]


## Reichweite nach Vorgabe, auf die Obergrenze gedeckelt.
func _cap(reach: float) -> float:
	return minf(reach, VisionConfig.MAX_SIGHT_RANGE)


func _fired(s: Soldier, seconds_ago: float = 0.0) -> Soldier:
	s.get_combat()._since_fired = seconds_ago
	return s


# ---------------------------------------------------------------- VisionConfig (Vertragswerte)

## Vom Nutzer festgelegte Werte (Stand 19.12.2026). Ändern sie sich, wird nur dieser Test angepasst.
func test_config_contract_values() -> void:
	assert_eq(VisionConfig.MAX_SIGHT_RANGE, 120.0, "Sicht höchstens 120 m")
	assert_eq(VisionConfig.DETECTION_RANGE[Stance.Id.STAND], 85.0, "stehend 85 m")
	assert_eq(VisionConfig.DETECTION_RANGE[Stance.Id.CROUCH], 40.0, "hockend 40 m")
	assert_eq(VisionConfig.DETECTION_RANGE[Stance.Id.PRONE], 17.0, "liegend 17 m")
	assert_eq(VisionConfig.MOVING_FACTOR, 1.25, "laufend × 1,25")
	assert_eq(VisionConfig.COVER_FACTOR, 0.6, "in Deckung × 0,6")
	assert_eq(VisionConfig.FOLIAGE_VISIBILITY, 0.5, "Baum lässt 50 % durch")
	assert_eq(VisionConfig.FENCE_VISIBILITY, 0.85, "Zaun lässt 85 % durch")
	assert_eq(VisionConfig.MIN_VISIBILITY, 0.1, "unter 10 % gesperrt")
	assert_eq(VisionConfig.SURE_DETECTION_FRACTION, 0.3, "sicher bis 30 %")
	assert_eq(VisionConfig.EDGE_DETECTION_CHANCE, 0.1, "10 % an der Grenze")
	assert_eq(VisionConfig.FIRING_REVEAL_TIME, 4.0, "Mündungsfeuer 4 s")
	assert_eq(VisionConfig.FIRING_REVEAL_RANGE, 120.0, "Mündungsfeuer bis 120 m")
	assert_eq(VisionConfig.TRACKING_FACTOR, 1.5, "Verfolgen 1,5-fach")
	assert_eq(VisionConfig.CHECK_RATE_HZ, 4.0, "4 Prüfungen je Soldat und Sekunde")
	assert_eq(VisionConfig.CONTACT_TIMEOUT, 1.0, "Kontakt verfällt nach 1 s")
	assert_eq(VisionConfig.MEMORY_TIME, 30.0, "letzte Position 30 s")
	for stance: int in Stance.Id.values():
		assert_true(VisionConfig.DETECTION_RANGE.has(stance), "Reichweite für Haltung %d vorhanden" % stance)


## Innere Stimmigkeit, unabhängig von den konkreten Zahlen.
func test_config_is_consistent() -> void:
	assert_true(_r(Stance.Id.STAND) > _r(Stance.Id.CROUCH), "Stehende sieht man weiter als Hockende")
	assert_true(_r(Stance.Id.CROUCH) > _r(Stance.Id.PRONE), "Hockende weiter als Liegende")
	assert_true(_r(Stance.Id.STAND) <= VisionConfig.MAX_SIGHT_RANGE, "Grundreichweite nie über der Obergrenze")
	assert_true(VisionConfig.FIRING_REVEAL_RANGE <= VisionConfig.MAX_SIGHT_RANGE, "Mündungsfeuer nie über der Obergrenze")
	assert_true(VisionConfig.FIRING_REVEAL_RANGE >= _r(Stance.Id.STAND), "Mündungsfeuer verrät mindestens so weit wie Stehen")
	assert_between(VisionConfig.SURE_DETECTION_FRACTION, 0.0, 1.0, "Anteil sichere Entdeckung")
	assert_between(VisionConfig.EDGE_DETECTION_CHANCE, 0.0, 1.0, "Chance an der Grenze")


func test_model_is_a_detection_model() -> void:
	assert_true(model is DetectionModel, "RealisticDetection erfüllt die Strategie-Schnittstelle")


# ---------------------------------------------------------------- max_reach

func test_max_reach_per_stance() -> void:
	for stance: Stance.Id in [Stance.Id.STAND, Stance.Id.CROUCH, Stance.Id.PRONE]:
		assert_almost(model.max_reach(_soldier(stance)), _cap(_r(stance)), 0.001, "Haltung %d" % stance)


func test_max_reach_moving() -> void:
	var f := VisionConfig.MOVING_FACTOR
	assert_almost(model.max_reach(_moving(_soldier(Stance.Id.CROUCH))), _cap(_r(Stance.Id.CROUCH) * f), 0.001, "hockend laufend × 1,25")
	assert_almost(model.max_reach(_moving(_soldier(Stance.Id.PRONE))), _cap(_r(Stance.Id.PRONE) * f), 0.001, "kriechend × 1,25")
	assert_true(model.max_reach(_moving(_soldier(Stance.Id.PRONE))) > model.max_reach(_soldier(Stance.Id.PRONE)), "Bewegung verrät")


func test_max_reach_in_cover() -> void:
	var f := VisionConfig.COVER_FACTOR
	for stance: Stance.Id in [Stance.Id.STAND, Stance.Id.CROUCH, Stance.Id.PRONE]:
		assert_almost(model.max_reach(_in_cover(_soldier(stance))), _cap(_r(stance) * f), 0.001, "in Deckung × 0,6 (Haltung %d)" % stance)


func test_max_reach_capped() -> void:
	var standing_moving := _r(Stance.Id.STAND) * VisionConfig.MOVING_FACTOR
	assert_almost(model.max_reach(_moving(_soldier(Stance.Id.STAND))), _cap(standing_moving), 0.001, "stehend laufend")
	assert_almost(model.max_reach(_fired(_moving(_soldier(Stance.Id.STAND)))), _cap(maxf(standing_moving, VisionConfig.FIRING_REVEAL_RANGE)), 0.001, "laufend und schießend")
	for stance: Stance.Id in [Stance.Id.STAND, Stance.Id.CROUCH, Stance.Id.PRONE]:
		for s: Soldier in [_soldier(stance), _moving(_soldier(stance)), _fired(_soldier(stance)), _in_cover(_soldier(stance)), _fired(_moving(_soldier(stance)))]:
			assert_true(model.max_reach(s) <= VisionConfig.MAX_SIGHT_RANGE, "Deckel MAX_SIGHT_RANGE (Haltung %d)" % stance)


func test_max_reach_with_muzzle_flash() -> void:
	var prone := _in_cover(_soldier(Stance.Id.PRONE))
	var hidden := _cap(_r(Stance.Id.PRONE) * VisionConfig.COVER_FACTOR)
	var flash := _cap(maxf(hidden, VisionConfig.FIRING_REVEAL_RANGE))
	assert_almost(model.max_reach(prone), hidden, 0.001, "ohne Schuss")
	_fired(prone, 0.0)
	assert_almost(model.max_reach(prone), flash, 0.001, "gerade geschossen")
	_fired(prone, VisionConfig.FIRING_REVEAL_TIME - 0.01)
	assert_almost(model.max_reach(prone), flash, 0.001, "kurz vor Ablauf noch verraten")
	_fired(prone, VisionConfig.FIRING_REVEAL_TIME)
	assert_almost(model.max_reach(prone), hidden, 0.001, "nach Ablauf nicht mehr")


func test_never_fired_is_not_revealed() -> void:
	var s := _soldier(Stance.Id.PRONE)
	assert_true(s.get_seconds_since_fired() > 1000.0, "Vorbedingung: nie geschossen")
	assert_almost(model.max_reach(s), _r(Stance.Id.PRONE), 0.001, "nie geschossen: Grundreichweite")


# ---------------------------------------------------------------- chance_within

func test_chance_sure_within_30_percent() -> void:
	assert_eq(RealisticDetection.chance_within(0.0, 400.0), 1.0, "Abstand 0")
	assert_eq(RealisticDetection.chance_within(60.0, 400.0), 1.0, "15 %")
	assert_eq(RealisticDetection.chance_within(120.0, 400.0), 1.0, "genau 30 %")


func test_chance_falls_linearly_to_10_percent() -> void:
	assert_almost(RealisticDetection.chance_within(400.0, 400.0), 0.1, 0.0001, "an der Grenze 10 %")
	assert_almost(RealisticDetection.chance_within(260.0, 400.0), 0.55, 0.0001, "Mitte zwischen 30 % und Grenze")
	assert_almost(RealisticDetection.chance_within(190.0, 400.0), 0.775, 0.0001, "ein Viertel des Abfalls")
	var previous := 1.0
	for i in range(0, 401, 5):
		var c := RealisticDetection.chance_within(float(i), 400.0)
		assert_true(c <= previous + 0.000001, "Chance steigt nie mit der Entfernung (%d m)" % i)
		assert_between(c, 0.1 - 0.000001, 1.0, "innerhalb der Reichweite zwischen 10 %% und 100 %% (%d m)" % i)
		previous = c


func test_chance_zero_beyond_reach() -> void:
	assert_eq(RealisticDetection.chance_within(400.01, 400.0), 0.0, "knapp dahinter")
	assert_eq(RealisticDetection.chance_within(1000.0, 400.0), 0.0, "weit dahinter")
	assert_eq(RealisticDetection.chance_within(10.0, 0.0), 0.0, "Reichweite 0")
	assert_eq(RealisticDetection.chance_within(0.0, 0.0), 0.0, "Reichweite 0, Abstand 0: keine Division durch 0")
	assert_eq(RealisticDetection.chance_within(10.0, -5.0), 0.0, "negative Reichweite")


# ---------------------------------------------------------------- detection_chance

func test_detection_chance_open_field() -> void:
	var sure := VisionConfig.SURE_DETECTION_FRACTION
	var edge := VisionConfig.EDGE_DETECTION_CHANCE
	for stance: Stance.Id in [Stance.Id.STAND, Stance.Id.CROUCH, Stance.Id.PRONE]:
		var s := _soldier(stance)
		var r := _cap(_r(stance))
		assert_eq(model.detection_chance(r * sure * 0.99, s, 1.0), 1.0, "knapp unter 30 %%: sicher (Haltung %d)" % stance)
		assert_almost(model.detection_chance(r * (1.0 + sure) / 2.0, s, 1.0), (1.0 + edge) / 2.0, 0.0001, "Mitte des Abfalls (Haltung %d)" % stance)
		assert_almost(model.detection_chance(r, s, 1.0), edge, 0.0001, "an der Grenze 10 %% (Haltung %d)" % stance)
		assert_eq(model.detection_chance(r + 1.0, s, 1.0), 0.0, "1 m dahinter: nie (Haltung %d)" % stance)


func test_detection_chance_scales_with_visibility() -> void:
	var s := _soldier(Stance.Id.STAND)
	var r := _r(Stance.Id.STAND)
	var tree := VisionConfig.FOLIAGE_VISIBILITY
	assert_eq(model.detection_chance(r * tree * 0.3, s, tree), 1.0, "hinter einem Baum sicher bis 30 % der halben Reichweite")
	assert_almost(model.detection_chance(r * tree, s, tree), 0.1, 0.0001, "hinter einem Baum Grenze bei halber Reichweite")
	assert_eq(model.detection_chance(r * tree + 1.0, s, tree), 0.0, "hinter einem Baum 1 m dahinter: nie")
	var fence := VisionConfig.FENCE_VISIBILITY
	assert_almost(model.detection_chance(r * fence, s, fence), 0.1, 0.0001, "hinter einem Zaun Grenze bei 85 %")


func test_detection_chance_zero_below_min_visibility() -> void:
	var s := _fired(_soldier(Stance.Id.STAND))
	assert_eq(model.detection_chance(5.0, s, 0.0999), 0.0, "Restsicht unter 10 %: nie, auch nah und schießend")
	assert_eq(model.detection_chance(5.0, s, 0.0), 0.0, "Restsicht 0")
	assert_eq(model.detection_chance(5.0, s, 0.1), 1.0, "genau 10 % zählt noch als Sicht")


func test_detection_chance_zero_beyond_max_sight() -> void:
	var s := _fired(_moving(_soldier(Stance.Id.STAND)))
	var m := VisionConfig.MAX_SIGHT_RANGE
	assert_eq(model.detection_chance(m + 0.01, s, 1.0), 0.0, "über der Obergrenze sieht niemand")
	assert_eq(model.detection_chance(m, s, 1.0), 1.0, "genau an der Obergrenze schießend (Mündungsfeuer reicht bis zur Obergrenze)")
	assert_eq(model.detection_chance(m * 10.0, s, 1.0), 0.0, "weit dahinter")


func test_detection_chance_muzzle_flash() -> void:
	var prone := _fired(_in_cover(_soldier(Stance.Id.PRONE)))
	var flash := minf(VisionConfig.FIRING_REVEAL_RANGE, VisionConfig.MAX_SIGHT_RANGE)
	var hidden := _r(Stance.Id.PRONE) * VisionConfig.COVER_FACTOR
	var tree := VisionConfig.FOLIAGE_VISIBILITY
	assert_eq(model.detection_chance(flash * 0.95, prone, 1.0), 1.0, "Schütze bei 95 % der Mündungsfeuer-Reichweite sicher entdeckt")
	assert_eq(model.detection_chance(VisionConfig.FIRING_REVEAL_RANGE * tree, prone, tree), 1.0, "hinter einem Baum bis zur halben Reichweite")
	assert_eq(model.detection_chance(VisionConfig.FIRING_REVEAL_RANGE * tree + 1.0, prone, tree), 0.0, "hinter einem Baum 1 m dahinter: nicht mehr")
	_fired(prone, VisionConfig.FIRING_REVEAL_TIME)
	assert_eq(model.detection_chance(flash * 0.95, prone, 1.0), 0.0, "nach Ablauf nicht mehr")
	assert_eq(model.detection_chance(hidden * VisionConfig.SURE_DETECTION_FRACTION * 0.9, prone, 1.0), 1.0, "aber nah weiterhin (unter 30 % der Grundreichweite)")


# ---------------------------------------------------------------- tracking_reach

func test_tracking_reach_is_one_and_a_half() -> void:
	var f := VisionConfig.TRACKING_FACTOR
	assert_almost(model.tracking_reach(_soldier(Stance.Id.CROUCH)), _cap(_r(Stance.Id.CROUCH) * f), 0.001, "hockend × 1,5")
	assert_almost(model.tracking_reach(_soldier(Stance.Id.PRONE)), _cap(_r(Stance.Id.PRONE) * f), 0.001, "liegend × 1,5")
	assert_almost(model.tracking_reach(_in_cover(_soldier(Stance.Id.STAND))), _cap(_r(Stance.Id.STAND) * VisionConfig.COVER_FACTOR * f), 0.001, "stehend in Deckung × 1,5")
	assert_almost(model.tracking_reach(_in_cover(_soldier(Stance.Id.PRONE))), _cap(_r(Stance.Id.PRONE) * VisionConfig.COVER_FACTOR * f), 0.001, "liegend in Deckung × 1,5")


func test_tracking_reach_capped() -> void:
	assert_almost(model.tracking_reach(_soldier(Stance.Id.STAND)), _cap(_r(Stance.Id.STAND) * VisionConfig.TRACKING_FACTOR), 0.001, "stehend")
	assert_almost(model.tracking_reach(_fired(_soldier(Stance.Id.PRONE))), VisionConfig.MAX_SIGHT_RANGE, 0.001, "schießend: Obergrenze")
	for s: Soldier in [_soldier(Stance.Id.STAND), _moving(_soldier(Stance.Id.STAND)), _fired(_soldier(Stance.Id.CROUCH))]:
		assert_true(model.tracking_reach(s) <= VisionConfig.MAX_SIGHT_RANGE, "nie über der Obergrenze")
