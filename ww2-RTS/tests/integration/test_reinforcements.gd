extends "res://tests/framework/integration_case.gd"
## Verstärkungssystem und Trupptypen (seit 21.12.2026) ohne Karte:
## [ReinforcementManager] (Nachschub, Anfordern, Eintreffen, Höchstzahl),
## Zusammenspiel mit [ConquestRules] (mehrere Flaggen, kein Aus mit Nachschub),
## Anzeigen [ObjectiveHud] (drei Flaggen) und [ReinforcementPanel],
## [SquadBuilder] mit Trupptyp und die Wirkung der Trupptypen auf Sicht,
## Treffer, Niederhaltung und Panzerfaust.
## Spezifikation: Klassenbeschreibungen in scripts/objectives, scripts/data,
## README.md ("Trupps und Verstärkung") und HELP_TEXT.

const PLAYER_SPAWN_A: Vector3 = Vector3(-20, 0, 150)
const PLAYER_SPAWN_B: Vector3 = Vector3(20, 0, 150)
const ENEMY_SPAWN: Vector3 = Vector3(0, 0, -150)

var _manager: ReinforcementManager
var _rules: ConquestRules
var _flags: Array[CapturePoint] = []
var _nodes: Array[Node] = []


func before_each() -> void:
	await super.before_each()
	_flags.clear()
	_nodes.clear()


func after_each() -> void:
	get_tree().paused = false
	for node in _nodes + [_rules, _manager] + _flags:
		if is_instance_valid(node):
			node.free()
	_rules = null
	_manager = null
	_flags.clear()
	await super.after_each()


## Verstärkungssystem in der Testwelt; Spieler = Deutsche, zwei Verstärkungspunkte
## für den Spieler, einer für den Gegner (Blick jeweils zum Feind).
func _new_manager(with_spawns: bool = true) -> ReinforcementManager:
	_manager = ReinforcementManager.new()
	_manager.setup(sandbox, Faction.Id.GERMAN)
	if with_spawns:
		_manager.set_spawn_points(Faction.Id.GERMAN, [[PLAYER_SPAWN_A, Vector3.FORWARD], [PLAYER_SPAWN_B, Vector3.FORWARD]])
		_manager.set_spawn_points(Faction.Id.SOVIET, [[ENEMY_SPAWN, Vector3.BACK]])
	sandbox.add_child(_manager)
	return _manager


## Flagge, die [param holder] sicher hält (−1 = neutral); zählt nicht selbst.
func _held_flag(position: Vector3, holder: int, display_name: String = "Flagge") -> CapturePoint:
	var flag := CapturePoint.new()
	flag.display_name = display_name
	sandbox.add_child(flag)
	flag.global_position = position
	flag.set_physics_process(false)
	if holder == Faction.Id.GERMAN:
		flag.set_present(1, 0)
		flag.advance(flag.capture_time * 2.0)
	elif holder == Faction.Id.SOVIET:
		flag.set_present(0, 1)
		flag.advance(flag.capture_time * 2.0)
	flag.set_present(0, 0)
	_flags.append(flag)
	return flag


## Trupp eines Trupptyps über den echten Builder.
func _typed_squad(type_id: StringName, faction: Faction.Id, position: Vector3, facing: Vector3, player: bool = false) -> Squad:
	return SquadBuilder.new().named("%s %d" % [type_id, randi()]).of_faction(faction).player_controlled(player) \
		.facing(facing).of_type(SquadTypes.get_type(type_id)).at(position).build(sandbox)


## Erster Soldat eines Trupps vom Typ [param type_id]; die übrigen werden weit
## weg geparkt und getötet (wie [method lone_soldier]).
func _typed_lone(type_id: StringName, faction: Faction.Id, position: Vector3, facing: Vector3) -> Soldier:
	var squad := _typed_squad(type_id, faction, position, facing)
	squad.execute_fire_mode(true)
	var chosen: Soldier = squad._soldiers[0]
	for s in squad._soldiers:
		if s != chosen:
			sandbox.place(s, Vector3(150, 0, 150 + randf() * 10))
			kill(s)
	sandbox.place(chosen, position)
	return chosen


# --- Nachschubpunkte ------------------------------------------------------------------------

func test_defaults_match_the_help_text() -> void:
	var m := ReinforcementManager.new()
	assert_eq(m.base_points_per_second, 0.5, "Grundnachschub 0,5 je s")
	assert_eq(m.points_per_flag, 1.25, "1,25 je Flagge und s")
	assert_eq(m.delivery_time, 15.0, "Lieferzeit 15 s")
	assert_eq(m.max_squads, 6, "höchstens 6 Trupps")
	assert_eq(m.max_points, 1000.0, "höchstens 1000 Punkte")
	assert_eq(m.start_points, 0.0, "Start ohne Punkte")
	m.free()


