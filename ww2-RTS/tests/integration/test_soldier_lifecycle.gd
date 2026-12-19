extends "res://tests/framework/integration_case.gd"
## Integrationstests für Soldier: Tod, Verwundung, Bewegung, Deckung, Haltung bei Niederhaltung.


func test_death_side_effects() -> void:
	var squad := sandbox.spawn_squad("T", Faction.Id.GERMAN, Vector3(0, 0, 50), Vector3.FORWARD, 8, true)
	var s: Soldier = squad.alive_soldiers()[3]
	var cover := sandbox.add_cover(s.global_position, Vector3.FORWARD)
	put_in_cover(s, cover)
	s.set_selected(true)
	s.set_stance_override(Stance.Id.STAND)
	s.add_suppression(0.5)
	var died_local := watch(s.died)
	var died_global := watch(GameEvents.soldier_died)
	var roster := watch(squad.roster_changed)
	kill(s)
	assert_false(s.is_alive(), "tot")
	assert_true(s.get_state() is SoldierDeadState, "Zustand Gefallen")
	assert_eq(s.collision_layer, 0, "nicht mehr anklickbar/treffbar")
	assert_false(s.is_in_group(&"soldiers"), "aus Gruppe soldiers")
	assert_false(s._ring.visible, "Auswahlring aus")
	assert_true(cover.is_free(), "Deckung freigegeben")
	assert_null(s.get_current_cover(), "keine aktuelle Deckung")
	assert_false(s.get_posture().has_override(), "Haltungsbefehl zurückgesetzt")
	assert_eq(s.get_suppression(), 0.0, "Niederhaltung zurückgesetzt")
	assert_null(s.get_combat().get_target(), "kein Ziel")
	assert_eq(died_local["count"], 1, "died einmal")
	assert_eq(died_global["count"], 1, "GameEvents.soldier_died einmal")
	assert_eq(died_global["args"][0][0], s, "Argument Soldat")
	assert_true(roster["count"] >= 1, "roster_changed")
	assert_eq(squad.get_alive_strength(), 7, "7 leben")
	assert_eq(squad.get_total_strength(), 8, "Gesamtstärke bleibt 8")
	assert_not_has(squad.alive_soldiers(), s, "nicht in alive_soldiers")


func test_hits_and_suppression_on_dead_are_ignored() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 0))
	kill(s)
	var died := watch(GameEvents.soldier_died)
	var hit := watch(GameEvents.soldier_hit)
	var supp := watch(GameEvents.soldier_suppressed)
	s.receive_hit(Vector3.FORWARD)
	s.add_suppression(1.0)
	assert_eq(died["count"] + hit["count"] + supp["count"], 0, "keine Ereignisse für Tote")


func test_wound_effects() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 0))
	var squad := s.get_squad()
	var roster := watch(squad.roster_changed)
	var hit := watch(GameEvents.soldier_hit)
	# Verwunden über den echten Weg: so lange treffen, bis verwundet (oder neu versuchen).
	var tries := 0
	while not s.is_wounded() and tries < 50:
		s = lone_soldier(Faction.Id.GERMAN, Vector3(tries, 0, 0))
		roster = watch(s.get_squad().roster_changed)
		hit = watch(GameEvents.soldier_hit)
		s.receive_hit(Vector3.FORWARD)
		tries += 1
	assert_true(s.is_wounded(), "irgendwann verwundet (30 %)")
	assert_eq(hit["count"], 1, "soldier_hit gemeldet")
	assert_true(roster["count"] >= 1, "roster_changed bei Verwundung (Trupp-Leiste)")
	assert_eq(s.get_speed_factor(), Soldier.WOUNDED_SPEED_FACTOR, "langsamer")


func test_wounded_soldier_moves_slower() -> void:
	var a := lone_soldier(Faction.Id.GERMAN, Vector3(-5, 0, 50))
	var b := lone_soldier(Faction.Id.GERMAN, Vector3(5, 0, 50))
	wound(b)
	a.move_to(Vector3(-5, 0, 0), Vector3.FORWARD)
	b.move_to(Vector3(5, 0, 0), Vector3.FORWARD)
	await wait_seconds(4.0)
	var da := 50.0 - a.global_position.z
	var db := 50.0 - b.global_position.z
	assert_almost(db / da, Soldier.WOUNDED_SPEED_FACTOR, 0.08, "Verhältnis der Wege (%.1f m / %.1f m)" % [db, da])


