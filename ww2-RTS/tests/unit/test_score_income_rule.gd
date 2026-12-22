extends "res://tests/framework/test_case.gd"
## Ertragsregeln ([ScoreIncomeRule], Strategy) und der Zähler der Anwesenden
## ([CaptureCounter], aus [CapturePoint] herausgelöst).
## Spezifikation: konzepte/field_hq.md, Abschnitte 3.1 (Punkte), 6 (Ausgleich
## bei großem Vorsprung) und 8.1 (Klassen).


# --- FlagIncomeRule: Grundertrag plus Flaggen ------------------------------------------

func test_default_income_is_half_a_point_plus_one_per_flag() -> void:
	var rule := FlagIncomeRule.new()
	assert_eq(rule.base_per_second, 0.5, "Grundertrag 0,5 je Sekunde")
	assert_eq(rule.per_flag, 1.0, "1 Punkt je Flagge und Sekunde (Entscheidung des Nutzers)")
	assert_eq(rule.income_per_second(0, 0.0), 0.5, "ohne Flagge nur der Grundertrag")
	assert_eq(rule.income_per_second(1, 0.0), 1.5, "eine Flagge")
	assert_eq(rule.income_per_second(3, 0.0), 3.5, "drei Flaggen")


func test_flag_income_ignores_the_lead() -> void:
	var rule := FlagIncomeRule.new()
	assert_eq(rule.income_per_second(3, 5000.0), 3.5, "Vorsprung spielt keine Rolle")
	assert_eq(rule.income_per_second(3, -5000.0), 3.5, "Rückstand auch nicht")


func test_custom_values_and_no_income() -> void:
	var rule := FlagIncomeRule.new(2.0, 0.25)
	assert_eq(rule.income_per_second(4, 0.0), 3.0, "2 + 4 × 0,25")
	var none := FlagIncomeRule.new(0.0, 0.0)
	assert_eq(none.income_per_second(3, 0.0), 0.0, "kein Ertrag (Testmap)")
	assert_eq(rule.flag_income(-2), 0.0, "negative Flaggenzahl zählt als 0")


func test_rules_share_the_strategy_interface() -> void:
	var rules: Array[ScoreIncomeRule] = [FlagIncomeRule.new(), LeadBrakeIncomeRule.new()]
	for rule in rules:
		assert_eq(rule.income_per_second(2, 0.0), 2.5, "beide Regeln liefern ohne Vorsprung dasselbe")


# --- LeadBrakeIncomeRule: Ausgleich bei großem Vorsprung -------------------------------

func test_no_brake_up_to_150_points_lead() -> void:
	var rule := LeadBrakeIncomeRule.new()
	assert_eq(rule.brake_start, 150.0, "Bremse ab 150 Punkten Vorsprung")
	assert_eq(rule.brake_full, 400.0, "volle Bremse bei 400 Punkten")
	assert_eq(rule.min_factor, 0.5, "höchstens auf die Hälfte")
	assert_eq(rule.brake_factor(0.0), 1.0, "Gleichstand: keine Bremse")
	assert_eq(rule.brake_factor(150.0), 1.0, "genau 150: noch keine Bremse")
	assert_eq(rule.income_per_second(3, 150.0), 3.5, "voller Ertrag")


func test_brake_falls_smoothly_to_half_at_400() -> void:
	var rule := LeadBrakeIncomeRule.new()
	assert_almost(rule.brake_factor(275.0), 0.75, 0.0001, "auf halbem Weg drei Viertel")
	assert_almost(rule.brake_factor(400.0), 0.5, 0.0001, "bei 400 die Hälfte")
	assert_almost(rule.brake_factor(2000.0), 0.5, 0.0001, "weiter sinkt er nicht")
	var previous := 1.0
	for lead in range(150, 401, 10):
		var factor := rule.brake_factor(float(lead))
		assert_true(factor <= previous + 0.0001, "stufenlos fallend bei %d" % lead)
		previous = factor