func test_income_is_base_plus_held_flags() -> void:
	var m := _new_manager()
	assert_eq(m.get_income(Faction.Id.GERMAN), 0.5, "ohne Flagge nur Grundnachschub")
	_held_flag(Vector3(-50, 0, 0), Faction.Id.GERMAN)
	_held_flag(Vector3(50, 0, 0), Faction.Id.GERMAN)
	_held_flag(Vector3(0, 0, -60), Faction.Id.SOVIET)
	_held_flag(Vector3(0, 0, 60), -1)
	assert_eq(m.get_income(Faction.Id.GERMAN), 0.5 + 2 * 1.25, "zwei Flaggen")
	assert_eq(m.get_income(Faction.Id.SOVIET), 0.5 + 1.25, "eine Flagge")


func test_points_grow_with_income_and_are_capped() -> void:
	var m := _new_manager()
	_held_flag(Vector3(-50, 0, 0), Faction.Id.SOVIET)
	await wait_seconds(4.0)
	assert_between(m.get_points(Faction.Id.GERMAN), 1.9, 2.1, "4 s × 0,5")
	assert_between(m.get_points(Faction.Id.SOVIET), 6.9, 7.1, "4 s × 1,75")
	m.add_points(Faction.Id.GERMAN, 5000.0)
	assert_eq(m.get_points(Faction.Id.GERMAN), m.max_points, "Obergrenze")
	await wait_frames(3)
	assert_eq(m.get_points(Faction.Id.GERMAN), m.max_points, "Nachschub über die Obergrenze geht verloren")
	m.add_points(Faction.Id.GERMAN, -5000.0)
	assert_eq(m.get_points(Faction.Id.GERMAN), 0.0, "nie unter null")


func test_points_changed_fires_on_whole_points() -> void:
	var m := _new_manager()
	var changed := watch(m.points_changed)
	await wait_seconds(4.0)
	var german: Array = changed.args.filter(func(a: Array) -> bool: return a[0] == Faction.Id.GERMAN)
	assert_between(german.size(), 1, 2, "bei 0,5 je s etwa alle 2 s eine Meldung (%d)" % german.size())
	m.add_points(Faction.Id.SOVIET, 3.0)
	assert_eq(changed.args[-1][0], Faction.Id.SOVIET, "Gutschrift wird sofort gemeldet")


# --- Anfordern --------------------------------------------------------------------------------

func test_request_needs_spawn_points_and_enough_points() -> void:
	var m := _new_manager(false)
	m.add_points(Faction.Id.GERMAN, 500.0)
	assert_eq(m.check_request(Faction.Id.GERMAN, &"rifle"), ReinforcementManager.NO_SPAWN, "ohne Verstärkungspunkt")
	m.set_spawn_points(Faction.Id.GERMAN, [[PLAYER_SPAWN_A, Vector3.FORWARD]])
	m.add_points(Faction.Id.GERMAN, -500.0)
	assert_eq(m.check_request(Faction.Id.GERMAN, &"rifle"), ReinforcementManager.NOT_ENOUGH_POINTS, "zu wenig Punkte")
	m.add_points(Faction.Id.GERMAN, 100.0)
	assert_eq(m.check_request(Faction.Id.GERMAN, &"rifle"), ReinforcementManager.OK, "100 Punkte reichen für Schützen")
	assert_eq(m.check_request(Faction.Id.GERMAN, &"assault"), ReinforcementManager.NOT_ENOUGH_POINTS, "aber nicht für Sturm")


func test_request_pays_queues_and_reports() -> void:
	var m := _new_manager()
	m.set_physics_process(false)
	m.add_points(Faction.Id.GERMAN, 150.0)
	var requested := watch(GameEvents.reinforcement_requested)
	var queue := watch(m.queue_changed)
	assert_true(m.request(Faction.Id.GERMAN, &"assault"), "angefordert")
	assert_eq(m.get_points(Faction.Id.GERMAN), 30.0, "120 Punkte abgezogen")
	assert_eq(m.pending_count(Faction.Id.GERMAN), 1, "unterwegs")
	assert_eq(m.pending_count(Faction.Id.SOVIET), 0, "nur für die eigene Partei")
	assert_eq(m.squad_count(Faction.Id.GERMAN), 1, "zählt zur Höchstzahl")
	var entries := m.get_queue(Faction.Id.GERMAN)
	assert_eq(entries.size(), 1, "ein Eintrag")
	assert_true(entries[0]["type"] == SquadTypes.get_type(&"assault"), "Trupptyp")
	assert_eq(entries[0]["time_left"], m.delivery_time, "volle Lieferzeit")
	assert_eq(requested.args, [[&"assault", Faction.Id.GERMAN]], "GameEvents.reinforcement_requested")
	assert_eq(queue.args, [[Faction.Id.GERMAN]], "queue_changed")


func test_denied_request_changes_nothing_and_reports() -> void:
	var m := _new_manager()
	m.set_physics_process(false)
	m.add_points(Faction.Id.SOVIET, 50.0)
	var denied := watch(GameEvents.reinforcement_denied)
	var requested := watch(GameEvents.reinforcement_requested)
	assert_false(m.request(Faction.Id.SOVIET, &"rifle"), "zu wenig Punkte")
	assert_eq(m.get_points(Faction.Id.SOVIET), 50.0, "nichts abgezogen")
	assert_eq(m.pending_count(Faction.Id.SOVIET), 0, "nichts unterwegs")
	assert_eq(denied.args, [[&"rifle", Faction.Id.SOVIET]], "GameEvents.reinforcement_denied")
	assert_eq(requested.count, 0, "keine Anforderung gemeldet")


