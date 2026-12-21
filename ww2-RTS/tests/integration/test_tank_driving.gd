extends "res://tests/framework/integration_case.gd"
## Fahren und Befehle der Panzer in der Testwelt: Fahrwerk, Hindernisse,
## Bewegungs- und Angriffsbefehl, Befehlsobjekte, Auswahl und Steuerung.
## Spezifikation: PANZER_FAHREN.md.

const EAST: Vector3 = Vector3(1, 0, 0)
const NORTH: Vector3 = Vector3(0, 0, -1)


func get_timeout_seconds() -> float:
	return 120.0


## Stellt einen Panzer des Typs [param kind] an die Stelle [param at]; er
## schaut nach −Z, [param yaw_degrees] dreht ihn nach links.
func _tank(kind: TankBlueprint.Kind, at: Vector3, yaw_degrees: float = 0.0, player: bool = false) -> Tank:
	var tank := Tank.create(kind, 0)
	tank.position = at  # vor dem Einhängen, damit der Körper nie am Ursprung steht
	tank.rotation.y = deg_to_rad(yaw_degrees)
	tank.player_controlled = player
	sandbox.add_child(tank)
	return tank


## Liefert die Blickrichtung der Wanne von [param tank] ohne Höhenanteil.
func _forward(tank: Tank) -> Vector3:
	var forward := -tank.global_basis.z
	forward.y = 0.0
	return forward.normalized()


## Liefert den Abstand von [param tank] zu [param point] ohne Höhe.
func _flat_distance(tank: Tank, point: Vector3) -> float:
	return Vector2(tank.global_position.x - point.x, tank.global_position.z - point.z).length()


## Hält [param targets] [param seconds] lang im Lagebild der Besatzung von [param tank].
func _keep_known(tank: Tank, targets: Array, seconds: float) -> void:
	for i in int(seconds * 60.0):
		for target: Soldier in targets:
			if is_instance_valid(target) and target.is_alive():
				tank.get_observer().get_knowledge().report_seen(target, VisionService.now())
		await get_tree().physics_frame


## Wartet, bis [param tank] steht und keine Fahrt mehr läuft (höchstens [param timeout] s).
func _wait_until_parked(tank: Tank, timeout: float) -> bool:
	return await wait_until(func() -> bool:
		return not tank.get_drive().is_driving() and absf(tank.get_drive().get_speed()) < 0.01, timeout)


# ================================================================ Fahrwerk

func test_tank_drives_to_the_ordered_point() -> void:
	var tank := _tank(TankBlueprint.Kind.PANZER_4, Vector3.ZERO, 0.0, true)
	await wait_frames(2)
	var arrived := watch(tank.get_drive().arrived)
	var target := Vector3(0, 0, -45)
	tank.order_move(target)
	assert_eq(tank.get_commander().get_order_kind(), &"move", "Befehl läuft")
	assert_true(tank.get_drive().is_driving(), "Fahrt läuft")
	var top_speed := 0.0
	var max_speed := tank.get_drive().get_mobility().max_speed
	for i in 60 * 20:
		await get_tree().physics_frame
		top_speed = maxf(top_speed, tank.get_drive().get_speed())
		if int(arrived["count"]) > 0:
			break
	assert_eq(int(arrived["count"]), 1, "Ziel erreicht")
	assert_true(await _wait_until_parked(tank, 4.0), "der Panzer rollt aus und steht")
	assert_true(_flat_distance(tank, target) < 1.2, "steht am Ziel (%.2f m daneben)" % _flat_distance(tank, target))
	assert_almost(top_speed, max_speed, 0.05, "fährt mit Höchsttempo, aber nicht schneller")
	assert_eq(tank.get_commander().get_order_kind(), &"idle", "Befehl erledigt")
	assert_almost(tank.global_position.y, 0.0, 0.05, "bleibt auf dem Boden")
	var tracks := tank.get_visual().get_track_travel()
	assert_almost(tracks.x, 45.0, 2.0, "linke Kette ist den Weg mitgelaufen")
	assert_almost(tracks.y, 45.0, 2.0, "rechte Kette ist den Weg mitgelaufen")


func test_tank_accelerates_and_brakes_gradually() -> void:
	var tank := _tank(TankBlueprint.Kind.T34, Vector3.ZERO)
	await wait_frames(2)
	tank.order_move(Vector3(0, 0, -200))
	await wait_seconds(1.0)
	var mobility := tank.get_drive().get_mobility()
	assert_between(tank.get_drive().get_speed(), 0.5, mobility.acceleration * 1.0 + 0.05, "nach 1 s höchstens a · t")
	await wait_seconds(6.0)
	assert_almost(tank.get_drive().get_speed(), mobility.max_speed, 0.05, "Höchsttempo erreicht")
	var before := tank.global_position
	tank.order_stop()
	assert_eq(tank.get_commander().get_order_kind(), &"idle", "Halt beendet den Befehl")
	assert_true(await _wait_until_parked(tank, 5.0), "kommt zum Stehen")
	var braking_distance := before.distance_to(tank.global_position)
	var expected := mobility.max_speed * mobility.max_speed / (2.0 * mobility.braking)
	assert_almost(braking_distance, expected, 0.6, "Bremsweg v² / 2a")


