extends "res://tests/framework/integration_case.gd"
## Runde 6: Gegner-KI ohne Karte.
## [SquadAI] (Zustände Vorrücken, Einnehmen, Halten, Rückzug; Verlustschwellen),
## [EnemyCommander] (Feuer und Bewegung, Angriffsbahnen) und
## [CoverBoundSelector] (Sprünge von Deckung zu Deckung).
## Spezifikation: Klassenbeschreibungen in scripts/ai.
## Die Entscheidungen werden mit [method SquadAI.update] von Hand getaktet;
## der Kommandeur läuft dabei nicht selbst.

var _commander: EnemyCommander
var _flag: CapturePoint


func before_each() -> void:
	await super.before_each()
	_commander = EnemyCommander.new()
	_commander.start_delay = 1000.0  # nie von selbst starten
	sandbox.add_child(_commander)
	_flag = CapturePoint.new()
	sandbox.add_child(_flag)
	_flag.global_position = Vector3(0, 0, 60)
	_flag.set_physics_process(false)
	_commander.set_objective(_flag)


## Sowjetischer KI-Trupp bei [param position] (Feind im Süden, +Z).
func _ai_squad(position: Vector3, size: int = 8, rally: Vector3 = Vector3(0, 0, -150)) -> SquadAI:
	var squad := sandbox.spawn_squad("KI%d" % randi(), Faction.Id.SOVIET, position, Vector3.BACK, size)
	return _commander.add_squad(squad, rally)


## Eine Entscheidung erzwingen (Takt 1 s).
func _decide(ai: SquadAI) -> void:
	ai.update(SquadAI.DECISION_INTERVAL + 0.01)


func _kill_n(ai: SquadAI, n: int) -> void:
	var members := ai.get_squad().alive_soldiers()
	for i in n:
		kill(members[i])


func _state(ai: SquadAI) -> String:
	return ai.get_state().get_state_name()


# --- Zustände -------------------------------------------------------------------------

func test_new_ai_starts_advancing() -> void:
	var ai := _ai_squad(Vector3(0, 0, -100))
	assert_true(ai.get_state() is SquadAIAdvanceState, "Startzustand Vorrücken")
	assert_eq(_state(ai), "Vorrücken", "Anzeigename")
	assert_eq(ai.get_rally(), Vector3(0, 0, -150), "Sammelpunkt übernommen")
	assert_eq(_commander.get_squad_ais(), [ai] as Array[SquadAI], "beim Kommandeur angemeldet")


func test_retreat_thresholds_squad_of_8() -> void:
	var ai := _ai_squad(Vector3(0, 0, -100), 8)
	_kill_n(ai, 4)
	assert_false(ai.should_retreat(), "4 von 8 übrig: noch kein Rückzug")
	assert_true(ai.can_attack(), "4 Soldaten greifen noch an")
	_kill_n(ai, 1)
	assert_true(ai.should_retreat(), "3 übrig: Rückzug")
	assert_false(ai.can_attack(), "3 Soldaten greifen nicht mehr an")


func test_retreat_thresholds_squad_of_12() -> void:
	var ai := _ai_squad(Vector3(0, 0, -100), 12)
	_kill_n(ai, 6)
	assert_false(ai.should_retreat(), "Hälfte übrig: noch kein Rückzug")
	_kill_n(ai, 1)
	assert_true(ai.should_retreat(), "mehr als die Hälfte gefallen: Rückzug")
	assert_true(ai.can_attack(), "5 Soldaten könnten noch angreifen")


func test_regroup_resets_the_loss_reference() -> void:
	var ai := _ai_squad(Vector3(0, 0, -100), 12)
	_kill_n(ai, 7)
	assert_true(ai.should_retreat(), "Vorbedingung: Rückzug")
	ai.regroup()
	assert_false(ai.should_retreat(), "nach dem Sammeln zählen nur neue Verluste")


func test_heavy_losses_trigger_retreat_to_rally() -> void:
	var rally := Vector3(0, 0, -150)
	var ai := _ai_squad(Vector3(0, 0, -60), 8, rally)
	_kill_n(ai, 5)
	_decide(ai)
	assert_true(ai.get_state() is SquadAIRetreatState, "Zustand Rückzug, war: %s" % _state(ai))
	await wait_frames(5)
	var squad := ai.get_squad()
	for s in squad.alive_soldiers():
		assert_true(s.is_running(), "Rückzug wird gerannt")
	var before := squad.get_center().distance_to(rally)
	await wait_seconds(3.0)
	assert_true(squad.get_center().distance_to(rally) < before - 5.0, "Trupp läuft zum Sammelpunkt")


