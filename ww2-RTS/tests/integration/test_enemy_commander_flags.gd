extends "res://tests/framework/integration_case.gd"
## Gegner-KI mit mehreren Flaggen und Verstärkung (seit 21.12.2026):
## Zielverteilung des [EnemyCommander] auf die Flaggen A, B, C, Halten und
## Weiterziehen, Bahnen je Flagge, Käufe nach [constant EnemyCommander.PURCHASE_PLAN]
## und Übernahme eintreffender Trupps.
## Spezifikation: Klassenbeschreibung von EnemyCommander, README.md
## ("verteilt ihre Trupps auf die Flaggen … kauft selbst Verstärkung").

const AI_FACTION: Faction.Id = Faction.Id.SOVIET

var _commander: EnemyCommander
var _flags: Array[CapturePoint] = []
var _manager: ReinforcementManager


func before_each() -> void:
	await super.before_each()
	_commander = EnemyCommander.new()
	_commander.start_delay = 0.0
	_commander.set_physics_process(false)  # Entscheidungen ruft der Test selbst auf
	sandbox.add_child(_commander)
	_flags.clear()
	for x in [-100.0, 0.0, 100.0]:
		var flag := CapturePoint.new()
		flag.display_name = "Flagge %s" % String.chr(66 + int(x / 100.0))
		sandbox.add_child(flag)
		flag.global_position = Vector3(x, 0, 0)
		flag.set_physics_process(false)
		_flags.append(flag)
	_commander.set_objectives(_flags)
	_commander.set_default_rally(Vector3(0, 0, -150))


func after_each() -> void:
	if is_instance_valid(_manager):
		_manager.free()
	_manager = null
	await super.after_each()


func _ai_squad(position: Vector3, size: int = 8) -> SquadAI:
	var squad := sandbox.spawn_squad("KI%d" % randi(), AI_FACTION, position, Vector3.BACK, size)
	return _commander.add_squad(squad, Vector3(position.x, 0, -150))


## Die KI-Partei hält [param flag] sicher.
func _secure(flag: CapturePoint) -> void:
	flag.set_present(0, 1)
	flag.advance(flag.capture_time * 2.0)
	flag.set_present(0, 0)


func _manager_with_spawn() -> ReinforcementManager:
	_manager = ReinforcementManager.new()
	_manager.setup(sandbox, Faction.Id.GERMAN)
	_manager.set_spawn_points(AI_FACTION, [[Vector3(0, 0, -160), Vector3.BACK]])
	_manager.set_spawn_points(Faction.Id.GERMAN, [[Vector3(0, 0, 160), Vector3.FORWARD]])
	_manager.set_physics_process(false)
	sandbox.add_child(_manager)
	_commander.set_reinforcements(_manager, AI_FACTION)
	return _manager


# --- Zielverteilung ------------------------------------------------------------------------------

func test_each_squad_attacks_its_nearest_open_flag() -> void:
	var west := _ai_squad(Vector3(-100, 0, -100))
	var east := _ai_squad(Vector3(100, 0, -100))
	await _commander.start()
	assert_eq(west.get_objective(), _flags[0], "West greift die westliche Flagge an")
	assert_eq(east.get_objective(), _flags[2], "Ost greift die östliche Flagge an")
	assert_eq(_commander.get_objectives(), _flags, "alle drei Flaggen sind Ziele")
	assert_eq(_commander.get_objective(), _flags[0], "get_objective liefert die erste (ältere Aufrufer)")


func test_secure_flag_keeps_one_holder_and_sends_the_rest_on() -> void:
	var a := _ai_squad(Vector3(-100, 0, -10))
	var b := _ai_squad(Vector3(-95, 0, -10))
	await _commander.start()
	a.set_objective(_flags[0])
	b.set_objective(_flags[0])
	_secure(_flags[0])
	_commander._reassign()
	var objectives := [a.get_objective(), b.get_objective()]
	assert_has(objectives, _flags[0], "einer hält die eingenommene Flagge")
	assert_has(objectives, _flags[1], "der andere zieht zur nächsten offenen Flagge")


func test_lone_holder_moves_on_when_nobody_attacks() -> void:
	var a := _ai_squad(Vector3(-100, 0, -10))
	await _commander.start()
	a.set_objective(_flags[0])
	_secure(_flags[0])
	_commander._reassign()
	assert_eq(a.get_objective(), _flags[1], "kein anderer Trupp greift an: der Halter zieht weiter")


func test_holder_stays_while_another_squad_attacks() -> void:
	var holder := _ai_squad(Vector3(-100, 0, -10))
	var attacker := _ai_squad(Vector3(100, 0, -100))
	await _commander.start()
	holder.set_objective(_flags[0])
	attacker.set_objective(_flags[2])
	_secure(_flags[0])
	_commander._reassign()
	assert_eq(holder.get_objective(), _flags[0], "Halter bleibt, solange einer angreift")
	assert_eq(attacker.get_objective(), _flags[2], "Angreifer behält sein Ziel")