func test_corpse_ignores_direct_move_order() -> void:
	# Edge-Case: Soldier.move_to prüft nicht, ob der Soldat lebt. Squad filtert zwar,
	# aber jeder andere Aufrufer (künftige KI, Skripte) lässt Tote laufen.
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 0))
	kill(s)
	await wait_frames(10)
	var pos := s.global_position
	s.move_to(Vector3(0, 0, -30), Vector3.FORWARD)
	await wait_seconds(2.0)
	assert_true(s.get_state() is SoldierDeadState, "bleibt im Zustand Gefallen (ist: %s)" % s.get_state().get_state_name())
	assert_true(Vector2(s.global_position.x, s.global_position.z).distance_to(Vector2(pos.x, pos.z)) < 0.2, "Leiche bewegt sich nicht")


func test_death_while_moving_stops_cleanly() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 50))
	var cover := sandbox.add_cover(Vector3(0, 0, 0), Vector3.FORWARD)
	s.move_to(cover.global_position, Vector3.FORWARD, cover)
	await wait_seconds(1.0)
	assert_true(s.is_moving(), "unterwegs")
	kill(s)
	assert_true(cover.is_free(), "reservierte Deckung sofort frei")
	assert_false(s.get_motor().is_active(), "Motor gestoppt")
	await wait_frames(5)
	var pos := s.global_position
	await wait_seconds(20.0)  # länger als der Restweg
	assert_true(s.get_state() is SoldierDeadState, "kein Zustandswechsel mehr (z. B. Ankunft)")
	assert_true(Vector2(s.global_position.x, s.global_position.z).distance_to(Vector2(pos.x, pos.z)) < 0.2, "liegt still")
	assert_true(cover.is_free(), "Deckung bleibt frei")


func test_death_in_frame_of_arrival_handler_after() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 3))
	var cover := sandbox.add_cover(Vector3(0, 0, 0), Vector3.FORWARD)
	s.move_to(cover.global_position, Vector3.FORWARD, cover)
	s.get_motor().arrived.connect(func() -> void: kill(s), CONNECT_ONE_SHOT)
	await wait_seconds(5.0)
	assert_true(s.get_state() is SoldierDeadState, "tot statt in Deckung")
	assert_true(cover.is_free(), "Deckung frei")


func test_death_in_frame_of_arrival_handler_before() -> void:
	# Edge-Case: Ein anderer Beobachter von „arrived“ tötet den Soldaten, BEVOR der
	# Bewegungszustand reagiert. MovingState.exit() trennt _on_arrived – Godot ruft aber
	# bereits laufende Signalempfänger evtl. trotzdem auf → Leiche würde „in Deckung“ gehen.
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 3))
	var cover := sandbox.add_cover(Vector3(0, 0, 0), Vector3.FORWARD)
	s.get_motor().arrived.connect(func() -> void: kill(s), CONNECT_ONE_SHOT)
	s.move_to(cover.global_position, Vector3.FORWARD, cover)
	await wait_seconds(5.0)
	assert_true(s.get_state() is SoldierDeadState, "tot (ist: %s)" % s.get_state().get_state_name())
	assert_true(cover.is_free(), "Deckung frei")


func test_death_same_physics_frame_as_arrival() -> void:
	# Realistischer Fall: Treffer im selben Physikbild, in dem der Soldat ankommt.
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 4))
	var cover := sandbox.add_cover(Vector3(0, 0, 0), Vector3.FORWARD)
	s.move_to(cover.global_position, Vector3.FORWARD, cover)
	var ok := await wait_until(func() -> bool: return not s.is_moving(), 10.0)
	assert_true(ok, "angekommen")
	kill(s)
	await wait_frames(3)
	assert_true(s.get_state() is SoldierDeadState, "tot")
	assert_true(cover.is_free(), "Deckung frei")


func test_arrival_occupies_reserved_cover() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 6))
	var cover := sandbox.add_cover(Vector3(0, 0, 0), Vector3.FORWARD, 0.6, CoverPoint.CoverType.LOW)
	s.move_to(cover.global_position, Vector3.FORWARD, cover)
	assert_true(cover.is_held_by(s), "reserviert beim Losgehen")
	var ok := await wait_until(func() -> bool: return s.get_state() is SoldierInCoverState, 10.0)
	assert_true(ok, "in Deckung angekommen")
	assert_eq(s.get_current_cover(), cover, "besetzt")
	await wait_frames(3)
	assert_eq(s.get_stance(), Stance.Id.CROUCH, "niedrige Deckung → hocken")
	assert_true(s.global_position.distance_to(cover.global_position) < 0.5, "steht am Deckungspunkt")


