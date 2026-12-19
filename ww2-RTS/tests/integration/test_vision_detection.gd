extends "res://tests/integration/qa_scene_case.gd"
## Integrationstests für RealisticDetection (Entdeckungsmodell) mit echten Soldaten:
## Einfluss von Haltung, Bewegung, Deckung, Bewuchs (Restsicht) und Mündungsfeuer.
##
## Spezifikation (docs/ARCHITEKTUR.md, „Sicht“ Punkt 2 und 3): Reichweite = Haltung des
## Ziels (stehend 400 m, hockend 200 m, liegend 80 m) × 1,25 wenn es läuft × 0,6 in Deckung
## × Restsicht der Linie, höchstens 500 m. Bis 30 % sicher, dann linear auf 10 % an der
## Grenze. Mündungsfeuer verrät 4 s lang bis 500 m (× Restsicht). Verfolgen bis zum
## 1,5-Fachen der Reichweite.

var model: RealisticDetection


func before_each() -> void:
	await super()
	model = RealisticDetection.new()


## Gegner an fester Stelle mit vorgegebener Haltung.
func _target(stance: Stance.Id) -> Soldier:
	var soldier := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0), Vector3.BACK)
	await set_stance(soldier, stance)
	return soldier


## Lässt den Soldaten gerade eben geschossen haben (vor [param seconds] Sekunden).
func _fired(soldier: Soldier, seconds: float = 0.0) -> void:
	soldier.get_combat()._since_fired = seconds


# ---------------------------------------------------------------- Haltung

func test_reach_by_stance() -> void:
	var target := await _target(Stance.Id.STAND)
	assert_almost(model.max_reach(target), 400.0, 0.001, "stehend")
	await set_stance(target, Stance.Id.CROUCH)
	assert_almost(model.max_reach(target), 200.0, 0.001, "hockend")
	await set_stance(target, Stance.Id.PRONE)
	assert_almost(model.max_reach(target), 80.0, 0.001, "liegend")


func test_lower_stance_is_harder_to_detect() -> void:
	var target := await _target(Stance.Id.STAND)
	var standing := model.detection_chance(150.0, target, 1.0)
	await set_stance(target, Stance.Id.CROUCH)
	var crouching := model.detection_chance(150.0, target, 1.0)
	await set_stance(target, Stance.Id.PRONE)
	var prone := model.detection_chance(150.0, target, 1.0)
	assert_true(standing > crouching, "stehend (%f) leichter zu entdecken als hockend (%f)" % [standing, crouching])
	assert_true(crouching > prone, "hockend (%f) leichter als liegend (%f)" % [crouching, prone])
	assert_eq(prone, 0.0, "Liegender auf 150 m gar nicht zu entdecken")


# ---------------------------------------------------------------- Bewegung

func test_moving_target_is_seen_further() -> void:
	var target := await _target(Stance.Id.CROUCH)
	assert_false(target.is_moving(), "Vorbedingung: steht")
	target.move_to(Vector3(0, 0, 150), Vector3.BACK)
	assert_true(target.is_moving(), "Vorbedingung: läuft")
	assert_almost(model.max_reach(target), 250.0, 0.001, "hockend laufend 200 × 1,25")
	assert_almost(model.detection_chance(250.0, target, 1.0), 0.1, 0.0001, "an der Grenze 250 m")
	assert_eq(model.detection_chance(251.0, target, 1.0), 0.0, "jenseits von 250 m")
	target.halt()
	assert_almost(model.max_reach(target), 200.0, 0.001, "nach Halt wieder 200 m")


func test_moving_standing_target_is_capped_at_500() -> void:
	var target := await _target(Stance.Id.STAND)
	target.move_to(Vector3(0, 0, 150), Vector3.BACK)
	assert_almost(model.max_reach(target), 500.0, 0.001, "400 × 1,25 = 500")
	target.set_stance_override(Stance.Id.PRONE)
	assert_almost(model.max_reach(target), 100.0, 0.001, "liegend kriechend 80 × 1,25")


# ---------------------------------------------------------------- Deckung