func test_contested_own_flag_is_a_target_again() -> void:
	var a := _ai_squad(Vector3(-100, 0, -10))
	await _commander.start()
	_secure(_flags[0])
	_flags[0].set_present(1, 1)
	_flags[0].advance(0.25)
	assert_true(_flags[0].is_contested(), "Vorbedingung: umkämpft")
	assert_has(_commander._targets(), _flags[0], "umkämpfte eigene Flagge muss verteidigt werden")
	a.set_objective(_flags[0])
	_commander._reassign()
	assert_eq(a.get_objective(), _flags[0], "bleibt an der umkämpften Flagge")


func test_all_flags_held_spreads_one_defender_per_flag() -> void:
	var ais: Array[SquadAI] = []
	for i in 3:
		ais.append(_ai_squad(Vector3(-100 + 5 * i, 0, -10)))
	await _commander.start()
	for ai in ais:
		ai.set_objective(_flags[0])
	for flag in _flags:
		_secure(flag)
	_commander._reassign()
	var count: Dictionary = {}
	for ai in ais:
		count[ai.get_objective()] = int(count.get(ai.get_objective(), 0)) + 1
	for flag in _flags:
		assert_eq(count.get(flag, 0), 1, "%s hat genau einen Halter" % flag.display_name)


func test_all_flags_held_new_squad_goes_to_the_front() -> void:
	for flag in _flags:
		_secure(flag)
	var ai := _ai_squad(Vector3(0, 0, -140))
	_commander._assign_new(ai)
	var farthest := _flags[0]
	for flag in _flags:
		if flag.global_position.distance_to(Vector3(0, 0, -150)) > farthest.global_position.distance_to(Vector3(0, 0, -150)):
			farthest = flag
	assert_eq(ai.get_objective(), farthest, "Flagge am weitesten vom eigenen Sammelpunkt (Front)")


func test_squad_added_while_running_gets_a_flag_at_once() -> void:
	_ai_squad(Vector3(-100, 0, -100))
	await _commander.start()
	var late := _ai_squad(Vector3(100, 0, -100))
	assert_eq(late.get_objective(), _flags[2], "nachgekaufter Trupp bekommt sofort die nächste Flagge")


func test_lanes_are_split_per_flag() -> void:
	var w1 := _ai_squad(Vector3(-110, 0, -100))
	var w2 := _ai_squad(Vector3(-90, 0, -100))
	var east := _ai_squad(Vector3(100, 0, -100))
	await _commander.start()
	assert_eq(w1.get_objective(), _flags[0], "Vorbedingung")
	assert_eq(w2.get_objective(), _flags[0], "Vorbedingung")
	assert_true(w1.get_goal().distance_to(w2.get_goal()) > 1.0, "zwei Trupps an einer Flagge: eigene Bahnen")
	assert_eq(east.get_goal(), _flags[2].global_position, "allein an seiner Flagge: Bahn in der Mitte")


func test_bounding_is_coordinated_only_within_one_flag() -> void:
	var w := _ai_squad(Vector3(-100, 0, -100))
	var e := _ai_squad(Vector3(100, 0, -100))
	await _commander.start()
	assert_eq(_commander._group_of(_flags[0]), [w] as Array[SquadAI], "Gruppe West")
	assert_eq(_commander._group_of(_flags[2]), [e] as Array[SquadAI], "Gruppe Ost")
	assert_true(_commander.may_bound(w) and _commander.may_bound(e), "ohne Feindberührung dürfen beide springen")


# --- Verstärkung ----------------------------------------------------------------------------------

func test_buys_by_plan_and_saves_for_the_next_entry() -> void:
	var m := _manager_with_spawn()
	assert_eq(EnemyCommander.PURCHASE_PLAN[0], &"rifle", "Plan beginnt mit Schützen")
	assert_eq(EnemyCommander.PURCHASE_PLAN[1], &"assault", "dann Sturm")
	_commander._purchase()
	assert_eq(m.pending_count(AI_FACTION), 0, "ohne Punkte kein Kauf")
	m.add_points(AI_FACTION, 100.0)
	_commander._purchase()
	assert_eq(m.pending_count(AI_FACTION), 1, "Schützentrupp gekauft")
	assert_eq(m.get_queue(AI_FACTION)[0]["type"].id, &"rifle", "nach Plan")
	m.add_points(AI_FACTION, 100.0)
	_commander._purchase()
	assert_eq(m.pending_count(AI_FACTION), 1, "100 Punkte reichen nicht für den Sturmtrupp: sparen, nichts anderes kaufen")
	m.add_points(AI_FACTION, 20.0)
	_commander._purchase()
	assert_eq(m.pending_count(AI_FACTION), 2, "dann der Sturmtrupp")
	assert_eq(m.get_queue(AI_FACTION)[1]["type"].id, &"assault", "nach Plan")
	assert_eq(m.pending_count(Faction.Id.GERMAN), 0, "kauft nie für den Spieler")


