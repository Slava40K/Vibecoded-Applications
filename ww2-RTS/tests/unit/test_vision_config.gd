extends "res://tests/framework/test_case.gd"
## Unit-Tests für VisionConfig (zentrale Werte des Sichtsystems) und die reine
## Rechenfunktion RealisticDetection.chance_within.
##
## Spezifikation: HANDOFF.md („Sichtsystem“), docs/ARCHITEKTUR.md („Sicht“) und
## die Doc-Kommentare in scripts/data/vision_config.gd.


# ---------------------------------------------------------------- VisionConfig

func test_max_sight_range_is_500_m() -> void:
	assert_eq(VisionConfig.MAX_SIGHT_RANGE, 500.0, "harte Obergrenze der Sicht (HANDOFF: höchstens 500 m)")
	assert_true(VisionConfig.FIRING_REVEAL_RANGE <= VisionConfig.MAX_SIGHT_RANGE,
			"Mündungsfeuer verrät nicht weiter als die Sichtgrenze")
	assert_eq(VisionConfig.FIRING_REVEAL_RANGE, 500.0, "Mündungsfeuer verrät bis 500 m")
	assert_eq(VisionConfig.FIRING_REVEAL_TIME, 4.0, "Mündungsfeuer verrät 4 s lang")


func test_detection_range_per_stance() -> void:
	assert_eq(VisionConfig.DETECTION_RANGE[Stance.Id.STAND], 400.0, "stehend 400 m")
	assert_eq(VisionConfig.DETECTION_RANGE[Stance.Id.CROUCH], 200.0, "hockend 200 m")
	assert_eq(VisionConfig.DETECTION_RANGE[Stance.Id.PRONE], 80.0, "liegend 80 m")
	assert_eq(VisionConfig.DETECTION_RANGE.size(), Stance.Id.size(), "ein Wert je Haltung")
	for stance: int in Stance.Id.values():
		assert_true(VisionConfig.DETECTION_RANGE.has(stance), "Haltung %d hat eine Reichweite" % stance)
		assert_true(VisionConfig.DETECTION_RANGE[stance] <= VisionConfig.MAX_SIGHT_RANGE,
				"Reichweite der Haltung %d liegt unter der Sichtgrenze" % stance)


func test_factors_for_movement_and_cover() -> void:
	assert_eq(VisionConfig.MOVING_FACTOR, 1.25, "laufendes Ziel × 1,25")
	assert_eq(VisionConfig.COVER_FACTOR, 0.6, "Ziel in Deckung × 0,6")
	assert_eq(VisionConfig.TRACKING_FACTOR, 1.5, "Verfolgen bis zum 1,5-Fachen")


func test_foliage_and_fence_only_dampen() -> void:
	assert_eq(VisionConfig.FOLIAGE_VISIBILITY, 0.5, "Baum lässt 50 % Sicht durch")
	assert_eq(VisionConfig.FENCE_VISIBILITY, 0.85, "Zaun lässt 85 % Sicht durch")
	assert_eq(VisionConfig.MIN_VISIBILITY, 0.1, "unter 10 % gilt die Linie als gesperrt")
	# Ein einzelner Baum oder Zaun darf nie ganz sperren (HANDOFF: „dämpfen nur“).
	assert_true(VisionConfig.FOLIAGE_VISIBILITY >= VisionConfig.MIN_VISIBILITY, "ein Baum sperrt nicht")
	assert_true(VisionConfig.FENCE_VISIBILITY >= VisionConfig.MIN_VISIBILITY, "ein Zaun sperrt nicht")
	# Drei Bäume: 12,5 % (noch offen), vier Bäume: 6,25 % (gesperrt).
	assert_true(pow(VisionConfig.FOLIAGE_VISIBILITY, 3) >= VisionConfig.MIN_VISIBILITY, "drei Bäume lassen noch Sicht")
	assert_true(pow(VisionConfig.FOLIAGE_VISIBILITY, 4) < VisionConfig.MIN_VISIBILITY, "vier Bäume sperren")
	assert_true(VisionConfig.MAX_OBSTACLES >= 4, "Strahl durchläuft genug Hindernisse für vier Bäume")