func test_squad_limit_counts_living_and_pending_squads() -> void:
	var m := _new_manager()
	m.set_physics_process(false)
	m.max_squads = 2
	var first := m.spawn_now(Faction.Id.GERMAN, &"rifle", Vector3(0, 0, 100), Vector3.FORWARD)
	m.add_points(Faction.Id.GERMAN, 1000.0)
	assert_true(m.request(Faction.Id.GERMAN, &"rifle"), "zweiter Trupp angefordert")
	assert_eq(m.squad_count(Faction.Id.GERMAN), 2, "einer lebt, einer unterwegs")
	assert_eq(m.check_request(Faction.Id.GERMAN, &"rifle"), ReinforcementManager.SQUAD_LIMIT, "Höchstzahl erreicht")
	assert_false(m.request(Faction.Id.GERMAN, &"rifle"), "dritter abgelehnt")
	for s in first.alive_soldiers():
		kill(s)
	await wait_frames(2)
	assert_eq(m.squad_count(Faction.Id.GERMAN), 1, "gefallener Trupp zählt nicht mehr")
	assert_eq(m.check_request(Faction.Id.GERMAN, &"rifle"), ReinforcementManager.OK, "wieder Platz")


func test_squad_limit_beats_points_in_the_reason() -> void:
	var m := _new_manager()
	m.set_physics_process(false)
	m.max_squads = 1
	m.spawn_now(Faction.Id.GERMAN, &"rifle", Vector3(0, 0, 100), Vector3.FORWARD)
	assert_eq(m.check_request(Faction.Id.GERMAN, &"elite"), ReinforcementManager.SQUAD_LIMIT, "Grund: Höchstzahl, nicht Punkte")


# --- Eintreffen -----------------------------------------------------------------------------

func test_requested_squads_arrive_after_delivery_time_at_alternating_spawns() -> void:
	var m := _new_manager()
	m.delivery_time = 1.0
	m.add_points(Faction.Id.GERMAN, 300.0)
	var arrived := watch(GameEvents.reinforcement_arrived)
	var squad_arrived := watch(m.squad_arrived)
	m.request(Faction.Id.GERMAN, &"rifle")
	m.request(Faction.Id.GERMAN, &"mg")
	await wait_seconds(0.5)
	assert_eq(arrived.count, 0, "noch unterwegs")
	assert_between(m.get_queue(Faction.Id.GERMAN)[0]["time_left"], 0.3, 0.7, "Restzeit läuft ab")
	await wait_seconds(0.7)
	assert_eq(arrived.count, 2, "beide eingetroffen")
	assert_eq(squad_arrived.count, 2, "squad_arrived je Trupp")
	assert_eq(m.pending_count(Faction.Id.GERMAN), 0, "Warteschlange leer")
	if arrived.count < 2:
		return
	var rifle: Squad = arrived.args[0][0]
	var mg: Squad = arrived.args[1][0]
	assert_eq(rifle.get_type_id(), &"rifle", "zuerst angefordert, zuerst da")
	assert_eq(mg.get_type_id(), &"mg", "MG-Trupp")
	assert_eq(arrived.args[0][1], PLAYER_SPAWN_A, "erster an Punkt 1")
	assert_eq(arrived.args[1][1], PLAYER_SPAWN_B, "zweiter an Punkt 2 (abwechselnd)")
	assert_true(rifle.get_center().distance_to(PLAYER_SPAWN_A) < 8.0, "steht am Verstärkungspunkt")
	assert_true(rifle.is_player_controlled() and mg.is_player_controlled(), "Spieler steuert die eigenen")
	assert_eq(rifle.get_faction(), Faction.Id.GERMAN, "Partei")
	assert_has(SquadRegistry.get_player_squads(), rifle, "angemeldet")


func test_enemy_squads_arrive_without_player_control() -> void:
	var m := _new_manager()
	m.delivery_time = 0.5
	m.add_points(Faction.Id.SOVIET, 200.0)
	var arrived := watch(m.squad_arrived)
	m.request(Faction.Id.SOVIET, &"recon")
	await wait_seconds(0.8)
	assert_eq(arrived.count, 1, "eingetroffen")
	if arrived.count == 1:
		var squad: Squad = arrived.args[0][0]
		assert_false(squad.is_player_controlled(), "Gegner steuert die KI")
		assert_eq(squad.get_faction(), Faction.Id.SOVIET, "Partei")
		assert_true(squad.get_center().distance_to(ENEMY_SPAWN) < 8.0, "am eigenen Verstärkungspunkt")


