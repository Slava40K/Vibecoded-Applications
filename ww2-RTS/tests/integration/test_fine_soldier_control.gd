extends "res://tests/framework/integration_case.gd"
## Feinere Steuerung einzelner Soldaten (21.12.2026): Ausrichten auf der Stelle,
## Handgranate auf Befehl, Einzelne behalten beim Bewegen ihre Aufstellung.
## Spezifikation: docs/ARCHITEKTUR.md, „Steuerung, Auswahl und HUD".

var squad: Squad


func get_timeout_seconds() -> float:
	return 60.0


func before_each() -> void:
	await super.before_each()
	squad = sandbox.spawn_squad("Trupp", Faction.Id.GERMAN, Vector3(0, 0, 100), Vector3.FORWARD, 8)
	await wait_frames(3)


func _moving(soldier: Soldier) -> bool:
	return soldier.get_state() is SoldierMovingState


func _yaw_of(direction: Vector3) -> float:
	return atan2(-direction.x, -direction.z)


# ================================================================ Ausrichten

func test_face_towards_sets_facing_to_point_and_turns_soldier() -> void:
	var s: Soldier = squad.alive_soldiers()[0]
	var point := s.global_position + Vector3(20, 0, 0)
	s.face_towards(point)
	assert_almost(s.get_ordered_facing(), Vector3.RIGHT, 0.001, "Blickrichtung zeigt zum Punkt")
	assert_false(_moving(s), "der Soldat geht nicht los")
	await wait_seconds(1.0)
	assert_almost(angle_difference(s.rotation.y, _yaw_of(Vector3.RIGHT)), 0.0, 0.05, "der Soldat hat sich gedreht")
	assert_almost(s.global_position.x, point.x - 20.0, 0.3, "und ist stehen geblieben")


func test_face_towards_own_position_keeps_facing() -> void:
	var s: Soldier = squad.alive_soldiers()[0]
	var before := s.get_ordered_facing()
	s.face_towards(s.global_position)
	assert_almost(s.get_ordered_facing(), before, 0.0001, "kein Punkt neben dem Soldaten: Richtung bleibt")


func test_face_towards_while_marching_counts_from_destination() -> void:
	var s: Soldier = squad.alive_soldiers()[0]
	s.move_to(Vector3(30, 0, 100), Vector3.FORWARD)
	s.face_towards(Vector3(30, 0, 80))
	assert_true(_moving(s), "der Marsch läuft weiter")
	assert_almost(s.get_ordered_facing(), Vector3.FORWARD, 0.001, "Richtung vom Marschziel aus")


func test_squad_face_turns_attached_and_skips_detached() -> void:
	var loner: Soldier = squad.alive_soldiers()[0]
	squad.set_member_detached(loner, true)
	var before := loner.get_ordered_facing()
	var point := squad.get_center() + Vector3(0, 0, 60)
	squad.as_order_receiver().receive_face(point)
	for s in squad.attached_soldiers():
		var expected := Vector3(point.x - s.global_position.x, 0, point.z - s.global_position.z).normalized()
		assert_almost(s.get_ordered_facing(), expected, 0.001, "jeder schaut zum Punkt hin")
		assert_false(_moving(s), "niemand geht los")
	assert_almost(loner.get_ordered_facing(), before, 0.0001, "der Eigenständige folgt nicht")


func test_single_face_detaches() -> void:
	var s: Soldier = squad.alive_soldiers()[0]
	SoldierOrderAdapter.new(s).receive_face(s.global_position + Vector3(-10, 0, 0))
	assert_true(s.is_detached(), "Einzelbefehl Ausrichten setzt eigenständig")
	assert_almost(s.get_ordered_facing(), Vector3.LEFT, 0.001, "und dreht ihn")
	assert_false(squad.alive_soldiers()[1].is_detached(), "Kameraden bleiben im Trupp")


