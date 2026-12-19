extends "res://tests/framework/test_case.gd"
## Unit-Tests für das Command-Muster: MoveCommand (gehen/rennen), StanceCommand, AttackCommand,
## FireModeCommand, StopCommand, RejoinCommand, CommandInvoker und OrderGroup (Composite) –
## mit Attrappen statt Trupps.

## Attrappe eines Befehlsempfängers, die alle Aufrufe protokolliert.
class FakeReceiver extends OrderReceiver:
	var calls: Array = []
	var faction: Faction.Id = Faction.Id.GERMAN
	var center: Vector3 = Vector3.ZERO
	var facing: Vector3 = Vector3(0, 0, -1)
	var empty: bool = false
	var holding: bool = false
	func receive_move(target: Vector3, f: Vector3, use_cover: bool, run: bool) -> void:
		calls.append(["move", target, f, use_cover, run])
	func receive_stop() -> void:
		calls.append(["stop"])
	func receive_rejoin() -> void:
		calls.append(["rejoin"])
	func receive_stance(stance: int) -> void:
		calls.append(["stance", stance])
	func receive_attack(target: Squad) -> void:
		calls.append(["attack", target])
	func receive_fire_mode(hold: bool) -> void:
		holding = hold
		calls.append(["fire_mode", hold])
	func is_holding_fire() -> bool:
		return holding
	func get_faction() -> Faction.Id:
		return faction
	func get_center() -> Vector3:
		return center
	func get_default_facing() -> Vector3:
		return facing
	func is_empty() -> bool:
		return empty


# ---------------------------------------------------------------- MoveCommand

func test_move_passes_parameters() -> void:
	var r := FakeReceiver.new()
	MoveCommand.new(Vector3(1, 0, 2), Vector3(1, 0, 0), false).execute(r)
	assert_eq(r.calls, [["move", Vector3(1, 0, 2), Vector3(1, 0, 0), false, false]], "Aufruf (gehen ist Standard)")


func test_move_zero_facing_uses_default() -> void:
	var r := FakeReceiver.new()
	r.facing = Vector3(0, 0, 1)
	MoveCommand.new(Vector3.ZERO).execute(r)
	assert_eq(r.calls[0][2], Vector3(0, 0, 1), "Standard-Blickrichtung")
	assert_eq(r.calls[0][3], true, "Deckung ist Standard")
	assert_eq(r.calls[0][4], false, "Gehen ist Standard")


func test_move_metadata() -> void:
	var c := MoveCommand.new(Vector3(10.4, 0, -3.6))
	assert_eq(c.get_order_kind(), &"move", "Art")
	assert_eq(c.get_order_position(FakeReceiver.new()), Vector3(10.4, 0, -3.6), "Position = Ziel")
	assert_false(c.describe().is_empty(), "Beschreibung")


# ---------------------------------------------------------------- MoveCommand: Rennen

func test_run_passes_parameters() -> void:
	var r := FakeReceiver.new()
	MoveCommand.new(Vector3(1, 0, 2), Vector3(1, 0, 0), false, true).execute(r)
	assert_eq(r.calls, [["move", Vector3(1, 0, 2), Vector3(1, 0, 0), false, true]], "run = true weitergereicht")


func test_run_properties_and_metadata() -> void:
	var walk := MoveCommand.new(Vector3(3, 0, 4))
	var run := MoveCommand.new(Vector3(3, 0, 4), Vector3.ZERO, true, true)
	assert_false(walk.run, "Standard: gehen")
	assert_true(run.run, "Eigenschaft run")
	assert_eq(run.target, Vector3(3, 0, 4), "Eigenschaft target")
	assert_true(run.use_cover, "Eigenschaft use_cover")
	assert_eq(run.get_order_kind(), &"run", "Art beim Rennen")
	assert_eq(run.get_order_position(FakeReceiver.new()), Vector3(3, 0, 4), "Position = Ziel")
	assert_true(run.describe().contains("Rennen"), "Beschreibung nennt Rennen: %s" % run.describe())
	assert_true(walk.describe().contains("Bewegen"), "Beschreibung nennt Bewegen: %s" % walk.describe())
	assert_ne(run.describe(), walk.describe(), "Gehen und Rennen unterscheidbar")