func test_occupied_spawn_moves_the_squad_back() -> void:
	var m := _new_manager()
	m.set_spawn_points(Faction.Id.GERMAN, [[PLAYER_SPAWN_A, Vector3.FORWARD]])
	m.spawn_now(Faction.Id.GERMAN, &"rifle", PLAYER_SPAWN_A, Vector3.FORWARD)
	await wait_frames(3)
	var spot := m._free_spot(PLAYER_SPAWN_A, Vector3.FORWARD)
	assert_almost(spot, PLAYER_SPAWN_A - Vector3.FORWARD * ReinforcementManager.CROWD_OFFSET, 0.01, "eine Reihe weiter hinten (vom Feind weg)")
	assert_eq(m._free_spot(Vector3(0, 0, -100), Vector3.FORWARD), Vector3(0, 0, -100), "freier Punkt bleibt")
	m.delivery_time = 0.3
	m.add_points(Faction.Id.GERMAN, 100.0)
	var arrived := watch(GameEvents.reinforcement_arrived)
	m.request(Faction.Id.GERMAN, &"rifle")
	await wait_seconds(0.5)
	assert_eq(arrived.count, 1, "eingetroffen")
	if arrived.count == 1:
		assert_almost(arrived.args[0][1], spot, 0.01, "Ankunft hinter dem besetzten Punkt")


func test_names_are_numbered_per_faction_and_type() -> void:
	var m := _new_manager()
	var a := m.spawn_now(Faction.Id.GERMAN, &"rifle", Vector3(-40, 0, 100), Vector3.FORWARD)
	var b := m.spawn_now(Faction.Id.GERMAN, &"rifle", Vector3(40, 0, 100), Vector3.FORWARD)
	var c := m.spawn_now(Faction.Id.GERMAN, &"elite", Vector3(0, 0, 120), Vector3.FORWARD)
	var d := m.spawn_now(Faction.Id.SOVIET, &"rifle", Vector3(0, 0, -100), Vector3.BACK)
	var e := m.spawn_now(Faction.Id.SOVIET, &"elite", Vector3(0, 0, -120), Vector3.BACK)
	assert_eq(a.get_display_name(), "1. Schützentrupp", "erster Schützentrupp")
	assert_eq(b.get_display_name(), "2. Schützentrupp", "zweiter Schützentrupp")
	assert_eq(c.get_display_name(), "1. Fallschirmjägertrupp", "deutsche Elite")
	assert_eq(d.get_display_name(), "1. Schützentrupp", "Zählung je Partei")
	assert_eq(e.get_display_name(), "1. Gardesturmtrupp", "sowjetische Elite")


func test_spawned_squad_carries_type_loadout_and_grenades() -> void:
	var m := _new_manager()
	for faction: Faction.Id in [Faction.Id.GERMAN, Faction.Id.SOVIET]:
		for type_id: StringName in SquadTypes.ORDER:
			var squad := m.spawn_now(faction, type_id, Vector3(randf_range(-150, 150), 0, randf_range(-150, 150)), Vector3.FORWARD)
			var type := SquadTypes.get_type(type_id)
			var loadout := FactionFactory.for_faction(faction).loadout_for(type_id)
			assert_true(squad.get_squad_type() == type, "%s: Trupptyp gesetzt" % type_id)
			assert_eq(squad.get_total_strength(), loadout.size(), "%s: Stärke aus der Ausstattung" % type_id)
			var soldiers: Array = squad._soldiers
			for i in soldiers.size():
				var s: Soldier = soldiers[i]
				assert_eq(s.get_weapon().id, loadout[i][1], "%s Soldat %d: Waffe" % [type_id, i])
				assert_eq(s.get_role(), loadout[i][0], "%s Soldat %d: Rolle" % [type_id, i])
				assert_eq(s.get_starting_grenades(), type.grenades_per_soldier, "%s: Granaten beim Eintreffen" % type_id)
				assert_eq(s.get_grenade_count(), type.grenades_per_soldier, "%s: Granatenvorrat" % type_id)
				assert_true(s.get_squad_type() == type, "Soldat kennt den Trupptyp")
			assert_eq(squad.can_engineer(), type.can_build, "%s: Pionierarbeit" % type_id)
			for s in squad.alive_soldiers():
				kill(s)


func test_builder_with_type_ignores_with_size() -> void:
	var squad := SquadBuilder.new().named("MG").of_faction(Faction.Id.GERMAN).with_size(12) \
		.of_type(SquadTypes.get_type(&"mg")).facing(Vector3.FORWARD).at(Vector3(0, 0, 50)).build(sandbox)
	assert_eq(squad.get_total_strength(), 4, "MG-Trupp hat 4 Mann, with_size gilt nicht")
	var classic := sandbox.spawn_squad("Alt", Faction.Id.GERMAN, Vector3(30, 0, 50), Vector3.FORWARD, 9)
	assert_null(classic.get_squad_type(), "klassischer Trupp ohne Typ")
	assert_eq(classic.get_type_id(), &"rifle", "ohne Typ gilt er als Schützentrupp (Icons)")
	assert_eq(classic.get_total_strength(), 9, "with_size gilt ohne Typ")
	assert_eq((classic._soldiers[0] as Soldier).get_starting_grenades(), SoldierGrenadier.START_COUNT, "Standardvorrat")


