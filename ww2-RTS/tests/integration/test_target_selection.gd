extends "res://tests/framework/integration_case.gd"
## Integrationstests für NearestVisibleTargetSelector (Zielwahl).
##
## Seit dem Sichtsystem wählt die Zielwahl nur Gegner, die der eigene Trupp gerade sieht
## ([SquadKnowledge], gefüllt vom Autoload VisionService). Tests der reinen Auswahllogik
## tragen die Sichtung mit [method spot] direkt ein; Tests der Sichtweiten lassen den
## echten VisionService entdecken (nur in Bereichen ohne Zufall: sicher entdeckt bis 30 %
## der Reichweite, nie jenseits der Reichweite).

var sel: NearestVisibleTargetSelector


func get_timeout_seconds() -> float:
	return 60.0


func before_each() -> void:
	await super()
	sel = NearestVisibleTargetSelector.new(LineOfSight.new(sandbox.get_world_3d().direct_space_state))


## Trägt [param enemies] als gerade gesehen in das Lagebild des Trupps von [param viewer] ein.
func spot(viewer: Soldier, enemies: Array) -> void:
	for enemy: Soldier in enemies:
		viewer.get_squad().get_knowledge().report_seen(enemy, VisionService.now())


## Liefert, ob der Trupp von [param viewer] den Soldaten [param target] gerade sieht.
func knows(viewer: Soldier, target: Soldier) -> bool:
	return viewer.get_squad().get_knowledge().is_current(target, VisionService.now())


## Wartet, bis der echte VisionService [param target] für den Trupp von [param viewer] entdeckt hat.
func wait_spotted(viewer: Soldier, target: Soldier, timeout: float = 2.0) -> bool:
	return await wait_until(func() -> bool: return knows(viewer, target), timeout)


func test_picks_nearest_enemy_and_ignores_allies_and_dead() -> void:
	var me := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	var ally := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 90))
	var dead_enemy := lone_soldier(Faction.Id.SOVIET, Vector3(2, 0, 80))
	var near := lone_soldier(Faction.Id.SOVIET, Vector3(-5, 0, 40))
	var far := lone_soldier(Faction.Id.SOVIET, Vector3(5, 0, 0))
	spot(me, [ally, dead_enemy, near, far])
	kill(dead_enemy)
	await wait_frames(3)
	assert_eq(sel.select(me, null), near, "nächster lebender Gegner")


func test_weapon_range_limits() -> void:
	var smg := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 150), Vector3.FORWARD, 0)  # MP 40, 120 m
	var rifle := lone_soldier(Faction.Id.GERMAN, Vector3(3, 0, 150), Vector3.FORWARD, 2)
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	await wait_frames(3)
	spot(smg, [enemy])
	spot(rifle, [enemy])
	assert_null(sel.select(smg, null), "MP: Gegner 150 m außer Reichweite")
	assert_eq(sel.select(rifle, null), enemy, "Gewehr: in Reichweite")


func test_undiscovered_enemy_is_not_selected() -> void:
	# Spezifikation (Doc-Kommentar NearestVisibleTargetSelector): nur Gegner, die der eigene Trupp
	# gerade sieht. Direkt nach dem Aufstellen hat der VisionService noch nichts geprüft.
	var me := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	enemy.set_stance_override(Stance.Id.STAND)
	assert_false(knows(me, enemy), "Vorbedingung: noch nicht entdeckt")
	assert_null(sel.select(me, null), "freie Sichtlinie, aber unentdeckt → kein Ziel")
	assert_true(await wait_spotted(me, enemy), "VisionService entdeckt den Stehenden auf 100 m (sicher bis 120 m)")
	assert_eq(sel.select(me, null), enemy, "entdeckt → Ziel")


func test_contact_expires_without_new_sighting() -> void:
	# Ein Kontakt ohne neue Sichtung verfällt nach CONTACT_TIMEOUT (1 s). Hier steht eine Mauer
	# dazwischen, der VisionService frischt die (von Hand eingetragene) Sichtung also nicht auf.
	var me := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	sandbox.add_wall(Vector3(0, 0, 50), Vector3(60, 6, 1))
	await wait_frames(3)
	spot(me, [enemy])
	assert_true(knows(me, enemy), "Kontakt eingetragen")
	await wait_seconds(VisionConfig.CONTACT_TIMEOUT + 0.3)
	assert_false(knows(me, enemy), "nach 1 s ohne Sichtung verfallen")
	assert_null(sel.select(me, null), "kein Ziel mehr")