func test_tank_turns_on_the_spot_towards_a_point_behind_it() -> void:
	var tank := _tank(TankBlueprint.Kind.PANZER_3, Vector3.ZERO)
	await wait_frames(2)
	tank.order_move(Vector3(0, 0, 60))   # genau hinter dem Panzer
	await wait_seconds(2.0)
	var mobility := tank.get_drive().get_mobility()
	assert_true(_flat_distance(tank, Vector3.ZERO) < 0.3, "wendet auf der Stelle")
	var turned := rad_to_deg(NORTH.angle_to(_forward(tank)))
	assert_almost(turned, mobility.turn_rate * 2.0, 3.0, "dreht mit der Wendegeschwindigkeit")
	var tracks := tank.get_visual().get_track_travel()
	assert_true(tracks.x * tracks.y < 0.0, "die Ketten laufen gegenläufig: %s" % tracks)
	assert_true(await wait_until(func() -> bool: return tank.global_position.z > 20.0, 20.0), "fährt danach los")


func test_tank_takes_the_ordered_facing_at_the_goal() -> void:
	var tank := _tank(TankBlueprint.Kind.PANZER_4, Vector3.ZERO)
	await wait_frames(2)
	var arrived := watch(tank.get_drive().arrived)
	tank.order_move(Vector3(0, 0, -25), EAST)
	assert_true(await wait_until(func() -> bool: return int(arrived["count"]) > 0, 25.0), "Ziel und Blickrichtung erreicht")
	assert_true(rad_to_deg(_forward(tank).angle_to(EAST)) < 3.0, "Wanne zeigt nach Osten: %s" % _forward(tank))
	assert_true(_flat_distance(tank, Vector3(0, 0, -25)) < 1.2, "steht am Ziel")


func test_new_order_replaces_the_old_one() -> void:
	var tank := _tank(TankBlueprint.Kind.T34, Vector3.ZERO)
	await wait_frames(2)
	tank.order_move(Vector3(0, 0, -100))
	await wait_seconds(3.0)
	tank.order_move(Vector3(40, 0, 0))
	assert_almost(tank.get_drive().get_destination(), Vector3(40, 0, 0), 0.5, "neues Ziel")
	assert_true(await wait_until(func() -> bool: return _flat_distance(tank, Vector3(40, 0, 0)) < 1.2, 30.0), "fährt zum neuen Ziel")


func test_moving_tank_shoots_less_accurately() -> void:
	var tank := _tank(TankBlueprint.Kind.PANZER_4, Vector3.ZERO)
	await wait_frames(2)
	assert_almost(tank.get_fire_stability(), 1.0, 0.0001, "im Stand volle Trefferchance")
	tank.order_move(Vector3(0, 0, -80))
	await wait_seconds(3.0)
	assert_almost(tank.get_fire_stability(), Tank.MOVING_STABILITY, 0.0001, "in der Fahrt verringert")
	assert_true(Tank.MOVING_STABILITY < 0.7, "deutlich schlechter als im Stand")
	tank.order_stop()
	await _wait_until_parked(tank, 5.0)
	assert_almost(tank.get_fire_stability(), 1.0, 0.0001, "nach dem Halt wieder volle Trefferchance")


func test_tank_follows_the_ground() -> void:
	# Eine 0,6 m hohe Stufe mit Rampe davor (beides Gelände).
	var ramp := sandbox.add_wall(Vector3(0, -0.3, -24), Vector3(20, 0.6, 12.2), &"ground")
	ramp.rotation.x = atan2(0.6, 12.0)
	sandbox.add_wall(Vector3(0, 0, -60), Vector3(20, 0.6, 60), &"ground")
	var tank := _tank(TankBlueprint.Kind.PANZER_4, Vector3.ZERO)
	await wait_frames(3)
	tank.order_move(Vector3(0, 0, -50))
	var steepest := 0.0
	for i in 60 * 25:
		await get_tree().physics_frame
		steepest = maxf(steepest, (-tank.global_basis.z).y)
		if not tank.get_drive().is_driving():
			break
	assert_true(await _wait_until_parked(tank, 4.0), "angekommen")
	assert_almost(tank.global_position.y, 0.6, 0.08, "steht oben auf der Stufe")
	assert_true(steepest > 0.02, "der Bug hebt sich auf der Rampe (%.3f)" % steepest)
	assert_true(absf((-tank.global_basis.z).y) < 0.02, "oben steht er wieder waagerecht")