func test_run_zero_facing_uses_default() -> void:
	var r := FakeReceiver.new()
	r.facing = Vector3(1, 0, 0)
	MoveCommand.new(Vector3.ZERO, Vector3.ZERO, true, true).execute(r)
	assert_eq(r.calls[0][2], Vector3(1, 0, 0), "Standard-Blickrichtung auch beim Rennen")
	assert_eq(r.calls[0][4], true, "run")


# ---------------------------------------------------------------- StopCommand

func test_stop_command() -> void:
	var r := FakeReceiver.new()
	r.center = Vector3(4, 0, -9)
	var c := StopCommand.new()
	c.execute(r)
	assert_eq(r.calls, [["stop"]], "Aufruf")
	assert_eq(c.get_order_kind(), &"stop", "Art")
	assert_eq(c.get_order_position(r), Vector3(4, 0, -9), "Position = Mitte des Empfängers")
	assert_eq(c.describe(), "Halt", "Beschreibung")
	assert_true(c.is_executable(), "immer ausführbar")


# ---------------------------------------------------------------- RejoinCommand

func test_rejoin_command() -> void:
	var r := FakeReceiver.new()
	r.center = Vector3(-2, 0, 6)
	var c := RejoinCommand.new()
	c.execute(r)
	assert_eq(r.calls, [["rejoin"]], "Aufruf")
	assert_eq(c.get_order_kind(), &"rejoin", "Art")
	assert_eq(c.get_order_position(r), Vector3(-2, 0, 6), "Position = Mitte des Empfängers")
	assert_eq(c.describe(), "Eingliedern", "Beschreibung")
	assert_true(c.is_executable(), "immer ausführbar")


# ---------------------------------------------------------------- StanceCommand

func test_stance_command() -> void:
	var r := FakeReceiver.new()
	StanceCommand.new(Stance.Id.PRONE).execute(r)
	assert_eq(r.calls, [["stance", Stance.Id.PRONE]], "Aufruf")
	assert_eq(StanceCommand.new(Stance.Id.STAND).get_order_kind(), &"stance", "Art")


func test_stance_describe_all_values() -> void:
	for v in [Stance.AUTOMATIC, Stance.Id.STAND, Stance.Id.CROUCH, Stance.Id.PRONE]:
		assert_false(StanceCommand.new(v).describe().is_empty(), "Beschreibung für %d" % v)


func test_stance_describe_invalid_value_does_not_crash() -> void:
	# Edge-Case: ungültiger Wert → Index außerhalb von NAMES.
	var text := StanceCommand.new(7).describe()
	assert_false(text.is_empty(), "Beschreibung auch für ungültigen Wert")


# ---------------------------------------------------------------- FireModeCommand

func test_fire_mode_command() -> void:
	var r := FakeReceiver.new()
	var hold := FireModeCommand.new(true)
	hold.execute(r)
	assert_eq(r.calls, [["fire_mode", true]], "Aufruf")
	assert_eq(hold.get_order_kind(), &"hold_fire", "Art halten")
	assert_eq(FireModeCommand.new(false).get_order_kind(), &"fire_at_will", "Art frei")
	assert_true(hold.hold, "Eigenschaft")


# ---------------------------------------------------------------- AttackCommand

func test_attack_command_live_target() -> void:
	var target := Squad.new()
	var r := FakeReceiver.new()
	var c := AttackCommand.new(target)
	c.execute(r)
	assert_eq(r.calls, [["attack", target]], "Aufruf")
	assert_eq(c.get_order_kind(), &"attack", "Art")
	target.free()


func test_attack_command_freed_target() -> void:
	var target := Squad.new()
	var c := AttackCommand.new(target)
	target.free()
	var r := FakeReceiver.new()
	r.center = Vector3(7, 0, 7)
	c.execute(r)
	assert_eq(r.calls.size(), 0, "kein Aufruf bei gelöschtem Ziel")
	assert_null(c.get_target(), "Ziel null")
	assert_eq(c.get_order_position(r), Vector3(7, 0, 7), "Position fällt auf Empfänger zurück")
	assert_true(c.describe().contains("?"), "Beschreibung mit ?")