func test_can_recover_with_pending_squad_or_enough_points() -> void:
	var m := _new_manager()
	m.set_physics_process(false)
	assert_false(m.can_recover(Faction.Id.GERMAN), "keine Punkte, nichts unterwegs")
	m.add_points(Faction.Id.GERMAN, 99.0)
	assert_false(m.can_recover(Faction.Id.GERMAN), "99 Punkte reichen für keinen Trupp")
	m.add_points(Faction.Id.GERMAN, 1.0)
	assert_true(m.can_recover(Faction.Id.GERMAN), "100 Punkte: Schützentrupp bezahlbar")
	m.request(Faction.Id.GERMAN, &"rifle")
	assert_eq(m.get_points(Faction.Id.GERMAN), 0.0, "Vorbedingung: Punkte ausgegeben")
	assert_true(m.can_recover(Faction.Id.GERMAN), "Trupp unterwegs")


func test_wiped_squad_unregisters_but_bodies_stay() -> void:
	var squad := _typed_squad(&"recon", Faction.Id.SOVIET, Vector3(0, 0, -40), Vector3.BACK)
	var removed := watch(SquadRegistry.squad_unregistered)
	var bodies: Array = squad._soldiers.duplicate()
	for s in squad.alive_soldiers():
		kill(s)
	await wait_frames(2)
	assert_not_has(SquadRegistry.get_all(), squad, "abgemeldet")
	assert_eq(removed.count, 1, "squad_unregistered einmal")
	for body: Soldier in bodies:
		assert_true(is_instance_valid(body), "Gefallene bleiben liegen")


# --- Spielregeln mit Verstärkung und mehreren Flaggen ----------------------------------------------

func test_each_held_flag_earns_victory_points() -> void:
	_held_flag(Vector3(-50, 0, 0), Faction.Id.GERMAN)
	_held_flag(Vector3(50, 0, 0), Faction.Id.GERMAN)
	_held_flag(Vector3(0, 0, -60), Faction.Id.SOVIET)
	_rules = ConquestRules.new()
	sandbox.add_child(_rules)
	await wait_seconds(3.0)
	assert_between(_rules.get_score(Faction.Id.GERMAN), 5.8, 6.2, "zwei Flaggen: 2 Punkte je s")
	assert_between(_rules.get_score(Faction.Id.SOVIET), 2.9, 3.1, "eine Flagge: 1 Punkt je s")


func test_side_without_soldiers_but_with_reinforcement_fights_on() -> void:
	var m := _new_manager()
	_rules = ConquestRules.new()
	_rules.reinforcements = m
	sandbox.add_child(_rules)
	var ended := watch(_rules.match_ended)
	var blues := sandbox.spawn_squad("Deutsch", Faction.Id.GERMAN, Vector3(0, 0, 120), Vector3.FORWARD, 8)
	sandbox.spawn_squad("Rot", Faction.Id.SOVIET, Vector3(0, 0, -120), Vector3.BACK, 8)
	m.add_points(Faction.Id.GERMAN, 150.0)
	await wait_frames(3)
	for s in blues.alive_soldiers():
		kill(s)
	await wait_frames(5)
	assert_false(_rules.is_over(), "Deutsche können noch einen Trupp bezahlen")
	m.request(Faction.Id.GERMAN, &"rifle")
	await wait_frames(5)
	assert_false(_rules.is_over(), "Trupp ist unterwegs")
	m._queue.clear()  # Lieferung bleibt aus (z. B. Test), Punkte sind ausgegeben
	await wait_frames(5)
	assert_true(_rules.is_over(), "keine Soldaten, nichts unterwegs, zu wenig Punkte: verloren")
	assert_eq(ended.args, [[Faction.Id.SOVIET, &"elimination"]], "Sowjets gewinnen durch Ausschalten")


func test_without_reinforcement_system_elimination_ends_at_once() -> void:
	_rules = ConquestRules.new()
	sandbox.add_child(_rules)
	assert_null(_rules.reinforcements, "Vorbedingung: kein Verstärkungssystem")
	sandbox.spawn_squad("Deutsch", Faction.Id.GERMAN, Vector3(0, 0, 120), Vector3.FORWARD, 8)
	var reds := sandbox.spawn_squad("Rot", Faction.Id.SOVIET, Vector3(0, 0, -120), Vector3.BACK, 8)
	await wait_frames(3)
	for s in reds.alive_soldiers():
		kill(s)
	await wait_frames(3)
	assert_eq(_rules.get_winner(), Faction.Id.GERMAN, "wie bisher sofort entschieden")


# --- Anzeigen ---------------------------------------------------------------------------------