# ================================================================ Hindernisse

func test_tank_flattens_fences_and_trees() -> void:
	var fence := sandbox.add_destructible(&"fences", Vector3(0, 0, -15), Vector3(8, 1.2, 0.2))
	var tree := sandbox.add_destructible(&"trees", Vector3(0.5, 0, -30))
	var fallen := watch(GameEvents.tree_or_fence_fallen)
	var tank := _tank(TankBlueprint.Kind.T34, Vector3.ZERO)
	await wait_frames(2)
	tank.order_move(Vector3(0, 0, -45))
	assert_true(await wait_until(func() -> bool: return _flat_distance(tank, Vector3(0, 0, -45)) < 1.2, 25.0), "fährt durch bis zum Ziel")
	assert_eq(int(fallen["count"]), 2, "Zaun und Baum sind umgefahren")
	assert_false(fence.can_be_trampled(), "der Zaun liegt")
	assert_true(is_instance_valid(tree), "der Baum liegt als Stamm am Boden")


func test_route_corridor_ignores_fences_and_ground_but_not_walls() -> void:
	var tank := _tank(TankBlueprint.Kind.PANZER_4, Vector3.ZERO)
	sandbox.add_destructible(&"fences", Vector3(0, 0, -15), Vector3(8, 1.2, 0.2))
	sandbox.add_destructible(&"trees", Vector3(0.5, 0, -22))
	sandbox.add_wall(Vector3(0, -0.3, -30), Vector3(20, 0.6, 12), &"ground")
	sandbox.add_wall(Vector3(40, 0, -30), Vector3(6, 0.9, 1))  # niedrig wie Sandsäcke
	await wait_frames(2)
	var planner := TankRoutePlanner.new(tank.get_blueprint().hull_width, [tank.get_body().get_rid()])
	var space := tank.get_world_3d().direct_space_state
	assert_true(planner.is_segment_free(space, Vector3.ZERO, Vector3(0, 0, -60)), "Zaun, Baum und Bodenstufe versperren den Weg nicht")
	assert_false(planner.is_segment_free(space, Vector3(40, 0, 0), Vector3(40, 0, -60)), "eine niedrige Mauer versperrt ihn")
	var beside := 3.0 + tank.get_blueprint().hull_width * 0.5 + 1.0
	assert_true(planner.is_segment_free(space, Vector3(40 + beside, 0, 0), Vector3(40 + beside, 0, -60)), "knapp daneben ist frei")
	assert_false(planner.is_segment_free(space, Vector3(40 + beside - 1.5, 0, 0), Vector3(40 + beside - 1.5, 0, -60)), "der Korridor ist so breit wie der Panzer")
	assert_true(planner.is_segment_free(space, Vector3.ZERO, Vector3(0, 0, -6)), "der eigene Körper zählt nicht")


func test_tank_stops_before_a_wall_and_drives_around_it() -> void:
	var wall := sandbox.add_wall(Vector3(0, 0, -30), Vector3(10, 4, 6))
	var tank := _tank(TankBlueprint.Kind.PANZER_4, Vector3.ZERO)
	await wait_frames(2)
	var arrived := watch(tank.get_drive().arrived)
	var target := Vector3(0, 0, -60)
	tank.order_move(target)
	var half_length := tank.get_blueprint().hull_length * 0.5
	var closest := INF
	for i in 60 * 60:
		await get_tree().physics_frame
		# Abstand der Panzermitte zum Rand der Wand (Kasten 10 × 6 m um (0, −30))
		var dx := maxf(absf(tank.global_position.x - wall.global_position.x) - 5.0, 0.0)
		var dz := maxf(absf(tank.global_position.z - wall.global_position.z) - 3.0, 0.0)
		closest = minf(closest, Vector2(dx, dz).length())
		if int(arrived["count"]) > 0:
			break
	assert_eq(int(arrived["count"]), 1, "kommt hinter der Wand an")
	assert_true(_flat_distance(tank, target) < 1.5, "steht am Ziel")
	assert_true(closest > half_length * 0.45, "fährt nicht in die Wand (kleinster Abstand der Mitte %.2f m)" % closest)


