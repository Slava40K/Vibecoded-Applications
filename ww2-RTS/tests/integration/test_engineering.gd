extends "res://tests/framework/integration_case.gd"
## Pioniere (seit 21.12.2026): Feldstellung bauen ([FortificationSite]),
## Bäume und Zäune räumen ([ObstacleClearing]), Befehl über
## [EngineeringCommand] und die KI, die auf gehaltenen Flaggen baut.
## Spezifikation: Klassenbeschreibungen von Squad.execute_engineering,
## EngineeringWork, FortificationSite, ObstacleClearing, SquadAIHoldState und
## HELP_TEXT ("B = Feldstellung bauen (20 s, höchstens 3), N = Bäume/Zäune räumen").

var _created: Array[Node] = []


func after_each() -> void:
	# Feldstellungen und laufende Arbeiten hängen an der aktuellen Szene, nicht an der Testwelt.
	for node in get_tree().current_scene.get_children():
		if node is EngineeringWork or String(node.name).begins_with("Feldstellung"):
			node.free()
	for node in _created:
		if is_instance_valid(node):
			node.free()
	_created.clear()
	await super.after_each()


func _squad(type_id: StringName, position: Vector3 = Vector3(0, 0, 50), player: bool = true) -> Squad:
	var squad := SquadBuilder.new().named("%s %d" % [type_id, randi()]).of_faction(Faction.Id.GERMAN).player_controlled(player) \
		.facing(Vector3.FORWARD).of_type(SquadTypes.get_type(type_id)).at(position).build(sandbox)
	squad.execute_fire_mode(true)
	return squad


## Lässt alle Soldaten des Trupps sofort an ihrem Ziel stehen.
func _settle(squad: Squad) -> void:
	for soldier in squad.alive_soldiers():
		soldier.settle_at_destination()
	await wait_frames(2)


func _fortification_segments() -> Array[Node]:
	var result: Array[Node] = []
	for node in get_tree().current_scene.get_children():
		if String(node.name).begins_with("Feldstellung"):
			result.append(node)
	return result


# --- Wer darf ----------------------------------------------------------------------------------

func test_only_pioneers_can_engineer() -> void:
	var rifle := _squad(&"rifle", Vector3(-30, 0, 50))
	var pioneers := _squad(&"pioneer", Vector3(30, 0, 50))
	assert_false(rifle.can_engineer(), "Schützen bauen nicht")
	assert_eq(rifle.get_fortifications_left(), 0, "Schützen: keine Stellungen")
	assert_false(rifle.execute_engineering(Squad.TASK_BUILD), "Bauen abgelehnt")
	assert_false(rifle.execute_engineering(Squad.TASK_CLEAR), "Räumen abgelehnt")
	assert_null(rifle.get_engineering_work(), "keine Arbeit")
	var classic := sandbox.spawn_squad("Alt", Faction.Id.GERMAN, Vector3(0, 0, 80), Vector3.FORWARD)
	assert_false(classic.can_engineer(), "klassischer Trupp ohne Typ baut nicht")
	assert_true(pioneers.can_engineer(), "Pioniere bauen")
	assert_eq(pioneers.get_fortifications_left(), Squad.MAX_FORTIFICATIONS, "drei Stellungen")
	assert_false(pioneers.execute_engineering(&"tanzen"), "unbekannte Aufgabe")
	assert_null(pioneers.get_engineering_work(), "unbekannte Aufgabe beginnt nichts")


