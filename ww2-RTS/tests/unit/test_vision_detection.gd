extends "res://tests/framework/test_case.gd"
## Unit-Tests für RealisticDetection und VisionConfig (Block A, Sichtsystem).
##
## Vorgabe (docs/ARCHITEKTUR.md, „Sicht“): Reichweite = Haltung des Ziels (stehend 400 m,
## hockend 200 m, liegend 80 m) × 1,25 wenn es läuft × 0,6 in Deckung × Restsicht der Linie,
## höchstens 500 m. Bis 30 % der Reichweite wird sicher entdeckt, danach sinkt die Chance
## je Prüfung linear auf 10 % an der Grenze. Mündungsfeuer verrät 4 s lang bis 500 m
## (× Restsicht). Verfolgen bis zum 1,5-Fachen der Reichweite.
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


func _fired(s: Soldier, seconds_ago: float = 0.0) -> Soldier:
	s.get_combat()._since_fired = seconds_ago
	return s


# ---------------------------------------------------------------- VisionConfig (Vertragswerte)

func test_config_contract_values() -> void:
	assert_eq(VisionConfig.MAX_SIGHT_RANGE, 500.0, "Sicht höchstens 500 m")
	assert_eq(VisionConfig.DETECTION_RANGE[Stance.Id.STAND], 400.0, "stehend 400 m")
	assert_eq(VisionConfig.DETECTION_RANGE[Stance.Id.CROUCH], 200.0, "hockend 200 m")
	assert_eq(VisionConfig.DETECTION_RANGE[Stance.Id.PRONE], 80.0, "liegend 80 m")
	assert_eq(VisionConfig.MOVING_FACTOR, 1.25, "laufend × 1,25")
	assert_eq(VisionConfig.COVER_FACTOR, 0.6, "in Deckung × 0,6")
	assert_eq(VisionConfig.FOLIAGE_VISIBILITY, 0.5, "Baum lässt 50 % durch")
	assert_eq(VisionConfig.FENCE_VISIBILITY, 0.85, "Zaun lässt 85 % durch")
	assert_eq(VisionConfig.MIN_VISIBILITY, 0.1, "unter 10 % gesperrt")
	assert_eq(VisionConfig.SURE_DETECTION_FRACTION, 0.3, "sicher bis 30 %")
	assert_eq(VisionConfig.EDGE_DETECTION_CHANCE, 0.1, "10 % an der Grenze")
	assert_eq(VisionConfig.FIRING_REVEAL_TIME, 4.0, "Mündungsfeuer 4 s")
	assert_eq(VisionConfig.FIRING_REVEAL_RANGE, 500.0, "Mündungsfeuer bis 500 m")
	assert_eq(VisionConfig.TRACKING_FACTOR, 1.5, "Verfolgen 1,5-fach")
	assert_eq(VisionConfig.CHECK_RATE_HZ, 4.0, "4 Prüfungen je Soldat und Sekunde")
	assert_eq(VisionConfig.CONTACT_TIMEOUT, 1.0, "Kontakt verfällt nach 1 s")
	assert_eq(VisionConfig.MEMORY_TIME, 30.0, "letzte Position 30 s")
	for stance: int in Stance.Id.values():
		assert_true(VisionConfig.DETECTION_RANGE.has(stance), "Reichweite für Haltung %d vorhanden" % stance)


func test_model_is_a_detection_model() -> void:
	assert_true(model is DetectionModel, "RealisticDetection erfüllt die Strategie-Schnittstelle")


# ---------------------------------------------------------------- max_reach

func test_max_reach_per_stance() -> void:
	assert_almost(model.max_reach(_soldier(Stance.Id.STAND)), 400.0, 0.001, "stehend")
	assert_almost(model.max_reach(_soldier(Stance.Id.CROUCH)), 200.0, 0.001, "hockend")
	assert_almost(model.max_reach(_soldier(Stance.Id.PRONE)), 80.0, 0.001, "liegend")


func test_max_reach_moving() -> void:
	assert_almost(model.max_reach(_moving(_soldier(Stance.Id.CROUCH))), 250.0, 0.001, "hockend laufend 200 × 1,25")
	assert_almost(model.max_reach(_moving(_soldier(Stance.Id.PRONE))), 100.0, 0.001, "kriechend 80 × 1,25")


func test_max_reach_in_cover() -> void:
	assert_almost(model.max_reach(_in_cover(_soldier(Stance.Id.STAND))), 240.0, 0.001, "stehend in Deckung 400 × 0,6")
	assert_almost(model.max_reach(_in_cover(_soldier(Stance.Id.CROUCH))), 120.0, 0.001, "hockend in Deckung")
	assert_almost(model.max_reach(_in_cover(_soldier(Stance.Id.PRONE))), 48.0, 0.001, "liegend in Deckung")


func test_max_reach_capped_at_500() -> void:
	assert_almost(model.max_reach(_moving(_soldier(Stance.Id.STAND))), 500.0, 0.001, "stehend laufend 400 × 1,25 = 500")
	assert_almost(model.max_reach(_fired(_moving(_soldier(Stance.Id.STAND)))), 500.0, 0.001, "laufend und schießend: nie über 500 m")
	for stance: Stance.Id in [Stance.Id.STAND, Stance.Id.CROUCH, Stance.Id.PRONE]:
		for s: Soldier in [_soldier(stance), _moving(_soldier(stance)), _fired(_soldier(stance)), _in_cover(_soldier(stance))]:
			assert_true(model.max_reach(s) <= VisionConfig.MAX_SIGHT_RANGE, "Deckel 500 m (Haltung %d)" % stance)


