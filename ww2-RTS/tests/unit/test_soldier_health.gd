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


func test_lethal_chance_contract_value() -> void:
	# Spezifikation seit dem Balancing vom 19.12.2026 („insgesamt weniger tödlich“): 50 % statt 70 %
	# (Doc-Kommentar in soldier_health.gd, docs/ARCHITEKTUR.md Abschnitt Kampf).
	assert_eq(SoldierHealth.LETHAL_CHANCE, 0.5, "erster Treffer zu 50 % tödlich")


func test_lethal_boundary() -> void:
	assert_eq(SoldierHealth.new().apply_hit(0.4999), SoldierHealth.Condition.DEAD, "knapp unter 0.5 tödlich")
	assert_eq(SoldierHealth.new().apply_hit(0.5), SoldierHealth.Condition.WOUNDED, "genau 0.5 verwundet")
	assert_eq(SoldierHealth.new().apply_hit(0.6999), SoldierHealth.Condition.WOUNDED, "0.6999 verwundet (früher tödlich)")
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