func test_face_command_metadata_and_execution() -> void:
	var point := Vector3(10, 0, 40)
	var command := FaceCommand.new(point)
	assert_eq(command.get_order_kind(), &"face", "Art face")
	assert_eq(command.get_order_position(squad.as_order_receiver()), point, "Ort ist der Blickpunkt")
	assert_true(command.describe().begins_with("Ausrichten"), "Beschreibung")
	var w := watch(GameEvents.order_issued)
	CommandInvoker.new().execute(command, squad.as_order_receiver())
	assert_eq(w["count"], 1, "Befehl wird gemeldet")
	var s: Soldier = squad.alive_soldiers()[3]
	var expected := Vector3(point.x - s.global_position.x, 0, point.z - s.global_position.z).normalized()
	assert_almost(s.get_ordered_facing(), expected, 0.001, "der Trupp schaut zum Punkt")


func test_fallen_soldier_ignores_face() -> void:
	var s: Soldier = squad.alive_soldiers()[0]
	var before := s.get_ordered_facing()
	kill(s)
	s.face_towards(s.global_position + Vector3(0, 0, 30))
	assert_almost(s.get_ordered_facing(), before, 0.0001, "Gefallene drehen sich nicht")


# ================================================================ Handgranate auf Befehl

func test_ordered_grenade_in_range_is_thrown_despite_hold_fire() -> void:
	var s: Soldier = squad.alive_soldiers()[0]
	assert_true(s.is_holding_fire(), "Vorbedingung: Feuer halten")
	var w := watch(GameEvents.grenade_thrown)
	var point := s.global_position + Vector3(0, 0, -20)
	assert_true(s.order_grenade(point), "Befehl angenommen")
	assert_false(_moving(s), "im Wurfbereich: kein Heranlaufen")
	await wait_until(func() -> bool: return w["count"] > 0, 3.0)
	assert_eq(w["count"], 1, "genau eine Granate fliegt")
	assert_eq(w["args"][0][0], s, "vom befohlenen Soldaten")
	var target: Vector3 = w["args"][0][2]
	assert_true(target.distance_to(point) < 5.0, "ungefähr aufs Ziel (Streuung) %.1f m" % target.distance_to(point))
	assert_eq(s.get_grenade_count(), 0, "Vorrat verbraucht")
	assert_false(s.get_grenadier().has_order(), "Befehl erledigt")


func test_ordered_grenade_out_of_range_walks_closer_then_throws() -> void:
	var s: Soldier = squad.alive_soldiers()[0]
	var reach := s.get_grenadier().get_data().max_throw_range
	var point := s.global_position + Vector3(0, 0, -(reach + 10.0))
	var w := watch(GameEvents.grenade_thrown)
	assert_true(s.order_grenade(point), "Befehl angenommen")
	assert_true(_moving(s), "zu weit: der Soldat läuft heran")
	await wait_until(func() -> bool: return w["count"] > 0, 20.0)
	assert_eq(w["count"], 1, "nach dem Heranlaufen fliegt die Granate")
	var distance := Vector2(point.x - s.global_position.x, point.z - s.global_position.z).length()
	assert_true(distance <= reach + SoldierGrenadier.ORDER_RANGE_TOLERANCE, "aus Wurfweite geworfen (%.1f m)" % distance)


func test_ordered_grenade_too_close_or_without_grenade_is_refused() -> void:
	var s: Soldier = squad.alive_soldiers()[0]
	var min_distance := s.get_grenadier().min_throw_distance()
	assert_false(s.order_grenade(s.global_position + Vector3(0, 0, -(min_distance - 1.0))), "zu nah: abgelehnt")
	assert_false(s.get_grenadier().has_order(), "kein Befehl offen")
	assert_eq(s.get_grenade_count(), 1, "Granate bleibt")
	s.get_grenadier()._count = 0
	assert_false(s.order_grenade(s.global_position + Vector3(0, 0, -20)), "ohne Granate: abgelehnt")