func test_brake_only_slows_the_flag_income() -> void:
	var rule := LeadBrakeIncomeRule.new()
	assert_almost(rule.income_per_second(3, 400.0), 0.5 + 3.0 * 0.5, 0.0001, "Flaggenertrag halbiert, Grundertrag voll")
	assert_almost(rule.income_per_second(0, 400.0), 0.5, 0.0001, "der Grundertrag wird nie gebremst")


func test_trailing_side_gets_no_bonus() -> void:
	var rule := LeadBrakeIncomeRule.new()
	assert_eq(rule.brake_factor(-400.0), 1.0, "Rückstand: kein Bonus")
	assert_eq(rule.income_per_second(2, -1000.0), 2.5, "Zurückfallen ist kein Vorteil")


func test_brake_can_be_switched_off() -> void:
	var rule := LeadBrakeIncomeRule.new()
	rule.min_factor = 1.0
	assert_eq(rule.income_per_second(3, 1000.0), 3.5, "min_factor 1 schaltet die Bremse ab")
	var odd := LeadBrakeIncomeRule.new()
	odd.brake_full = odd.brake_start
	assert_eq(odd.brake_factor(1000.0), 1.0, "ohne Spanne zwischen Beginn und voller Bremse: keine Bremse, kein Rechenfehler")


# --- CaptureCounter --------------------------------------------------------------------

func test_counter_starts_empty_and_stores_counts() -> void:
	var counter := CaptureCounter.new()
	assert_eq(counter.get_present(Faction.Id.GERMAN), 0, "anfangs niemand (deutsch)")
	assert_eq(counter.get_present(Faction.Id.SOVIET), 0, "anfangs niemand (sowjetisch)")
	counter.set_present(3, 1)
	assert_eq(counter.get_present(Faction.Id.GERMAN), 3, "Deutsche")
	assert_eq(counter.get_present(Faction.Id.SOVIET), 1, "Sowjets")


func test_counter_circle_and_height_limit() -> void:
	var center := Vector3(10, 2, -5)
	assert_true(CaptureCounter.is_inside(center, 20.0, center), "Mitte")
	assert_true(CaptureCounter.is_inside(center, 20.0, center + Vector3(19.9, 0, 0)), "knapp im Radius")
	assert_false(CaptureCounter.is_inside(center, 20.0, center + Vector3(20.1, 0, 0)), "knapp außerhalb")
	assert_true(CaptureCounter.is_inside(center, 20.0, center + Vector3(14, 0, 14)), "diagonal 19,8 m")
	assert_false(CaptureCounter.is_inside(center, 20.0, center + Vector3(15, 0, 15)), "diagonal 21,2 m")
	assert_true(CaptureCounter.is_inside(center, 20.0, center + Vector3(0, CaptureCounter.MAX_HEIGHT_DIFFERENCE - 0.1, 0)), "Höhe knapp erlaubt")
	assert_false(CaptureCounter.is_inside(center, 20.0, center + Vector3(0, CaptureCounter.MAX_HEIGHT_DIFFERENCE + 0.1, 0)), "zu hoch")
	assert_false(CaptureCounter.is_inside(center, 20.0, center - Vector3(0, CaptureCounter.MAX_HEIGHT_DIFFERENCE + 0.1, 0)), "zu tief")
	assert_eq(CaptureCounter.MAX_HEIGHT_DIFFERENCE, 6.0, "höchstens 6 m Höhenunterschied")
	assert_eq(CapturePoint.MAX_HEIGHT_DIFFERENCE, CaptureCounter.MAX_HEIGHT_DIFFERENCE, "Flagge benutzt denselben Wert")


func test_flag_and_headquarters_share_the_objective_interface() -> void:
	var flag := CapturePoint.new()
	var hq := FieldHQ.new()
	assert_true(flag is ObjectiveZone, "Flagge ist ein ObjectiveZone")
	assert_true(hq is ObjectiveZone, "Feldquartier ist ein ObjectiveZone")
	assert_eq(flag.radius, 15.0, "Flagge: 15 m")
	assert_eq(hq.radius, 20.0, "Feldquartier: 20 m")
	assert_eq(flag.display_name, "Flagge", "Anzeigename der Flagge")
	assert_eq(hq.display_name, "Feldquartier", "Anzeigename des Feldquartiers")
	flag.free()
	hq.free()
