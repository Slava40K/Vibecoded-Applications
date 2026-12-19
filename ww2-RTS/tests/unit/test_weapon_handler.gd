extends "res://tests/framework/test_case.gd"
## Unit-Tests für WeaponHandler (Schussabstand, Feuerstöße, Magazin, Nachladen).

var rng: RandomNumberGenerator


func before_each() -> void:
	rng = RandomNumberGenerator.new()
	rng.seed = 42


func _handler(id: StringName) -> WeaponHandler:
	return WeaponHandler.new(Weapons.get_weapon(id), rng)


func test_starts_with_full_magazine_and_ready() -> void:
	for id in [&"kar98k", &"mp40", &"mg34", &"mosin", &"ppsh41", &"dp28"]:
		var h := _handler(id)
		assert_eq(h.get_rounds(), Weapons.get_weapon(id).magazine_size, "%s volles Magazin" % id)
		assert_true(h.can_fire(), "%s sofort feuerbereit" % id)
		assert_false(h.is_reloading(), "%s lädt nicht" % id)


func test_cooldown_after_shot() -> void:
	var h := _handler(&"kar98k")
	h.consume_round()
	assert_false(h.can_fire(), "direkt nach dem Schuss nicht bereit")
	h.update(1.59)
	assert_false(h.can_fire(), "vor Ablauf von 1.6 s nicht bereit")
	h.update(0.02)
	assert_true(h.can_fire(), "nach 1.6 s bereit")


func test_shot_index_increments() -> void:
	var h := _handler(&"mp40")
	assert_eq(h.consume_round(), 1, "erster Schuss")
	assert_eq(h.consume_round(), 2, "zweiter Schuss")


func test_burst_pause_after_burst() -> void:
	var w := Weapons.get_weapon(&"mg34")
	var h := _handler(&"mg34")
	var shots_in_burst := 0
	# Schießen, bis eine Pause > fire_interval entsteht.
	for i in 30:
		h.consume_round()
		shots_in_burst += 1
		if h._cooldown > w.fire_interval + 0.001:
			break
	assert_between(shots_in_burst, w.burst_min, w.burst_max, "Feuerstoßlänge")
	assert_almost(h._cooldown, w.fire_interval + w.burst_pause, 0.0001, "Pause nach Feuerstoß")


func test_empty_magazine_triggers_reload() -> void:
	var w := Weapons.get_weapon(&"kar98k")
	var h := _handler(&"kar98k")
	var started := watch(h.reload_started)
	var finished := watch(h.reload_finished)
	for i in w.magazine_size:
		h.update(10.0)  # Schussabstand abwarten (lädt nicht, da Magazin noch voll)
		assert_true(h.can_fire(), "Schuss %d möglich" % (i + 1))
		h.consume_round()
	assert_eq(h.get_rounds(), 0, "leer")
	assert_true(h.is_reloading(), "lädt nach")
	assert_eq(started["count"], 1, "reload_started einmal")
	assert_false(h.can_fire(), "beim Nachladen kein Schuss")
	h.update(w.reload_time - 0.01)
	assert_true(h.is_reloading(), "noch beim Nachladen")
	h.update(0.02)
	assert_false(h.is_reloading(), "fertig")
	assert_eq(h.get_rounds(), w.magazine_size, "wieder voll")
	assert_eq(finished["count"], 1, "reload_finished einmal")
	assert_true(h.can_fire(), "wieder bereit")


func test_reload_not_restarted_while_reloading() -> void:
	var h := _handler(&"mp40")
	var started := watch(h.reload_started)
	h.reload()
	h.update(1.0)
	h.reload()
	assert_eq(started["count"], 1, "nur einmal gestartet")
	h.update(2.01)
	assert_false(h.is_reloading(), "Nachladezeit läuft vom ersten Start (3 s)")


func test_reload_finishes_with_single_large_delta() -> void:
	var h := _handler(&"dp28")
	h.reload()
	h.update(100.0)
	assert_false(h.is_reloading(), "fertig")
	assert_eq(h.get_rounds(), 47, "voll")


func test_rate_of_fire_over_one_minute() -> void:
	# Integrationsartig: dauerfeuernd über 60 s, Kadenz grob plausibel.
	var expected := {&"kar98k": [10, 30], &"mp40": [150, 400], &"mg34": [150, 400]}
	for id: StringName in expected:
		var h := _handler(id)
		var shots := 0
		for frame in 3600:
			h.update(1.0 / 60.0)
			if h.can_fire():
				h.consume_round()
				shots += 1
		assert_between(shots, expected[id][0], expected[id][1], "%s Schüsse pro Minute" % id)


func test_interrupt_burst_rerolls() -> void:
	var w := Weapons.get_weapon(&"ppsh41")
	var h := _handler(&"ppsh41")
	h.consume_round()
	h.interrupt_burst()
	assert_between(h._burst_left, w.burst_min, w.burst_max, "neuer Feuerstoß")