func test_detection_curve_and_timing_values() -> void:
	assert_eq(VisionConfig.SURE_DETECTION_FRACTION, 0.3, "bis 30 % der Reichweite sicher")
	assert_eq(VisionConfig.EDGE_DETECTION_CHANCE, 0.1, "10 % an der Grenze")
	assert_eq(VisionConfig.CHECK_RATE_HZ, 4.0, "4 Prüfungen je Soldat und Sekunde")
	assert_eq(VisionConfig.CONTACT_TIMEOUT, 1.0, "Kontakt verfällt nach 1 s")
	assert_eq(VisionConfig.MEMORY_TIME, 30.0, "letzte Position 30 s gemerkt")
	# Ein Kontakt darf zwischen zwei Prüfungen desselben Soldaten nicht verfallen.
	assert_true(VisionConfig.CONTACT_TIMEOUT > 1.0 / VisionConfig.CHECK_RATE_HZ,
			"Kontaktdauer ist länger als der Abstand zweier Prüfungen")
	assert_true(VisionConfig.MEMORY_TIME > VisionConfig.CONTACT_TIMEOUT, "Erinnerung hält länger als der Kontakt")


# ---------------------------------------------------------------- chance_within

func test_chance_is_sure_up_to_30_percent() -> void:
	assert_eq(RealisticDetection.chance_within(0.0, 400.0), 1.0, "Abstand 0")
	assert_eq(RealisticDetection.chance_within(60.0, 400.0), 1.0, "15 % der Reichweite")
	assert_eq(RealisticDetection.chance_within(120.0, 400.0), 1.0, "genau 30 % der Reichweite")


func test_chance_falls_linearly_to_edge() -> void:
	# Reichweite 400: sicher bis 120, dann linear bis 0,1 bei 400.
	assert_almost(RealisticDetection.chance_within(260.0, 400.0), 0.55, 0.0001, "Mitte zwischen 120 und 400")
	assert_almost(RealisticDetection.chance_within(190.0, 400.0), 0.775, 0.0001, "ein Viertel der Strecke")
	assert_almost(RealisticDetection.chance_within(330.0, 400.0), 0.325, 0.0001, "drei Viertel der Strecke")
	assert_almost(RealisticDetection.chance_within(400.0, 400.0), 0.1, 0.0001, "genau an der Grenze 10 %")
	var just_past_sure := RealisticDetection.chance_within(120.5, 400.0)
	assert_true(just_past_sure < 1.0 and just_past_sure > 0.99, "knapp hinter 30 %% fast sicher (%f)" % just_past_sure)


func test_chance_is_monotonic() -> void:
	var previous := 1.0
	for step in 101:
		var distance := 200.0 * step / 100.0
		var chance := RealisticDetection.chance_within(distance, 200.0)
		assert_true(chance <= previous + 0.000001, "Chance steigt nicht mit der Entfernung (bei %.0f m)" % distance)
		assert_between(chance, 0.1 - 0.000001, 1.0, "Chance bei %.0f m" % distance)
		previous = chance


func test_chance_is_zero_beyond_reach() -> void:
	assert_eq(RealisticDetection.chance_within(400.01, 400.0), 0.0, "knapp jenseits der Reichweite")
	assert_eq(RealisticDetection.chance_within(1000.0, 400.0), 0.0, "weit jenseits")


func test_chance_with_degenerate_reach() -> void:
	assert_eq(RealisticDetection.chance_within(0.0, 0.0), 0.0, "Reichweite 0: nie entdeckt")
	assert_eq(RealisticDetection.chance_within(10.0, 0.0), 0.0, "Reichweite 0, Abstand 10")
	assert_eq(RealisticDetection.chance_within(1.0, -5.0), 0.0, "negative Reichweite")
	var tiny := RealisticDetection.chance_within(0.0005, 0.001)
	assert_true(is_finite(tiny) and tiny >= 0.1 and tiny <= 1.0, "winzige Reichweite liefert endlichen Wert (%f)" % tiny)


func test_detection_model_is_a_strategy() -> void:
	var model := RealisticDetection.new()
	assert_true(model is DetectionModel, "RealisticDetection ist ein DetectionModel")
	for method: StringName in [&"max_reach", &"detection_chance", &"tracking_reach"]:
		assert_true(model.has_method(method), "Methode %s vorhanden" % method)