func test_objective_hud_has_a_column_per_flag() -> void:
	var a := _held_flag(Vector3(-50, 0, 0), Faction.Id.GERMAN, "Flagge A")
	var b := _held_flag(Vector3(0, 0, 0), -1, "Flagge B")
	var c := _held_flag(Vector3(50, 0, 0), Faction.Id.SOVIET, "Flagge C")
	_rules = ConquestRules.new()
	sandbox.add_child(_rules)
	var hud := ObjectiveHud.new([a, b, c] as Array[CapturePoint], _rules, Faction.Id.GERMAN)
	_nodes.append(hud)
	add_child(hud)
	hud._refresh()
	assert_eq(hud._flag_rows.size(), 3, "drei Spalten")
	var texts: Array[String] = []
	for row: Dictionary in hud._flag_rows:
		texts.append((row["label"] as Label).text)
	assert_true(texts[0].begins_with("Flagge A: eigene"), "A: %s" % texts[0])
	assert_true(texts[1].begins_with("Flagge B: neutral"), "B: %s" % texts[1])
	assert_true(texts[2].begins_with("Flagge C: Feind"), "C: %s" % texts[2])
	assert_eq((hud._flag_rows[0]["bar"] as ProgressBar).value, 1.0, "A ganz deutsch")
	assert_eq((hud._flag_rows[2]["bar"] as ProgressBar).value, -1.0, "C ganz sowjetisch")
	b.set_present(2, 1)
	b.advance(0.5)
	hud._refresh()
	assert_true((hud._flag_rows[1]["label"] as Label).text.contains("umkämpft"), "B umkämpft")
	assert_true((hud._flag_rows[1]["label"] as Label).text.ends_with("2:1"), "eigene Soldaten zuerst")


func test_reinforcement_panel_follows_points_limit_and_queue() -> void:
	var m := _new_manager()
	m.set_physics_process(false)
	var panel := ReinforcementPanel.new(m, Faction.Id.GERMAN)
	_nodes.append(panel)
	add_child(panel)
	panel._refresh()
	assert_eq(panel._buttons.size(), SquadTypes.ORDER.size(), "ein Knopf je Trupptyp")
	for type_id: StringName in panel._buttons:
		var button: Button = panel._buttons[type_id]
		assert_true(button.disabled, "ohne Punkte gesperrt: %s" % type_id)
		assert_true(button.tooltip_text.contains("Zu wenig Punkte."), "Tooltip nennt den Grund")
		assert_true(button.tooltip_text.contains("Handgranaten: %d je Soldat" % SquadTypes.get_type(type_id).grenades_per_soldier), "Tooltip nennt die Granaten")
	assert_true((panel._buttons[&"elite"] as Button).text.begins_with("Fallschirmjägertrupp  (8)"), "Name und Stärke: %s" % (panel._buttons[&"elite"] as Button).text)
	assert_true((panel._buttons[&"elite"] as Button).text.ends_with("220"), "Kosten")
	m.add_points(Faction.Id.GERMAN, 130.0)
	panel._refresh()
	for type_id: StringName in panel._buttons:
		var affordable := SquadTypes.get_type(type_id).cost <= 130
		assert_eq((panel._buttons[type_id] as Button).disabled, not affordable, "%s bei 130 Punkten" % type_id)
	assert_true(panel._points_label.text.begins_with("130 Punkte"), "Punkte: %s" % panel._points_label.text)
	assert_true(panel._points_label.text.contains("+0.5 je s"), "Nachschub: %s" % panel._points_label.text)
	(panel._buttons[&"rifle"] as Button).pressed.emit()
	panel._refresh()
	assert_eq(m.pending_count(Faction.Id.GERMAN), 1, "Knopf fordert an")
	assert_eq(panel._count_label.text, "Trupps: 1 / 6", "Zähler")
	assert_true(panel._queue_label.visible, "Warteschlange sichtbar")
	assert_eq(panel._queue_label.text, "Schützentrupp trifft in 15 s ein", "Restzeit")
	m.max_squads = 1
	m.add_points(Faction.Id.GERMAN, 500.0)
	panel._refresh()
	assert_true((panel._buttons[&"rifle"] as Button).disabled, "Höchstzahl sperrt")
	assert_true((panel._buttons[&"rifle"] as Button).tooltip_text.contains("Höchstzahl der Trupps erreicht."), "Tooltip nennt die Höchstzahl")


func test_soviet_panel_uses_soviet_names_and_weapons() -> void:
	var m := _new_manager()
	var panel := ReinforcementPanel.new(m, Faction.Id.SOVIET)
	_nodes.append(panel)
	add_child(panel)
	assert_true((panel._buttons[&"elite"] as Button).text.begins_with("Gardesturmtrupp"), "sowjetische Elite")
	assert_true((panel._buttons[&"at"] as Button).tooltip_text.contains("PTRD-41"), "Panzerbüchse im Tooltip")


# --- Wirkung der Trupptypen -----------------------------------------------------------------

func test_spotting_and_concealment_scale_the_sight_distance() -> void:
	var recon := _typed_lone(&"recon", Faction.Id.GERMAN, Vector3(-60, 0, 60), Vector3.FORWARD)
	var sniper := _typed_lone(&"sniper", Faction.Id.SOVIET, Vector3(60, 0, -60), Vector3.BACK)
	var plain := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -60), Vector3.BACK)
	var plain_viewer := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 60), Vector3.FORWARD)
	assert_almost(VisionSystem._range_factor(recon, plain), 1.6, 0.001, "Aufklärer sieht 1,6-mal so weit")
	assert_almost(VisionSystem._range_factor(plain_viewer, sniper), 0.6, 0.001, "Scharfschütze wird erst auf 60 % entdeckt")
	assert_almost(VisionSystem._range_factor(recon, sniper), 1.6 * 0.6, 0.001, "beides zusammen")
	assert_almost(VisionSystem._range_factor(plain_viewer, plain), 1.0, 0.001, "klassische Trupps unverändert")