func test_engineering_command_reaches_only_pioneers_in_a_group() -> void:
	var rifle := _squad(&"rifle", Vector3(-30, 0, 50))
	var pioneers := _squad(&"pioneer", Vector3(30, 0, 50))
	var group := OrderGroup.new()
	group.add(rifle.as_order_receiver())
	group.add(pioneers.as_order_receiver())
	var command := EngineeringCommand.new(Squad.TASK_BUILD)
	assert_eq(command.get_order_kind(), &"build", "Befehlsart build")
	assert_eq(command.describe(), "Feldstellung bauen", "Beschreibung")
	assert_eq(EngineeringCommand.new(Squad.TASK_CLEAR).describe(), "Hindernisse räumen", "Beschreibung Räumen")
	command.execute(group)
	assert_null(rifle.get_engineering_work(), "Schützen ignorieren den Befehl")
	assert_true(pioneers.get_engineering_work() is FortificationSite, "Pioniere beginnen")


# --- Feldstellung ----------------------------------------------------------------------------

func test_build_starts_a_site_ahead_and_moves_the_squad_behind_it() -> void:
	var pioneers := _squad(&"pioneer")
	await wait_frames(2)
	var center := pioneers.get_center()
	assert_true(pioneers.execute_engineering(Squad.TASK_BUILD), "Bau beginnt")
	var site := pioneers.get_engineering_work() as FortificationSite
	assert_not_null(site, "Baustelle")
	if site == null:
		return
	var spot := center + Vector3.FORWARD * Squad.FORTIFICATION_AHEAD
	assert_almost(site.global_position, spot, 0.05, "3 m vor der Truppmitte, zum Feind")
	assert_almost(site.get_facing(), Vector3.FORWARD, 0.001, "Front zum Feind")
	assert_eq(site.duration, FortificationSite.BUILD_TIME, "20 s Bauzeit")
	assert_eq(site.get_squad(), pioneers, "gehört dem Trupp")
	assert_eq(pioneers.get_fortifications_left(), Squad.MAX_FORTIFICATIONS - 1, "eine Stellung verbraucht")
	var behind := spot - Vector3.FORWARD * Squad.BUILD_STANDOFF
	var nearest := INF
	for soldier in pioneers.alive_soldiers():
		nearest = minf(nearest, soldier.get_motor().get_destination().distance_to(behind))
	assert_true(nearest < 3.0, "Trupp geht hinter die Baustelle (%.1f m)" % nearest)
	assert_eq(site.get_progress(), 0.0, "noch nichts gebaut")


func test_site_grows_while_pioneers_work_and_completes_with_cover() -> void:
	var pioneers := _squad(&"pioneer")
	pioneers.execute_engineering(Squad.TASK_BUILD)
	await _settle(pioneers)
	var site := pioneers.get_engineering_work()
	var completed := watch(site.completed)
	var geometry := watch(GameEvents.world_geometry_changed_at)
	var covers_before := get_tree().get_nodes_in_group(&"cover_points").size()
	await wait_seconds(FortificationSite.BUILD_TIME * 0.5)
	assert_between(site.get_progress(), 0.35, 0.65, "nach der halben Bauzeit etwa halb fertig (%.2f)" % site.get_progress())
	await wait_seconds(FortificationSite.BUILD_TIME * 0.5 + 1.0)
	assert_eq(completed.count, 1, "fertig nach 20 s")
	assert_false(is_instance_valid(site) and not site.is_queued_for_deletion(), "Baustelle verschwindet")
	assert_null(pioneers.get_engineering_work(), "keine laufende Arbeit mehr")
	assert_eq(_fortification_segments().size(), 2, "zwei Sandsackstücke")
	assert_true(get_tree().get_nodes_in_group(&"cover_points").size() > covers_before, "neue Deckungsplätze")
	assert_true(geometry.count >= 1, "Wegfindung wird neu gerechnet")
	await wait_frames(3)
	var target := pioneers.alive_soldiers()[0].get_motor().get_destination()
	assert_true(target.distance_to(pioneers.get_center()) < 15.0, "Trupp besetzt die neue Stellung")


