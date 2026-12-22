extends "res://tests/framework/integration_case.gd"
## Feldquartiere und Gegner-KI (22.12.2026, konzepte/field_hq.md, Abschnitt 6).
## Geprüft wird der [EnemyCommander]: Er schickt Trupps zurück, wenn das
## eigene Feldquartier bedrängt wird, greift das feindliche an, wenn er stark
## genug ist, und lenkt die Panzer mit. Dazu die Zustände der [SquadAI] an
## einem Feldquartier (Einnehmen, Halten).
## Die KI läuft nicht von selbst; die Neuverteilung wird von Hand ausgelöst.

const GERMAN := Faction.Id.GERMAN
const SOVIET := Faction.Id.SOVIET

var _commander: EnemyCommander
var _flags: Array[CapturePoint] = []
var _own_hq: FieldHQ
var _enemy_hq: FieldHQ


func before_each() -> void:
	await super.before_each()
	_commander = EnemyCommander.new()
	_commander.start_delay = 1000.0  # nie von selbst starten
	sandbox.add_child(_commander)
	_flags = [_flag(Vector3(-60, 0, 0)), _flag(Vector3(0, 0, 0)), _flag(Vector3(60, 0, 0))]
	_commander.set_objectives(_flags)
	_own_hq = _hq(SOVIET, Vector3(0, 0, -150))
	_enemy_hq = _hq(GERMAN, Vector3(0, 0, 150))
	_commander.set_own_headquarters(_own_hq)
	_commander.set_enemy_headquarters(_enemy_hq)
	_commander.set_default_rally(Vector3(0, 0, -150))


## Flagge bei [param position]; sie zählt nicht selbst (Stärke von Hand).
func _flag(position: Vector3) -> CapturePoint:
	var flag := CapturePoint.new()
	sandbox.add_child(flag)
	flag.global_position = position
	flag.set_physics_process(false)
	return flag


## Feldquartier von [param faction] bei [param position]; zählt nicht selbst.
func _hq(faction: Faction.Id, position: Vector3) -> FieldHQ:
	var hq := FieldHQ.new()
	hq.faction = faction
	sandbox.add_child(hq)
	hq.global_position = position
	hq.set_physics_process(false)
	return hq


## Gibt [param flag] der Partei [param faction].
func _give(flag: CapturePoint, faction: Faction.Id) -> void:
	flag.set_present(1 if faction == GERMAN else 0, 1 if faction == SOVIET else 0)
	flag.advance(flag.capture_time * 2.0)
	flag.set_present(0, 0)


## Sowjetischer KI-Trupp bei [param position] mit dem Ziel [param objective].
func _ai_squad(position: Vector3, objective: ObjectiveZone = null) -> SquadAI:
	var squad := sandbox.spawn_squad("KI%d" % randi(), SOVIET, position, Vector3.BACK, 6)
	var ai := _commander.add_squad(squad, Vector3(0, 0, -150))
	if objective:
		ai.set_objective(objective)
	return ai


## Die KI hält alle drei Flaggen mit je einem Trupp; liefert die Halter.
func _hold_all_flags() -> Array[SquadAI]:
	var holders: Array[SquadAI] = []
	for flag in _flags:
		_give(flag, SOVIET)
		holders.append(_ai_squad(flag.global_position, flag))
	return holders


## Das eigene Feldquartier wird von [param attackers] Deutschen bedrängt.
func _threaten_own_hq(attackers: int = 2) -> void:
	_own_hq.set_present(0, attackers)
	_own_hq.advance(5.0)


func _objectives_of(ais: Array[SquadAI]) -> Array:
	var result: Array = []
	for ai in ais:
		result.append(ai.get_objective())
	return result


# --- Anbindung ------------------------------------------------------------------------

func test_commander_knows_both_headquarters() -> void:
	assert_eq(_commander.get_own_headquarters(), _own_hq, "eigenes Feldquartier")
	assert_eq(_commander.get_enemy_headquarters(), _enemy_hq, "feindliches Feldquartier")


func test_freed_headquarters_reads_as_null() -> void:
	_enemy_hq.free()
	assert_null(_commander.get_enemy_headquarters(), "entferntes Feldquartier ist kein Ziel mehr")
	_commander._reassign()
	assert_eq(_commander._assault_size(0), 0, "kein Angriff ohne Ziel")


func test_squads_without_headquarters_keep_to_the_flags() -> void:
	var commander := EnemyCommander.new()
	commander.start_delay = 1000.0
	sandbox.add_child(commander)
	commander.set_objectives(_flags)
	var squad := sandbox.spawn_squad("Ohne", SOVIET, Vector3(0, 0, -100), Vector3.BACK, 6)
	var ai := commander.add_squad(squad, Vector3(0, 0, -150))
	commander._reassign()
	assert_true(ai.get_objective() is CapturePoint, "Karte ohne Feldquartier: Ziel bleibt eine Flagge")
	assert_false(commander._own_hq_threatened(), "nichts zu verteidigen")
	assert_eq(commander._assault_size(0), 0, "nichts anzugreifen")