func test_blocked_soldier_does_not_claim_far_cover() -> void:
	# Edge-Case: Bleibt ein Soldat hängen (STUCK_TIMEOUT 1 s), meldet der Motor „angekommen“.
	# Der Soldat besetzt dann die reservierte Deckung, obwohl er weit weg steht → er bekommt
	# deren Schutz (bis 80 %) und blockiert den Punkt für andere.
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 20))
	var cover := sandbox.add_cover(Vector3(0, 0, 0), Vector3.FORWARD, 0.8)
	sandbox.add_wall(Vector3(0, 0, 10), Vector3(30, 3, 1))  # Navigationsnetz kennt die Wand nicht
	await wait_frames(2)
	s.move_to(cover.global_position, Vector3.FORWARD, cover)
	await wait_seconds(15.0)
	var distance := s.global_position.distance_to(cover.global_position)
	assert_true(distance > 5.0, "Vorbedingung: Soldat steckt hinter der Wand (%.1f m)" % distance)
	assert_false(s.get_current_cover() == cover, "weit entfernt (%.1f m) zählt nicht als „in Deckung“" % distance)
	assert_false(s.get_state() is SoldierInCoverState, "Zustand nicht „In Deckung“")


func test_suppression_lowers_stance() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 0))
	await wait_frames(3)
	assert_eq(s.get_stance(), Stance.Id.STAND, "bereit: stehen")
	s.add_suppression(0.5)
	await wait_frames(2)
	assert_eq(s.get_stance(), Stance.Id.CROUCH, "niedergehalten: hocken")
	var cover := sandbox.add_cover(Vector3(5, 0, 0), Vector3.FORWARD)
	put_in_cover(s, cover)
	s.add_suppression(0.5)
	await wait_frames(2)
	assert_eq(s.get_stance(), Stance.Id.PRONE, "in Deckung niedergehalten: liegen")
	await wait_seconds(4.0)
	assert_eq(s.get_stance(), Stance.Id.CROUCH, "nach Abklingen wieder hocken")


func test_suppression_vs_ordered_stance() -> void:
	# Spezifikation unklar: ARCHITEKTUR.md sagt „Niedergehaltene gehen eine Haltung tiefer“.
	# Ein Haltungsbefehl (V = stehen) hat aber Vorrang – ein niedergehaltener Soldat bleibt stehen.
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 0))
	s.set_stance_override(Stance.Id.STAND)
	s.add_suppression(0.95)
	await wait_frames(2)
	assert_ne(s.get_stance(), Stance.Id.STAND, "auch mit Befehl „stehen“ geht ein Niedergehaltener tiefer")


func test_soldier_stands_on_ground_and_stays_finite() -> void:
	var squad := sandbox.spawn_squad("Boden", Faction.Id.SOVIET, Vector3(0, 0, 0), Vector3.BACK, 12)
	await wait_seconds(2.0)
	for s in squad.alive_soldiers():
		assert_finite(s.global_position, "Position")
		assert_between(s.global_position.y, -0.2, 0.3, "steht auf dem Boden")
	kill(squad.alive_soldiers()[0])
	await wait_seconds(2.0)
	for s in squad._soldiers:
		assert_true(s.global_position.y > -0.5, "auch Gefallene fallen nicht durch den Boden")


func test_turns_towards_ordered_facing() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 10))
	s.move_to(Vector3(0, 0, 8), Vector3(1, 0, 0))
	await wait_seconds(3.0)
	var forward := -s.global_basis.z
	assert_true(forward.dot(Vector3(1, 0, 0)) > 0.95, "schaut nach Ankunft in befohlene Richtung (%s)" % forward)


func test_muzzle_position_plausible() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 0))
	await wait_frames(3)
	var m := s.get_muzzle_position()
	assert_finite(m, "endlich")
	assert_true(m.distance_to(s.global_position) < 2.5, "Mündung am Körper (%.2f m)" % m.distance_to(s.global_position))
	assert_between(m.y - s.global_position.y, 0.1, 1.9, "Mündungshöhe")