func test_tank_gives_up_when_boxed_in() -> void:
	# Nach vorn und zu beiden Seiten versperrt, nur nach hinten offen.
	sandbox.add_wall(Vector3(0, 0, -14), Vector3(40, 4, 2))
	sandbox.add_wall(Vector3(-9, 0, 2), Vector3(2, 4, 34))
	sandbox.add_wall(Vector3(9, 0, 2), Vector3(2, 4, 34))
	var tank := _tank(TankBlueprint.Kind.PANZER_3, Vector3.ZERO)
	await wait_frames(2)
	var blocked := watch(tank.get_drive().blocked)
	tank.order_move(Vector3(0, 0, -60))
	assert_true(await wait_until(func() -> bool: return int(blocked["count"]) > 0, 30.0), "gibt die Fahrt auf")
	assert_eq(tank.get_commander().get_order_kind(), &"idle", "Befehl beendet")
	assert_false(tank.get_drive().is_driving(), "keine Fahrt mehr")
	assert_true(tank.global_position.z > -14.0 + 1.0 + tank.get_blueprint().hull_length * 0.5 - 0.5, "steht vor der Wand, nicht darin (z = %.2f)" % tank.global_position.z)


func test_wreck_blocks_other_tanks() -> void:
	var wreck := _tank(TankBlueprint.Kind.T34, Vector3(0, 0, -30), 90.0)
	var tank := _tank(TankBlueprint.Kind.PANZER_4, Vector3.ZERO)
	tank.set_hold_fire(true)
	await wait_frames(2)
	wreck.destroy()
	tank.order_move(Vector3(0, 0, -60))
	var closest := INF
	for i in 60 * 60:
		await get_tree().physics_frame
		closest = minf(closest, _flat_distance(tank, wreck.global_position))
		if not tank.get_drive().is_driving():
			break
	assert_true(_flat_distance(tank, Vector3(0, 0, -60)) < 1.5, "umfährt das Wrack und kommt an")
	assert_true(closest > 3.0, "hält Abstand zum Wrack (%.2f m)" % closest)


# ================================================================ Angriffsbefehl

func test_attack_order_drives_into_range_and_stops_to_fire() -> void:
	var tank := _tank(TankBlueprint.Kind.T34, Vector3.ZERO)
	var enemy := _tank(TankBlueprint.Kind.PANZER_4, Vector3(0, 0, -345), 180.0)
	enemy.set_hold_fire(true)
	tank.set_hold_fire(true)
	await wait_seconds(1.0)
	assert_null(tank.get_main_gun().get_target(), "außer Reichweite: kein Ziel")
	tank.order_attack(enemy)
	assert_eq(tank.get_commander().get_order_kind(), &"attack", "Befehl läuft")
	assert_false(tank.is_holding_fire(), "der Angriffsbefehl hebt das Feuerverbot auf")
	assert_true(await wait_until(func() -> bool: return tank.get_drive().is_driving(), 2.0), "fährt los")
	assert_true(await wait_until(func() -> bool: return tank.get_main_gun().get_target() == enemy, 30.0), "nimmt das Ziel auf, sobald es in Reichweite ist")
	var shots := watch(tank.get_main_gun().fired)
	assert_true(await _wait_until_parked(tank, 6.0), "hält zum Feuern an")
	var distance := tank.global_position.distance_to(enemy.global_position)
	assert_between(distance, 250.0, TankGuns.RANGE, "steht an der Grenze der Reichweite")
	# Der erste Schuss kann schon im Ausrollen fallen; danach lädt die Kanone nach.
	var reload: float = tank.get_main_gun().get_weapon().reload_time
	assert_true(await wait_until(func() -> bool: return int(shots["count"]) >= 1, reload + 3.0), "feuert auf das befohlene Ziel")
	assert_false(tank.get_drive().is_driving(), "und bleibt dabei stehen")


func test_attack_order_ends_when_the_target_is_destroyed() -> void:
	var tank := _tank(TankBlueprint.Kind.T34, Vector3.ZERO)
	var enemy := _tank(TankBlueprint.Kind.PANZER_3, Vector3(0, 0, -340), 180.0)
	enemy.set_hold_fire(true)
	await wait_frames(2)
	tank.order_attack(enemy)
	await wait_seconds(2.0)
	assert_true(tank.get_drive().is_driving(), "auf dem Weg zum Ziel")
	enemy.destroy()
	await wait_seconds(1.0)
	assert_eq(tank.get_commander().get_order_kind(), &"idle", "Befehl beendet")
	assert_true(await _wait_until_parked(tank, 5.0), "bleibt stehen")
	assert_null(tank.get_commander().get_focus_selector().get_focus(), "kein befohlenes Ziel mehr")


func test_attack_order_prefers_the_ordered_squad() -> void:
	var tank := _tank(TankBlueprint.Kind.PANZER_4, Vector3.ZERO)
	tank.set_hold_fire(true)
	var near := lone_soldier(Faction.Id.SOVIET, Vector3(-12, 0, -70))
	var far := lone_soldier(Faction.Id.SOVIET, Vector3(15, 0, -130))
	await _keep_known(tank, [near, far], 0.2)
	tank.set_hold_fire(false)
	await _keep_known(tank, [near, far], 0.8)
	assert_true(tank.get_main_gun().get_target() == near, "ohne Befehl: das nächste Ziel")
	tank.order_attack(far.get_squad())
	await _keep_known(tank, [near, far], 0.8)
	assert_true(tank.get_main_gun().get_target() == far, "mit Befehl: der befohlene Trupp")
	assert_false(tank.get_drive().is_driving(), "in Reichweite und mit Schussbahn bleibt der Panzer stehen")
	assert_true(tank.get_commander().get_focus_selector().get_focus() == far.get_squad(), "befohlenes Ziel")


