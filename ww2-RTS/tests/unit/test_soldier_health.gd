extends "res://tests/framework/test_case.gd"
## Unit-Tests für SoldierHealth (Zustände gesund → verwundet → gefallen).

var health: SoldierHealth


func before_each() -> void:
	health = SoldierHealth.new()


func test_starts_healthy() -> void:
	assert_eq(health.get_condition(), SoldierHealth.Condition.HEALTHY, "Start")
	assert_true(health.is_alive(), "lebt")
	assert_false(health.is_wounded(), "nicht verwundet")


func test_lethal_roll_kills_healthy() -> void:
	var died := watch(health.died)
	var wounded := watch(health.wounded)
	assert_eq(health.apply_hit(0.0), SoldierHealth.Condition.DEAD, "Wurf 0.0")
	assert_false(health.is_alive(), "tot")
	assert_eq(died["count"], 1, "died einmal")
	assert_eq(wounded["count"], 0, "wounded nie")


func test_lethal_boundary() -> void:
	# Angepasst in Runde 4: laut ARCHITEKTUR.md tötet ein Treffer mit 50 % (vorher 70 %).
	assert_eq(SoldierHealth.LETHAL_CHANCE, 0.5, "Vorgabe: 50 % tödlich")
	assert_eq(SoldierHealth.new().apply_hit(0.4999), SoldierHealth.Condition.DEAD, "knapp unter 0.5 tödlich")
	assert_eq(SoldierHealth.new().apply_hit(0.5), SoldierHealth.Condition.WOUNDED, "genau 0.5 verwundet")
	assert_eq(SoldierHealth.new().apply_hit(1.0), SoldierHealth.Condition.WOUNDED, "1.0 verwundet")


func test_second_hit_always_kills() -> void:
	health.apply_hit(0.99)
	assert_true(health.is_wounded(), "verwundet")
	var died := watch(health.died)
	assert_eq(health.apply_hit(0.99), SoldierHealth.Condition.DEAD, "zweiter Treffer tötet auch bei hohem Wurf")
	assert_eq(died["count"], 1, "died einmal")
	assert_false(health.is_wounded(), "Tote gelten nicht als verwundet")


func test_hits_on_dead_change_nothing() -> void:
	health.apply_hit(0.0)
	var died := watch(health.died)
	var wounded := watch(health.wounded)
	for i in 5:
		assert_eq(health.apply_hit(randf()), SoldierHealth.Condition.DEAD, "bleibt tot")
	assert_eq(died["count"], 0, "kein weiteres died")
	assert_eq(wounded["count"], 0, "kein wounded")


func test_lethal_ratio_statistics() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var dead := 0
	for i in 2000:
		if SoldierHealth.new().apply_hit(rng.randf()) == SoldierHealth.Condition.DEAD:
			dead += 1
	assert_between(dead / 2000.0, 0.46, 0.54, "Anteil tödlicher Ersttreffer ≈ 50 %")


# ---------------------------------------------------------------- Schwer verwundet

func test_downed_boundary() -> void:
	assert_eq(SoldierHealth.DOWNED_CHANCE, 0.33, "Vorgabe: 33 % überleben schwer verwundet")
	assert_eq(SoldierHealth.new().apply_hit(0.0, 0.3299), SoldierHealth.Condition.DOWNED, "knapp unter 0.33")
	assert_eq(SoldierHealth.new().apply_hit(0.0, 0.33), SoldierHealth.Condition.DEAD, "genau 0.33 tötet")
	assert_eq(SoldierHealth.new().apply_hit(0.9, 0.0), SoldierHealth.Condition.WOUNDED, "leichte Wunde bleibt leicht")


func test_lightly_wounded_can_be_downed() -> void:
	health.apply_hit(0.9)
	var died := watch(health.died)
	assert_eq(health.apply_hit(0.9, 0.0), SoldierHealth.Condition.DOWNED, "zweiter Treffer verwundet schwer")
	assert_true(health.is_downed(), "schwer verwundet")
	assert_false(health.is_alive() or health.is_wounded() or health.is_dead(), "nicht einsatzfähig, nicht tot")
	assert_eq(died["count"], 0, "noch nicht gefallen")


func test_hit_on_downed_kills() -> void:
	health.apply_hit(0.0, 0.0)
	assert_eq(health.apply_hit(0.99, 0.0), SoldierHealth.Condition.DEAD, "weiterer Treffer tötet immer")
	assert_eq(health.get_bleed_time_left(), 0.0, "keine Restzeit")


func test_bleeding_out() -> void:
	assert_eq(SoldierHealth.BLEED_OUT_TIME, 90.0, "Vorgabe: 90 s")
	assert_false(health.bleed(1000.0), "Gesunde bluten nicht")
	health.apply_hit(0.0, 0.0)
	var died := watch(health.died)
	assert_false(health.bleed(89.0), "nach 89 s noch am Leben")
	assert_almost(health.get_bleed_time_left(), 1.0, 0.001, "Restzeit")
	assert_true(health.bleed(1.1), "danach verblutet")
	assert_true(health.is_dead(), "tot")
	assert_false(health.bleed(1.0), "nur einmal")
	assert_eq(died["count"], 1, "died einmal")


func test_treatment() -> void:
	assert_false(health.treat(), "Gesunde brauchen keine Hilfe")
	health.apply_hit(0.0, 0.0)
	assert_true(health.treat(), "versorgt")
	assert_true(health.is_alive() and health.is_wounded(), "wieder einsatzfähig, leicht verwundet")
	assert_false(health.bleed(1000.0), "blutet nicht mehr")
	health.kill()
	assert_false(health.treat(), "Tote sind nicht zu retten")
