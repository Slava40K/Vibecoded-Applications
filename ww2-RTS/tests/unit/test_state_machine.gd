extends "res://tests/framework/test_case.gd"
## Unit-Tests für SoldierStateMachine und die Basisklasse SoldierState (State-Muster).

## Testzustand, der Aufrufe protokolliert.
class ProbeState extends SoldierState:
	var log: Array
	var label: String
	func _init(p_log: Array, p_label: String) -> void:
		super(null)
		log = p_log
		label = p_label
	func enter() -> void:
		log.append("enter " + label)
	func exit() -> void:
		log.append("exit " + label)
	func physics_update(_d: float) -> Vector3:
		return Vector3.ZERO
	func get_automatic_stance() -> Stance.Id:
		return Stance.Id.STAND
	func get_state_name() -> String:
		return label


func test_start_enters_without_signal() -> void:
	var log := []
	var sm := SoldierStateMachine.new()
	var w := watch(sm.state_changed)
	var a := ProbeState.new(log, "A")
	sm.start(a)
	assert_eq(log, ["enter A"], "enter aufgerufen")
	assert_eq(sm.get_current(), a, "aktueller Zustand")
	assert_eq(w["count"], 0, "kein state_changed beim Start")


func test_transition_order_and_signal() -> void:
	var log := []
	var sm := SoldierStateMachine.new()
	var a := ProbeState.new(log, "A")
	var b := ProbeState.new(log, "B")
	sm.start(a)
	var w := watch(sm.state_changed)
	sm.transition_to(b)
	assert_eq(log, ["enter A", "exit A", "enter B"], "Reihenfolge exit vor enter")
	assert_eq(w["count"], 1, "ein Signal")
	assert_eq(w["args"][0], [a, b], "Argumente (vorher, nachher)")


func test_transition_without_start() -> void:
	var log := []
	var sm := SoldierStateMachine.new()
	sm.transition_to(ProbeState.new(log, "A"))
	assert_eq(log, ["enter A"], "ohne vorherigen Zustand kein exit")


func test_base_state_defaults() -> void:
	var s := ProbeState.new([], "X")
	assert_false(s.is_moving(), "Basis: steht")
	assert_true(s.can_engage(), "Basis: darf kämpfen")


func test_concrete_state_contracts() -> void:
	var idle := SoldierIdleState.new(null)
	var dead := SoldierDeadState.new(null)
	assert_eq(idle.get_automatic_stance(), Stance.Id.STAND, "Bereit: stehen")
	assert_true(idle.can_engage(), "Bereit: kämpft")
	assert_false(idle.is_moving(), "Bereit: steht")
	assert_eq(dead.get_automatic_stance(), Stance.Id.PRONE, "Gefallen: liegt")
	assert_false(dead.can_engage(), "Gefallen: kämpft nicht")
	assert_eq(dead.physics_update(1.0), Vector3.ZERO, "Gefallen: bewegt sich nicht")
	for s: SoldierState in [idle, dead]:
		assert_false(s.get_state_name().is_empty(), "Name gesetzt")