func test_attack_order_on_unseen_squad_approaches_but_keeps_distance() -> void:
	var tank := _tank(TankBlueprint.Kind.T34, Vector3.ZERO)
	var squad := sandbox.spawn_squad("Fern", Faction.Id.GERMAN, Vector3(0, 0, -180), Vector3(0, 0, 1))
	squad.execute_stance(Stance.Id.PRONE)   # liegend erst aus 17 m zu entdecken
	await wait_frames(3)
	tank.order_attack(squad)
	assert_true(await wait_until(func() -> bool: return tank.get_drive().is_driving(), 2.0), "fährt auf den Trupp zu")
	assert_true(await _wait_until_parked(tank, 40.0), "hält an")
	var distance := _flat_distance(tank, squad.get_center())
	assert_almost(distance, TankAttackState.STAND_OFF, 4.0, "bleibt auf Abstand (%.1f m)" % distance)
	assert_eq(tank.get_commander().get_order_kind(), &"attack", "der Befehl gilt weiter")


func test_own_faction_and_itself_are_no_attack_targets() -> void:
	var tank := _tank(TankBlueprint.Kind.PANZER_4, Vector3.ZERO)
	await wait_frames(2)
	tank.order_attack(tank)
	assert_eq(tank.get_commander().get_order_kind(), &"idle", "sich selbst greift er nicht an")
	var friend := _tank(TankBlueprint.Kind.PANZER_3, Vector3(30, 0, -100))
	tank.order_attack(friend)
	await wait_seconds(1.5)
	assert_null(tank.get_main_gun().get_target(), "auf die eigene Partei schießt er auch auf Befehl nicht")


func test_destroyed_tank_ignores_orders_and_stops() -> void:
	var tank := _tank(TankBlueprint.Kind.PANZER_4, Vector3.ZERO)
	await wait_frames(2)
	tank.order_move(Vector3(0, 0, -100))
	await wait_seconds(4.0)
	tank.destroy()
	assert_true(await _wait_until_parked(tank, 5.0), "das Wrack rollt aus")
	var rest := tank.global_position
	tank.order_move(Vector3(50, 0, 0))
	tank.order_attack(_tank(TankBlueprint.Kind.T34, Vector3(0, 0, -200)))
	await wait_seconds(1.0)
	assert_almost(tank.global_position, rest, 0.01, "ein Wrack fährt nicht mehr")
	assert_true(tank.as_order_receiver().is_empty(), "als Befehlsempfänger leer")


# ================================================================ Befehlsobjekte

func test_commands_reach_tanks_through_the_invoker() -> void:
	var a := _tank(TankBlueprint.Kind.PANZER_4, Vector3(-10, 0, 0))
	var b := _tank(TankBlueprint.Kind.PANZER_3, Vector3(10, 0, 0))
	var enemy := _tank(TankBlueprint.Kind.T34, Vector3(0, 0, -200), 180.0)
	for tank: Tank in [a, b, enemy]:
		tank.set_hold_fire(true)
	await wait_frames(2)
	var invoker := CommandInvoker.new()
	var executed := watch(invoker.command_executed)
	var issued := watch(GameEvents.order_issued)
	var group := TankOrderGroup.new([a, b])
	assert_eq(group.size(), 2, "zwei Panzer in der Gruppe")
	assert_eq(group.get_faction(), Faction.Id.GERMAN, "Partei der Gruppe")
	invoker.execute(MoveCommand.new(Vector3(0, 0, -60), NORTH, false, false), group)
	assert_eq(a.get_commander().get_order_kind(), &"move", "Panzer A fährt")
	assert_eq(b.get_commander().get_order_kind(), &"move", "Panzer B fährt")
	var gap := a.get_drive().get_destination().distance_to(b.get_drive().get_destination())
	assert_almost(gap, TankOrderGroup.TANK_SPACING, 0.5, "die Ziele liegen nebeneinander")
	assert_almost((a.get_drive().get_destination() + b.get_drive().get_destination()) * 0.5, Vector3(0, 0, -60), 0.5, "um den befohlenen Punkt")
	assert_eq(issued["args"][0][0], &"move", "Befehl wird wie bei den Trupps gemeldet")
	invoker.execute(FireModeCommand.new(false), group)
	assert_false(a.is_holding_fire() or b.is_holding_fire(), "Feuer frei für beide")
	assert_false(group.is_holding_fire(), "die Gruppe meldet Feuer frei")
	invoker.execute(AttackTankCommand.new(enemy), group)
	assert_eq(a.get_commander().get_order_kind(), &"attack", "A greift an")
	assert_true(b.get_commander().get_focus_selector().get_focus() == enemy, "B hat den Panzer als Ziel")
	invoker.execute(StopCommand.new(), group)
	assert_eq(a.get_commander().get_order_kind(), &"idle", "Halt für A")
	assert_eq(b.get_commander().get_order_kind(), &"idle", "Halt für B")
	var squad := sandbox.spawn_squad("Ziel", Faction.Id.SOVIET, Vector3(0, 0, -150), Vector3(0, 0, 1))
	invoker.execute(AttackCommand.new(squad), group)
	assert_true(a.get_commander().get_focus_selector().get_focus() == squad, "der vorhandene Angriffsbefehl gilt auch für Panzer")
	invoker.execute(StanceCommand.new(Stance.Id.PRONE), group)
	invoker.execute(RejoinCommand.new(), group)
	assert_eq(a.get_commander().get_order_kind(), &"attack", "Haltung und Eingliedern lassen Panzer unberührt")
	assert_eq(int(executed["count"]), 7, "alle Befehle liefen über den Ausführer")


