extends "res://tests/framework/integration_case.gd"
## Integrationstests für RealisticHitChance mit echten Soldaten.

var model: RealisticHitChance
var shooter: Soldier
var target: Soldier


func before_each() -> void:
	await super()
	model = RealisticHitChance.new()
	shooter = lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100), Vector3.FORWARD, 2)  # kar98k
	target = lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0), Vector3.BACK, 2)
	await wait_frames(20)


func _base(distance: float) -> float:
	var w := shooter.get_weapon()
	return w.accuracy * RealisticHitChance.distance_factor(distance, w)


func test_formula_both_standing() -> void:
	await set_stance(shooter, Stance.Id.STAND)
	await set_stance(target, Stance.Id.STAND)
	var d := shooter.global_position.distance_to(target.global_position)
	assert_almost(model.chance(shooter, target), _base(d) * 0.8 * 1.0, 0.0005, "Stehend auf Stehend")


func test_stance_matrix() -> void:
	var d := shooter.global_position.distance_to(target.global_position)
	for s_stance in [Stance.Id.STAND, Stance.Id.CROUCH, Stance.Id.PRONE]:
		for t_stance in [Stance.Id.STAND, Stance.Id.CROUCH, Stance.Id.PRONE]:
			await set_stance(shooter, s_stance)
			await set_stance(target, t_stance)
			var expected: float = _base(d) * RealisticHitChance.SHOOTER_STANCE[s_stance] * RealisticHitChance.TARGET_STANCE[t_stance]
			assert_almost(model.chance(shooter, target), expected, 0.0005, "Schütze %d / Ziel %d" % [s_stance, t_stance])


func test_lower_stance_is_always_better() -> void:
	await set_stance(target, Stance.Id.STAND)
	await set_stance(shooter, Stance.Id.STAND)
	var stand := model.chance(shooter, target)
	await set_stance(shooter, Stance.Id.PRONE)
	var prone := model.chance(shooter, target)
	assert_true(prone > stand, "Liegend schießt besser")
	await set_stance(target, Stance.Id.PRONE)
	assert_true(model.chance(shooter, target) < prone, "Liegendes Ziel schwerer")


func test_distance_falloff_monotonic() -> void:
	var last := 2.0
	for z in [5.0, 50.0, 150.0, 300.0, 499.0]:  # Kar98k: wirksam 225 m, größte 500 m
		sandbox.place(shooter, Vector3(0, 0, z))
		await wait_frames(1)
		var c := model.chance(shooter, target)
		assert_true(c < last, "Chance sinkt mit Entfernung (%.0f m: %.3f)" % [z, c])
		assert_between(c, 0.0, RealisticHitChance.MAX_CHANCE, "im Bereich")
		last = c


func test_moving_shooter_and_target() -> void:
	await wait_frames(1)
	var still := model.chance(shooter, target)
	shooter.move_to(Vector3(50, 0, 100), Vector3.FORWARD)
	await wait_frames(2)
	assert_true(shooter.is_moving(), "Schütze läuft")
	var s_stance := shooter.get_stance()
	var expected: float = _base(shooter.global_position.distance_to(target.global_position)) \
		* RealisticHitChance.SHOOTER_STANCE[s_stance] * shooter.get_weapon().moving_fire_factor(shooter.is_running()) * RealisticHitChance.TARGET_STANCE[target.get_stance()]
	# Runde 6: Faktor je Waffengattung (Weapons.MOVING_FIRE) statt fest 0,3.
	assert_almost(model.chance(shooter, target), expected, 0.001, "Laufender Schütze × Faktor der Waffe")
	assert_true(model.chance(shooter, target) < still, "schlechter als stehend")


func test_wounded_shooter() -> void:
	var before := model.chance(shooter, target)
	wound(shooter)
	assert_almost(model.chance(shooter, target), before * RealisticHitChance.SHOOTER_WOUNDED, 0.0005, "verwundet × 0,6")


func test_suppressed_shooter() -> void:
	var before := model.chance(shooter, target)
	shooter.add_suppression(0.5)
	assert_almost(model.chance(shooter, target), before * (1.0 - 0.6 * 0.5), 0.0005, "Niederhaltung 0,5 → × 0,7")


func test_cover_facing_shooter_protects() -> void:
	var before := model.chance(shooter, target)
	var cover := sandbox.add_cover(target.global_position, Vector3.BACK, 0.75)  # zeigt zum Schützen (+Z)
	put_in_cover(target, cover)
	assert_almost(model.chance(shooter, target), before * 0.25, 0.0005, "Deckung 0,75 → × 0,25")


func test_cover_facing_away_does_not_protect() -> void:
	var before := model.chance(shooter, target)
	var cover := sandbox.add_cover(target.global_position, Vector3.FORWARD, 0.9)  # zeigt weg
	put_in_cover(target, cover)
	assert_almost(model.chance(shooter, target), before, 0.0005, "Flanke/Rücken ungeschützt")