# ---------------------------------------------------------------- CommandInvoker

func test_invoker_executes_and_records() -> void:
	var inv := CommandInvoker.new()
	var r := FakeReceiver.new()
	r.faction = Faction.Id.SOVIET
	var executed := watch(inv.command_executed)
	var issued := watch(GameEvents.order_issued)
	var cmd := MoveCommand.new(Vector3(5, 0, 5))
	inv.execute(cmd, r)
	assert_eq(r.calls.size(), 1, "ausgeführt")
	assert_eq(inv.get_history(), [cmd] as Array[UnitCommand], "protokolliert")
	assert_eq(executed["count"], 1, "command_executed")
	assert_eq(issued["count"], 1, "GameEvents.order_issued")
	assert_eq(issued["args"][0], [&"move", Faction.Id.SOVIET, Vector3(5, 0, 5)], "Ereignisdaten (Art, Partei, Ort)")


func test_invoker_reports_new_order_kinds() -> void:
	# Vertrag HANDOFF.md: order_issued kennt zusätzlich run, stop und rejoin.
	var inv := CommandInvoker.new()
	var r := FakeReceiver.new()
	r.center = Vector3(1, 0, 1)
	var issued := watch(GameEvents.order_issued)
	inv.execute(MoveCommand.new(Vector3(9, 0, 9), Vector3.ZERO, true, true), r)
	inv.execute(StopCommand.new(), r)
	inv.execute(RejoinCommand.new(), r)
	assert_eq(issued["count"], 3, "drei Meldungen")
	assert_eq(issued["args"][0], [&"run", Faction.Id.GERMAN, Vector3(9, 0, 9)], "run am Ziel")
	assert_eq(issued["args"][1], [&"stop", Faction.Id.GERMAN, Vector3(1, 0, 1)], "stop am Empfänger")
	assert_eq(issued["args"][2], [&"rejoin", Faction.Id.GERMAN, Vector3(1, 0, 1)], "rejoin am Empfänger")
	assert_eq(inv.get_history().size(), 3, "alle protokolliert")
	assert_eq(r.calls.size(), 3, "alle ausgeführt")


func test_invoker_stop_and_rejoin_skip_empty_receiver() -> void:
	var inv := CommandInvoker.new()
	var r := FakeReceiver.new()
	r.empty = true
	var issued := watch(GameEvents.order_issued)
	inv.execute(StopCommand.new(), r)
	inv.execute(RejoinCommand.new(), r)
	assert_eq(r.calls.size(), 0, "leerer Empfänger bekommt nichts")
	assert_eq(issued["count"], 0, "kein order_issued")


func test_invoker_ignores_null_and_empty_receivers() -> void:
	var inv := CommandInvoker.new()
	var issued := watch(GameEvents.order_issued)
	inv.execute(MoveCommand.new(Vector3.ZERO), null)
	var r := FakeReceiver.new()
	r.empty = true
	inv.execute(MoveCommand.new(Vector3.ZERO), r)
	assert_eq(r.calls.size(), 0, "leerer Empfänger bekommt nichts")
	assert_eq(inv.get_history().size(), 0, "nichts protokolliert")
	assert_eq(issued["count"], 0, "kein order_issued (sonst spielt Audio einen Funkspruch ohne Befehl)")


func test_invoker_history_limit_and_copy() -> void:
	var inv := CommandInvoker.new()
	var r := FakeReceiver.new()
	var last: UnitCommand
	for i in CommandInvoker.HISTORY_LIMIT + 5:
		last = StanceCommand.new(Stance.Id.STAND)
		inv.execute(last, r)
	var hist := inv.get_history()
	assert_eq(hist.size(), CommandInvoker.HISTORY_LIMIT, "auf 32 begrenzt")
	assert_eq(hist.back(), last, "neuester zuletzt")
	hist.clear()
	assert_eq(inv.get_history().size(), CommandInvoker.HISTORY_LIMIT, "Kopie, Original unverändert")


