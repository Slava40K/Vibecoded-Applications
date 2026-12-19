extends "res://tests/integration/qa_scene_case.gd"
## Integrationstests für die Befehlsleiste (CommandBar) im Zusammenspiel mit dem
## PlayerController: Knöpfe lösen die richtigen Befehle aus, der Zustand folgt der Auswahl.
##
## Spezifikation (docs/ARCHITEKTUR.md „Befehlsleiste“; Doc-Kommentar in
## scripts/ui/command_bar.gd): Bewegen, Rennen, Angreifen (warten auf Linksklick,
## Rechtsklick oder Esc bricht ab), Halt, Feuer halten, Stehen, Hocken, Liegen, Auto,
## Eingliedern. Meldet Wünsche an PlayerController.request_*.

const BUTTONS: PackedStringArray = ["Bewegen", "Rennen", "Angreifen", "Halt", "Feuer halten",
		"Stehen", "Hocken", "Liegen", "Auto", "Eingliedern"]

var squad: Squad
var enemies: Squad
var bar: CommandBar
var selection: SelectionModel
var issued: Dictionary


func before_each() -> void:
	await super()
	blind_vision()
	add_camera(Vector3.ZERO, 80.0)
	squad = sandbox.spawn_squad("1. Trupp", Faction.Id.GERMAN, Vector3(0, 0, 30), Vector3.FORWARD, 8, true, false)
	enemies = sandbox.spawn_squad("Feind 1", Faction.Id.SOVIET, Vector3(0, 0, -30), Vector3.BACK)
	await add_player_rig()
	bar = command_bar()
	selection = controller.get_selection()
	issued = watch(GameEvents.order_issued)


func after_each() -> void:
	if is_instance_valid(controller):
		controller.get_selection().clear()
	await super()


func _last_command() -> UnitCommand:
	var history := controller.get_invoker().get_history()
	return history.back() if not history.is_empty() else null


func _info() -> String:
	return bar._info.text


# ---------------------------------------------------------------- Aufbau

func test_bar_has_all_buttons() -> void:
	assert_eq(String(bar.name), "CommandBar", "Knotenname")
	for text in BUTTONS:
		assert_not_null(bar_button(text), "Knopf „%s“ vorhanden" % text)
	assert_eq(bar._all_buttons.size(), BUTTONS.size(), "genau zehn Knöpfe")
	for button in bar._all_buttons:
		assert_false(button.tooltip_text.is_empty(), "Knopf „%s“ hat einen Hinweistext" % button.text)
		assert_eq(button.focus_mode, Control.FOCUS_NONE, "Knopf „%s“ nimmt der Karte keine Tasten weg" % button.text)
	assert_eq(bar.mouse_filter, Control.MOUSE_FILTER_STOP, "Klicks auf die Leiste gehen nicht in die Welt")


func test_bar_sits_bottom_right() -> void:
	await wait_frames(2)
	var screen := get_viewport().get_visible_rect().size
	var rect := bar.get_global_rect()
	assert_true(rect.size.x > 0.0 and rect.size.y > 0.0, "Leiste hat eine Größe (%s)" % rect.size)
	assert_almost(rect.end.x, screen.x - CommandBar.MARGIN, 1.0, "rechter Rand mit Abstand zum Bildschirmrand")
	assert_almost(rect.end.y, screen.y - CommandBar.MARGIN, 1.0, "unterer Rand mit Abstand zum Bildschirmrand")
	assert_true(rect.position.x > screen.x / 2.0, "in der rechten Bildschirmhälfte")
	assert_true(rect.position.y > screen.y / 2.0, "in der unteren Bildschirmhälfte")


# ---------------------------------------------------------------- Zustand folgt der Auswahl

func test_buttons_are_disabled_without_selection() -> void:
	for button in bar._all_buttons:
		assert_true(button.disabled, "ohne Auswahl ist „%s“ gesperrt" % button.text)
	assert_eq(_info(), "Auswahl: Nichts ausgewählt", "Infozeile ohne Auswahl")


