extends Node
var _fails := 0
var shots := {0: 0, 1: 0}
var deaths := {0: 0, 1: 0}
var hits := 0
var impacts := {}
var suppressed := 0
var orders: Array = []
var falls := 0
func check(c: bool, m: String) -> void:
	if c: print("OK   ", m)
	else:
		_fails += 1; print("FAIL ", m)
func frames(n: int) -> void:
	for i in n: await get_tree().physics_frame
func _ready() -> void:
	_run.call_deferred()
func _run() -> void:
	GameEvents.shot_fired.connect(func(_w, _m, _d, f): shots[f] += 1)
	GameEvents.soldier_died.connect(func(s: Soldier, _p): deaths[s.get_faction()] += 1)
	GameEvents.soldier_hit.connect(func(_s, _p): hits += 1)
	GameEvents.bullet_impact.connect(func(_p, surf): impacts[surf] = impacts.get(surf, 0) + 1)
	GameEvents.soldier_suppressed.connect(func(_s, _p): suppressed += 1)
	GameEvents.order_issued.connect(func(k, f, _p): orders.append([k, f]))
	GameEvents.tree_or_fence_fallen.connect(func(_o): falls += 1)
	var scene: Node = load("res://scenes/maps/test_map.tscn").instantiate()
	get_tree().root.add_child(scene)
	get_tree().current_scene = scene
	await frames(5)
	var nav: NavRegion = scene.get_node("Navigation")
	var t := 0
	while not nav.is_nav_ready and t < 4000:
		await get_tree().physics_frame; t += 1
	await frames(60 * 10)
	check(orders.size() >= 2 and orders[0][0] == &"move", "order_issued gemeldet: %s" % [orders])
	var players: Array[Squad] = SquadRegistry.get_player_squads()
	var pc: PlayerController = scene.get_node("PlayerController")
	var inv := pc.get_invoker()
	# Trupp 2: Feuer halten
	inv.execute(FireModeCommand.new(true), players[1].as_order_receiver())
	check(players[1].is_holding_fire(), "Trupp 2 hält Feuer")
	var p2_fired := [0]
	for s in players[1].alive_soldiers():
		s.get_combat().fired.connect(func(): p2_fired[0] += 1)
	# Vorrücken ins offene Feld ~120 m vor den Feindgraben
	inv.execute(StanceCommand.new(Stance.Id.CROUCH), pc.get_selection().as_order_receiver() if false else players[0].as_order_receiver())
	inv.execute(StanceCommand.new(Stance.Id.CROUCH), players[1].as_order_receiver())
	inv.execute(MoveCommand.new(Vector3(-15, 0, 74), Vector3(0,0,-1), true), players[0].as_order_receiver())
	inv.execute(MoveCommand.new(Vector3(15, 0, 74), Vector3(0,0,-1), true), players[1].as_order_receiver())
	var enemy: Squad = SquadRegistry.get_squads_of(Faction.Id.SOVIET)[0]
	inv.execute(AttackCommand.new(enemy), players[0].as_order_receiver())
	check(players[0].get_focus_target() == enemy, "Zieltrupp gesetzt")
	for k in 10:
		await frames(60 * 10)
		print("t=%ds Schüsse D:%d S:%d  Tote D:%d S:%d  Verwundet:%d  Niedergehalten:%d" % [(k+1)*10, shots[0], shots[1], deaths[0], deaths[1], hits, suppressed])
	check(shots[0] > 20 and shots[1] > 20, "Beide Seiten schießen")
	check(deaths[0] + deaths[1] > 0, "Es gibt Gefallene")
	check(p2_fired[0] == 0, "Trupp 2 hat Feuer gehalten (%d)" % p2_fired[0])
	check(impacts.size() >= 2, "Einschläge: %s" % [impacts])
	check(suppressed > 0, "Niederhaltung gemeldet")
	var alive := players[0].get_alive_strength()
	check(alive < 10 or deaths[1] > 0, "Verluste wirken sich aus (Trupp 1: %d/10)" % alive)
	# Tote sind nicht mehr wählbar / zielbar
	for s in players[0]._soldiers:
		if not s.is_alive():
			check(s.collision_layer == 0 and not s.is_in_group(&"soldiers") and s.get_state() is SoldierDeadState, "Gefallener korrekt")
			break
	# Feuer frei für Trupp 2
	inv.execute(FireModeCommand.new(false), players[1].as_order_receiver())
	await frames(60 * 8)
	check(p2_fired[0] > 0 or players[1].get_alive_strength() == 0, "Trupp 2 schießt nach Feuer frei (%d, lebend %d)" % [p2_fired[0], players[1].get_alive_strength()])
	# Zaun durch Beschuss
	var fence: Destructible = get_tree().get_first_node_in_group(&"fences")
	check(fence.bullet_hits_to_fell == 10 and fence.can_be_trampled(), "Zaun: 10 Treffer, umlaufbar")
	var tree: Destructible = get_tree().get_first_node_in_group(&"trees")
	check(tree.bullet_hits_to_fell == 60 and not tree.can_be_trampled(), "Baum: 60 Treffer, nicht umlaufbar")
	var f0 := falls
	for i in 10: fence.take_bullet(Vector3.FORWARD)
	check(fence.is_destroyed and falls == f0 + 1, "Zaun fällt nach 10 Treffern")
	print("ERGEBNIS: ", "ALLES OK" if _fails == 0 else "%d FEHLER" % _fails)
	get_tree().quit(_fails)