func test_cover_reduces_reach() -> void:
	var target := await _target(Stance.Id.CROUCH)
	var cover := sandbox.add_cover(Vector3.ZERO, Vector3.BACK)
	put_in_cover(target, cover)
	await set_stance(target, Stance.Id.CROUCH)
	assert_not_null(target.get_current_cover(), "Vorbedingung: in Deckung")
	assert_almost(model.max_reach(target), 120.0, 0.001, "hockend in Deckung 200 × 0,6")
	await set_stance(target, Stance.Id.STAND)
	assert_almost(model.max_reach(target), 240.0, 0.001, "stehend in Deckung 400 × 0,6")
	await set_stance(target, Stance.Id.PRONE)
	assert_almost(model.max_reach(target), 48.0, 0.001, "liegend in Deckung 80 × 0,6")
	assert_eq(model.detection_chance(49.0, target, 1.0), 0.0, "liegend in Deckung auf 49 m unsichtbar")
	assert_eq(model.detection_chance(14.4, target, 1.0), 1.0, "bis 30 % von 48 m sicher")


func test_leaving_cover_restores_reach() -> void:
	var target := await _target(Stance.Id.CROUCH)
	put_in_cover(target, sandbox.add_cover(Vector3.ZERO, Vector3.BACK))
	await set_stance(target, Stance.Id.CROUCH)
	target.release_cover()
	assert_null(target.get_current_cover(), "Vorbedingung: Deckung verlassen")
	assert_almost(model.max_reach(target), 200.0, 0.001, "ohne Deckung wieder 200 m")


# ---------------------------------------------------------------- Bewuchs (Restsicht)

func test_visibility_scales_reach() -> void:
	var target := await _target(Stance.Id.STAND)
	# Ein Baum: Reichweite 400 × 0,5 = 200 m.
	assert_eq(model.detection_chance(60.0, target, 0.5), 1.0, "hinter einem Baum bis 60 m sicher")
	assert_almost(model.detection_chance(200.0, target, 0.5), 0.1, 0.0001, "hinter einem Baum Grenze bei 200 m")
	assert_eq(model.detection_chance(201.0, target, 0.5), 0.0, "hinter einem Baum jenseits von 200 m nicht")
	# Ein Zaun: Reichweite 400 × 0,85 = 340 m.
	assert_eq(model.detection_chance(102.0, target, 0.85), 1.0, "hinter einem Zaun bis 102 m sicher")
	assert_almost(model.detection_chance(340.0, target, 0.85), 0.1, 0.0001, "hinter einem Zaun Grenze bei 340 m")
	assert_eq(model.detection_chance(341.0, target, 0.85), 0.0, "hinter einem Zaun jenseits von 340 m nicht")


func test_visibility_below_minimum_blocks() -> void:
	var target := await _target(Stance.Id.STAND)
	assert_eq(model.detection_chance(1.0, target, 0.0), 0.0, "Restsicht 0: gesperrt")
	assert_eq(model.detection_chance(1.0, target, 0.0999), 0.0, "Restsicht knapp unter 10 %: gesperrt")
	assert_eq(model.detection_chance(10.0, target, 0.1), 1.0, "Restsicht genau 10 %: offen (Reichweite 40 m)")
	_fired(target)
	assert_eq(model.detection_chance(1.0, target, 0.05), 0.0, "auch Mündungsfeuer dringt nicht durch eine gesperrte Linie")


# ---------------------------------------------------------------- harte Sichtgrenze

func test_exactly_at_reach_and_just_beyond() -> void:
	var target := await _target(Stance.Id.STAND)
	assert_almost(model.detection_chance(400.0, target, 1.0), 0.1, 0.0001, "genau an der Reichweite: 10 %")
	assert_eq(model.detection_chance(400.01, target, 1.0), 0.0, "knapp jenseits: 0")
	assert_eq(model.detection_chance(120.0, target, 1.0), 1.0, "genau bei 30 %: sicher")


func test_hard_limit_500_m() -> void:
	var target := await _target(Stance.Id.STAND)
	target.move_to(Vector3(0, 0, 150), Vector3.BACK)  # Reichweite 500 m
	assert_almost(model.detection_chance(500.0, target, 1.0), 0.1, 0.0001, "genau 500 m: noch 10 %")
	assert_eq(model.detection_chance(500.01, target, 1.0), 0.0, "jenseits von 500 m sieht niemand")
	_fired(target)
	assert_eq(model.detection_chance(500.0, target, 1.0), 1.0, "Mündungsfeuer bei genau 500 m sicher")
	assert_eq(model.detection_chance(500.01, target, 1.0), 0.0, "Mündungsfeuer jenseits von 500 m nicht")
	assert_eq(model.detection_chance(5000.0, target, 1.0), 0.0, "weit jenseits")
	assert_true(model.max_reach(target) <= 500.0, "Vorfilter nie über 500 m")
	assert_true(model.tracking_reach(target) <= 500.0, "Verfolgen nie über 500 m")