func test_new_move_or_halt_cancels_ordered_grenade() -> void:
	var s: Soldier = squad.alive_soldiers()[0]
	var reach := s.get_grenadier().get_data().max_throw_range
	assert_true(s.order_grenade(s.global_position + Vector3(0, 0, -(reach + 15.0))), "Befehl angenommen")
	assert_true(s.get_grenadier().has_order(), "Wurf steht an")
	s.move_to(s.global_position + Vector3(10, 0, 0), Vector3.FORWARD)
	assert_false(s.get_grenadier().has_order(), "neuer Marsch verwirft den Wurf")
	assert_true(s.order_grenade(s.global_position + Vector3(0, 0, -(reach + 15.0))), "erneut befohlen")
	s.halt()
	assert_false(s.get_grenadier().has_order(), "Halt verwirft den Wurf")
	var w := watch(GameEvents.grenade_thrown)
	await wait_seconds(1.5)
	assert_eq(w["count"], 0, "es fliegt nichts")


func test_squad_grenade_sends_one_thrower_nearest_to_target() -> void:
	var members := squad.alive_soldiers()
	var point := squad.get_center() + Vector3(0, 0, -25)
	var nearest: Soldier = null
	for s in members:
		if nearest == null or s.global_position.distance_to(point) < nearest.global_position.distance_to(point):
			nearest = s
	var w := watch(GameEvents.grenade_thrown)
	squad.as_order_receiver().receive_grenade(point)
	assert_true(nearest.get_grenadier().has_order() or nearest.get_grenadier().is_throwing(), "der Nächste wirft")
	await wait_until(func() -> bool: return w["count"] > 0, 3.0)
	await wait_seconds(1.0)
	assert_eq(w["count"], 1, "nur ein Werfer je Trupp")
	assert_eq(w["args"][0][0], nearest, "der Soldat nächst dem Ziel")
	assert_false(nearest.is_detached(), "Truppbefehl setzt niemanden eigenständig")


func test_squad_grenade_skips_detached_and_empty() -> void:
	var members := squad.alive_soldiers()
	var point := squad.get_center() + Vector3(0, 0, -25)
	for s in members:
		if s != members[5]:
			s.get_grenadier()._count = 0
	squad.set_member_detached(members[5], true)
	assert_false(squad.execute_grenade(point), "nur der Eigenständige hat noch eine: niemand wirft")
	squad.set_member_detached(members[5], false)
	assert_true(squad.execute_grenade(point), "eingegliedert wirft er")
	assert_true(members[5].get_grenadier().has_order() or members[5].get_grenadier().is_throwing(), "der mit Granate")


func test_single_grenade_detaches_only_when_accepted() -> void:
	var s: Soldier = squad.alive_soldiers()[0]
	var adapter := SoldierOrderAdapter.new(s)
	adapter.receive_grenade(s.global_position + Vector3(0, 0, -2))
	assert_false(s.is_detached(), "zu nah: Befehl abgelehnt, Soldat bleibt im Trupp")
	adapter.receive_grenade(s.global_position + Vector3(0, 0, -20))
	assert_true(s.is_detached(), "angenommener Einzelbefehl setzt eigenständig")
	assert_true(s.get_grenadier().has_order() or s.get_grenadier().is_throwing(), "der Wurf steht an")


func test_grenade_command_reaches_every_selected_single() -> void:
	var a: Soldier = squad.alive_soldiers()[0]
	var b: Soldier = squad.alive_soldiers()[1]
	var sel := SelectionModel.new()
	sel.set_selection([] as Array[Squad], [a, b] as Array[Soldier])
	var point := squad.get_center() + Vector3(0, 0, -25)
	var command := GrenadeCommand.new(point)
	assert_eq(command.get_order_kind(), &"grenade", "Art grenade")
	assert_eq(command.get_order_position(sel.as_order_receiver()), point, "Ort ist das Ziel")
	var w := watch(GameEvents.grenade_thrown)
	CommandInvoker.new().execute(command, sel.as_order_receiver())
	await wait_until(func() -> bool: return w["count"] >= 2, 3.0)
	assert_eq(w["count"], 2, "jeder einzeln Gewählte wirft selbst")