func test_buttons_are_enabled_with_selection() -> void:
	selection.select_only(squad)
	for button in bar._all_buttons:
		assert_false(button.disabled, "mit Auswahl ist „%s“ bedienbar" % button.text)
	assert_eq(_info(), "Auswahl: 1. Trupp", "Infozeile nennt den Trupp")
	selection.clear()
	for button in bar._all_buttons:
		assert_true(button.disabled, "nach dem Abwählen ist „%s“ wieder gesperrt" % button.text)
	assert_eq(_info(), "Auswahl: Nichts ausgewählt", "Infozeile wieder leer")


func test_info_line_describes_single_soldier() -> void:
	var soldier := squad.alive_soldiers()[3]
	selection.select_soldier_only(soldier)
	assert_eq(_info(), "Auswahl: Schütze (1. Trupp)", "Infozeile nennt Rolle und Trupp")
	assert_false(bar_button("Halt").disabled, "auch für einen einzelnen Soldaten bedienbar")


func test_disabled_buttons_give_no_orders() -> void:
	for text in BUTTONS:
		press(text)
	assert_eq(issued["count"], 0, "ohne Auswahl kein Befehl")
	assert_eq(controller.get_pending_order(), &"", "und kein wartender Befehl")


func test_no_order_for_wiped_out_selected_squad() -> void:
	selection.select_only(squad)
	for soldier in squad.alive_soldiers():
		kill(soldier)
	press("Liegen")
	assert_eq(issued["count"], 0, "an einen aufgeriebenen Trupp geht kein Befehl")


# ---------------------------------------------------------------- Haltung

func test_stance_buttons() -> void:
	selection.select_only(squad)
	var expected := {"Liegen": Stance.Id.PRONE, "Hocken": Stance.Id.CROUCH, "Stehen": Stance.Id.STAND}
	for text: String in expected:
		press(text)
		await wait_frames(2)
		var command := _last_command() as StanceCommand
		assert_not_null(command, "„%s“ erteilt einen Haltungsbefehl" % text)
		if command:
			assert_eq(command.stance, expected[text], "„%s“: richtige Haltung" % text)
		for soldier in squad.alive_soldiers():
			assert_eq(soldier.get_stance(), expected[text], "„%s“: %s folgt" % [text, soldier.name])
	assert_eq(issued["count"], 3, "drei Befehle gemeldet")
	for args: Array in issued["args"]:
		assert_eq(args[0], &"stance", "Befehlsart stance")


func test_auto_button_clears_stance_order() -> void:
	selection.select_only(squad)
	press("Liegen")
	await wait_frames(2)
	assert_true(squad.alive_soldiers()[0].get_posture().has_override(), "Vorbedingung: Haltung vorgegeben")
	press("Auto")
	await wait_frames(2)
	var command := _last_command() as StanceCommand
	assert_true(command != null and command.stance == Stance.AUTOMATIC, "„Auto“ erteilt den Befehl „automatisch“")
	for soldier in squad.alive_soldiers():
		assert_false(soldier.get_posture().has_override(), "%s wählt die Haltung wieder selbst" % soldier.name)
		assert_eq(soldier.get_stance(), Stance.Id.STAND, "%s steht im offenen Gelände wieder" % soldier.name)


# ---------------------------------------------------------------- Halt, Feuer halten, Eingliedern

func test_halt_button() -> void:
	selection.select_only(squad)
	squad.execute_move(Vector3(0, 0, -10), Vector3.FORWARD, false)
	await wait_seconds(0.5)
	press("Halt")
	assert_true(_last_command() is StopCommand, "„Halt“ erteilt einen StopCommand")
	for soldier in squad.alive_soldiers():
		assert_false(soldier.is_moving(), "%s bleibt stehen" % soldier.name)
	assert_eq(issued["args"].back()[0], &"stop", "order_issued: stop")


