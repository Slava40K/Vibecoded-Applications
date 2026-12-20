extends Node
## Automatischer Rauchtest: lädt die Testkarte, wartet auf die Wegfindung,
## prüft Trupps, Befehle, Deckung, Zerstörung und die Oberfläche.

var _fails: int = 0

func check(cond: bool, msg: String) -> void:
	if cond:
		print("OK   ", msg)
	else:
		_fails += 1
		print("FAIL ", msg)

func wait_frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var scene: Node = load("res://scenes/maps/test_map.tscn").instantiate()
	get_tree().root.add_child(scene)
	get_tree().current_scene = scene
	await wait_frames(5)
	var nav: NavRegion = scene.get_node("Navigation")
	var t := 0
	while not nav.is_nav_ready and t < 4000:
		await get_tree().physics_frame
		t += 1
	check(nav.is_nav_ready, "Wegfindung fertig nach %d Frames" % t)
	var reg = get_tree().root.get_node("SquadRegistry")
	var all: Array = reg.get_all()
	check(all.size() == 4, "4 Trupps angemeldet (%d)" % all.size())
	var players: Array = reg.get_player_squads()
	check(players.size() == 2, "2 Spieler-Trupps")
	var sq: Squad = players[0]
	check(sq.get_total_strength() == 10 and sq.get_alive_strength() == 10, "Trupp hat 10 Soldaten")
	var s0: Soldier = sq.alive_soldiers()[0]
	check(s0.get_role() == SoldierRole.Id.LEADER and s0.get_weapon().id == &"mp40", "Truppführer mit MP 40")
	check(sq.alive_soldiers()[1].get_weapon().id == &"mg34", "MG-Schütze mit MG 34")
	var enemy: Squad = reg.get_squads_of(Faction.Id.SOVIET)[0]
	check(enemy.alive_soldiers()[2].get_weapon().id == &"mosin", "Gegner-Schütze mit Mosin")
	check(Weapons.get_weapon(&"kar98k") == Weapons.get_weapon(&"kar98k"), "Flyweight: gleiche Waffe = gleiches Objekt")
	check(Weapons.get_data(&"mp40")["length"] == 0.83, "Vertrag Weapons.get_data")

	# Gegner laufen in den Graben
	await wait_frames(60 * 12)
	var in_cover := 0
	for s in enemy.alive_soldiers():
		if s.get_state() is SoldierInCoverState:
			in_cover += 1
	check(in_cover >= 5, "Gegner in Deckung: %d/10" % in_cover)
	check(enemy.alive_soldiers()[0].get_stance() != Stance.Id.PRONE, "Gegnerhaltung plausibel")

	# Spielerbefehl über Controller: Auswahl + Bewegen in Spielergraben
	var pc: PlayerController = scene.get_node("PlayerController")
	var panel: SquadPanel = scene.get_node("HUD/SquadPanel")
	check(panel.get_child_count() == 2, "Trupp-Leiste hat 2 Knöpfe")
	var sel := pc.get_selection()
	sel.set_squads(players)
	check((panel.get_child(0) as Button).button_pressed, "Knopf zeigt Auswahl")
	var recv := sel.as_order_receiver()
	# Player trench: find cover points with z > 0
	var player_cover: CoverPoint = null
	for n in get_tree().get_nodes_in_group(&"cover_points"):
		var cp := n as CoverPoint
		if cp.global_position.z > 50 and cp.global_position.z < 100 and cp.get_facing().z < -0.5:
			player_cover = cp
			break
	check(player_cover != null, "Spieler-Deckung gefunden bei %s" % (player_cover.global_position if player_cover else Vector3.ZERO))
	pc.get_invoker().execute(MoveCommand.new(player_cover.global_position, Vector3.ZERO, true), recv)
	check(pc.get_invoker().get_history().size() == 1, "Befehl protokolliert: " + pc.get_invoker().get_history()[0].describe())
	await wait_frames(2)
	check(sq.alive_soldiers()[0].is_moving(), "Soldat läuft")
	await wait_frames(60 * 25)
	var c1 := 0
	var moving := 0
	for s: Soldier in sq.alive_soldiers() + players[1].alive_soldiers():
		if s.get_state() is SoldierInCoverState:
			c1 += 1
		if s.is_moving():
			moving += 1
	check(c1 >= 8, "Spieler in Deckung: %d/20" % c1)
	check(moving == 0, "Niemand läuft mehr (%d)" % moving)
	# Deckung doppelt belegt?
	var owners := {}
	var dup := false
	for s: Soldier in sq.alive_soldiers() + players[1].alive_soldiers():
		var cp: CoverPoint = s.get_current_cover()
		if cp:
			if owners.has(cp): dup = true
			owners[cp] = true
	check(not dup, "Keine Deckung doppelt belegt")

	# Haltungsbefehl
	pc.get_invoker().execute(StanceCommand.new(Stance.Id.PRONE), recv)
	await wait_frames(3)
	check(sq.alive_soldiers()[3].get_stance() == Stance.Id.PRONE, "Haltung liegen übernommen")
	# Formation ohne Deckung (vorher wieder aufstehen, liegend kriecht der Trupp mit 0,6 m/s)
	pc.get_invoker().execute(StanceCommand.new(Stance.AUTOMATIC), recv)
	pc.get_invoker().execute(MoveCommand.new(Vector3(0, 0, 140), Vector3(0,0,-1), false), recv)
	await wait_frames(2)
	check(player_cover.is_free() or not player_cover.is_held_by(sq.alive_soldiers()[0]), "Deckung beim Weggehen freigegeben")
	await wait_frames(60 * 40)
	var idle := 0
	for s in sq.alive_soldiers():
		if s.get_state() is SoldierIdleState:
			idle += 1
	check(idle == 10, "Trupp in Formation angekommen: %d/10" % idle)

	# Zerstörung
	var tree_node: Destructible = get_tree().get_first_node_in_group(&"trees") as Destructible
	var rebakes := [0]
	get_tree().root.get_node("GameEvents").world_geometry_changed.connect(func() -> void: rebakes[0] += 1)
	tree_node.knock_down(Vector3.RIGHT)
	tree_node.knock_down(Vector3.RIGHT)
	check(tree_node.is_destroyed and tree_node.collision_layer == 0, "Baum umgeworfen, Kollision aus")
	await wait_frames(90)
	check(rebakes[0] == 1, "Kartenänderung gemeldet (%d)" % rebakes[0])

	# OrderMarker prototype
	var proto := OrderMarker.create_prototype()
	var m1 := proto.spawn_copy(scene, Vector3(0,0,100), Vector3.FORWARD)
	var m2 := proto.spawn_copy(scene, Vector3(5,0,100), Vector3.FORWARD)
	check(m1._material != m2._material, "Markierungen mit eigenem Material")
	proto.free()
	await wait_frames(70)
	check(not is_instance_valid(m1), "Markierung verschwindet")

	print("ERGEBNIS: ", "ALLES OK" if _fails == 0 else "%d FEHLER" % _fails)
	get_tree().quit(_fails)