func test_near_flag_switches_to_capture_and_marches_in() -> void:
	var ai := _ai_squad(_flag.global_position + Vector3(0, 0, -(_flag.radius + 20.0)))
	_decide(ai)
	assert_true(ai.get_state() is SquadAICaptureState, "35 m vor der Flagge: einnehmen, war: %s" % _state(ai))
	await wait_frames(5)
	assert_true(ai.is_moving(), "Trupp marschiert in die Flagge")
	var reached := await wait_until(func() -> bool:
		return _flag.contains(ai.get_squad().get_center()) and not ai.is_moving(), 60.0)
	assert_true(reached, "Trupp steht im Radius")


func test_far_from_flag_keeps_advancing_and_bounds() -> void:
	var ai := _ai_squad(Vector3(0, 0, -100))
	_decide(ai)
	assert_true(ai.get_state() is SquadAIAdvanceState, "weit weg: weiter vorrücken")
	assert_true(ai.get_state().is_bounding(ai), "erster Sprung sofort")
	await wait_frames(5)
	assert_true(ai.is_moving(), "Trupp bewegt sich")
	var before := ai.get_squad().get_center().distance_to(_flag.global_position)
	await wait_seconds(5.0)
	assert_true(ai.get_squad().get_center().distance_to(_flag.global_position) < before - 3.0, "nähert sich der Flagge")


func test_capture_turns_into_hold_and_back_when_contested() -> void:
	var ai := _ai_squad(_flag.global_position + Vector3(0, 0, -5))
	ai.change_state(SquadAICaptureState.new())
	_decide(ai)
	assert_true(ai.get_state() is SquadAICaptureState, "Flagge noch neutral: weiter einnehmen")
	_flag.set_present(0, 1)
	_flag.advance(_flag.capture_time)
	assert_eq(_flag.get_owner_faction(), Faction.Id.SOVIET, "Vorbedingung: sowjetisch")
	_decide(ai)
	assert_true(ai.get_state() is SquadAIHoldState, "eigene Flagge: halten, war: %s" % _state(ai))
	_flag.set_present(1, 1)
	_flag.advance(0.25)
	_decide(ai)
	assert_true(ai.get_state() is SquadAICaptureState, "umkämpft: wieder einnehmen, war: %s" % _state(ai))


func test_hold_retreats_after_heavy_losses() -> void:
	var ai := _ai_squad(_flag.global_position)
	ai.change_state(SquadAIHoldState.new())
	_kill_n(ai, 5)
	_decide(ai)
	assert_true(ai.get_state() is SquadAIRetreatState, "Halten mit 3 Mann: Rückzug, war: %s" % _state(ai))


func test_retreat_regroups_for_40_seconds_then_advances() -> void:
	var here := Vector3(0, 0, -100)
	var ai := _ai_squad(here, 8, here)
	ai.change_state(SquadAIRetreatState.new())
	assert_true(await wait_until(func() -> bool: return not ai.is_moving(), 20.0), "am Sammelpunkt angekommen")
	_decide(ai)  # Ankunft feststellen
	var regroup := int(SquadAIRetreatState.REGROUP_TIME / SquadAI.DECISION_INTERVAL)
	for i in regroup - 1:
		ai.update(SquadAI.DECISION_INTERVAL)
	assert_true(ai.get_state() is SquadAIRetreatState, "39 s gesammelt: noch Rückzug")
	ai.update(SquadAI.DECISION_INTERVAL)
	assert_true(ai.get_state() is SquadAIAdvanceState, "nach 40 s: wieder vorrücken, war: %s" % _state(ai))


func test_too_weak_squad_stays_at_rally() -> void:
	var here := Vector3(0, 0, -100)
	var ai := _ai_squad(here, 8, here)
	_kill_n(ai, 5)
	ai.change_state(SquadAIRetreatState.new())
	await wait_until(func() -> bool: return not ai.is_moving(), 20.0)
	for i in 80:
		ai.update(SquadAI.DECISION_INTERVAL)
	assert_true(ai.get_state() is SquadAIRetreatState, "3 Mann greifen nicht wieder an")


func test_dead_squad_makes_no_decisions() -> void:
	var ai := _ai_squad(Vector3(0, 0, -100))
	var state := ai.get_state()
	_kill_n(ai, 8)
	_decide(ai)
	assert_eq(ai.get_state(), state, "aufgeriebener Trupp entscheidet nichts mehr")


# --- Kommandeur ------------------------------------------------------------------------