func test_hold_fire_button_toggles() -> void:
	selection.select_only(squad)
	assert_false(squad.is_holding_fire(), "Vorbedingung: Feuer frei")
	press("Feuer halten")
	assert_true(squad.is_holding_fire(), "„Feuer halten“ schaltet ein")
	var command := _last_command() as FireModeCommand
	assert_true(command != null and command.hold, "FireModeCommand(halten)")
	await wait_frames(2)
	assert_true(bar_button("Feuer halten").button_pressed, "Knopf zeigt den Zustand")
	press("Feuer halten")
	assert_false(squad.is_holding_fire(), "erneut: Feuer frei")
	await wait_frames(2)
	assert_false(bar_button("Feuer halten").button_pressed, "Knopf wieder gelöst")
	assert_eq(issued["args"][0][0], &"hold_fire", "order_issued: hold_fire")
	assert_eq(issued["args"][1][0], &"fire_at_will", "order_issued: fire_at_will")


func test_hold_fire_button_follows_state_changed_elsewhere() -> void:
	selection.select_only(squad)
	await wait_frames(2)
	assert_false(bar_button("Feuer halten").button_pressed, "Vorbedingung: gelöst")
	key(KEY_H)
	await wait_frames(2)
	assert_true(bar_button("Feuer halten").button_pressed, "Taste H: Knopf folgt")
	squad.execute_fire_mode(false)
	await wait_frames(2)
	assert_false(bar_button("Feuer halten").button_pressed, "Änderung am Trupp: Knopf folgt")
	squad.execute_fire_mode(true)
	selection.clear()
	await wait_frames(2)
	assert_false(bar_button("Feuer halten").button_pressed, "ohne Auswahl ist der Knopf gelöst")


func test_hold_fire_button_with_mixed_selection() -> void:
	var second := sandbox.spawn_squad("2. Trupp", Faction.Id.GERMAN, Vector3(40, 0, 30), Vector3.FORWARD, 8, true, true)
	selection.set_squads([squad, second] as Array[Squad])
	await wait_frames(2)
	assert_false(bar_button("Feuer halten").button_pressed, "gemischt (einer hält, einer nicht): Knopf gelöst")
	press("Feuer halten")
	assert_true(squad.is_holding_fire() and second.is_holding_fire(), "gemischt → alle halten Feuer")
	await wait_frames(2)
	assert_true(bar_button("Feuer halten").button_pressed, "Knopf gedrückt, wenn alle halten")


func test_rejoin_button() -> void:
	var soldier := squad.alive_soldiers()[3]
	squad.set_member_detached(soldier, true)
	selection.select_soldier_only(soldier)
	press("Eingliedern")
	assert_true(_last_command() is RejoinCommand, "„Eingliedern“ erteilt einen RejoinCommand")
	assert_false(soldier.is_detached(), "der Soldat folgt wieder seinem Trupp")
	assert_eq(issued["args"].back()[0], &"rejoin", "order_issued: rejoin")


# ---------------------------------------------------------------- Befehle mit Ziel

func test_move_button_waits_for_target() -> void:
	selection.select_only(squad)
	press("Bewegen")
	assert_eq(controller.get_pending_order(), &"move", "„Bewegen“ wartet auf ein Ziel")
	assert_true(bar_button("Bewegen").button_pressed, "Knopf ist markiert")
	assert_false(bar_button("Rennen").button_pressed, "die anderen nicht")
	assert_eq(_info(), CommandBar.PENDING_HINTS[&"move"], "Infozeile zeigt den Hinweis")
	assert_true(_info().contains("Linksklick"), "Hinweis nennt den Linksklick")
	assert_eq(issued["count"], 0, "noch kein Befehl")
	click(MOUSE_BUTTON_LEFT, screen_of_ground(Vector3(20, 0, 0)))
	var command := _last_command() as MoveCommand
	assert_true(command != null and not command.run, "Linksklick: MoveCommand (gehen)")
	if command:
		assert_almost(command.target, Vector3(20, 0, 0), 1.0, "Ziel am Klickpunkt")
	assert_false(bar_button("Bewegen").button_pressed, "Markierung gelöst")
	assert_eq(_info(), "Auswahl: 1. Trupp", "Infozeile zeigt wieder die Auswahl")
	assert_true(squad.alive_soldiers()[0].is_moving(), "der Trupp marschiert")