func test_attack_tank_command_describes_and_expires() -> void:
	var tank := _tank(TankBlueprint.Kind.PANZER_4, Vector3.ZERO)
	var enemy := _tank(TankBlueprint.Kind.T34, Vector3(0, 0, -120), 180.0)
	enemy.set_hold_fire(true)
	tank.set_hold_fire(true)
	await wait_frames(2)
	var command := AttackTankCommand.new(enemy)
	assert_eq(command.get_order_kind(), &"attack", "Art des Befehls")
	assert_true(command.describe().contains("T-34"), "Beschreibung nennt das Ziel: %s" % command.describe())
	assert_almost(command.get_order_position(tank.as_order_receiver()), enemy.global_position, 0.01, "Ort ist der Zielpanzer")
	assert_true(command.is_executable(), "ausführbar, solange das Ziel fährt")
	command.execute(tank.as_order_receiver())
	assert_eq(tank.get_commander().get_order_kind(), &"attack", "wirkt auch auf einen einzelnen Panzer")
	# Ein Trupp kann keinen Panzer bekämpfen: der Befehl lässt ihn unberührt.
	var squad := sandbox.spawn_squad("Schützen", Faction.Id.GERMAN, Vector3(60, 0, 60), NORTH)
	command.execute(squad.as_order_receiver())
	assert_null(squad.get_focus_target(), "Trupps ignorieren den Befehl")
	enemy.destroy()
	assert_false(command.is_executable(), "nicht mehr ausführbar, wenn das Ziel zerstört ist")


# ================================================================ Auswahl und Steuerung

## Stellt eine Kamera senkrecht über die Testwelt und liefert sie.
func _camera_above(center: Vector3, height: float) -> Camera3D:
	var camera := Camera3D.new()
	sandbox.add_child(camera)
	camera.look_at_from_position(center + Vector3.UP * height, center, Vector3.FORWARD)
	camera.make_current()
	return camera


## Liefert die Steuerung der Panzer in der Testwelt.
func _controller() -> TankController:
	return get_tree().get_first_node_in_group(TankController.GROUP) as TankController


## Schickt einen Klick (Drücken und Loslassen) der Taste [param button] an
## [param controller]; mit [param to] wird von [param from] dorthin gezogen.
func _click(controller: TankController, button: MouseButton, from: Vector2, shift: bool = false, to: Vector2 = Vector2.INF) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.pressed = pressed
		event.shift_pressed = shift
		event.position = from if pressed or to == Vector2.INF else to
		controller._unhandled_input(event)


func test_selection_marks_tanks_and_drops_wrecks() -> void:
	var a := _tank(TankBlueprint.Kind.PANZER_4, Vector3(-10, 0, 0), 0.0, true)
	var b := _tank(TankBlueprint.Kind.PANZER_3, Vector3(10, 0, 0), 0.0, true)
	await wait_frames(2)
	var selection := TankSelection.new()
	var changed := watch(selection.changed)
	var marked := watch(a.selection_changed)
	selection.select_only(a)
	assert_true(a.is_selected() and not b.is_selected(), "nur A ist ausgewählt")
	var ring := a.get_node_or_null(^"SelectionRing") as TankSelectionRing
	assert_true(ring != null and ring.visible, "A zeigt den Auswahlring")
	selection.toggle(b)
	assert_eq(selection.get_tanks().size(), 2, "B kommt dazu")
	selection.toggle(a)
	assert_true(not a.is_selected() and b.is_selected(), "A ist wieder abgewählt")
	assert_false(ring.visible, "der Ring von A ist aus")
	assert_eq(int(marked["count"]), 2, "A meldet Aus- und Abwahl")
	b.destroy()
	assert_true(selection.is_empty(), "ein Wrack fällt aus der Auswahl")
	assert_false(b.is_selected(), "und ist nicht mehr markiert")
	selection.set_tanks([a, a, b])
	assert_eq(selection.get_tanks(), [a] as Array[Tank], "jeden nur einmal, keine Wracks")
	selection.clear()
	assert_true(selection.is_empty(), "Auswahl aufgehoben")
	assert_true(int(changed["count"]) >= 5, "Beobachter werden benachrichtigt")


