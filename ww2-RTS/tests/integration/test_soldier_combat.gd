extends "res://tests/framework/integration_case.gd"
## Integrationstests für SoldierCombat im Zusammenspiel mit Soldier, WeaponHandler,
## Zielwahl und ShotResolver (echte Kampfschleife, echte Zufallszahlen).


func get_timeout_seconds() -> float:
	return 60.0


func _duel(distance: float = 60.0) -> Array[Soldier]:
	var a := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, distance / 2.0), Vector3.FORWARD, 2, false)
	var b := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -distance / 2.0), Vector3.BACK, 2, true)
	return [a, b] as Array[Soldier]


func test_engages_visible_enemy_after_aiming() -> void:
	var pair := _duel()
	var fired := watch(pair[0].get_combat().fired)
	var target := watch(pair[0].get_combat().target_changed)
	await wait_seconds(0.6)
	assert_eq(fired["count"], 0, "nicht vor der Zielzeit (≥ 0,7 s) schießen")
	await wait_seconds(2.5)
	assert_true(target["count"] >= 1, "Ziel gewählt")
	assert_true(fired["count"] >= 1, "geschossen")
	assert_true(pair[0].get_seconds_since_fired() < 3.0, "Zeit seit Schuss zurückgesetzt")


func test_turns_to_face_target() -> void:
	var a := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 0), Vector3.FORWARD, 2, false)
	var b := lone_soldier(Faction.Id.SOVIET, Vector3(60, 0, 0), Vector3.BACK, 2, true)
	var ok := await wait_until(func() -> bool: return a.get_combat().get_target() == b, 2.0)
	assert_true(ok, "Ziel erfasst")
	await wait_frames(30)
	assert_true((-a.global_basis.z).dot(Vector3(1, 0, 0)) > 0.95 or not b.is_alive(), "dreht sich zum Ziel")


func test_hold_fire_prevents_shots() -> void:
	var pair := _duel()
	pair[0].get_squad().execute_fire_mode(true)
	var fired := watch(pair[0].get_combat().fired)
	await wait_seconds(5.0)
	assert_eq(fired["count"], 0, "Feuer halten: kein Schuss")
	assert_null(pair[0].get_combat().get_target(), "kein Ziel")


func test_pinned_soldier_does_not_fire() -> void:
	var pair := _duel()
	var fired := watch(pair[0].get_combat().fired)
	for i in 300:
		pair[0].add_suppression(1.0)
		await wait_frames(1)
	assert_eq(fired["count"], 0, "festgenagelt (≥ 0,9): kein Schuss")


func test_dead_soldier_never_fires() -> void:
	var pair := _duel()
	await wait_seconds(0.2)
	var fired := watch(pair[0].get_combat().fired)
	var shots := watch(GameEvents.shot_fired)
	kill(pair[0])
	await wait_seconds(5.0)
	assert_eq(fired["count"], 0, "Tote schießen nicht")
	assert_eq(shots["count"], 0, "kein shot_fired")


func test_retargets_immediately_when_target_dies() -> void:
	var a := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 30), Vector3.FORWARD, 2, false)
	var squad := sandbox.spawn_squad("Ziele", Faction.Id.SOVIET, Vector3(0, 0, -30), Vector3.BACK, 8, false, true)
	# Runde 6: Erst töten, wenn der Trupp mindestens zwei Gegner kennt; sonst gibt es
	# (Entdeckung ist ein Wurf) manchmal kein zweites Ziel (sporadisch 1 von 3 Läufen).
	var ok := await wait_until(func() -> bool:
		return a.get_combat().get_target() != null \
			and a.get_squad().get_knowledge().current_contacts(VisionService.now()).size() >= 2, 5.0)
	assert_true(ok, "erstes Ziel, zweiter Gegner entdeckt")
	var first := a.get_combat().get_target()
	kill(first)
	await wait_frames(2)
	var second := a.get_combat().get_target()
	assert_not_null(second, "neues Ziel nach höchstens 2 Bildern")
	assert_ne(second, first, "nicht der Tote")


func test_magazine_and_reload_cycle() -> void:
	var mg := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 40), Vector3.FORWARD, 1, false)  # MG 34
	var squad := sandbox.spawn_squad("Ziele", Faction.Id.SOVIET, Vector3(0, 0, -40), Vector3.BACK, 12, false, true)
	var handler := mg.get_combat().get_weapon_handler()
	var reloads := watch(handler.reload_started)
	var fired := watch(mg.get_combat().fired)
	for s in squad.alive_soldiers():
		s.get_combat().add_suppression(0.0)
	# Ziele unverwundbar machen wäre Eingriff in Spielcode – stattdessen genug Ziele.
	await wait_seconds(20.0)
	assert_true(fired["count"] >= 50 or squad.get_alive_strength() == 0, "MG feuert ein Magazin leer (%d Schüsse)" % fired["count"])
	assert_true(reloads["count"] >= 1 or squad.get_alive_strength() == 0, "lädt nach")


func test_wounded_target_retains_focus() -> void:
	# Nach einer Verwundung bleibt das Ziel gültig (lebt weiter).
	var pair := _duel()
	var ok := await wait_until(func() -> bool: return pair[0].get_combat().get_target() == pair[1], 3.0)
	assert_true(ok, "Ziel erfasst")
	wound(pair[1])
	await wait_frames(2)
	assert_eq(pair[0].get_combat().get_target(), pair[1], "verwundetes Ziel bleibt Ziel")


func test_target_freed_is_handled() -> void:
	# Edge-Case: Ziel wird gelöscht (queue_free, z. B. Aufräumen von Leichen später).
	var pair := _duel()
	var ok := await wait_until(func() -> bool: return pair[0].get_combat().get_target() == pair[1], 3.0)
	assert_true(ok, "Ziel erfasst")
	pair[1].get_squad().queue_free()
	await wait_seconds(1.0)
	assert_null(pair[0].get_combat().get_target(), "kein Ziel mehr, kein Absturz")


func test_two_squads_fight_to_casualties() -> void:
	# Runde 5: Abstand aus der Sicht auf Stehende (vorher fest 120 m, heute weiter als 85 m Sicht).
	var d := VisionConfig.DETECTION_RANGE[Stance.Id.STAND] * 0.7
	var de := sandbox.spawn_squad("DE", Faction.Id.GERMAN, Vector3(0, 0, d / 2.0), Vector3.FORWARD, 10, false, false)
	var su := sandbox.spawn_squad("SU", Faction.Id.SOVIET, Vector3(0, 0, -d / 2.0), Vector3.BACK, 10, false, false)
	var died := watch(GameEvents.soldier_died)
	await wait_seconds(30.0)
	assert_true(died["count"] > 0, "nach 30 s auf %.0f m offenem Feld gibt es Gefallene (%d)" % [d, died["count"]])
	for s in de._soldiers + su._soldiers:
		if not s.is_alive():
			assert_null(s.get_combat().get_target(), "Gefallener ohne Ziel")