# ================================================================ Aufstellung halten

func test_singles_keep_their_shape_when_moving() -> void:
	var a: Soldier = squad.alive_soldiers()[0]
	var b: Soldier = squad.alive_soldiers()[1]
	var c: Soldier = squad.alive_soldiers()[2]
	sandbox.place(a, Vector3(0, 0, 100))
	sandbox.place(b, Vector3(4, 0, 104))
	sandbox.place(c, Vector3(-3, 0, 96))
	var center := (a.global_position + b.global_position + c.global_position) / 3.0
	var sel := SelectionModel.new()
	sel.set_selection([] as Array[Squad], [a, b, c] as Array[Soldier])
	var target := Vector3(20, 0, 50)
	sel.as_order_receiver().receive_move(target, Vector3.FORWARD, false, false)
	for s: Soldier in [a, b, c]:
		var expected := target + (s.global_position - center) * Vector3(1, 0, 1)
		var destination := s.get_motor().get_destination()
		assert_almost(destination.x, expected.x, 0.01, "Versatz bleibt (x)")
		assert_almost(destination.z, expected.z, 0.01, "Versatz bleibt (z)")


func test_scattered_singles_are_fanned_out() -> void:
	var a: Soldier = squad.alive_soldiers()[0]
	var b: Soldier = squad.alive_soldiers()[1]
	sandbox.place(a, Vector3(-30, 0, 100))
	sandbox.place(b, Vector3(30, 0, 100))
	var sel := SelectionModel.new()
	sel.set_selection([] as Array[Squad], [a, b] as Array[Soldier])
	sel.as_order_receiver().receive_move(Vector3(0, 0, 40), Vector3.FORWARD, false, false)
	var xs: Array[float] = [a.get_motor().get_destination().x, b.get_motor().get_destination().x]
	xs.sort()
	assert_almost(xs[1] - xs[0], SelectionModel.SOLDIER_SPACING, 0.01, "weit verstreut: 2,5 m aufgefächert")
	assert_almost((xs[0] + xs[1]) / 2.0, 0.0, 0.01, "um das Ziel zentriert")


func test_squads_are_still_fanned_out() -> void:
	var group := OrderGroup.new(18.0)
	assert_false(group.keep_shape, "Gruppen fächern standardmäßig auf")
	var sel := SelectionModel.new()
	sel.set_squads([squad] as Array[Squad])
	assert_false((sel.as_order_receiver() as OrderGroup).keep_shape, "die Truppgruppe fächert auf")


# ================================================================ Eingaben und Hilfe

func test_input_actions_and_help_text() -> void:
	assert_true(InputMap.has_action(&"face_order"), "Aktion Ausrichten")
	assert_true(InputMap.has_action(&"grenade_order"), "Aktion Handgranate")
	assert_true(PlayerController.PENDING_ORDERS.has(&"face"), "Ausrichten wartet auf Linksklick")
	assert_true(PlayerController.PENDING_ORDERS.has(&"grenade"), "Handgranate wartet auf Linksklick")
	assert_true(HelpPanel.HELP_TEXT.contains("Strg + Rechtsklick oder T"), "Hilfe nennt Ausrichten")
	assert_true(HelpPanel.HELP_TEXT.contains("G, dann Linksklick"), "Hilfe nennt Handgranate")
	assert_true(HelpPanel.HELP_TEXT.contains("Alt + Klick"), "Hilfe nennt Alt + Klick")
	for id: StringName in [&"face", &"grenade"]:
		assert_true(CommandIcons.has_icon(id), "Piktogramm %s" % id)
		assert_true(CommandBar.BUTTON_NAMES.has(id), "Knopfname %s" % id)
		assert_true(CommandBar.PENDING_HINTS.has(id), "Hinweis %s" % id)