func test_player_tanks_bring_their_controller() -> void:
	assert_null(_controller(), "ohne Panzer des Spielers keine Steuerung")
	_tank(TankBlueprint.Kind.T34, Vector3(0, 0, -100), 180.0)
	await wait_frames(2)
	assert_null(_controller(), "gegnerische Panzer brauchen keine")
	_tank(TankBlueprint.Kind.PANZER_4, Vector3(-10, 0, 0), 0.0, true)
	_tank(TankBlueprint.Kind.PANZER_3, Vector3(10, 0, 0), 0.0, true)
	await wait_frames(2)
	assert_not_null(_controller(), "die Steuerung entsteht mit dem ersten Panzer des Spielers")
	assert_eq(get_tree().get_nodes_in_group(TankController.GROUP).size(), 1, "genau eine je Szene")


func test_left_click_selects_own_tanks_only() -> void:
	var own := _tank(TankBlueprint.Kind.PANZER_4, Vector3(-15, 0, 0), 0.0, true)
	var second := _tank(TankBlueprint.Kind.PANZER_3, Vector3(15, 0, 0), 0.0, true)
	var enemy := _tank(TankBlueprint.Kind.T34, Vector3(0, 0, -40), 180.0)
	for tank: Tank in [own, second, enemy]:
		tank.set_hold_fire(true)
	var camera := _camera_above(Vector3(0, 0, -15), 90.0)
	await wait_frames(3)
	var controller := _controller()
	var selection := controller.get_selection()
	_click(controller, MOUSE_BUTTON_LEFT, camera.unproject_position(own.get_aim_point()))
	assert_eq(selection.get_tanks(), [own] as Array[Tank], "Klick wählt den eigenen Panzer")
	_click(controller, MOUSE_BUTTON_LEFT, camera.unproject_position(second.get_aim_point()), true)
	assert_eq(selection.get_tanks().size(), 2, "Shift + Klick nimmt den zweiten dazu")
	_click(controller, MOUSE_BUTTON_LEFT, camera.unproject_position(enemy.get_aim_point()))
	assert_true(selection.is_empty(), "ein Klick auf den Gegner wählt nichts und hebt die Auswahl auf")
	var from := camera.unproject_position(Vector3(-25, 0, 12))
	var to := camera.unproject_position(Vector3(25, 0, -12))
	_click(controller, MOUSE_BUTTON_LEFT, from, false, to)
	assert_eq(selection.get_tanks().size(), 2, "der Rahmen wählt beide eigenen Panzer")
	assert_false(enemy.is_selected(), "nie den Gegner")
	_click(controller, MOUSE_BUTTON_LEFT, camera.unproject_position(Vector3(40, 0, 30)))
	assert_true(selection.is_empty(), "Klick ins Leere hebt die Auswahl auf")


func test_right_click_orders_move_and_attack() -> void:
	var own := _tank(TankBlueprint.Kind.PANZER_4, Vector3(-15, 0, 0), 0.0, true)
	var enemy := _tank(TankBlueprint.Kind.T34, Vector3(10, 0, -45), 180.0)
	own.set_hold_fire(true)
	enemy.set_hold_fire(true)
	var camera := _camera_above(Vector3(0, 0, -15), 90.0)
	await wait_frames(3)
	var controller := _controller()
	var ground := Vector3(20, 0, 10)
	_click(controller, MOUSE_BUTTON_RIGHT, camera.unproject_position(ground))
	assert_eq(own.get_commander().get_order_kind(), &"idle", "ohne Auswahl kein Befehl")
	controller.get_selection().select_only(own)
	_click(controller, MOUSE_BUTTON_RIGHT, camera.unproject_position(ground))
	assert_eq(own.get_commander().get_order_kind(), &"move", "Rechtsklick auf den Boden: fahren")
	assert_almost(own.get_drive().get_destination(), ground, 0.6, "zum angeklickten Punkt")
	_click(controller, MOUSE_BUTTON_RIGHT, camera.unproject_position(enemy.get_aim_point()))
	assert_eq(own.get_commander().get_order_kind(), &"attack", "Rechtsklick auf gegnerischen Panzer: angreifen")
	assert_true(own.get_commander().get_focus_selector().get_focus() == enemy, "dieser Panzer ist das Ziel")
	assert_false(own.is_holding_fire(), "Feuer frei")
	# Rechts ziehen legt die Blickrichtung am Ziel fest.
	_click(controller, MOUSE_BUTTON_RIGHT, camera.unproject_position(Vector3(-20, 0, 20)), false, camera.unproject_position(Vector3(-5, 0, 20)))
	assert_eq(own.get_commander().get_order_kind(), &"move", "neuer Fahrbefehl ersetzt den Angriff")
	assert_almost(own.get_drive().get_destination(), Vector3(-20, 0, 20), 0.6, "Ziel ist der Punkt des Drückens")
	assert_true(await wait_until(func() -> bool: return not own.get_drive().is_driving(), 40.0), "Fahrt beendet")
	assert_true(rad_to_deg(_forward(own).angle_to(EAST)) < 3.0, "Wanne zeigt in die gezogene Richtung")