func test_max_reach_with_muzzle_flash() -> void:
	var prone := _in_cover(_soldier(Stance.Id.PRONE))
	assert_almost(model.max_reach(prone), 48.0, 0.001, "ohne Schuss")
	_fired(prone, 0.0)
	assert_almost(model.max_reach(prone), 500.0, 0.001, "gerade geschossen: 500 m")
	_fired(prone, 3.99)
	assert_almost(model.max_reach(prone), 500.0, 0.001, "nach 3,99 s noch verraten")
	_fired(prone, 4.0)
	assert_almost(model.max_reach(prone), 48.0, 0.001, "nach 4 s nicht mehr")


func test_never_fired_is_not_revealed() -> void:
	var s := _soldier(Stance.Id.PRONE)
	assert_true(s.get_seconds_since_fired() > 1000.0, "Vorbedingung: nie geschossen")
	assert_almost(model.max_reach(s), 80.0, 0.001, "nie geschossen: Grundreichweite")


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
	var s := _soldier(Stance.Id.STAND)
	assert_eq(model.detection_chance(100.0, s, 1.0), 1.0, "100 m: sicher")
	assert_almost(model.detection_chance(260.0, s, 1.0), 0.55, 0.0001, "260 m")
	assert_almost(model.detection_chance(400.0, s, 1.0), 0.1, 0.0001, "400 m: 10 %")
	assert_eq(model.detection_chance(401.0, s, 1.0), 0.0, "401 m: nie")
	var crouch := _soldier(Stance.Id.CROUCH)
	assert_eq(model.detection_chance(60.0, crouch, 1.0), 1.0, "hockend 60 m sicher")
	assert_almost(model.detection_chance(200.0, crouch, 1.0), 0.1, 0.0001, "hockend 200 m: 10 %")
	assert_eq(model.detection_chance(255.0, crouch, 1.0), 0.0, "hockend 255 m (Startabstand): nie")
	var prone := _soldier(Stance.Id.PRONE)
	assert_eq(model.detection_chance(24.0, prone, 1.0), 1.0, "liegend 24 m sicher")
	assert_eq(model.detection_chance(81.0, prone, 1.0), 0.0, "liegend 81 m: nie")


func test_detection_chance_scales_with_visibility() -> void:
	var s := _soldier(Stance.Id.STAND)
	# Ein Baum: Restsicht 0,5 → Reichweite 200 m.
	assert_eq(model.detection_chance(60.0, s, 0.5), 1.0, "hinter einem Baum sicher bis 60 m")
	assert_almost(model.detection_chance(200.0, s, 0.5), 0.1, 0.0001, "hinter einem Baum Grenze 200 m")
	assert_eq(model.detection_chance(201.0, s, 0.5), 0.0, "hinter einem Baum 201 m: nie")
	# Ein Zaun: Restsicht 0,85 → Reichweite 340 m.
	assert_almost(model.detection_chance(340.0, s, 0.85), 0.1, 0.0001, "hinter einem Zaun Grenze 340 m")


func test_detection_chance_zero_below_min_visibility() -> void:
	var s := _fired(_soldier(Stance.Id.STAND))
	assert_eq(model.detection_chance(5.0, s, 0.0999), 0.0, "Restsicht unter 10 %: nie, auch nah und schießend")
	assert_eq(model.detection_chance(5.0, s, 0.0), 0.0, "Restsicht 0")
	assert_eq(model.detection_chance(5.0, s, 0.1), 1.0, "genau 10 % zählt noch als Sicht")


func test_detection_chance_zero_beyond_max_sight() -> void:
	var s := _fired(_moving(_soldier(Stance.Id.STAND)))
	assert_eq(model.detection_chance(500.01, s, 1.0), 0.0, "über 500 m sieht niemand")
	assert_eq(model.detection_chance(500.0, s, 1.0), 1.0, "genau 500 m schießend: sicher")


func test_detection_chance_muzzle_flash() -> void:
	var prone := _fired(_in_cover(_soldier(Stance.Id.PRONE)))
	assert_eq(model.detection_chance(450.0, prone, 1.0), 1.0, "Schütze auf 450 m sicher entdeckt")
	assert_eq(model.detection_chance(250.0, prone, 0.5), 1.0, "hinter einem Baum bis 250 m")
	assert_eq(model.detection_chance(251.0, prone, 0.5), 0.0, "hinter einem Baum 251 m: nicht mehr")
	_fired(prone, 4.0)
	assert_eq(model.detection_chance(450.0, prone, 1.0), 0.0, "4 s nach dem Schuss nicht mehr")
	assert_eq(model.detection_chance(10.0, prone, 1.0), 1.0, "aber nah weiterhin (48 m × 30 %)")


# ---------------------------------------------------------------- tracking_reach

func test_tracking_reach_is_one_and_a_half() -> void:
	assert_almost(model.tracking_reach(_soldier(Stance.Id.CROUCH)), 300.0, 0.001, "hockend 200 × 1,5")
	assert_almost(model.tracking_reach(_soldier(Stance.Id.PRONE)), 120.0, 0.001, "liegend 80 × 1,5")
	assert_almost(model.tracking_reach(_in_cover(_soldier(Stance.Id.STAND))), 360.0, 0.001, "stehend in Deckung 240 × 1,5")
	assert_almost(model.tracking_reach(_in_cover(_soldier(Stance.Id.PRONE))), 72.0, 0.001, "liegend in Deckung 48 × 1,5")


func test_tracking_reach_capped_at_500() -> void:
	assert_almost(model.tracking_reach(_soldier(Stance.Id.STAND)), 500.0, 0.001, "stehend 600 → 500")
	assert_almost(model.tracking_reach(_fired(_soldier(Stance.Id.PRONE))), 500.0, 0.001, "schießend 750 → 500")
