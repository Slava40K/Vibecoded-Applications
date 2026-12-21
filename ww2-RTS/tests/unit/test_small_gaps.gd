extends "res://tests/framework/test_case.gd"
## Block H: kleinere Lücken ohne Spielwelt (OrderGroup, Halt/Eingliedern,
## Auswahlring, Tastenbelegung laut README, Randscrollen).

class FakeReceiver extends OrderReceiver:
	var calls: Array = []
	var empty: bool = false
	func receive_move(_t: Vector3, _f: Vector3, _c: bool, _r: bool) -> void:
		calls.append("move")
	func receive_stop() -> void:
		calls.append("stop")
	func receive_rejoin() -> void:
		calls.append("rejoin")
	func receive_stance(_s: int) -> void:
		calls.append("stance")
	func receive_attack(_t: Squad) -> void:
		calls.append("attack")
	func receive_fire_mode(_h: bool) -> void:
		calls.append("fire_mode")
	func is_holding_fire() -> bool:
		return false
	func get_faction() -> Faction.Id:
		return Faction.Id.SOVIET
	func get_center() -> Vector3:
		return Vector3(4, 0, 2)
	func get_default_facing() -> Vector3:
		return Vector3.FORWARD
	func is_empty() -> bool:
		return empty


## Tasten, die README.md im Abschnitt „Steuerung" nennt: Text im README → Taste.
const README_KEYS: Dictionary = {
	"WASD": [KEY_W, KEY_A, KEY_S, KEY_D],
	"Pfeiltasten": [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT],
	"Shift = schneller": [KEY_SHIFT],
	"Q / E": [KEY_Q, KEY_E],
	"1 bis 6 wählt Trupp": [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6],
	"B: Feldstellung bauen": [KEY_B],
	"N: Bäume und Zäune räumen": [KEY_N],
	"V / C / X": [KEY_V, KEY_C, KEY_X],
	"H: Feuer halten": [KEY_H],
	"F1: Hilfe": [KEY_F1],
	"Esc bricht": [KEY_ESCAPE],
	"mit R oder": [KEY_R],
	"F8": [KEY_F8],
}


func _action_for_key(key: Key) -> StringName:
	for action in InputMap.get_actions():
		if String(action).begins_with("ui_"):
			continue
		for event in InputMap.action_get_events(action):
			var k := event as InputEventKey
			if k and (k.physical_keycode == key or k.keycode == key):
				return action
	return &""


# --- OrderGroup ----------------------------------------------------------------

func test_group_stop_reaches_all_members() -> void:
	var a := FakeReceiver.new()
	var b := FakeReceiver.new()
	var group := OrderGroup.new()
	group.add(a)
	group.add(b)
	group.receive_stop()
	assert_eq(a.calls, ["stop"], "erstes Mitglied hält")
	assert_eq(b.calls, ["stop"], "zweites Mitglied hält")


func test_group_rejoin_reaches_all_members() -> void:
	var a := FakeReceiver.new()
	var b := FakeReceiver.new()
	var group := OrderGroup.new()
	group.add(a)
	group.add(b)
	group.receive_rejoin()
	assert_eq(a.calls, ["rejoin"], "erstes Mitglied gliedert ein")
	assert_eq(b.calls, ["rejoin"], "zweites Mitglied gliedert ein")


func test_nested_group_passes_stop_and_rejoin_down() -> void:
	var leaf := FakeReceiver.new()
	var inner := OrderGroup.new(2.5)
	inner.add(leaf)
	var outer := OrderGroup.new()
	outer.add(inner)
	outer.receive_stop()
	outer.receive_rejoin()
	assert_eq(leaf.calls, ["stop", "rejoin"], "verschachtelte Gruppe reicht beide Befehle durch")
	assert_almost(inner.lateral_spacing, 2.5, 0.001, "eigener Abstand der Untergruppe")
	assert_almost(outer.lateral_spacing, 18.0, 0.001, "Standardabstand 18 m")


func test_empty_group_stop_and_rejoin_are_safe() -> void:
	var group := OrderGroup.new()
	group.receive_stop()
	group.receive_rejoin()
	assert_true(group.is_empty(), "leere Gruppe bleibt leer")
	assert_eq(group.size(), 0, "keine Mitglieder")


func test_removed_member_gets_no_orders() -> void:
	var a := FakeReceiver.new()
	var group := OrderGroup.new()
	group.add(a)
	group.remove(a)
	group.receive_stop()
	assert_eq(a.calls.size(), 0, "entferntes Mitglied bekommt nichts")


# --- StopCommand und RejoinCommand ------------------------------------------------

func test_stop_command() -> void:
	var command := StopCommand.new()
	var r := FakeReceiver.new()
	command.execute(r)
	assert_eq(r.calls, ["stop"], "ruft receive_stop")
	assert_eq(command.get_order_kind(), &"stop", "Befehlsart stop")
	assert_eq(command.describe(), "Halt", "Beschreibung")
	assert_true(command.is_executable(), "immer ausführbar")
	assert_eq(command.get_order_position(r), Vector3(4, 0, 2), "Ort = Mittelpunkt des Empfängers")