func test_site_needs_a_worker_nearby_and_is_abandoned_otherwise() -> void:
	var pioneers := _squad(&"pioneer")
	pioneers.execute_engineering(Squad.TASK_BUILD)
	var site := pioneers.get_engineering_work()
	var abandoned := watch(site.abandoned)
	pioneers.execute_stop()
	for soldier in pioneers.alive_soldiers():
		sandbox.place(soldier, site.global_position + Vector3(0, 0, EngineeringWork.WORK_RADIUS + 10.0))
	await wait_frames(3)
	await wait_seconds(2.0)
	assert_eq(site.get_progress(), 0.0, "ohne Pioniere in 12 m kein Fortschritt")
	await wait_seconds(EngineeringWork.ABANDON_TIME)
	assert_eq(abandoned.count, 1, "nach 8 s aufgegeben")
	assert_null(pioneers.get_engineering_work(), "Arbeit beendet")
	assert_eq(_fortification_segments().size(), 0, "nichts gebaut")


func test_work_ends_when_the_squad_falls() -> void:
	var pioneers := _squad(&"pioneer")
	pioneers.execute_engineering(Squad.TASK_BUILD)
	var site := pioneers.get_engineering_work()
	var abandoned := watch(site.abandoned)
	for soldier in pioneers.alive_soldiers():
		kill(soldier)
	await wait_frames(3)
	assert_eq(abandoned.count, 1, "abgebrochen")
	assert_false(pioneers.execute_engineering(Squad.TASK_BUILD), "Gefallene bauen nicht")


func test_at_most_three_fortifications() -> void:
	var pioneers := _squad(&"pioneer")
	for i in Squad.MAX_FORTIFICATIONS:
		assert_true(pioneers.execute_engineering(Squad.TASK_BUILD), "Stellung %d" % (i + 1))
	assert_eq(pioneers.get_fortifications_left(), 0, "keine mehr übrig")
	var running := pioneers.get_engineering_work()
	assert_false(pioneers.execute_engineering(Squad.TASK_BUILD), "vierte abgelehnt")
	assert_true(is_instance_valid(running) and not running.is_queued_for_deletion(), "abgelehnter Befehl lässt die laufende Baustelle stehen")
	assert_eq(pioneers.get_engineering_work(), running, "dieselbe Arbeit läuft weiter")
	assert_true(pioneers.execute_engineering(Squad.TASK_CLEAR), "Räumen geht weiterhin")


func test_new_work_replaces_the_old_one() -> void:
	var pioneers := _squad(&"pioneer")
	pioneers.execute_engineering(Squad.TASK_BUILD)
	var site := pioneers.get_engineering_work()
	var abandoned := watch(site.abandoned)
	pioneers.execute_engineering(Squad.TASK_CLEAR)
	assert_eq(abandoned.count, 1, "Baustelle abgebrochen")
	assert_true(pioneers.get_engineering_work() is ObstacleClearing, "jetzt wird geräumt")


func test_progress_label_only_for_the_player() -> void:
	var own := _squad(&"pioneer", Vector3(-30, 0, 50), true)
	var ai := _squad(&"pioneer", Vector3(30, 0, 50), false)
	own.execute_engineering(Squad.TASK_BUILD)
	ai.execute_engineering(Squad.TASK_BUILD)
	await wait_frames(1)
	var own_label := own.get_engineering_work()._label
	assert_not_null(own_label, "eigene Baustelle zeigt den Fortschritt")
	if own_label:
		assert_eq(own_label.text, "Feldstellung 0 %", "Text")
	assert_null(ai.get_engineering_work()._label, "gegnerische Baustelle ohne Anzeige")


# --- Räumen ---------------------------------------------------------------------------------

