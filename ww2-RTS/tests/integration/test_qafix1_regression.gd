extends "res://tests/framework/integration_case.gd"
## Regressionstests für die Korrekturen aus QA-Runde 1 (Integrationsebene):
## SoldierMotor.stuck, Deckung nur bis 1 m, Haltungsbefehl gegen Festnageln (Q1),
## Angriff auf eigene Trupps, Zielwahl, Sichtbarkeit beim Schießen, Schüsse ab Augenhöhe,
## UnitPicker filtert nach gegnerischer Partei.

class FixedChance extends HitChanceModel:
	var value: float
	func _init(v: float) -> void:
		value = v
	func chance(_s: Soldier, _t: Soldier) -> float:
		return value


func get_timeout_seconds() -> float:
	return 60.0


func test_stuck_signal_reports_distance_and_no_arrival() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 20))
	sandbox.add_wall(Vector3(0, 0, 10), Vector3(30, 3, 1))
	await wait_frames(2)
	var stuck := watch(s.get_motor().stuck)
	var arrived := watch(s.get_motor().arrived)
	s.move_to(Vector3(0, 0, 0), Vector3.FORWARD)
	await wait_seconds(10.0)
	assert_eq(stuck["count"], 1, "stuck einmal")
	assert_eq(arrived["count"], 0, "kein arrived")
	if stuck["count"] > 0:
		assert_between(stuck["args"][0][0], 9.0, 11.0, "Restentfernung ≈ 10 m")
	assert_true(s.get_state() is SoldierIdleState, "Zustand Bereit")
	assert_false(s.get_motor().is_active(), "Motor gestoppt")


func test_stuck_releases_cover_for_others() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 20))
	var cover := sandbox.add_cover(Vector3(0, 0, 0), Vector3.FORWARD)
	sandbox.add_wall(Vector3(0, 0, 10), Vector3(30, 3, 1))
	await wait_frames(2)
	s.move_to(cover.global_position, Vector3.FORWARD, cover)
	await wait_seconds(10.0)
	assert_true(cover.is_free(), "Deckung freigegeben")
	var other := lone_soldier(Faction.Id.GERMAN, Vector3(5, 0, 0))
	assert_true(cover.claim(other), "anderer Soldat kann sie belegen")


func test_stuck_close_to_cover_still_occupies() -> void:
	# Bleibt der Soldat < 1 m vor dem Punkt hängen (z. B. an einer Brüstung), zählt er als in Deckung.
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 6))
	var cover := sandbox.add_cover(Vector3(0, 0, 0), Vector3.FORWARD)
	sandbox.add_wall(Vector3(0, 0, 0.4), Vector3(4, 2, 0.1))
	await wait_frames(2)
	s.move_to(cover.global_position, Vector3.FORWARD, cover)
	await wait_seconds(8.0)
	var d := Vector2(s.global_position.x, s.global_position.z).length()
	assert_true(d < 1.0, "Vorbedingung: hängt knapp vor dem Punkt (%.2f m)" % d)
	assert_true(s.get_state() is SoldierInCoverState, "in Deckung (%s)" % s.get_state().get_state_name())
	assert_eq(s.get_current_cover(), cover, "Punkt besetzt")


func test_death_inside_stuck_handler() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 20))
	var cover := sandbox.add_cover(Vector3(0, 0, 0), Vector3.FORWARD)
	sandbox.add_wall(Vector3(0, 0, 10), Vector3(30, 3, 1))
	await wait_frames(2)
	s.get_motor().stuck.connect(func(_d: float) -> void: kill(s), CONNECT_ONE_SHOT)
	s.move_to(cover.global_position, Vector3.FORWARD, cover)
	await wait_seconds(10.0)
	assert_true(s.get_state() is SoldierDeadState, "bleibt tot (%s)" % s.get_state().get_state_name())
	assert_true(cover.is_free(), "Deckung frei")


func test_move_order_replaces_stuck_state() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 20))
	sandbox.add_wall(Vector3(0, 0, 10), Vector3(30, 3, 1))
	await wait_frames(2)
	s.move_to(Vector3(0, 0, 0), Vector3.FORWARD)
	await wait_seconds(6.0)
	s.move_to(Vector3(0, 0, 30), Vector3.FORWARD)
	var ok := await wait_until(func() -> bool: return s.get_state() is SoldierIdleState and s.global_position.distance_to(Vector3(0, 0, 30)) < 0.5, 10.0)
	assert_true(ok, "nach dem Festhängen läuft er auf neuen Befehl wieder los")


func test_pinned_overrides_ordered_stance_by_one_step() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 0))
	s.set_stance_override(Stance.Id.STAND)
	s.add_suppression(0.5)
	await wait_frames(2)
	assert_eq(s.get_stance(), Stance.Id.STAND, "leicht niedergehalten: Befehl „stehen“ gilt")
	s.add_suppression(0.5)
	await wait_frames(2)
	assert_eq(s.get_stance(), Stance.Id.CROUCH, "festgenagelt: eine Stufe tiefer")
	s.set_stance_override(Stance.Id.CROUCH)
	s.add_suppression(1.0)
	await wait_frames(2)
	assert_eq(s.get_stance(), Stance.Id.PRONE, "hocken + festgenagelt → liegen")
	await wait_seconds(1.0)
	assert_eq(s.get_stance(), Stance.Id.CROUCH, "nach Abklingen unter 0,9 wieder befohlene Haltung")


