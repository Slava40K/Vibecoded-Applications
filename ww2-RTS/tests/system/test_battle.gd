extends "res://tests/framework/map_case.gd"
## Systemtest: Gefecht auf der echten Karte über mehrere Minuten Spielzeit. In jedem
## Physikbild werden Invarianten geprüft (Regeln, die nie verletzt werden dürfen).
## Zusätzlich gibt der Test Kennzahlen zum Balancing aus.

var violations: Dictionary = {}
var shots := {0: 0, 1: 0}
var deaths := {0: 0, 1: 0}
var first_death_time: float = -1.0
var elapsed: float = 0.0
## Soldaten, die „in Deckung“ weit vom Punkt entfernt sind: Name → größte Entfernung.
var far_cover: Dictionary = {}
## Soldaten unter dem Gelände: Name → erste Beobachtung.
var under_ground: Dictionary = {}
## Todeszeitpunkt je Soldat (für die Prüfung „Toter bewegt sich“ erst nach dem Umfallen).
var death_time: Dictionary = {}


func _violate(msg: String) -> void:
	violations[msg] = violations.get(msg, 0) + 1


func _all_soldiers() -> Array[Soldier]:
	var result: Array[Soldier] = []
	for sq in SquadRegistry.get_all():
		for s in sq._soldiers:
			result.append(s)
	return result


## Prüft nur jedes 30. Bild per Strahl, ob ein Soldat unter der Geländeoberfläche steckt
## (Gelände hat seit Runde 3 eingegrabene Gräben und Krater, y < 0 ist also normal).
var _check_ground_now: bool = false


func _below_terrain(s: Soldier) -> bool:
	# Strahlen genau auf Gitterlinien des Höhenfelds können durchrutschen; deshalb drei leicht
	# versetzte Strahlen. „Unter dem Gelände“ nur, wenn alle drei es bestätigen.
	var space := s.get_world_3d().direct_space_state
	for offset in [Vector3(0.037, 0, 0.051), Vector3(-0.043, 0, 0.029), Vector3(0.011, 0, -0.047)]:
		var p: Vector3 = s.global_position + offset
		var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 60.0, p + Vector3.DOWN * 60.0, PhysicsLayers.WORLD)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return false  # unklar (kein Gelände getroffen) → nicht als Verstoß werten
		if hit["position"].y <= s.global_position.y + 0.6 or _roofed(s, hit):
			return false
	return true


## Ein Treffer über dem Soldaten kann ein Dach/eine Decke sein: dann von unten prüfen.
func _roofed(s: Soldier, roof_hit: Dictionary) -> bool:
	var space := s.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(s.global_position + Vector3.UP * 0.5, s.global_position + Vector3.DOWN * 2.0, PhysicsLayers.WORLD)
	return not space.intersect_ray(q).is_empty()