func test_visibility_by_stance() -> void:
	# Entdeckungsreichweiten (VisionConfig.DETECTION_RANGE): liegend 80 m, stehend 400 m.
	var me := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))  # 100 m
	enemy.set_stance_override(Stance.Id.PRONE)
	await wait_seconds(2.0)
	assert_false(knows(me, enemy), "Liegender auf 100 m bleibt unentdeckt (Reichweite 80 m)")
	assert_null(sel.select(me, null), "Liegender auf 100 m kein Ziel")
	await set_stance(enemy, Stance.Id.STAND)
	assert_true(await wait_spotted(me, enemy), "Stehender auf 100 m wird entdeckt")
	assert_eq(sel.select(me, null), enemy, "Stehender ist Ziel")


func test_crouching_detection_range() -> void:
	# Hockend 200 m: auf 210 m nie entdeckt, auf 55 m sicher (30 % von 200 m = 60 m).
	var far_viewer := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 110))
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -100))  # 210 m
	enemy.set_stance_override(Stance.Id.CROUCH)
	await wait_seconds(2.0)
	assert_false(knows(far_viewer, enemy), "Hockender auf 210 m bleibt unentdeckt")
	assert_null(sel.select(far_viewer, null), "Hockender auf 210 m kein Ziel")
	var near_viewer := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, -45))  # 55 m
	assert_true(await wait_spotted(near_viewer, enemy), "Hockender auf 55 m wird entdeckt")
	assert_eq(sel.select(near_viewer, null), enemy, "und ist Ziel")
	assert_false(knows(far_viewer, enemy), "anderer Trupp weiß davon nichts (Lagebild je Trupp)")


func test_tracking_keeps_contact_beyond_detection_range() -> void:
	# Spezifikation (ARCHITEKTUR „Sicht“ Punkt 3): Ein entdecktes Ziel bleibt bekannt, solange die
	# Sichtlinie besteht und es näher als das 1,5-Fache der Reichweite ist.
	var me := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 80))  # 20 m
	enemy.set_stance_override(Stance.Id.PRONE)
	assert_true(await wait_spotted(me, enemy), "Liegender auf 20 m entdeckt")
	sandbox.place(enemy, Vector3(0, 0, -10))  # 110 m: über 80 m, unter 120 m
	await wait_seconds(2.0)
	assert_true(knows(me, enemy), "auf 110 m weiter verfolgt (bis 120 m)")
	sandbox.place(enemy, Vector3(0, 0, -30))  # 130 m
	await wait_seconds(VisionConfig.CONTACT_TIMEOUT + 1.0)
	assert_false(knows(me, enemy), "auf 130 m verloren")


func test_firing_reveals_position() -> void:
	var me := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 150))
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))  # 150 m, über der Verfolgungsgrenze 120 m
	enemy.set_stance_override(Stance.Id.PRONE)
	await wait_seconds(1.0)
	assert_null(sel.select(me, null), "unsichtbar")
	enemy.get_combat()._since_fired = 0.0
	assert_true(await wait_spotted(me, enemy), "Mündungsfeuer verrät den Liegenden (bis 500 m)")
	assert_eq(sel.select(me, null), enemy, "nach eigenem Schuss Ziel")
	enemy.get_combat()._since_fired = VisionConfig.FIRING_REVEAL_TIME + 0.01
	await wait_seconds(VisionConfig.CONTACT_TIMEOUT + 1.0)
	assert_false(knows(me, enemy), "nach 4 s nicht mehr verraten, Kontakt verfallen")
	assert_null(sel.select(me, null), "nach 4 s wieder unsichtbar")


func test_visibility_range_values() -> void:
	# Früher NearestVisibleTargetSelector.visibility_range_of, jetzt RealisticDetection.max_reach.
	var model := RealisticDetection.new()
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	await set_stance(enemy, Stance.Id.STAND)
	assert_almost(model.max_reach(enemy), 400.0, 0.01, "offen stehend")
	assert_almost(model.tracking_reach(enemy), 500.0, 0.01, "Verfolgen stehend: 600 m, begrenzt auf 500 m")
	await set_stance(enemy, Stance.Id.CROUCH)
	assert_almost(model.max_reach(enemy), 200.0, 0.01, "offen hockend")
	assert_almost(model.tracking_reach(enemy), 300.0, 0.01, "Verfolgen hockend")
	put_in_cover(enemy, sandbox.add_cover(Vector3.ZERO, Vector3.BACK))
	await set_stance(enemy, Stance.Id.PRONE)
	assert_almost(model.max_reach(enemy), 80.0 * 0.6, 0.01, "liegend in Deckung")
	assert_almost(model.detection_chance(10.0, enemy, 1.0), 1.0, 0.001, "bis 30 % sicher")
	assert_almost(model.detection_chance(48.0, enemy, 1.0), 0.1, 0.001, "an der Grenze 10 %")
	assert_eq(model.detection_chance(48.1, enemy, 1.0), 0.0, "jenseits der Grenze 0")
	assert_eq(model.detection_chance(10.0, enemy, 0.05), 0.0, "Restsicht unter 10 % → 0")
	assert_almost(model.detection_chance(20.0, enemy, 0.5), 0.1 + 0.9 * (24.0 - 20.0) / (24.0 - 7.2), 0.001, "Restsicht 50 % halbiert die Reichweite")