func test_clearing_fells_trees_and_fences_within_12_m() -> void:
	var pioneers := _squad(&"pioneer", Vector3(0, 0, 50))
	await _settle(pioneers)
	var center := pioneers.get_center()
	var near_tree := sandbox.add_destructible(&"trees", center + Vector3(6, 0, 0))
	var near_fence := sandbox.add_destructible(&"fences", center + Vector3(0, 0, -10), Vector3(3, 1.2, 0.2))
	var far_tree := sandbox.add_destructible(&"trees", center + Vector3(20, 0, 0))
	var fallen := watch(GameEvents.tree_or_fence_fallen)
	assert_true(pioneers.execute_engineering(Squad.TASK_CLEAR), "Räumen beginnt")
	var work := pioneers.get_engineering_work() as ObstacleClearing
	assert_eq(work.duration, ObstacleClearing.CLEAR_TIME, "8 s")
	assert_almost(work.global_position, center, 0.05, "um die Truppmitte")
	await wait_seconds(ObstacleClearing.CLEAR_TIME * 0.5)
	assert_false(near_tree.is_destroyed, "erst nach der Arbeitszeit")
	await wait_seconds(ObstacleClearing.CLEAR_TIME * 0.5 + 1.0)
	assert_true(near_tree.is_destroyed, "Baum in 6 m gefällt")
	assert_true(near_fence.is_destroyed, "Zaun in 10 m umgelegt")
	assert_false(far_tree.is_destroyed, "Baum in 20 m bleibt")
	assert_eq(fallen.count, 2, "zwei Meldungen für Audio")


# --- KI ---------------------------------------------------------------------------------------

func test_ai_pioneers_fortify_a_held_flag_once() -> void:
	var commander := EnemyCommander.new()
	commander.start_delay = 1000.0
	sandbox.add_child(commander)
	_created.append(commander)
	var flag := CapturePoint.new()
	sandbox.add_child(flag)
	_created.append(flag)
	flag.global_position = Vector3(0, 0, -40)
	flag.set_physics_process(false)
	commander.set_objective(flag)
	var pioneers := SquadBuilder.new().named("KI-Pioniere").of_faction(Faction.Id.SOVIET) \
		.facing(Vector3.BACK).of_type(SquadTypes.get_type(&"pioneer")).at(Vector3(0, 0, -40)).build(sandbox)
	var ai := commander.add_squad(pioneers, Vector3(0, 0, -150))
	await _settle(pioneers)
	flag.set_present(0, 1)
	flag.advance(flag.capture_time * 2.0)
	ai.change_state(SquadAIHoldState.new())
	ai.update(SquadAI.DECISION_INTERVAL + 0.01)
	assert_null(pioneers.get_engineering_work(), "erst nach %d s im Halten" % int(SquadAIHoldState.FORTIFY_DELAY))
	for i in int(SquadAIHoldState.FORTIFY_DELAY) + 1:
		ai.update(SquadAI.DECISION_INTERVAL + 0.01)
		if pioneers.get_engineering_work():
			break
	assert_true(pioneers.get_engineering_work() is FortificationSite, "KI-Pioniere bauen an der Flagge")
	var left := pioneers.get_fortifications_left()
	var site := pioneers.get_engineering_work()
	for i in 5:
		ai.update(SquadAI.DECISION_INTERVAL + 0.01)
	assert_eq(pioneers.get_fortifications_left(), left, "nur einmal je Halten")
	assert_eq(pioneers.get_engineering_work(), site, "Baustelle läuft weiter")


func test_ai_riflemen_never_fortify() -> void:
	var commander := EnemyCommander.new()
	commander.start_delay = 1000.0
	sandbox.add_child(commander)
	_created.append(commander)
	var rifle := SquadBuilder.new().named("KI-Schützen").of_faction(Faction.Id.SOVIET) \
		.facing(Vector3.BACK).of_type(SquadTypes.get_type(&"rifle")).at(Vector3(0, 0, -40)).build(sandbox)
	var ai := commander.add_squad(rifle, Vector3(0, 0, -150))
	ai.change_state(SquadAIHoldState.new())
	for i in 10:
		ai.update(SquadAI.DECISION_INTERVAL + 0.01)
	assert_null(rifle.get_engineering_work(), "kein Bau ohne Pioniere")
