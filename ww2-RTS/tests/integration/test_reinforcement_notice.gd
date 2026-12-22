extends "res://tests/framework/integration_case.gd"
## Meldung beim Eintreffen von Verstärkungen (21.12.2026): [ReinforcementNotice]
## zeigt "Verstärkung bereit: …", wenn ein angeforderter Trupp oder Panzer des
## Spielers am Verstärkungspunkt eintrifft, nicht für den Gegner und nicht für
## die Starttrupps, und blendet die Meldung nach einigen Sekunden aus.
## Spezifikation: Wunsch des Nutzers vom 21.12.2026 ("Es fehlt noch ein
## Feedback sobald Verstärkungen eintreffen. Ein einfaches 'Verstärkungen sind
## bereit' oder sowas reicht.").

const GERMAN := Faction.Id.GERMAN
const SOVIET := Faction.Id.SOVIET
const PLAYER_SPAWN := Vector3(0, 0, 150)
const ENEMY_SPAWN := Vector3(0, 0, -150)

var _manager: ReinforcementManager
var _notice: ReinforcementNotice
var _units: Node3D


func get_timeout_seconds() -> float:
	return 60.0


func after_each() -> void:
	for node in get_tree().get_nodes_in_group(TankController.GROUP):
		node.free()
	if is_instance_valid(_notice):
		_notice.free()
	if is_instance_valid(_manager):
		_manager.free()
	_notice = null
	_manager = null
	await super.after_each()


## Verstärkungssystem und Meldung in der Testwelt; der Spieler ist deutsch.
func _setup() -> void:
	_units = Node3D.new()
	_units.name = "Units"
	sandbox.add_child(_units)
	_manager = ReinforcementManager.new()
	_manager.setup(_units, GERMAN)
	_manager.income_rule = FlagIncomeRule.new(0.0, 0.0)  # kein Ertrag (seit 22.12.2026 über die Ertragsregel)
	sandbox.add_child(_manager)
	_manager.set_spawn_points(GERMAN, [[PLAYER_SPAWN, Vector3(0, 0, -1)]])
	_manager.set_spawn_points(SOVIET, [[ENEMY_SPAWN, Vector3(0, 0, 1)]])
	_notice = ReinforcementNotice.new(GERMAN)
	add_child(_notice)


## Lässt alle angeforderten Einheiten sofort eintreffen.
func _deliver_now() -> void:
	_manager._physics_process(_manager.tank_delivery_time + 1.0)
	await wait_frames(3)


func test_notice_is_hidden_until_something_arrives() -> void:
	_setup()
	await wait_frames(2)
	assert_false(_notice.visible, "ohne Verstärkung keine Meldung")
	assert_eq(_notice.get_messages().size(), 0)


func test_arriving_player_squad_shows_notice_with_squad_name() -> void:
	_setup()
	_manager.add_points(GERMAN, 1000.0)
	assert_true(_manager.request(GERMAN, &"rifle"), "Trupp angefordert")
	await wait_frames(2)
	assert_false(_notice.visible, "angefordert, aber noch nicht da: keine Meldung")
	await _deliver_now()
	assert_true(_notice.visible, "Meldung sichtbar")
	var squad: Squad = SquadRegistry.get_squads_of(GERMAN).back()
	assert_eq(_notice.get_messages(), PackedStringArray(["Verstärkung bereit: %s" % squad.get_display_name()]))
	assert_true(_notice.text.begins_with("Verstärkung bereit"), "Text steht im Label")


func test_arriving_player_tank_shows_notice_with_tank_name() -> void:
	_setup()
	_manager.add_points(GERMAN, 1000.0)
	assert_true(_manager.request(GERMAN, &"panzer4"), "Panzer angefordert")
	await _deliver_now()
	assert_eq(_notice.get_messages(), PackedStringArray(["Verstärkung bereit: Panzer IV"]), "Panzer wird gemeldet")
	assert_true(_notice.visible)


func test_enemy_reinforcements_are_not_announced() -> void:
	_setup()
	_manager.add_points(SOVIET, 1000.0)
	assert_true(_manager.request(SOVIET, &"rifle"))
	assert_true(_manager.request(SOVIET, &"t34"))
	await _deliver_now()
	assert_false(_notice.visible, "gegnerische Verstärkung bleibt geheim")
	assert_eq(_notice.get_messages().size(), 0)


func test_start_squads_are_not_announced() -> void:
	_setup()
	_manager.spawn_now(GERMAN, &"rifle", PLAYER_SPAWN, Vector3(0, 0, -1))
	await wait_frames(2)
	assert_false(_notice.visible, "Starttrupps sind keine Verstärkung")


func test_several_arrivals_stack_up_to_the_limit() -> void:
	_setup()
	for i in ReinforcementNotice.MAX_LINES + 1:
		_notice.show_message("Meldung %d" % i)
	var messages := _notice.get_messages()
	assert_eq(messages.size(), ReinforcementNotice.MAX_LINES, "höchstens MAX_LINES Zeilen")
	assert_eq(messages[messages.size() - 1], "Meldung %d" % ReinforcementNotice.MAX_LINES, "neueste unten")
	assert_eq(messages[0], "Meldung 1", "älteste fällt weg")


func test_notice_fades_out_after_show_time() -> void:
	_setup()
	_notice.show_message("Verstärkung bereit: Test")
	_notice._process(ReinforcementNotice.SHOW_TIME * 0.5)
	assert_true(_notice.visible, "steht noch")
	assert_almost(_notice.modulate.a, 1.0, 0.001, "noch voll sichtbar")
	_notice._process(ReinforcementNotice.SHOW_TIME * 0.5 + ReinforcementNotice.FADE_TIME * 0.5)
	assert_between(_notice.modulate.a, 0.01, 0.99, "blendet aus")
	_notice._process(ReinforcementNotice.FADE_TIME)
	assert_false(_notice.visible, "danach verschwunden")


func test_notice_does_not_block_clicks() -> void:
	_setup()
	assert_eq(_notice.mouse_filter, Control.MOUSE_FILTER_IGNORE, "Klicks gehen durch")


func test_tank_name_covers_all_tank_types() -> void:
	for type in TankTypes.all():
		assert_eq(ReinforcementNotice.tank_name(type.kind), type.short_name)