func test_right_click_on_known_enemy_squad_orders_attack() -> void:
	var own := _tank(TankBlueprint.Kind.PANZER_4, Vector3(-15, 0, 0), 0.0, true)
	own.set_hold_fire(true)
	var soldier := lone_soldier(Faction.Id.SOVIET, Vector3(5, 0, -40))
	sandbox.add_wall(Vector3(-5, 0, -20), Vector3(24, 4, 2))  # der Panzer sieht ihn nicht
	var camera := _camera_above(Vector3(0, 0, -15), 90.0)
	await wait_seconds(1.0)
	var controller := _controller()
	controller.get_selection().select_only(own)
	assert_false(own.get_observer().known_soldiers().has(soldier), "hinter der Mauer unentdeckt")
	var on_screen := camera.unproject_position(LineOfSight.aim_point_of(soldier))
	_click(controller, MOUSE_BUTTON_RIGHT, on_screen)
	assert_eq(own.get_commander().get_order_kind(), &"move", "unentdeckte Gegner lassen sich nicht angreifen (Nebel des Krieges)")
	own.order_stop()
	own.get_observer().get_knowledge().report_seen(soldier, VisionService.now())
	_click(controller, MOUSE_BUTTON_RIGHT, on_screen)
	assert_eq(own.get_commander().get_order_kind(), &"attack", "aufgeklärter Trupp: angreifen")
	assert_true(own.get_commander().get_focus_selector().get_focus() == soldier.get_squad(), "dieser Trupp ist das Ziel")


func test_tank_fog_of_war_shows_what_own_tanks_see() -> void:
	var own := _tank(TankBlueprint.Kind.PANZER_4, Vector3(-15, 0, 0), 0.0, true)
	own.set_hold_fire(true)
	var soldier := lone_soldier(Faction.Id.SOVIET, Vector3(5, 0, -40))
	sandbox.add_wall(Vector3(-5, 0, -20), Vector3(24, 4, 2))  # der Panzer sieht ihn nicht
	var fog := TankFogOfWar.new(Faction.Id.GERMAN)
	sandbox.add_child(fog)
	await wait_seconds(0.5)
	assert_false(soldier.visible, "unentdeckte Gegner sind ausgeblendet")
	own.get_observer().get_knowledge().report_seen(soldier, VisionService.now())
	await wait_frames(3)
	assert_true(soldier.visible, "was der eigene Panzer sieht, wird gezeigt")
	own.destroy()
	await wait_frames(3)
	assert_false(soldier.visible, "ein Wrack sieht nichts mehr")
	fog.free()
	soldier.visible = true


func test_hold_fire_key_toggles_selected_tanks() -> void:
	var own := _tank(TankBlueprint.Kind.PANZER_4, Vector3.ZERO, 0.0, true)
	var other := _tank(TankBlueprint.Kind.PANZER_3, Vector3(20, 0, 0), 0.0, true)
	await wait_frames(3)
	var controller := _controller()
	controller.get_selection().select_only(own)
	var key := InputEventAction.new()
	key.action = &"hold_fire"
	key.pressed = true
	controller._unhandled_input(key)
	assert_true(own.is_holding_fire(), "H: Feuer halten")
	assert_false(other.is_holding_fire(), "nur für die Auswahl")
	controller._unhandled_input(key)
	assert_false(own.is_holding_fire(), "H noch einmal: Feuer frei")
	controller.request_move(Vector3(0, 0, -30))
	assert_eq(own.get_commander().get_order_kind(), &"move", "Befehle auch ohne Maus (für Bedienelemente)")
	controller.request_stop()
	assert_eq(own.get_commander().get_order_kind(), &"idle", "Halt")