func test_attack_on_own_squad_is_ignored() -> void:
	var a := sandbox.spawn_squad("A", Faction.Id.GERMAN, Vector3(0, 0, 50), Vector3.FORWARD, 8, true, true)
	var b := sandbox.spawn_squad("B", Faction.Id.GERMAN, Vector3(25, 0, 50), Vector3.FORWARD, 8, true, true)
	var ft := watch(a.focus_target_changed)
	a.execute_attack(b)
	a.execute_attack(a)
	assert_null(a.get_focus_target(), "kein Fokus auf eigene Partei")
	assert_true(a.is_holding_fire(), "Feuer halten bleibt bestehen")
	assert_eq(ft["count"], 0, "kein focus_target_changed")


func test_attack_null_clears_focus() -> void:
	var a := sandbox.spawn_squad("A", Faction.Id.GERMAN, Vector3(0, 0, 50), Vector3.FORWARD, 8, true, true)
	var e := sandbox.spawn_squad("E", Faction.Id.SOVIET, Vector3(0, 0, -50), Vector3.BACK, 8)
	a.execute_attack(e)
	a.execute_attack(null)
	assert_null(a.get_focus_target(), "null hebt Fokus auf")


func test_selector_focus_on_wiped_squad_falls_back() -> void:
	var sel := NearestVisibleTargetSelector.new(LineOfSight.new(sandbox.get_world_3d().direct_space_state))
	var me := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 100))
	var focus := sandbox.spawn_squad("Fokus", Faction.Id.SOVIET, Vector3(0, 0, 0), Vector3.BACK, 8)
	var other := lone_soldier(Faction.Id.SOVIET, Vector3(30, 0, 50))
	var knowledge := me.get_squad().get_knowledge()
	for s in focus.alive_soldiers():
		knowledge.report_seen(s, VisionService.now())
		kill(s)
	await wait_frames(2)
	# Seit dem Sichtsystem wählt die Zielwahl nur entdeckte Gegner (SquadKnowledge).
	knowledge.report_seen(other, VisionService.now())
	assert_eq(sel.select(me, focus), other, "aufgeriebener Fokus → nächster lebender Gegner")


func test_firing_soldier_visible_to_500m() -> void:
	# Früher „400 m“ über NearestVisibleTargetSelector.visibility_range_of; seit dem Sichtsystem
	# verrät Mündungsfeuer bis VisionConfig.FIRING_REVEAL_RANGE = 500 m (RealisticDetection).
	var model := RealisticDetection.new()
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -195))
	put_in_cover(enemy, sandbox.add_cover(Vector3(0, 0, -195), Vector3.BACK))
	await set_stance(enemy, Stance.Id.PRONE)
	assert_almost(model.max_reach(enemy), 80.0 * 0.6, 0.01, "liegend in Deckung, schießt nicht")
	var sel := NearestVisibleTargetSelector.new(LineOfSight.new(sandbox.get_world_3d().direct_space_state))
	var mg := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 195), Vector3.FORWARD, 1)  # MG, 800 m; Abstand 390 m
	var smg := lone_soldier(Faction.Id.GERMAN, Vector3(3, 0, 195), Vector3.FORWARD, 0)  # MP, 120 m
	await wait_seconds(1.5)
	var now := VisionService.now()
	assert_false(mg.get_squad().get_knowledge().is_current(enemy, now), "ohne Schuss auf 390 m unentdeckt")
	assert_null(sel.select(mg, null), "ohne Schuss kein Ziel")
	enemy.get_combat()._since_fired = 0.0
	assert_almost(model.max_reach(enemy), 500.0, 0.01, "schießend: 500 m")
	assert_almost(model.detection_chance(390.0, enemy, 1.0), 1.0, 0.001, "schießend auf 390 m sicher entdeckt")
	var seen := await wait_until(func() -> bool:
		var t := VisionService.now()
		return mg.get_squad().get_knowledge().is_current(enemy, t) and smg.get_squad().get_knowledge().is_current(enemy, t), 2.0)
	assert_true(seen, "VisionService entdeckt den Schützen auf 390 m")
	assert_eq(sel.select(mg, null), enemy, "MG sieht Schützen auf 390 m")
	assert_null(sel.select(smg, null), "MP außer Reichweite")


