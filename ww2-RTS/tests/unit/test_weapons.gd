extends "res://tests/framework/test_case.gd"
## Unit-Tests für Weapons (Flyweight-Fabrik) und WeaponData.

const ALL_IDS: Array[StringName] = [&"kar98k", &"mp40", &"mg34", &"mosin", &"ppsh41", &"dp28"]


func test_all_contract_weapons_exist() -> void:
	for id in ALL_IDS:
		assert_true(Weapons.has_weapon(id), "Waffe %s vorhanden" % id)
	assert_false(Weapons.has_weapon(&"panzerschreck"), "unbekannte Waffe")


func test_flyweight_returns_same_instance() -> void:
	for id in ALL_IDS:
		assert_true(Weapons.get_weapon(id) == Weapons.get_weapon(id), "gleiches Objekt für %s" % id)
	assert_false(Weapons.get_weapon(&"kar98k") == Weapons.get_weapon(&"mosin"), "verschiedene Waffen verschiedene Objekte")


func test_get_data_returns_copy() -> void:
	var data := Weapons.get_data(&"mp40")
	data["max_range"] = 99999.0
	assert_eq(Weapons.get_data(&"mp40")["max_range"], 120.0, "Originaldaten unverändert")


func test_weapon_values_are_sane() -> void:
	for id in ALL_IDS:
		var w := Weapons.get_weapon(id)
		assert_eq(w.id, id, "id")
		assert_false(w.display_name.is_empty(), "%s Name" % id)
		assert_true(w.effective_range > 0.0, "%s wirksame Reichweite > 0 (sonst Division durch 0)" % id)
		assert_true(w.max_range > w.effective_range, "%s größte > wirksame Reichweite (sonst Division durch 0)" % id)
		assert_true(w.fire_interval > 0.0, "%s Schussabstand > 0" % id)
		assert_true(w.magazine_size > 0, "%s Magazin > 0" % id)
		assert_true(w.reload_time > 0.0, "%s Nachladezeit > 0" % id)
		assert_between(w.accuracy, 0.01, 1.0, "%s Genauigkeit" % id)
		assert_true(w.burst_min >= 1, "%s Feuerstoß min >= 1" % id)
		assert_true(w.burst_min <= w.burst_max, "%s Feuerstoß min <= max" % id)
		assert_true(w.burst_max <= w.magazine_size, "%s Feuerstoß passt ins Magazin" % id)
		assert_true(w.tracer_every >= 1, "%s Leuchtspur >= 1 (sonst Modulo 0)" % id)
		assert_between(w.suppression_power, 0.0, 1.0, "%s Niederhaltung" % id)
		assert_true(w.length > 0.3 and w.length < 2.0, "%s Länge plausibel" % id)


func test_kinds_and_automatic_flag() -> void:
	for id in [&"kar98k", &"mosin"]:
		assert_eq(Weapons.get_weapon(id).kind, &"rifle", "%s Gewehr" % id)
		assert_false(Weapons.get_weapon(id).is_automatic, "%s nicht automatisch" % id)
	for id in [&"mp40", &"ppsh41"]:
		assert_eq(Weapons.get_weapon(id).kind, &"smg", "%s MP" % id)
		assert_true(Weapons.get_weapon(id).is_automatic, "%s automatisch" % id)
	for id in [&"mg34", &"dp28"]:
		assert_eq(Weapons.get_weapon(id).kind, &"mg", "%s MG" % id)
		assert_true(Weapons.get_weapon(id).is_automatic, "%s automatisch" % id)


func test_balance_counterparts_similar() -> void:
	# Gegenstücke beider Seiten sollen grob gleich stark sein (Fairness).
	var pairs := [[&"kar98k", &"mosin"], [&"mp40", &"ppsh41"], [&"mg34", &"dp28"]]
	for p in pairs:
		var a := Weapons.get_weapon(p[0])
		var b := Weapons.get_weapon(p[1])
		assert_eq(a.max_range, b.max_range, "größte Reichweite %s/%s" % p)
		assert_almost(a.effective_range / b.effective_range, 1.0, 0.15, "wirksame Reichweite %s/%s (±15 %%)" % p)
		assert_almost(a.accuracy, b.accuracy, 0.05, "Genauigkeit %s/%s" % p)