func test_rejoin_command() -> void:
	var command := RejoinCommand.new()
	var r := FakeReceiver.new()
	command.execute(r)
	assert_eq(r.calls, ["rejoin"], "ruft receive_rejoin")
	assert_eq(command.get_order_kind(), &"rejoin", "Befehlsart rejoin")
	assert_eq(command.describe(), "Eingliedern", "Beschreibung")
	assert_true(command.is_executable(), "immer ausführbar")


func test_invoker_runs_stop_and_rejoin() -> void:
	var invoker := CommandInvoker.new()
	var r := FakeReceiver.new()
	var executed := watch(invoker.command_executed)
	var issued := watch(GameEvents.order_issued)
	invoker.execute(StopCommand.new(), r)
	invoker.execute(RejoinCommand.new(), r)
	assert_eq(r.calls, ["stop", "rejoin"], "beide ausgeführt")
	assert_eq(executed.count, 2, "command_executed je Befehl")
	assert_eq(issued.args[0][0], &"stop", "order_issued stop")
	assert_eq(issued.args[1][0], &"rejoin", "order_issued rejoin")
	assert_eq(issued.args[1][1], Faction.Id.SOVIET, "Partei des Empfängers")
	r.empty = true
	invoker.execute(StopCommand.new(), r)
	assert_eq(executed.count, 2, "leerer Empfänger: nichts")
	assert_eq(invoker.get_history().size(), 2, "Verlauf enthält nur ausgeführte Befehle")


# --- SelectionRing -----------------------------------------------------------------

func test_selection_ring() -> void:
	var ring := SelectionRing.new()
	assert_false(ring.visible, "anfangs unsichtbar")
	assert_not_null(ring.mesh, "hat ein Netz")
	var material := (ring.mesh as TorusMesh).material as StandardMaterial3D
	assert_eq(material.albedo_color, SelectionRing.COLOR, "grün im Trupp")
	ring.set_shown(true)
	assert_true(ring.visible, "eingeblendet")
	ring.set_detached(true)
	assert_eq(material.albedo_color, SelectionRing.DETACHED_COLOR, "hellblau für Eigenständige")
	assert_true(SelectionRing.DETACHED_COLOR.b > SelectionRing.DETACHED_COLOR.r, "die Farbe ist bläulich")
	ring.set_detached(false)
	assert_eq(material.albedo_color, SelectionRing.COLOR, "zurück auf grün")
	ring.set_shown(false)
	assert_false(ring.visible, "ausgeblendet")
	assert_ne(SelectionRing.COLOR, SelectionRing.DETACHED_COLOR, "die Farben unterscheiden sich")
	ring.free()


# --- InputSetup --------------------------------------------------------------------

func test_every_key_action_is_registered() -> void:
	for action: String in InputSetup.KEY_ACTIONS:
		assert_true(InputMap.has_action(action), "Aktion registriert: %s" % action)
		var keys: Array = InputSetup.KEY_ACTIONS[action]
		assert_eq(InputMap.action_get_events(action).size(), keys.size(), "alle Tasten von %s belegt" % action)


func test_every_key_named_in_readme_has_an_action() -> void:
	var readme := FileAccess.get_file_as_string("res://README.md")
	assert_false(readme.is_empty(), "README.md lesbar")
	for phrase: String in README_KEYS:
		assert_true(readme.contains(phrase), "README nennt weiterhin „%s“ (sonst Test anpassen)" % phrase)
		for key: Key in README_KEYS[phrase]:
			assert_ne(_action_for_key(key), &"", "Taste %s (README: „%s“) hat eine Aktion" % [OS.get_keycode_string(key), phrase])


func test_no_key_is_bound_to_two_actions() -> void:
	var seen: Dictionary = {}
	for action: String in InputSetup.KEY_ACTIONS:
		for key: Key in InputSetup.KEY_ACTIONS[action]:
			assert_false(seen.has(key), "Taste %s doppelt belegt: %s und %s" % [OS.get_keycode_string(key), seen.get(key, ""), action])
			seen[key] = action


func test_squad_hotkey_actions() -> void:
	var manager := ReinforcementManager.new()
	assert_eq(InputSetup.SQUAD_HOTKEY_COUNT, manager.max_squads, "eine Schnelltaste je möglichem Trupp (6)")
	manager.free()
	for i in InputSetup.SQUAD_HOTKEY_COUNT:
		assert_true(InputMap.has_action(InputSetup.squad_hotkey_action(i)), "Schnelltaste %d registriert" % (i + 1))
	assert_eq(String(InputSetup.squad_hotkey_action(0)), "select_squad_1", "Zählung beginnt bei 1")


# --- EdgeScroller ------------------------------------------------------------------

func test_edge_scroller_returns_bounded_direction() -> void:
	var scroller := EdgeScroller.new(get_viewport(), 12)
	var input := scroller.get_input()
	assert_between(input.x, -1.0, 1.0, "x zwischen −1 und 1")
	assert_between(input.y, -1.0, 1.0, "y zwischen −1 und 1")
	if not DisplayServer.window_is_focused():
		assert_eq(input, Vector2.ZERO, "ohne Fensterfokus kein Randscrollen")