func test_invoker_attack_on_vanished_target_not_reported() -> void:
	# Edge-Case: Ziel wurde gelöscht, bevor der Befehl ausgeführt wird. Der Befehl tut
	# nichts – er sollte dann auch nicht als „attack“ gemeldet/protokolliert werden.
	var inv := CommandInvoker.new()
	var target := Squad.new()
	var cmd := AttackCommand.new(target)
	target.free()
	var issued := watch(GameEvents.order_issued)
	inv.execute(cmd, FakeReceiver.new())
	assert_eq(issued["count"], 0, "kein order_issued für wirkungslosen Angriff")


# ---------------------------------------------------------------- OrderGroup (Composite)

func test_empty_group_defaults() -> void:
	var g := OrderGroup.new()
	assert_true(g.is_empty(), "leer")
	assert_false(g.is_holding_fire(), "hält kein Feuer")
	assert_eq(g.get_center(), Vector3.ZERO, "Mitte")
	assert_eq(g.get_default_facing(), Vector3.FORWARD, "Blickrichtung")
	g.receive_move(Vector3.ZERO, Vector3.FORWARD, true, false)  # darf nicht abstürzen
	g.receive_stop()
	g.receive_rejoin()


func test_group_spreads_moves_laterally() -> void:
	var g := OrderGroup.new(18.0)
	var a := FakeReceiver.new()
	var b := FakeReceiver.new()
	var c := FakeReceiver.new()
	g.add(a); g.add(b); g.add(c)
	g.receive_move(Vector3(0, 0, 0), Vector3(0, 0, -1), true, false)
	assert_almost(a.calls[0][1], Vector3(18, 0, 0) * -1.0, 0.001, "links")
	assert_almost(b.calls[0][1], Vector3.ZERO, 0.001, "Mitte")
	assert_almost(c.calls[0][1], Vector3(18, 0, 0), 0.001, "rechts")
	for r: FakeReceiver in [a, b, c]:
		assert_eq(r.calls[0][2], Vector3(0, 0, -1), "gleiche Blickrichtung")


func test_group_two_members_symmetric() -> void:
	var g := OrderGroup.new(10.0)
	var a := FakeReceiver.new()
	var b := FakeReceiver.new()
	g.add(a); g.add(b)
	g.receive_move(Vector3(100, 0, 0), Vector3(1, 0, 0), false, true)
	assert_almost(a.calls[0][1].distance_to(b.calls[0][1]), 10.0, 0.001, "Abstand 10")
	assert_almost((a.calls[0][1] + b.calls[0][1]) / 2.0, Vector3(100, 0, 0), 0.001, "um Ziel zentriert")
	assert_eq(a.calls[0][3], false, "use_cover weitergereicht")
	assert_eq(a.calls[0][4], true, "run weitergereicht")
	assert_eq(b.calls[0][4], true, "run an alle weitergereicht")


func test_group_zero_facing_still_spreads() -> void:
	# Edge-Case: Blickrichtung 0 → alle Trupps bekommen dasselbe Ziel.
	var g := OrderGroup.new(18.0)
	var a := FakeReceiver.new()
	var b := FakeReceiver.new()
	g.add(a); g.add(b)
	g.receive_move(Vector3.ZERO, Vector3.ZERO, true, false)
	assert_true(a.calls[0][1].distance_to(b.calls[0][1]) > 1.0, "zwei Trupps nicht auf denselben Punkt")


func test_group_broadcasts() -> void:
	var g := OrderGroup.new()
	var a := FakeReceiver.new()
	var b := FakeReceiver.new()
	g.add(a); g.add(b)
	g.receive_stance(Stance.Id.CROUCH)
	g.receive_fire_mode(true)
	var target := Squad.new()
	g.receive_attack(target)
	for r: FakeReceiver in [a, b]:
		assert_eq(r.calls, [["stance", Stance.Id.CROUCH], ["fire_mode", true], ["attack", target]], "alle Befehle an alle")
	target.free()