func test_run_button_waits_for_target_and_runs() -> void:
	selection.select_only(squad)
	press("Rennen")
	assert_eq(controller.get_pending_order(), &"run", "„Rennen“ wartet auf ein Ziel")
	assert_true(bar_button("Rennen").button_pressed, "Knopf ist markiert")
	assert_eq(_info(), CommandBar.PENDING_HINTS[&"run"], "Hinweis für Rennen")
	click(MOUSE_BUTTON_LEFT, screen_of_ground(Vector3(20, 0, 0)))
	var command := _last_command() as MoveCommand
	assert_true(command != null and command.run, "Linksklick: MoveCommand mit run")
	assert_eq(issued["args"].back()[0], &"run", "order_issued: run")
	for soldier in squad.alive_soldiers():
		assert_true(soldier.is_running(), "%s rennt" % soldier.name)
	assert_false(bar_button("Rennen").button_pressed, "Markierung gelöst")


func test_attack_button_waits_for_enemy() -> void:
	VisionService.set_detection_model(RealisticDetection.new())
	squad.execute_fire_mode(true)
	selection.select_only(squad)
	var foe := enemies.alive_soldiers()[3]
	assert_true(await wait_seen(squad.alive_soldiers()[0], foe), "Vorbedingung: Gegner entdeckt")
	press("Angreifen")
	assert_eq(controller.get_pending_order(), &"attack", "„Angreifen“ wartet auf ein Ziel")
	assert_true(bar_button("Angreifen").button_pressed, "Knopf ist markiert")
	assert_eq(_info(), CommandBar.PENDING_HINTS[&"attack"], "Hinweis für Angreifen")
	click(MOUSE_BUTTON_LEFT, screen_of(foe))
	var command := _last_command() as AttackCommand
	assert_true(command != null and command.get_target() == enemies, "Klick auf den Feind: AttackCommand auf seinen Trupp")
	assert_eq(squad.get_focus_target(), enemies, "Zieltrupp gesetzt")
	assert_false(bar_button("Angreifen").button_pressed, "Markierung gelöst")
	squad.execute_fire_mode(true)


func test_pressing_pending_button_again_cancels() -> void:
	selection.select_only(squad)
	press("Bewegen")
	press("Bewegen")
	assert_eq(controller.get_pending_order(), &"", "zweiter Druck bricht ab")
	assert_false(bar_button("Bewegen").button_pressed, "Markierung gelöst")
	assert_eq(_info(), "Auswahl: 1. Trupp", "Infozeile zeigt wieder die Auswahl")


func test_switching_pending_button() -> void:
	selection.select_only(squad)
	press("Bewegen")
	press("Angreifen")
	assert_eq(controller.get_pending_order(), &"attack", "der neue Befehl ersetzt den wartenden")
	assert_true(bar_button("Angreifen").button_pressed, "„Angreifen“ markiert")
	assert_false(bar_button("Bewegen").button_pressed, "„Bewegen“ gelöst")


func test_pending_button_is_released_by_escape_and_right_click() -> void:
	selection.select_only(squad)
	press("Rennen")
	key(KEY_ESCAPE)
	assert_false(bar_button("Rennen").button_pressed, "Esc löst die Markierung")
	assert_eq(_info(), "Auswahl: 1. Trupp", "Infozeile zeigt wieder die Auswahl")
	press("Angreifen")
	click(MOUSE_BUTTON_RIGHT, screen_of_ground(Vector3(20, 0, 0)))
	assert_false(bar_button("Angreifen").button_pressed, "Rechtsklick löst die Markierung")
	assert_eq(issued["count"], 0, "Abbrechen erteilt keinen Befehl")


func test_immediate_buttons_do_not_start_pending_order() -> void:
	selection.select_only(squad)
	for text: String in ["Halt", "Feuer halten", "Stehen", "Hocken", "Liegen", "Auto", "Eingliedern"]:
		press(text)
		assert_eq(controller.get_pending_order(), &"", "„%s“ wirkt sofort und wartet auf kein Ziel" % text)
	squad.execute_fire_mode(true)