func _check_invariants(last_alive: Dictionary) -> void:
	for sq in SquadRegistry.get_all():
		var alive := sq.get_alive_strength()
		if last_alive.has(sq) and alive > last_alive[sq]:
			_violate("Trupp %s: Lebende nehmen zu" % sq.get_display_name())
		last_alive[sq] = alive
	for s in _all_soldiers():
		if not s.global_position.is_finite():
			_violate("Position NaN/INF")
			continue
		if s.global_position.y < -20.0:
			_violate("Soldat unter der Karte (y < -20 m)")
		elif _check_ground_now and _below_terrain(s):
			_violate("Soldat unter dem Gelände")
			var key := "%s/%s" % [s.get_squad().get_display_name(), s.name]
			if not under_ground.has(key):
				var q := PhysicsRayQueryParameters3D.create(s.global_position + Vector3.UP * 60.0, s.global_position + Vector3.DOWN * 60.0, PhysicsLayers.WORLD)
				var hit := s.get_world_3d().direct_space_state.intersect_ray(q)
				under_ground[key] = "t=%.0fs pos=%s %s Boden=%s (%s)" % [elapsed, s.global_position.snapped(Vector3.ONE * 0.01), "lebt" if s.is_alive() else "tot",
					str(hit["position"].snapped(Vector3.ONE * 0.01)) if not hit.is_empty() else "keiner", (hit["collider"] as Node).get_path() if not hit.is_empty() else ""]
		var cover := s.get_current_cover()
		if s.is_alive():
			if s.get_state() is SoldierDeadState:
				_violate("Lebender im Zustand Gefallen")
			if cover and not cover.is_held_by(s):
				_violate("Soldat in Deckung, die ihm nicht gehört")
			if s.get_state() is SoldierInCoverState and cover and s.global_position.distance_to(cover.global_position) > 2.0:
				_violate("„In Deckung“ weit weg vom Deckungspunkt (> 2 m)")
				var key := "%s/%s" % [s.get_squad().get_display_name(), s.name]
				far_cover[key] = maxf(far_cover.get(key, 0.0), s.global_position.distance_to(cover.global_position))
			if not s.is_in_group(&"soldiers"):
				_violate("Lebender nicht in Gruppe soldiers")
			var t := s.get_combat().get_target()
			if t and t.get_faction() == s.get_faction():
				_violate("Ziel ist ein Kamerad")
			if t and not t.is_alive():
				_violate("Ziel ist tot")
		else:
			if not (s.get_state() is SoldierDeadState):
				_violate("Toter nicht im Zustand Gefallen (%s)" % s.get_state().get_state_name())
			if cover:
				_violate("Toter belegt Deckung")
			if s.get_combat().get_target():
				_violate("Toter hat Ziel")
			if s.collision_layer != 0:
				_violate("Toter noch kollidierbar")
			if not death_time.has(s):
				death_time[s] = elapsed
			if elapsed - death_time[s] > 0.5 and s.get_real_velocity().length() > 0.5 and s.is_on_floor():
				_violate("Toter bewegt sich")
	for n in get_tree().get_nodes_in_group(&"cover_points"):
		var cp := n as CoverPoint
		if not cp.is_free():
			var occ: Soldier = cp._occupant as Soldier
			if occ and not occ.is_alive():
				_violate("Deckungspunkt von Totem belegt")


func _on_fired(s: Soldier) -> void:
	shots[s.get_faction()] += 1
	if not s.is_alive():
		_violate("Toter schießt")
	if s.get_squad().is_holding_fire():
		_violate("Schuss trotz Feuer halten")
	if s.get_combat().get_suppression_state().is_pinned():
		_violate("Festgenagelter schießt")


## z des Feindgrabens laut Startmarkern (SpawnPoints/EnemyPosition1), sonst Rückfallwert.
func _trench_z() -> float:
	var marker := scene.get_node_or_null(^"SpawnPoints/EnemyPosition1") as Node3D
	return marker.global_position.z if marker else -160.0


## Bodenhöhe an (x, z) per Strahl von oben (Ebene Welt).
func _ground_y(x: float, z: float) -> float:
	var space := scene.get_viewport().world_3d.direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 80.0, z), Vector3(x, -80.0, z), PhysicsLayers.WORLD)
	var hit := space.intersect_ray(q)
	return (hit["position"] as Vector3).y if not hit.is_empty() else 0.0


## Setzt alle Soldaten von [param squad] in Linie um [param center] (Testaufbau, kein Befehl).
func _teleport_squad(squad: Squad, center: Vector3) -> void:
	var soldiers := squad.alive_soldiers()
	for i in soldiers.size():
		var x := center.x + (i - soldiers.size() / 2.0) * 2.5
		var s: Soldier = soldiers[i]
		s.global_position = Vector3(x, _ground_y(x, center.z) + 0.1, center.z)
		s.velocity = Vector3.ZERO


## Seit dem Verstärkungssystem (21.12.2026) beginnt jede Seite mit einem
## Schützentrupp und die KI zieht zu den Flaggen. Geprüft wird weiter das
## Gefecht am Feindgraben wie zuvor: je Seite ein zweiter Schützentrupp (wie
## eine eingetroffene Verstärkung), die KI und der Nachschub ruhen, die Gegner
## sitzen auf ihren Grabenplätzen.
func _prepare_trench_battle() -> void:
	var commander := scene.get_node_or_null(^"GameSetup/EnemyCommander")
	if commander:
		commander.set_physics_process(false)
	reinforcements().set_physics_process(false)
	# Das Spielende (Auslöschung) würde den Baum pausieren und alle folgenden Systemtests stoppen.
	var rules := scene.get_node_or_null(^"GameSetup/ConquestRules")
	if rules:
		rules.set_physics_process(false)
	await add_player_squad()
	var trench_marker := scene.get_node(^"SpawnPoints/EnemyPosition1") as Node3D
	var trench := trench_marker.global_position
	reinforcements().spawn_now(enemy_squads()[0].get_faction(), &"rifle", trench + Vector3(25, 0, -20), GameSetup.SOUTH)
	var enemies := enemy_squads()
	for i in enemies.size():
		enemies[i].execute_move(trench + Vector3(-12.0 + 24.0 * i, 0, 0), GameSetup.SOUTH, true)
		for soldier in enemies[i].alive_soldiers():
			soldier.settle_at_destination()
	await wait_frames(5)