func test_group_broadcasts_stop_and_rejoin() -> void:
	var g := OrderGroup.new()
	var a := FakeReceiver.new()
	var b := FakeReceiver.new()
	g.add(a); g.add(b)
	g.receive_stop()
	g.receive_rejoin()
	for r: FakeReceiver in [a, b]:
		assert_eq(r.calls, [["stop"], ["rejoin"]], "Halt und Eingliedern an alle")


func test_nested_group_passes_run_stop_rejoin() -> void:
	# Verschachtelt wie SelectionModel.as_order_receiver(): Trupps und eine Gruppe einzelner Soldaten.
	var outer := OrderGroup.new(18.0)
	var inner := OrderGroup.new(2.0)
	var squad := FakeReceiver.new()
	var s1 := FakeReceiver.new()
	var s2 := FakeReceiver.new()
	inner.add(s1); inner.add(s2)
	outer.add(squad); outer.add(inner)
	outer.receive_move(Vector3.ZERO, Vector3(0, 0, -1), true, true)
	outer.receive_stop()
	outer.receive_rejoin()
	for r: FakeReceiver in [squad, s1, s2]:
		assert_eq(r.calls.size(), 3, "drei Aufrufe")
		assert_eq(r.calls[0][0], "move", "zuerst Bewegung")
		assert_eq(r.calls[0][4], true, "run durch alle Ebenen")
		assert_eq(r.calls[1], ["stop"], "Halt")
		assert_eq(r.calls[2], ["rejoin"], "Eingliedern")
	assert_almost(s1.calls[0][1].distance_to(s2.calls[0][1]), 2.0, 0.001, "innere Gruppe enger gefächert")
	assert_almost((s1.calls[0][1] + s2.calls[0][1]) / 2.0, Vector3(9, 0, 0), 0.001, "innere Gruppe um ihren Platz zentriert")
	assert_almost(squad.calls[0][1], Vector3(-9, 0, 0), 0.001, "Trupp auf seinem Platz")


func test_group_aggregates() -> void:
	var g := OrderGroup.new()
	var a := FakeReceiver.new()
	var b := FakeReceiver.new()
	a.center = Vector3(0, 0, 0); b.center = Vector3(10, 0, 0)
	a.faction = Faction.Id.SOVIET
	g.add(a); g.add(b)
	assert_eq(g.get_center(), Vector3(5, 0, 0), "Mittelwert")
	assert_eq(g.get_faction(), Faction.Id.SOVIET, "Partei des ersten")
	a.holding = true
	assert_false(g.is_holding_fire(), "nur einer hält Feuer")
	b.holding = true
	assert_true(g.is_holding_fire(), "alle halten Feuer")
	a.empty = true
	assert_false(g.is_empty(), "einer leer reicht nicht")
	b.empty = true
	assert_true(g.is_empty(), "alle leer")
	g.remove(a)
	assert_eq(g.size(), 1, "entfernt")


func test_group_skips_empty_members() -> void:
	# Edge-Case: Ein Trupp der Auswahl ist komplett gefallen (bleibt aber ausgewählt).
	# Der überlebende Trupp sollte genau zum Klickpunkt gehen, nicht 9 m daneben, und die
	# Gruppenmitte sollte nur aus lebenden Trupps berechnet werden.
	var g := OrderGroup.new(18.0)
	var dead := FakeReceiver.new()
	dead.empty = true
	dead.center = Vector3(-100, 0, 0)
	var alive := FakeReceiver.new()
	alive.center = Vector3(50, 0, 0)
	g.add(dead); g.add(alive)
	g.receive_move(Vector3(10, 0, 10), Vector3(0, 0, -1), true, false)
	assert_almost(alive.calls[0][1], Vector3(10, 0, 10), 0.001, "Überlebender Trupp geht genau zum Ziel")
	assert_eq(g.get_center(), Vector3(50, 0, 0), "Mitte nur aus lebenden Trupps")