func test_without_contact_all_squads_may_bound() -> void:
	var a := _ai_squad(Vector3(-20, 0, -100))
	var b := _ai_squad(Vector3(20, 0, -100))
	_decide(a)
	assert_true(a.get_state().is_bounding(a), "Vorbedingung: A springt")
	assert_true(_commander.may_bound(b), "ohne Feindberührung springen alle zugleich")


func test_in_contact_only_one_squad_bounds() -> void:
	var a := _ai_squad(Vector3(-20, 0, -100))
	var b := _ai_squad(Vector3(20, 0, -100))
	var enemy := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 150))
	a.get_squad().get_knowledge().report_seen(enemy, VisionService.now())
	assert_false(a.threats().is_empty(), "Vorbedingung: A kennt einen Gegner")
	_decide(a)
	assert_true(a.get_state().is_bounding(a), "A springt")
	assert_false(_commander.may_bound(b), "B gibt Feuerschutz, solange A springt")
	assert_true(_commander.may_bound(a), "A selbst darf")
	_decide(b)
	assert_false(b.get_state().is_bounding(b), "B springt nicht")


func test_dead_squad_does_not_block_bounding() -> void:
	var a := _ai_squad(Vector3(-20, 0, -100))
	var b := _ai_squad(Vector3(20, 0, -100))
	var enemy := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 150))
	b.get_squad().get_knowledge().report_seen(enemy, VisionService.now())
	_decide(a)
	assert_true(a.get_state().is_bounding(a), "Vorbedingung: A springt")
	_kill_n(a, 8)
	assert_true(_commander.may_bound(b), "aufgeriebener Trupp blockiert nicht")


func test_lanes_split_squads_around_the_flag() -> void:
	var west := _ai_squad(Vector3(-40, 0, -100), 8, Vector3(-40, 0, -120))
	var east := _ai_squad(Vector3(40, 0, -100), 8, Vector3(40, 0, -120))
	_commander.start()
	var gw := west.get_goal()
	var ge := east.get_goal()
	assert_true(_flag.contains(gw) and _flag.contains(ge), "beide Ziele im Eroberungsradius")
	assert_almost(gw.distance_to(ge), 2.0 * _flag.radius * 0.4, 0.01, "Bahnen auf 0,4 × Radius begrenzt")
	assert_true(gw.x < _flag.global_position.x and ge.x > _flag.global_position.x, "Bahnen kreuzen sich nicht: West links, Ost rechts")


func test_goal_without_lane_is_the_flag() -> void:
	var ai := _ai_squad(Vector3(0, 0, -100))
	assert_eq(ai.get_goal(), _flag.global_position, "ohne Bahnversatz: Flagge")


func test_without_objective_nothing_breaks() -> void:
	_commander.set_objective(null)
	var ai := _ai_squad(Vector3(0, 0, -100))
	_decide(ai)
	assert_eq(ai.get_goal(), ai.get_squad().get_center(), "ohne Flagge: eigener Standort")
	assert_true(ai.get_state() is SquadAIAdvanceState, "bleibt beim Vorrücken")


# --- Sprungwahl ----------------------------------------------------------------------------

func _selector() -> CoverBoundSelector:
	return CoverBoundSelector.new()


func _threat() -> Array[Vector3]:
	return [Vector3(0, 0, 150)] as Array[Vector3]


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func test_bound_is_goal_when_within_reach() -> void:
	var ai := _ai_squad(Vector3(0, 0, 0))
	await wait_frames(2)
	var squad := ai.get_squad()
	var none: Array[Vector3] = []
	assert_eq(_selector().next_bound(squad, Vector3(0, 0, 60), none), Vector3(0, 0, 60), "ruhig: bis 70 m direkt ans Ziel")
	assert_ne(_selector().next_bound(squad, Vector3(0, 0, 60), _threat()), Vector3(0, 0, 60), "mit Gegnern: höchstens 45 m")
	assert_eq(_selector().next_bound(squad, Vector3(0, 0, 40), _threat()), Vector3(0, 0, 40), "40 m: direkt ans Ziel")


func test_calm_far_approach_goes_straight_without_cover() -> void:
	var ai := _ai_squad(Vector3(0, 0, -150))
	await wait_frames(2)
	var squad := ai.get_squad()
	var none: Array[Vector3] = []
	var goal := Vector3(0, 0, 150)
	assert_false(_selector().wants_cover(squad, goal, none), "300 m ohne Gegner: Anmarsch ohne Deckung")
	assert_true(_selector().wants_cover(squad, goal, _threat()), "mit Gegnern: Deckung")
	var bound := _selector().next_bound(squad, goal, none)
	var leg := _flat_distance(bound, squad.get_center())
	assert_almost(leg, CoverBoundSelector.MAX_BOUND_CALM, 1.0, "Anmarsch-Abschnitt 70 m")
	assert_true(absf(bound.x) < 1.0, "auf gerader Linie")


