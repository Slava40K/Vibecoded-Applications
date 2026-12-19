extends "res://tests/framework/test_case.gd"
## Regressionstests für die Korrekturen aus QA-Runde 1 (Unit-Ebene):
## Stance.is_valid/display_name, SoldierPosture (ungültige Werte, force_lower),
## UnitCommand.is_executable, CommandInvoker überspringt wirkungslose Befehle,
## OrderGroup mit leeren Mitgliedern.

const FakeReceiver := preload("res://tests/unit/test_commands.gd").FakeReceiver


func test_stance_is_valid() -> void:
	for v in [Stance.Id.STAND, Stance.Id.CROUCH, Stance.Id.PRONE]:
		assert_true(Stance.is_valid(v), "%d gültig" % v)
	for v in [Stance.AUTOMATIC, 3, 99, -5]:
		assert_false(Stance.is_valid(v), "%d ungültig" % v)


func test_stance_display_name() -> void:
	assert_eq(Stance.display_name(Stance.AUTOMATIC), "automatisch", "automatisch")
	assert_eq(Stance.display_name(Stance.Id.STAND), "stehen", "stehen")
	assert_eq(Stance.display_name(Stance.Id.CROUCH), "hocken", "hocken")
	assert_eq(Stance.display_name(Stance.Id.PRONE), "liegen", "liegen")
	for v in [3, 99, -7]:
		assert_true(Stance.display_name(v).contains("unbekannt"), "%d → unbekannt" % v)


func test_posture_invalid_override_keeps_previous() -> void:
	var p := SoldierPosture.new()
	p.set_override(Stance.Id.CROUCH)
	p.set_override(99)
	p.set_override(-3)
	assert_eq(p.resolve(Stance.Id.STAND), Stance.Id.CROUCH, "vorheriger gültiger Befehl bleibt")
	p.set_override(Stance.AUTOMATIC)
	assert_false(p.has_override(), "AUTOMATIC weiterhin erlaubt")


func test_posture_force_lower_steps() -> void:
	var p := SoldierPosture.new()
	p.set_override(Stance.Id.STAND)
	assert_eq(p.resolve(Stance.Id.STAND, true), Stance.Id.CROUCH, "stehen → hocken")
	p.set_override(Stance.Id.CROUCH)
	assert_eq(p.resolve(Stance.Id.STAND, true), Stance.Id.PRONE, "hocken → liegen")
	p.set_override(Stance.Id.PRONE)
	assert_eq(p.resolve(Stance.Id.STAND, true), Stance.Id.PRONE, "liegen bleibt liegen")
	p.set_override(Stance.Id.STAND)
	assert_eq(p.resolve(Stance.Id.CROUCH, false), Stance.Id.STAND, "ohne force_lower gilt der Befehl")


func test_posture_force_lower_without_override_uses_automatic() -> void:
	var p := SoldierPosture.new()
	assert_eq(p.resolve(Stance.Id.CROUCH, true), Stance.Id.CROUCH, "ohne Befehl entscheidet die Automatik")


func test_is_executable_defaults() -> void:
	assert_true(MoveCommand.new(Vector3.ZERO).is_executable(), "Bewegen")
	assert_true(StanceCommand.new(Stance.Id.PRONE).is_executable(), "Haltung")
	assert_true(FireModeCommand.new(true).is_executable(), "Feuermodus")
	assert_true(MoveCommand.new(Vector3.ZERO, Vector3.ZERO, true, true).is_executable(), "Rennen")
	assert_true(StopCommand.new().is_executable(), "Halt")
	assert_true(RejoinCommand.new().is_executable(), "Eingliedern")


func test_attack_is_executable() -> void:
	var root := Node3D.new()
	add_child(root)
	var squad := SquadBuilder.new().named("Ziel").of_faction(Faction.Id.SOVIET).at(Vector3(500, 0, 500)).build(root)
	var cmd := AttackCommand.new(squad)
	assert_true(cmd.is_executable(), "lebender Trupp")
	for s in squad.alive_soldiers():
		s.receive_hit(Vector3.FORWARD)
		s.receive_hit(Vector3.FORWARD)
	assert_false(cmd.is_executable(), "aufgeriebener Trupp")
	var issued := watch(GameEvents.order_issued)
	var inv := CommandInvoker.new()
	inv.execute(cmd, FakeReceiver.new())
	assert_eq(issued["count"], 0, "kein order_issued")
	assert_eq(inv.get_history().size(), 0, "nicht protokolliert")
	root.free()
	assert_false(cmd.is_executable(), "gelöschter Trupp")


func test_group_all_members_empty() -> void:
	var g := OrderGroup.new()
	var a := FakeReceiver.new()
	var b := FakeReceiver.new()
	a.empty = true
	b.empty = true
	a.center = Vector3(10, 0, 0)
	b.center = Vector3(20, 0, 0)
	g.add(a); g.add(b)
	g.receive_move(Vector3.ZERO, Vector3.FORWARD, true, false)
	g.receive_move(Vector3.ZERO, Vector3.FORWARD, true, true)
	assert_eq(a.calls.size() + b.calls.size(), 0, "keine Bewegung (gehen oder rennen) an leere Trupps")
	assert_eq(g.get_center(), Vector3(15, 0, 0), "Mitte fällt auf alle Mitglieder zurück")
	assert_true(g.is_empty(), "leer")


func test_group_zero_facing_uses_living_default() -> void:
	var g := OrderGroup.new(10.0)
	var dead := FakeReceiver.new()
	dead.empty = true
	dead.facing = Vector3(1, 0, 0)
	var a := FakeReceiver.new()
	a.facing = Vector3(0, 0, 1)
	var b := FakeReceiver.new()
	g.add(dead); g.add(a); g.add(b)
	g.receive_move(Vector3.ZERO, Vector3.ZERO, true, false)
	var offset: Vector3 = a.calls[0][1] - b.calls[0][1]
	assert_almost(absf(offset.x), 10.0, 0.001, "Verteilung quer zur Blickrichtung des ersten lebenden Trupps (+Z)")


func test_line_formation_vertical_facing() -> void:
	var slots := LineFormation.new().compute_slots(Vector3.ZERO, Vector3.UP, 5, RID())
	var distinct := {}
	for s in slots:
		assert_finite(s, "endlich")
		distinct[s.snapped(Vector3.ONE * 0.01)] = true
	assert_eq(distinct.size(), 5, "senkrechte Blickrichtung → trotzdem 5 Plätze")


func test_has_navigation_mesh_invalid_map() -> void:
	assert_false(FormationStrategy.has_navigation_mesh(RID(), Vector3.ZERO), "ungültige Karte")
	assert_eq(FormationStrategy.snap_to_navigation(Vector3(3, 0, 4), RID()), Vector3(3, 0, 4), "Punkt bleibt unverändert")