func test_range_vs_sight() -> void:
	# Spezifikation seit 19.12. abends: Gewehre/MG erreichen mit der größten Reichweite jedes
	# sichtbare Ziel (auch Schießende), MPs reichen deutlich weniger weit als die Sicht.
	# Seit dem Sichtsystem (VisionConfig): Mündungsfeuer verrät bis FIRING_REVEAL_RANGE (500 m),
	# harte Obergrenze MAX_SIGHT_RANGE (500 m), Stehende werden bis 400 m entdeckt.
	var reveal: float = VisionConfig.FIRING_REVEAL_RANGE
	for id in [&"kar98k", &"mosin", &"mg34", &"dp28"]:
		assert_true(Weapons.get_weapon(id).max_range >= reveal, "%s größte Reichweite >= %.0f m (Schießende)" % [id, reveal])
		assert_true(Weapons.get_weapon(id).max_range >= VisionConfig.MAX_SIGHT_RANGE, "%s größte Reichweite >= größte Sichtweite" % id)
	var stand_range: float = VisionConfig.DETECTION_RANGE[Stance.Id.STAND]
	for id in [&"mp40", &"ppsh41"]:
		assert_true(Weapons.get_weapon(id).max_range < stand_range, "%s < Entdeckungsreichweite Stehender (%.0f m)" % [id, stand_range])
		assert_true(Weapons.get_weapon(id).max_range < VisionConfig.MAX_SIGHT_RANGE, "%s < größte Sichtweite" % id)


func test_vision_config_contract_values() -> void:
	# Werte laut HANDOFF.md (Sichtsystem) und docs/ARCHITEKTUR.md (Abschnitt Sicht).
	assert_eq(VisionConfig.MAX_SIGHT_RANGE, 500.0, "Sicht höchstens 500 m")
	assert_eq(VisionConfig.DETECTION_RANGE[Stance.Id.STAND], 400.0, "stehend 400 m")
	assert_eq(VisionConfig.DETECTION_RANGE[Stance.Id.CROUCH], 200.0, "hockend 200 m")
	assert_eq(VisionConfig.DETECTION_RANGE[Stance.Id.PRONE], 80.0, "liegend 80 m")
	assert_eq(VisionConfig.MOVING_FACTOR, 1.25, "laufend × 1,25")
	assert_eq(VisionConfig.COVER_FACTOR, 0.6, "in Deckung × 0,6")
	assert_eq(VisionConfig.FOLIAGE_VISIBILITY, 0.5, "Baum 50 %")
	assert_eq(VisionConfig.FENCE_VISIBILITY, 0.85, "Zaun 85 %")
	assert_eq(VisionConfig.MIN_VISIBILITY, 0.1, "unter 10 % gesperrt")
	assert_eq(VisionConfig.FIRING_REVEAL_TIME, 4.0, "Mündungsfeuer verrät 4 s")
	assert_eq(VisionConfig.FIRING_REVEAL_RANGE, 500.0, "Mündungsfeuer bis 500 m")
	assert_eq(VisionConfig.SURE_DETECTION_FRACTION, 0.3, "sicher bis 30 %")
	assert_eq(VisionConfig.EDGE_DETECTION_CHANCE, 0.1, "10 % an der Grenze")
	assert_eq(VisionConfig.TRACKING_FACTOR, 1.5, "Verfolgen bis zum 1,5-Fachen")
	assert_eq(VisionConfig.CONTACT_TIMEOUT, 1.0, "Kontakt verfällt nach 1 s")
	assert_eq(VisionConfig.MEMORY_TIME, 30.0, "letzte Position 30 s")
	assert_eq(VisionConfig.CHECK_RATE_HZ, 4.0, "4 Prüfungen je Soldat und Sekunde")


func test_contract_range_values() -> void:
	# Werte laut Gameplay-Logic (19.12.2026, 18:04).
	var expected := {&"kar98k": [225.0, 500.0], &"mosin": [225.0, 500.0], &"mp40": [50.0, 120.0],
		&"ppsh41": [50.0, 120.0], &"mg34": [300.0, 800.0], &"dp28": [275.0, 800.0]}
	for id: StringName in expected:
		var w := Weapons.get_weapon(id)
		assert_eq(w.effective_range, expected[id][0], "%s wirksame Reichweite" % id)
		assert_eq(w.max_range, expected[id][1], "%s größte Reichweite" % id)