func test_no_purchase_at_the_squad_limit() -> void:
	var m := _manager_with_spawn()
	m.max_squads = 1
	_ai_squad(Vector3(0, 0, -100))
	m.add_points(AI_FACTION, 1000.0)
	_commander._purchase()
	assert_eq(m.pending_count(AI_FACTION), 0, "Höchstzahl erreicht")
	assert_eq(m.get_points(AI_FACTION), 1000.0, "keine Punkte ausgegeben")


func test_purchases_run_on_their_interval_once_started() -> void:
	var m := _manager_with_spawn()
	m.add_points(AI_FACTION, 1000.0)
	_commander.set_physics_process(true)
	await _commander.start()
	await wait_seconds(EnemyCommander.PURCHASE_INTERVAL * 2.0 + 0.5)
	assert_between(m.pending_count(AI_FACTION), 2, 3, "etwa ein Kauf je %.0f s (%d)" % [EnemyCommander.PURCHASE_INTERVAL, m.pending_count(AI_FACTION)])


func test_takes_over_arriving_squads_of_its_own_side_only() -> void:
	var m := _manager_with_spawn()
	await _commander.start()
	var own := m.spawn_now(AI_FACTION, &"mg", Vector3(-30, 0, -140), Vector3.BACK)
	var player := m.spawn_now(Faction.Id.GERMAN, &"rifle", Vector3(0, 0, 140), Vector3.FORWARD)
	var ais := _commander.get_squad_ais()
	assert_eq(ais.size(), 1, "nur der eigene Trupp")
	if ais.size() == 1:
		assert_eq(ais[0].get_squad(), own, "übernommen")
		assert_eq(ais[0].get_rally(), Vector3(0, 0, -150), "Sammelpunkt der KI")
		assert_ne(ais[0].get_objective(), null, "bekommt sofort eine Flagge")
	m.squad_arrived.emit(own)
	assert_eq(_commander.get_squad_ais().size(), 1, "nicht doppelt übernommen")
	assert_false(player.is_player_controlled() == false, "Spieler-Trupp bleibt beim Spieler")


func test_without_reinforcements_nothing_is_bought() -> void:
	_commander._purchase()  # kein Verstärkungssystem: kein Fehler
	assert_null(_commander._reinforcements, "nichts verbunden")


# --- Nachzügler (seit 21.12.2026) --------------------------------------------------------------

func test_bound_ends_when_only_stragglers_still_walk() -> void:
	var ai := _ai_squad(Vector3(0, 0, -100))
	await wait_frames(3)
	var state := SquadAIAdvanceState.new()
	assert_false(state._stragglers_only(ai), "ohne Sprung nie")
	state._bounding = true
	state._bound_time = SquadAIAdvanceState.STRAGGLER_WAIT - 1.0
	assert_true(ai.is_mostly_settled(), "Vorbedingung: alle stehen")
	assert_false(state._stragglers_only(ai), "vor %.0f s wird gewartet" % SquadAIAdvanceState.STRAGGLER_WAIT)
	state._bound_time = SquadAIAdvanceState.STRAGGLER_WAIT
	assert_true(state._stragglers_only(ai), "danach zählen Nachzügler nicht mehr")
	ai.get_squad().execute_move(Vector3(0, 0, -20), Vector3.BACK, false)
	await wait_frames(3)
	assert_false(ai.is_mostly_settled(), "Vorbedingung: der Trupp läuft")
	assert_false(state._stragglers_only(ai), "der ganze Trupp läuft noch: weiter warten")
	state._bound_time = SquadAIAdvanceState.BOUND_TIMEOUT
	assert_true(state._stragglers_only(ai), "nach %.0f s endet jeder Sprung" % SquadAIAdvanceState.BOUND_TIMEOUT)


func test_mostly_settled_allows_a_quarter_still_moving() -> void:
	var ai := _ai_squad(Vector3(0, 0, -100), 8)
	await wait_frames(3)
	var members := ai.get_squad().attached_soldiers()
	members[0].move_to(Vector3(5, 0, -60), Vector3.BACK)
	members[1].move_to(Vector3(-5, 0, -60), Vector3.BACK)
	await wait_frames(3)
	assert_true(ai.is_mostly_settled(), "2 von 8 laufen (25 %): gilt als angekommen")
	members[2].move_to(Vector3(0, 0, -60), Vector3.BACK)
	await wait_frames(3)
	assert_false(ai.is_mostly_settled(), "3 von 8 laufen: noch unterwegs")