func test_battle_invariants_and_balance() -> void:
	await _prepare_trench_battle()
	var pc := player_controller()
	var inv := pc.get_invoker()
	var players := player_squads()
	var enemy := enemy_squads()
	for s in _all_soldiers():
		s.get_combat().fired.connect(_on_fired.bind(s))
	var died_cb := func(s: Soldier, _p: Vector3) -> void:
		deaths[s.get_faction()] += 1
		if first_death_time < 0.0:
			first_death_time = elapsed
	GameEvents.soldier_died.connect(died_cb)
	# Runde 5 (große Karte seit 20.12.): Spieler starten 590 m vor dem Feindgraben, die Sicht
	# reicht nur 120 m. Der Anmarsch ist nicht Gegenstand dieses Tests; die Spieler-Trupps
	# werden deshalb 110 m vor den Graben gesetzt (außer Sicht) und rücken von dort vor.
	var trench_z := _trench_z()
	for i in players.size():
		_teleport_squad(players[i], Vector3(-15.0 + 30.0 * i, 0.0, trench_z + 110.0))
	await wait_frames(5)
	# Vorrücken bis ca. 70 m vor den Feindgraben (Sicht auf Stehende 85 m), Trupp 1 mit Fokus.
	inv.execute(StanceCommand.new(Stance.Id.CROUCH), players[0].as_order_receiver())
	inv.execute(MoveCommand.new(Vector3(-15, 0, trench_z + 70.0), Vector3(0, 0, -1), true), players[0].as_order_receiver())
	inv.execute(MoveCommand.new(Vector3(15, 0, trench_z + 70.0), Vector3(0, 0, -1), true), players[1].as_order_receiver())
	inv.execute(AttackCommand.new(enemy[0]), players[0].as_order_receiver())
	var last_alive := {}
	var frame_times: Array[int] = []
	var seconds := 180
	for frame in seconds * 60:
		var t0 := Time.get_ticks_usec()
		await get_tree().physics_frame
		frame_times.append(Time.get_ticks_usec() - t0)
		elapsed += 1.0 / 60.0
		_check_ground_now = frame % 30 == 0
		_check_invariants(last_alive)
		if frame % (60 * 30) == 0:
			print("      t=%3ds  Schüsse D:%d S:%d  Gefallene D:%d S:%d" % [int(elapsed), shots[0], shots[1], deaths[0], deaths[1]])
		if frame == 60 * 90:
			# Halbzeit: Trupp 2 hält Feuer, Trupp 1 rückt weiter vor (Bewegung unter Beschuss).
			inv.execute(FireModeCommand.new(true), players[1].as_order_receiver())
			inv.execute(MoveCommand.new(Vector3(-10, 0, trench_z + 30.0), Vector3(0, 0, -1), true), players[0].as_order_receiver())
	GameEvents.soldier_died.disconnect(died_cb)
	frame_times.sort()
	print("      Ergebnis nach %d s: Schüsse D:%d S:%d, Gefallene D:%d S:%d, erster Gefallener nach %.1f s" % [seconds, shots[0], shots[1], deaths[0], deaths[1], first_death_time])
	print("      Bildzeit (headless, inkl. Warten): Median %.2f ms, 99%% %.2f ms" % [frame_times[frame_times.size() / 2] / 1000.0, frame_times[int(frame_times.size() * 0.99)] / 1000.0])
	for k: String in under_ground:
		print("      Unter dem Gelände: %s %s" % [k, under_ground[k]])
	if not far_cover.is_empty():
		print("      „In Deckung“ fern vom Punkt: ", far_cover)
	for msg: String in violations:
		fail("Invariante verletzt (%d Bilder): %s" % [violations[msg], msg])
	assert_true(shots[0] > 20 and shots[1] > 20, "beide Seiten schießen")
	assert_true(deaths[0] + deaths[1] > 0, "es gibt Gefallene")