# --- Verteidigung ---------------------------------------------------------------------

func test_threatened_headquarters_recalls_the_two_nearest_squads() -> void:
	var near_a := _ai_squad(Vector3(-10, 0, -90), _flags[1])
	var near_b := _ai_squad(Vector3(10, 0, -80), _flags[1])
	var far := _ai_squad(Vector3(0, 0, 40), _flags[1])
	_commander._reassign()
	assert_false(_objectives_of([near_a, near_b, far]).has(_own_hq), "ruhiges Feldquartier: niemand geht zurück")
	_threaten_own_hq()
	assert_true(_commander._own_hq_threatened(), "Vorbedingung: Feldquartier bedrängt")
	_commander._reassign()
	assert_eq(near_a.get_objective(), _own_hq, "nächster Trupp verteidigt")
	assert_eq(near_b.get_objective(), _own_hq, "zweitnächster Trupp verteidigt")
	assert_ne(far.get_objective(), _own_hq, "der dritte bleibt an den Flaggen")
	assert_eq(_commander._group_of(_own_hq).size(), EnemyCommander.HQ_DEFENDERS, "genau zwei Verteidiger")


func test_single_squad_defends_alone() -> void:
	var only := _ai_squad(Vector3(0, 0, -20), _flags[1])
	_threaten_own_hq()
	_commander._reassign()
	assert_eq(only.get_objective(), _own_hq, "der einzige Trupp geht zurück")


func test_free_squads_go_before_sole_flag_holders() -> void:
	_give(_flags[1], SOVIET)
	var holder := _ai_squad(Vector3(0, 0, -5), _flags[1])       # hält die Flagge allein, näher am Feldquartier
	var free_a := _ai_squad(Vector3(-60, 0, 20), _flags[0])     # greift an
	var free_b := _ai_squad(Vector3(-50, 0, 30), _flags[0])
	assert_true(_commander._is_sole_holder(holder), "Vorbedingung: einziger Halter")
	_threaten_own_hq()
	# Nur die Aufgaben am Feldquartier; die Flaggen verteilt _reassign danach neu.
	assert_true(_commander._assign_hq_duties(), "Ziele haben sich geändert")
	assert_eq(free_a.get_objective(), _own_hq, "freier Trupp verteidigt")
	assert_eq(free_b.get_objective(), _own_hq, "freier Trupp verteidigt")
	assert_eq(holder.get_objective(), _flags[1], "der Halter bleibt an seiner Flagge")
	assert_false(_commander._assign_hq_duties(), "zweiter Aufruf ändert nichts mehr")


func test_defenders_return_to_the_flags_when_the_headquarters_is_safe() -> void:
	var a := _ai_squad(Vector3(-10, 0, -90), _flags[1])
	var b := _ai_squad(Vector3(10, 0, -80), _flags[1])
	_threaten_own_hq()
	_commander._reassign()
	assert_eq(_commander._group_of(_own_hq).size(), 2, "Vorbedingung: zwei Verteidiger")
	_own_hq.set_present(2, 0)
	_own_hq.advance(60.0)
	assert_false(_own_hq.is_under_attack(), "Vorbedingung: Feldquartier wieder sicher")
	_commander._reassign()
	assert_true(a.get_objective() is CapturePoint, "A hat wieder eine Flagge")
	assert_true(b.get_objective() is CapturePoint, "B hat wieder eine Flagge")
	assert_true(_commander._group_of(_own_hq).is_empty(), "niemand bleibt am Feldquartier")


func test_wiped_out_defender_is_replaced() -> void:
	var a := _ai_squad(Vector3(-10, 0, -90), _flags[1])
	var b := _ai_squad(Vector3(10, 0, -80), _flags[1])
	var c := _ai_squad(Vector3(0, 0, 40), _flags[1])
	_threaten_own_hq()
	_commander._reassign()
	assert_ne(c.get_objective(), _own_hq, "Vorbedingung: C ist kein Verteidiger")
	for soldier in a.get_squad().alive_soldiers():
		kill(soldier)
	_commander._reassign()
	assert_eq(b.get_objective(), _own_hq, "B verteidigt weiter")
	assert_eq(c.get_objective(), _own_hq, "C rückt für den aufgeriebenen Trupp nach")