func test_recon_spots_a_standing_enemy_beyond_normal_range() -> void:
	var recon := _typed_lone(&"recon", Faction.Id.GERMAN, Vector3(-20, 0, 50), Vector3.FORWARD)
	var plain_viewer := lone_soldier(Faction.Id.GERMAN, Vector3(20, 0, 50), Vector3.FORWARD)
	var target := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -50), Vector3.BACK)
	await set_stance(target, Stance.Id.STAND)
	await set_stance(recon, Stance.Id.STAND)
	await set_stance(plain_viewer, Stance.Id.STAND)
	assert_true(recon.global_position.distance_to(target.global_position) > VisionConfig.DETECTION_RANGE[Stance.Id.STAND], "Vorbedingung: weiter als 85 m")
	await let_vision_run(4.0)
	assert_true(knows(recon, target), "Aufklärer entdeckt ihn (100 m wirken wie 63 m)")
	assert_false(knows(plain_viewer, target), "normaler Soldat nicht")


func test_sniper_stays_hidden_where_a_rifleman_is_seen() -> void:
	var viewer := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 30), Vector3.FORWARD)
	var sniper := _typed_lone(&"sniper", Faction.Id.SOVIET, Vector3(-10, 0, -30), Vector3.BACK)
	var rifleman := lone_soldier(Faction.Id.SOVIET, Vector3(10, 0, -30), Vector3.BACK)
	await set_stance(viewer, Stance.Id.STAND)
	await set_stance(sniper, Stance.Id.STAND)
	await set_stance(rifleman, Stance.Id.STAND)
	sniper.get_squad().execute_fire_mode(true)
	await let_vision_run(4.0)
	assert_true(knows(viewer, rifleman), "Schütze auf 60 m entdeckt")
	assert_false(knows(viewer, sniper), "Scharfschütze auf 60 m nicht (wirkt wie 100 m)")


func test_elite_hits_better_than_riflemen() -> void:
	var model := RealisticHitChance.new()
	var target := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -50), Vector3.BACK)
	var elite := _typed_lone(&"elite", Faction.Id.GERMAN, Vector3(-5, 0, 50), Vector3.FORWARD)
	var rifle := _typed_lone(&"rifle", Faction.Id.GERMAN, Vector3(5, 0, 50), Vector3.FORWARD)
	elite._weapon = Weapons.get_weapon(&"kar98k")
	rifle._weapon = Weapons.get_weapon(&"kar98k")
	await wait_frames(2)
	var with_training := model.chance(elite, target)
	var without := model.chance(rifle, target)
	assert_true(without > 0.0, "Vorbedingung: Treffer möglich")
	assert_almost(with_training / without, SquadTypes.get_type(&"elite").accuracy_factor, 0.01, "Elite × 1,2")


func test_elite_suffers_less_suppression() -> void:
	var elite := _typed_lone(&"elite", Faction.Id.GERMAN, Vector3(-5, 0, 50), Vector3.FORWARD)
	var rifle := _typed_lone(&"rifle", Faction.Id.GERMAN, Vector3(5, 0, 50), Vector3.FORWARD)
	elite.add_suppression(0.5)
	rifle.add_suppression(0.5)
	assert_almost(elite.get_suppression() / rifle.get_suppression(), SquadTypes.get_type(&"elite").suppression_factor, 0.01, "Elite × 0,7")


func test_assault_squad_throws_more_often() -> void:
	var assault := _typed_squad(&"assault", Faction.Id.GERMAN, Vector3(-20, 0, 50), Vector3.FORWARD)
	var rifle := _typed_squad(&"rifle", Faction.Id.GERMAN, Vector3(20, 0, 50), Vector3.FORWARD)
	var interval := SquadTypes.get_type(&"assault").grenade_interval
	assert_true(assault.claim_grenade_throw(100.0), "erste Granate frei")
	assert_true(rifle.claim_grenade_throw(100.0), "erste Granate frei")
	assert_false(assault.claim_grenade_throw(100.0 + interval - 0.1), "Sturmtrupp wartet %.1f s" % interval)
	assert_true(assault.claim_grenade_throw(100.0 + interval + 0.1), "dann wieder frei")
	assert_false(rifle.claim_grenade_throw(100.0 + interval + 0.1), "Schützentrupp noch nicht (%.1f s)" % Squad.GRENADE_INTERVAL)
	assert_true(rifle.claim_grenade_throw(100.0 + Squad.GRENADE_INTERVAL + 0.1), "Schützentrupp nach dem Standardabstand")


# --- Panzerfaust -------------------------------------------------------------------------------