func test_bound_picks_cover_between_12_and_45_m_with_progress() -> void:
	var ai := _ai_squad(Vector3(0, 0, -60))
	await wait_frames(2)
	var squad := ai.get_squad()
	var here := squad.get_center()
	var goal := Vector3(0, 0, 60)
	var too_close := sandbox.add_cover(here + Vector3(0, 0, 8), Vector3.BACK)
	var too_far := sandbox.add_cover(here + Vector3(0, 0, 50), Vector3.BACK)
	var sideways := sandbox.add_cover(here + Vector3(30, 0, 3), Vector3.BACK)
	var good := sandbox.add_cover(here + Vector3(2, 0, 30), Vector3.BACK)
	var bound := _selector().next_bound(squad, goal, _threat())
	assert_eq(bound, good.global_position, "gewählt: 30 m voraus")
	assert_true(is_instance_valid(too_close) and is_instance_valid(too_far) and is_instance_valid(sideways), "Deckungen da")
	var leg := _flat_distance(bound, here)
	assert_between(leg, CoverBoundSelector.MIN_BOUND, CoverBoundSelector.MAX_BOUND, "Sprunglänge %.1f m" % leg)
	var progress := _flat_distance(here, goal) - _flat_distance(bound, goal)
	assert_true(progress >= CoverBoundSelector.MIN_PROGRESS, "mindestens 8 m näher: %.1f" % progress)


func test_bound_avoids_cover_next_to_known_enemy() -> void:
	var ai := _ai_squad(Vector3(0, 0, -60))
	await wait_frames(2)
	var squad := ai.get_squad()
	var here := squad.get_center()
	var left := sandbox.add_cover(here + Vector3(-6, 0, 30), Vector3.BACK)
	var right := sandbox.add_cover(here + Vector3(6, 0, 30), Vector3.BACK)
	var threats: Array[Vector3] = [left.global_position + Vector3(-15, 0, 0)]
	var bound := _selector().next_bound(squad, Vector3(0, 0, 60), threats)
	assert_eq(bound, right.global_position, "nicht in die Deckung 15 m neben dem Gegner (die andere ist 27 m entfernt)")


func test_bound_without_cover_goes_30_m_in_the_open() -> void:
	var ai := _ai_squad(Vector3(0, 0, -60))
	await wait_frames(2)
	var squad := ai.get_squad()
	var here := squad.get_center()
	var bound := _selector().next_bound(squad, Vector3(here.x, 0, 60), _threat())
	assert_almost(_flat_distance(bound, here), CoverBoundSelector.OPEN_BOUND, 0.5, "30 m auf offenem Feld")
	assert_true(bound.z > here.z, "Richtung Ziel")


func test_occupied_cover_is_not_chosen() -> void:
	var ai := _ai_squad(Vector3(0, 0, -60))
	await wait_frames(2)
	var squad := ai.get_squad()
	var here := squad.get_center()
	var taken := sandbox.add_cover(here + Vector3(0, 0, 25), Vector3.BACK)
	var other := lone_soldier(Faction.Id.SOVIET, taken.global_position)
	put_in_cover(other, taken)
	assert_false(taken.is_free(), "Vorbedingung: besetzt")
	var bound := _selector().next_bound(squad, Vector3(here.x, 0, 60), _threat())
	assert_ne(bound, taken.global_position, "besetzte Deckung wird übersprungen")


func test_nearby_cover_prefers_close_cover_within_30_m() -> void:
	var ai := _ai_squad(Vector3(0, 0, -60))
	await wait_frames(2)
	var squad := ai.get_squad()
	var here := squad.get_center()
	assert_eq(_selector().nearby_cover(squad, _threat()), here, "ohne Deckung: eigener Standort")
	var far := sandbox.add_cover(here + Vector3(0, 0, 40), Vector3.BACK)
	var near := sandbox.add_cover(here + Vector3(-15, 0, 0), Vector3.BACK)
	assert_eq(_selector().nearby_cover(squad, _threat()), near.global_position, "nahe Deckung (15 m), nicht 40 m")
	assert_true(is_instance_valid(far), "ferne Deckung da")