func test_attack_signal_triggers_reassignment_at_once() -> void:
	_ai_squad(Vector3(0, 0, -20), _flags[1])  # legt die Partei der KI fest
	_commander._reassign_left = 4.0
	GameEvents.hq_attacked.emit(GERMAN)
	assert_eq(_commander._reassign_left, 4.0, "fremdes Feldquartier: Takt bleibt")
	GameEvents.hq_attacked.emit(SOVIET)
	assert_eq(_commander._reassign_left, 0.0, "eigenes Feldquartier: sofort neu verteilen")


# --- Angriff --------------------------------------------------------------------------

func test_no_assault_without_the_majority_of_flags() -> void:
	_give(_flags[0], SOVIET)  # eine von drei
	for i in 6:
		_ai_squad(Vector3(-40 + i * 15, 0, -30), _flags[1])
	assert_eq(_commander._assault_size(0), 0, "eine von drei Flaggen: kein Angriff")
	_commander._reassign()
	assert_true(_commander._group_of(_enemy_hq).is_empty(), "niemand greift das Feldquartier an")


func test_no_assault_with_only_one_spare_squad() -> void:
	_hold_all_flags()
	_ai_squad(Vector3(0, 0, 20), _flags[1])
	assert_eq(_commander._assault_size(0), 0, "ein überzähliger Trupp beginnt keinen Angriff")
	_commander._reassign()
	assert_true(_commander._group_of(_enemy_hq).is_empty(), "niemand greift an")


func test_spare_squads_assault_the_enemy_headquarters() -> void:
	var holders := _hold_all_flags()
	var spare_a := _ai_squad(Vector3(-20, 0, 30), _flags[1])
	var spare_b := _ai_squad(Vector3(20, 0, 30), _flags[1])
	assert_eq(_commander._assault_size(0), 2, "zwei überzählige Trupps greifen an")
	_commander._reassign()
	assert_eq(spare_a.get_objective(), _enemy_hq, "überzähliger Trupp greift das Feldquartier an")
	assert_eq(spare_b.get_objective(), _enemy_hq, "überzähliger Trupp greift das Feldquartier an")
	for i in holders.size():
		assert_eq(holders[i].get_objective(), _flags[i], "Flagge %d behält ihren Halter" % i)
	assert_ne(spare_a.get_goal(), spare_b.get_goal(), "eigene Angriffsbahnen am Feldquartier")


func test_two_of_three_flags_are_enough_for_the_assault() -> void:
	_give(_flags[0], SOVIET)
	_give(_flags[1], SOVIET)
	_give(_flags[2], GERMAN)
	for i in 5:
		_ai_squad(Vector3(-40 + i * 20, 0, -10), _flags[i % 3])
	assert_eq(_commander._assault_size(0), 2, "Mehrheit der Flaggen und zwei Trupps über")


func test_running_assault_continues_with_one_spare_squad() -> void:
	_hold_all_flags()
	var spare_a := _ai_squad(Vector3(-20, 0, 30), _flags[1])
	var spare_b := _ai_squad(Vector3(20, 0, 30), _flags[1])
	_commander._reassign()
	for soldier in spare_a.get_squad().alive_soldiers():
		kill(soldier)
	assert_eq(_commander._assault_size(0), 1, "laufender Angriff geht mit einem Trupp weiter")
	_commander._reassign()
	assert_eq(spare_b.get_objective(), _enemy_hq, "der Rest greift weiter an")


func test_assault_is_called_off_when_the_flags_are_lost() -> void:
	_hold_all_flags()
	var spare_a := _ai_squad(Vector3(-20, 0, 30), _flags[1])
	var spare_b := _ai_squad(Vector3(20, 0, 30), _flags[1])
	_commander._reassign()
	assert_eq(_commander._group_of(_enemy_hq).size(), 2, "Vorbedingung: Angriff läuft")
	_give(_flags[0], GERMAN)
	_give(_flags[2], GERMAN)
	_commander._reassign()
	assert_true(_commander._group_of(_enemy_hq).is_empty(), "ohne Mehrheit der Flaggen: Angriff abgebrochen")
	assert_true(spare_a.get_objective() is CapturePoint and spare_b.get_objective() is CapturePoint,
		"die Angreifer holen die Flaggen zurück")


func test_defense_comes_before_the_assault() -> void:
	_hold_all_flags()
	var spare_a := _ai_squad(Vector3(-20, 0, 30), _flags[1])
	var spare_b := _ai_squad(Vector3(20, 0, 30), _flags[1])
	_commander._reassign()
	assert_eq(_commander._group_of(_enemy_hq).size(), 2, "Vorbedingung: Angriff läuft")
	_threaten_own_hq()
	_commander._reassign()
	assert_eq(_commander._group_of(_own_hq).size(), 2, "zwei Trupps verteidigen")
	assert_true(_commander._group_of(_enemy_hq).is_empty(), "für den Angriff bleibt niemand übrig")
	for flag in _flags:
		assert_eq(_commander._group_of(flag).size(), 1, "jede Flagge behält einen Halter")
	assert_true(is_instance_valid(spare_a.get_squad()) and is_instance_valid(spare_b.get_squad()), "Trupps leben")