# ---------------------------------------------------------------- Mündungsfeuer

func test_firing_reveals_shooter() -> void:
	var target := await _target(Stance.Id.PRONE)
	assert_eq(model.detection_chance(300.0, target, 1.0), 0.0, "Liegender auf 300 m unentdeckbar")
	assert_almost(model.max_reach(target), 80.0, 0.001, "Vorfilter 80 m")
	_fired(target)
	assert_eq(model.detection_chance(300.0, target, 1.0), 1.0, "nach einem Schuss sicher entdeckt")
	assert_almost(model.max_reach(target), 500.0, 0.001, "Vorfilter bis 500 m")


func test_firing_reveal_lasts_4_seconds() -> void:
	var target := await _target(Stance.Id.PRONE)
	_fired(target, 3.9)
	assert_eq(model.detection_chance(300.0, target, 1.0), 1.0, "3,9 s nach dem Schuss noch verraten")
	_fired(target, 4.1)
	assert_eq(model.detection_chance(300.0, target, 1.0), 0.0, "4,1 s nach dem Schuss nicht mehr")
	assert_almost(model.max_reach(target), 80.0, 0.001, "Vorfilter wieder 80 m")


func test_never_fired_is_not_revealed() -> void:
	var target := await _target(Stance.Id.PRONE)
	assert_true(target.get_seconds_since_fired() > VisionConfig.FIRING_REVEAL_TIME, "Vorbedingung: nie geschossen")
	assert_eq(model.detection_chance(300.0, target, 1.0), 0.0, "ohne Schuss kein Verrat")


func test_firing_reveal_is_dampened_by_foliage() -> void:
	var target := await _target(Stance.Id.PRONE)
	_fired(target)
	assert_eq(model.detection_chance(250.0, target, 0.5), 1.0, "hinter einem Baum bis 250 m verraten")
	assert_eq(model.detection_chance(251.0, target, 0.5), 0.0, "hinter einem Baum auf 251 m nicht (liegend 40 m)")
	assert_eq(model.detection_chance(425.0, target, 0.85), 1.0, "hinter einem Zaun bis 425 m verraten")


func test_firing_never_lowers_chance() -> void:
	var target := await _target(Stance.Id.STAND)
	var before := model.detection_chance(300.0, target, 1.0)
	var reach_before := model.max_reach(target)
	_fired(target)
	assert_true(model.detection_chance(300.0, target, 1.0) >= before, "Schießen macht nicht unsichtbarer")
	assert_true(model.max_reach(target) >= reach_before, "Schießen verkürzt die Reichweite nicht")


# ---------------------------------------------------------------- Verfolgen

func test_tracking_reach_is_one_and_a_half_times() -> void:
	var target := await _target(Stance.Id.CROUCH)
	assert_almost(model.tracking_reach(target), 300.0, 0.001, "hockend 200 × 1,5")
	await set_stance(target, Stance.Id.PRONE)
	assert_almost(model.tracking_reach(target), 120.0, 0.001, "liegend 80 × 1,5")
	await set_stance(target, Stance.Id.STAND)
	assert_almost(model.tracking_reach(target), 500.0, 0.001, "stehend 600, begrenzt auf 500")
	put_in_cover(target, sandbox.add_cover(Vector3.ZERO, Vector3.BACK))
	await set_stance(target, Stance.Id.CROUCH)
	assert_almost(model.tracking_reach(target), 180.0, 0.001, "hockend in Deckung 120 × 1,5")


func test_dead_target_does_not_crash_model() -> void:
	var target := await _target(Stance.Id.STAND)
	kill(target)
	await wait_frames(2)
	assert_true(is_finite(model.max_reach(target)), "max_reach für Gefallenen endlich")
	assert_true(is_finite(model.tracking_reach(target)), "tracking_reach für Gefallenen endlich")
	assert_between(model.detection_chance(10.0, target, 1.0), 0.0, 1.0, "Chance für Gefallenen im gültigen Bereich")
