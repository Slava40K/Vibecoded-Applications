extends "res://tests/framework/test_case.gd"
## Unit-Tests für Suppression (Niederhaltung).

var s: Suppression


func before_each() -> void:
	s = Suppression.new()


func test_starts_at_zero() -> void:
	assert_eq(s.get_value(), 0.0, "Start")
	assert_false(s.is_suppressed(), "nicht niedergehalten")
	assert_false(s.is_pinned(), "nicht festgenagelt")


func test_value_clamped_to_unit_range() -> void:
	s.add(5.0)
	assert_eq(s.get_value(), 1.0, "max 1")
	s.add(-10.0)
	assert_eq(s.get_value(), 0.0, "min 0")


func test_thresholds() -> void:
	s.add(Suppression.SUPPRESSED - 0.001)
	assert_false(s.is_suppressed(), "knapp unter Schwelle")
	s.add(0.001)
	assert_true(s.is_suppressed(), "genau an Schwelle")
	assert_false(s.is_pinned(), "nicht festgenagelt")
	s.add(Suppression.PINNED - s.get_value())
	assert_true(s.is_pinned(), "festgenagelt ab 0.9")


func test_became_suppressed_emitted_once_per_crossing() -> void:
	var w := watch(s.became_suppressed)
	s.add(0.3)
	assert_eq(w["count"], 0, "unter Schwelle kein Signal")
	s.add(0.3)
	assert_eq(w["count"], 1, "Überschreiten → Signal")
	s.add(0.3)
	assert_eq(w["count"], 1, "weiter oben kein neues Signal")
	s.update(10.0)
	assert_eq(s.get_value(), 0.0, "abgeklungen")
	s.add(0.5)
	assert_eq(w["count"], 2, "erneutes Überschreiten → neues Signal")


func test_decay_rate() -> void:
	s.add(1.0)
	s.update(1.0)
	assert_almost(s.get_value(), 1.0 - Suppression.DECAY_PER_SECOND, 0.0001, "Abklingen pro Sekunde")
	s.update(100.0)
	assert_eq(s.get_value(), 0.0, "nicht negativ")


func test_decay_from_pinned_to_free_time() -> void:
	s.add(1.0)
	var t := 0.0
	while s.is_pinned():
		s.update(1.0 / 60.0)
		t += 1.0 / 60.0
	assert_almost(t, 0.1 / Suppression.DECAY_PER_SECOND, 0.05, "Zeit bis nicht mehr festgenagelt (s)")


func test_reset() -> void:
	s.add(0.8)
	s.reset()
	assert_eq(s.get_value(), 0.0, "zurückgesetzt")