func test_cover_flank_threshold() -> void:
	var before := model.chance(shooter, target)
	var cover := sandbox.add_cover(target.global_position, Vector3(1, 0, 0), 0.9)  # 90° zur Schussrichtung
	put_in_cover(target, cover)
	assert_almost(model.chance(shooter, target), before, 0.0005, "90° Flanke ungeschützt")


func test_shooter_in_cover_rests_weapon() -> void:
	# Fehlerbericht 21.12.2026: Schützen am Fenster (stehend, 0,8) trafen schlechter
	# als ein Gegner, der offen im Krater lag (1,2). In Deckung wird aufgelegt.
	await set_stance(shooter, Stance.Id.STAND)
	await set_stance(target, Stance.Id.STAND)
	var d := shooter.global_position.distance_to(target.global_position)
	assert_almost(model.chance(shooter, target), _base(d) * 0.8, 0.0005, "stehend ohne Deckung: freihändig")
	var window := sandbox.add_cover(shooter.global_position, Vector3.FORWARD, 0.8, CoverPoint.CoverType.WINDOW)
	put_in_cover(shooter, window)
	await wait_frames(2)
	assert_eq(shooter.get_stance(), Stance.Id.STAND, "Vorbedingung: am Fenster steht der Schütze")
	assert_almost(model.chance(shooter, target), _base(d) * RealisticHitChance.SHOOTER_RESTED, 0.0005,
			"am Fenster aufgelegt: so ruhig wie liegend")


func test_rested_never_worse_than_own_stance() -> void:
	var cover := sandbox.add_cover(shooter.global_position, Vector3.FORWARD, 0.6)
	put_in_cover(shooter, cover)
	for stance in [Stance.Id.STAND, Stance.Id.CROUCH, Stance.Id.PRONE]:
		await set_stance(shooter, stance)
		var d := shooter.global_position.distance_to(target.global_position)
		var expected: float = _base(d) * maxf(RealisticHitChance.SHOOTER_STANCE[stance], RealisticHitChance.SHOOTER_RESTED) * RealisticHitChance.TARGET_STANCE[target.get_stance()]
		assert_almost(model.chance(shooter, target), expected, 0.0005, "Haltung %d in Deckung" % stance)


func test_window_defender_out_shoots_prone_attacker_in_open() -> void:
	# Kernaussage des Fehlerberichts als Zahl: Schütze am Fenster (Schutz 0,8 zum
	# Gegner) gegen einen liegenden Gegner ohne Deckungspunkt, beide mit Kar98k.
	var window := sandbox.add_cover(shooter.global_position, Vector3.FORWARD, 0.8, CoverPoint.CoverType.WINDOW)
	put_in_cover(shooter, window)
	await set_stance(target, Stance.Id.PRONE)
	await wait_frames(2)
	var defender := model.chance(shooter, target)
	var attacker := model.chance(target, shooter)
	assert_true(defender > attacker * 1.5,
			"Verteidiger am Fenster trifft deutlich besser (%.3f) als der Liegende im Feld (%.3f)" % [defender, attacker])


func test_full_protection_means_zero() -> void:
	var cover := sandbox.add_cover(target.global_position, Vector3.BACK, 1.0)
	put_in_cover(target, cover)
	assert_eq(model.chance(shooter, target), 0.0, "Schutz 1,0 → unverwundbar")


func test_same_position_is_finite() -> void:
	sandbox.place(shooter, target.global_position)
	var cover := sandbox.add_cover(target.global_position, Vector3.BACK, 0.5)
	put_in_cover(target, cover)
	var c := model.chance(shooter, target)
	assert_true(is_finite(c), "kein NaN bei Abstand 0")
	assert_between(c, 0.0, RealisticHitChance.MAX_CHANCE, "im Bereich")


func test_chance_never_exceeds_max_for_all_weapons() -> void:
	sandbox.place(shooter, Vector3(0, 0, 0.5))
	await set_stance(shooter, Stance.Id.PRONE)
	for id in [&"kar98k", &"mp40", &"mg34", &"mosin", &"ppsh41", &"dp28"]:
		shooter._weapon = Weapons.get_weapon(id)
		assert_between(model.chance(shooter, target), 0.0, RealisticHitChance.MAX_CHANCE, "%s aus nächster Nähe" % id)
	shooter._weapon = Weapons.get_weapon(&"kar98k")


func test_beyond_max_range_is_zero() -> void:
	sandbox.place(shooter, Vector3(0, 0, 520))  # Kar98k größte Reichweite 500 m
	await wait_frames(1)
	assert_eq(model.chance(shooter, target), 0.0, "jenseits der größten Reichweite kein Treffer")