func test_wall_hides_target() -> void:
	var me := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	var hidden := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	var visible := lone_soldier(Faction.Id.SOVIET, Vector3(60, 0, -20))
	sandbox.add_wall(Vector3(0, 0, 10), Vector3(8, 5, 1))
	await wait_frames(3)
	# Der Trupp kennt beide (z. B. von einem Kameraden gemeldet); der Schütze braucht eine eigene Sichtlinie.
	spot(me, [hidden, visible])
	assert_eq(sel.select(me, null), visible, "verdeckter näherer Gegner wird übersprungen")
	spot(me, [hidden])
	visible.get_squad().free()
	await wait_frames(2)
	spot(me, [hidden])
	assert_null(sel.select(me, null), "nur der verdeckte bekannt → kein Ziel trotz Lagebild")


func test_focus_squad_preferred() -> void:
	var me := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	var near := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 60))
	var focus_member := lone_soldier(Faction.Id.SOVIET, Vector3(20, 0, 0))
	await wait_frames(3)
	spot(me, [near, focus_member])
	assert_eq(sel.select(me, focus_member.get_squad()), focus_member, "Zieltrupp hat Vorrang")
	assert_eq(sel.select(me, null), near, "ohne Zieltrupp der nächste")


func test_focus_undiscovered_falls_back() -> void:
	# Spezifikation: Der Zieltrupp wird nur bevorzugt, wenn davon jemand entdeckt ist.
	var me := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	var near := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 60))
	var focus_member := lone_soldier(Faction.Id.SOVIET, Vector3(20, 0, -90))
	focus_member.set_stance_override(Stance.Id.PRONE)  # 191 m liegend: unentdeckbar
	spot(me, [near])
	assert_eq(sel.select(me, focus_member.get_squad()), near, "Zieltrupp unentdeckt → nächster entdeckter")


func test_focus_not_visible_falls_back() -> void:
	var me := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	var near := lone_soldier(Faction.Id.SOVIET, Vector3(30, 0, 60))
	var focus_member := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	sandbox.add_wall(Vector3(0, 0, 10), Vector3(8, 5, 1))
	await wait_frames(3)
	spot(me, [near, focus_member])
	assert_eq(sel.select(me, focus_member.get_squad()), near, "Zieltrupp verdeckt → nächster sichtbarer")


func test_focus_on_own_or_allied_squad_never_targets_friends() -> void:
	# Edge-Case/Bug-Verdacht: Der Fokus-Pfad prüft die Partei nicht. Ein AttackCommand auf einen
	# eigenen/verbündeten Trupp (z. B. durch künftige KI oder enemy_squad_at, das nur
	# „nicht Spieler“ statt „Gegner“ prüft) würde Freunde – oder den Schützen selbst – wählen.
	var squad := sandbox.spawn_squad("Eigene", Faction.Id.GERMAN, Vector3(0, 0, 100), Vector3.FORWARD)
	var ally_squad := sandbox.spawn_squad("Verbündete", Faction.Id.GERMAN, Vector3(20, 0, 100), Vector3.FORWARD)
	var me: Soldier = squad.alive_soldiers()[2]
	await wait_frames(3)
	# Schlimmster Fall: Kameraden stehen (fälschlich) im Lagebild.
	spot(me, squad.alive_soldiers())
	spot(me, ally_squad.alive_soldiers())
	var t1 := sel.select(me, squad)
	assert_true(t1 == null or t1.get_faction() != me.get_faction(), "Fokus auf eigenen Trupp wählt keinen Kameraden (gewählt: %s)" % (t1.name if t1 else "null"))
	var t2 := sel.select(me, ally_squad)
	assert_true(t2 == null or t2.get_faction() != me.get_faction(), "Fokus auf verbündeten Trupp wählt keinen Verbündeten")
	assert_null(sel.select(me, null), "auch ohne Fokus nie ein Kamerad aus dem Lagebild")


func test_focus_freed_squad_is_safe() -> void:
	var me := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	var other := sandbox.spawn_squad("Weg", Faction.Id.SOVIET, Vector3(50, 0, 0), Vector3.BACK)
	spot(me, other.alive_soldiers())
	other.free()
	await wait_frames(2)
	spot(me, [enemy])
	assert_eq(sel.select(me, null), enemy, "nach Löschen eines Trupps (mit Kontakten im Lagebild) weiter normal")


func test_no_enemies_returns_null() -> void:
	var me := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	await wait_frames(2)
	assert_null(sel.select(me, null), "keine Gegner → null")