func test_panzerfaust_shot_explodes_at_the_target() -> void:
	var shooter := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 20), Vector3.FORWARD)
	var target := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -5), Vector3.BACK)
	shooter._weapon = Weapons.get_weapon(&"panzerfaust")
	await wait_frames(5)
	var explosion := watch(GameEvents.explosion)
	var path := watch(GameEvents.bullet_path)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var resolver := ShotResolver.new(_FixedChance.new(1.0), LineOfSight.new(sandbox.get_world_3d().direct_space_state), rng)
	resolver.fire(shooter, target, 1)
	assert_eq(explosion.count, 1, "eine Explosion")
	if explosion.count == 1:
		assert_true((explosion.args[0][0] as Vector3).distance_to(LineOfSight.aim_point_of(target)) < 0.6, "am Ziel")
		assert_eq(explosion.args[0][1], Grenades.get_data(&"panzerfaust").power, "Stärke des Sprengkopfs")
	assert_eq(path.count, 1, "eine Geschossbahn")
	if path.count == 1:
		assert_true(path.args[0][3], "sichtbar wie eine Leuchtspur")
	await wait_frames(2)
	assert_false(target.is_alive(), "Volltreffer tötet")


func test_missed_panzerfaust_lands_beside_the_target() -> void:
	var shooter := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 25), Vector3.FORWARD)
	var target := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -5), Vector3.BACK)
	shooter._weapon = Weapons.get_weapon(&"panzerfaust")
	await wait_frames(5)
	var explosion := watch(GameEvents.explosion)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var resolver := ShotResolver.new(_FixedChance.new(0.0), LineOfSight.new(sandbox.get_world_3d().direct_space_state), rng)
	for i in 5:
		resolver.fire(shooter, target, i + 1)
	assert_eq(explosion.count, 5, "jeder Schuss explodiert")
	for args: Array in explosion.args:
		var point: Vector3 = args[0]
		var miss := Vector2(point.x - target.global_position.x, point.z - target.global_position.z).length()
		assert_between(miss, ShotResolver.EXPLOSIVE_MISS_MIN - 0.01, ShotResolver.EXPLOSIVE_MISS_MAX + 0.01, "Fehlschuss %.1f m daneben" % miss)


func test_panzerfaust_explodes_at_a_wall_in_between() -> void:
	var shooter := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 25), Vector3.FORWARD)
	var target := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -5), Vector3.BACK)
	shooter._weapon = Weapons.get_weapon(&"panzerfaust")
	sandbox.add_wall(Vector3(0, 0, 10), Vector3(8, 4, 0.5))
	await wait_frames(5)
	var explosion := watch(GameEvents.explosion)
	var resolver := ShotResolver.new(_FixedChance.new(1.0), LineOfSight.new(sandbox.get_world_3d().direct_space_state), RandomNumberGenerator.new())
	resolver.fire(shooter, target, 1)
	assert_eq(explosion.count, 1, "Explosion")
	if explosion.count == 1:
		assert_between((explosion.args[0][0] as Vector3).z, 9.5, 10.6, "an der Wand (z %.2f)" % (explosion.args[0][0] as Vector3).z)
	assert_true(target.is_alive(), "Ziel hinter der Wand überlebt")


func test_panzerfaust_holds_fire_when_comrades_are_near_the_target() -> void:
	var squad := _typed_squad(&"at", Faction.Id.GERMAN, Vector3(0, 0, 30), Vector3.FORWARD)
	var gunner: Soldier = null
	for s in squad.alive_soldiers():
		if s.get_weapon().is_explosive:
			gunner = s
	assert_not_null(gunner, "Panzerabwehrschütze mit Panzerfaust")
	if gunner == null:
		return
	var target := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -10), Vector3.BACK)
	var radius := Grenades.get_data(&"panzerfaust").wound_radius + SoldierCombat.EXPLOSIVE_SAFETY_MARGIN
	for s in squad.alive_soldiers():
		sandbox.place(s, Vector3(randf_range(-5, 5), 0, 30))
	assert_true(gunner.get_combat()._explosive_is_safe(target), "alle weit weg: frei")
	var comrade: Soldier = squad.alive_soldiers()[0] if squad.alive_soldiers()[0] != gunner else squad.alive_soldiers()[1]
	sandbox.place(comrade, target.global_position + Vector3(radius - 1.0, 0, 0))
	assert_false(gunner.get_combat()._explosive_is_safe(target), "Kamerad %.0f m am Ziel: kein Schuss" % (radius - 1.0))
	sandbox.place(comrade, target.global_position + Vector3(radius + 1.0, 0, 0))
	assert_true(gunner.get_combat()._explosive_is_safe(target), "außerhalb des Splitterradius: frei")
	var rifle_shooter: Soldier = squad.alive_soldiers()[0] if squad.alive_soldiers()[0] != gunner else squad.alive_soldiers()[1]
	sandbox.place(rifle_shooter, target.global_position + Vector3(1, 0, 0))
	assert_true(rifle_shooter.get_combat()._explosive_is_safe(target), "Gewehre schießen immer")


class _FixedChance extends HitChanceModel:
	var value: float
	func _init(v: float) -> void:
		value = v
	func chance(_s: Soldier, _t: Soldier) -> float:
		return value