func test_no_assault_on_a_fallen_headquarters() -> void:
	_hold_all_flags()
	_ai_squad(Vector3(-20, 0, 30), _flags[1])
	_ai_squad(Vector3(20, 0, 30), _flags[1])
	_enemy_hq.set_present(0, 4)
	_enemy_hq.advance(500.0)
	assert_true(_enemy_hq.is_captured(), "Vorbedingung: Feldquartier gefallen")
	assert_eq(_commander._assault_size(0), 0, "gefallenes Feldquartier ist kein Ziel")


# --- Zustände der Trupp-KI am Feldquartier --------------------------------------------

func test_squad_ai_captures_at_the_enemy_headquarters() -> void:
	var ai := _ai_squad(_enemy_hq.global_position + Vector3(0, 0, -10), _enemy_hq)
	ai.update(SquadAI.DECISION_INTERVAL + 0.01)
	assert_true(ai.get_state() is SquadAICaptureState, "am feindlichen Feldquartier: einnehmen, war: %s" % ai.get_state().get_state_name())
	ai.update(SquadAI.DECISION_INTERVAL + 0.01)
	assert_true(ai.get_state() is SquadAICaptureState, "ein feindliches Feldquartier ist nie sicher: nicht halten")


func test_squad_ai_holds_the_own_headquarters_once_it_is_safe() -> void:
	var ai := _ai_squad(_own_hq.global_position + Vector3(0, 0, 5), _own_hq)
	ai.change_state(SquadAICaptureState.new())
	_threaten_own_hq()
	ai.update(SquadAI.DECISION_INTERVAL + 0.01)
	assert_true(ai.get_state() is SquadAICaptureState, "bedrängtes Feldquartier: weiter kämpfen")
	_own_hq.set_present(2, 0)
	_own_hq.advance(60.0)
	ai.update(SquadAI.DECISION_INTERVAL + 0.01)
	assert_true(ai.get_state() is SquadAIHoldState, "sicheres Feldquartier: halten, war: %s" % ai.get_state().get_state_name())


func test_squad_ai_marches_to_the_headquarters() -> void:
	var ai := _ai_squad(Vector3(0, 0, -60), _own_hq)
	ai.update(SquadAI.DECISION_INTERVAL + 0.01)
	await wait_frames(5)
	var before := ai.get_squad().get_center().distance_to(_own_hq.global_position)
	await wait_seconds(5.0)
	assert_true(ai.get_squad().get_center().distance_to(_own_hq.global_position) < before - 3.0,
		"Trupp nähert sich dem Feldquartier")


# --- Panzer ---------------------------------------------------------------------------

func test_tanks_return_to_a_threatened_headquarters() -> void:
	_ai_squad(Vector3(0, 0, -20), _flags[1])  # legt die Partei der KI fest
	var from := Vector3(50, 0, 20)
	assert_eq(_commander.tank_objective_for(from), _flags[2], "ruhige Lage: nächste offene Flagge")
	_threaten_own_hq()
	assert_eq(_commander.tank_objective_for(from), _own_hq, "bedrängtes Feldquartier geht vor")


func test_tanks_join_a_running_assault() -> void:
	_hold_all_flags()
	assert_true(_commander.tank_objective_for(Vector3.ZERO) is CapturePoint, "ohne Angriff: an der vordersten Flagge")
	_ai_squad(Vector3(-20, 0, 30), _flags[1])
	_ai_squad(Vector3(20, 0, 30), _flags[1])
	_commander._reassign()
	assert_eq(_commander.tank_objective_for(Vector3.ZERO), _enemy_hq, "Panzer begleiten den Angriff auf das Feldquartier")


# --- Besatzung ------------------------------------------------------------------------

func test_commander_does_not_take_over_the_garrison() -> void:
	var manager := ReinforcementManager.new()
	sandbox.add_child(manager)
	manager.set_physics_process(false)
	_commander.set_reinforcements(manager, SOVIET)
	var garrison := HQDefenseBuilder.new().for_headquarters(_own_hq).facing(Vector3.BACK).build(sandbox)
	assert_not_null(garrison, "Vorbedingung: Besatzung aufgestellt")
	manager.squad_arrived.emit(garrison)
	assert_true(_commander.get_squad_ais().is_empty(), "die feste Besatzung führt der Kommandeur nicht")