func test_firing_soldier_seen_by_rifle_at_480m() -> void:
	# Gewehre erreichen jedes sichtbare Ziel: größte Reichweite 500 m = Enttarnung durch Mündungsfeuer.
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(-170, 0, -170))
	enemy.set_stance_override(Stance.Id.PRONE)
	var rifle := lone_soldier(Faction.Id.GERMAN, Vector3(170, 0, 170), Vector3.FORWARD, 2)  # 480,8 m
	var sel := NearestVisibleTargetSelector.new(LineOfSight.new(sandbox.get_world_3d().direct_space_state))
	enemy.get_combat()._since_fired = 0.0
	var seen := await wait_until(func() -> bool:
		return rifle.get_squad().get_knowledge().is_current(enemy, VisionService.now()), 2.0)
	assert_true(seen, "Schütze auf 480 m entdeckt")
	assert_eq(sel.select(rifle, null), enemy, "Gewehr (500 m) wählt ihn")


func _resolver(chance: float, seed: int = 3) -> ShotResolver:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	return ShotResolver.new(FixedChance.new(chance), LineOfSight.new(sandbox.get_world_3d().direct_space_state), rng)


func test_shot_from_eye_over_low_wall() -> void:
	# Stehender Schütze direkt hinter 1,4-m-Mauer: Augen (1,6 m) über der Mauer → Treffer möglich.
	var shooter := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 60), Vector3.FORWARD)
	var target := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0), Vector3.BACK)
	sandbox.add_wall(Vector3(0, 0, 59.4), Vector3(4, 1.4, 0.3))
	await set_stance(shooter, Stance.Id.STAND)
	await set_stance(target, Stance.Id.STAND)
	var impact := watch(GameEvents.bullet_impact)
	_resolver(1.0).fire(shooter, target, 1)
	assert_eq(impact["args"][0][1], Surface.FLESH, "stehend über die Mauer getroffen")
	await set_stance(shooter, Stance.Id.CROUCH)
	_resolver(1.0).fire(shooter, target, 2)
	assert_eq(impact["args"][1][1], Surface.STONE, "hockend (Augen 1,1 m) ohne Deckungspunkt → Mauer")


func test_bullet_path_still_starts_at_muzzle() -> void:
	var shooter := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 60), Vector3.FORWARD)
	var target := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0), Vector3.BACK)
	await wait_frames(3)
	var path := watch(GameEvents.bullet_path)
	var fired := watch(GameEvents.shot_fired)
	_resolver(0.0).fire(shooter, target, 1)
	assert_almost(path["args"][0][0], fired["args"][0][1], 0.001, "Leuchtspur beginnt an der Mündung (Vertrag mit Grafik)")


func test_near_miss_behind_target_still_suppresses() -> void:
	# Fehlschuss, der hinter dem Ziel in eine Mauer einschlägt, hält das Ziel weiterhin nieder.
	var shooter := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 60), Vector3.FORWARD)
	var target := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0), Vector3.BACK)
	sandbox.add_wall(Vector3(0, 0, -2), Vector3(30, 6, 1))
	await wait_frames(3)
	_resolver(0.0).fire(shooter, target, 1)
	assert_true(target.get_suppression() > 0.0, "Ziel niedergehalten (%.2f)" % target.get_suppression())


func test_enemy_picker_ignores_allied_ai_squads() -> void:
	var cam := Camera3D.new()
	sandbox.add_child(cam)
	cam.global_position = Vector3(0, 60, 0.01)
	cam.look_at(Vector3.ZERO, Vector3.FORWARD)
	cam.current = true
	var player := sandbox.spawn_squad("Spieler", Faction.Id.GERMAN, Vector3(0, 0, 40), Vector3.FORWARD, 8, true)
	var ally := sandbox.spawn_squad("Verbündet", Faction.Id.GERMAN, Vector3(0, 0, 0), Vector3.FORWARD, 8, false)
	var enemy := sandbox.spawn_squad("Feind", Faction.Id.SOVIET, Vector3(20, 0, 0), Vector3.BACK, 8, false)
	var picker := UnitPicker.new(get_viewport())
	var target: Soldier = enemy.alive_soldiers()[3]
	# Nebel des Krieges (ARCHITEKTUR „Sicht“ Punkt 6): Gegner, die gerade kein Spieler-Trupp sieht,
	# lassen sich nicht anklicken. Direkt nach dem Aufstellen ist noch niemand entdeckt.
	assert_false(VisionService.is_known_to_faction(target, Faction.Id.GERMAN), "Vorbedingung: Gegner noch unentdeckt")
	assert_null(picker.enemy_squad_at(cam.unproject_position(target.global_position + Vector3.UP)), "unentdeckter Gegner ist nicht anklickbar")
	var seen := await wait_until(func() -> bool: return VisionService.is_known_to_faction(target, Faction.Id.GERMAN), 3.0)
	assert_true(seen, "Spieler-Trupp entdeckt den Gegner auf rund 45 m")
	var on_ally := cam.unproject_position(ally.alive_soldiers()[3].global_position + Vector3.UP)
	var on_enemy := cam.unproject_position(target.global_position + Vector3.UP)
	assert_null(picker.enemy_squad_at(on_ally), "verbündeter KI-Trupp ist kein Angriffsziel")
	assert_eq(picker.enemy_squad_at(on_enemy), enemy, "entdeckter Gegner wird erkannt")
	cam.free()
