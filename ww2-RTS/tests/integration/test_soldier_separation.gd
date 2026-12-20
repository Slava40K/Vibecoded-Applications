extends "res://tests/framework/integration_case.gd"
## Runde 6: Soldaten weichen einander aus ([SoldierSeparation]).
## Spezifikation: Klassenbeschreibung (Laufende nur seitlich an Stehenden
## vorbei, Stehende rücken erst bei Überlappung, Deckung und Gefallene bleiben).
## push_for wird direkt geprüft: Erst ein Physikbild warten (gemeinsame Liste
## frisch), dann aufstellen und sofort fragen.

const FORWARD := Vector3(0, 0, -1)
const WALK := FORWARD * 1.5


func _pair(a_pos: Vector3, b_pos: Vector3) -> Array[Soldier]:
	var a := lone_soldier(Faction.Id.GERMAN, a_pos)
	var b := lone_soldier(Faction.Id.GERMAN, b_pos)
	await wait_frames(2)
	sandbox.place(a, a_pos)
	sandbox.place(b, b_pos)
	return [a, b] as Array[Soldier]


func test_idle_soldiers_beyond_idle_radius_stay() -> void:
	var p := await _pair(Vector3(0, 0, 0), Vector3(SoldierSeparation.IDLE_RADIUS + 0.1, 0, 0))
	assert_eq(SoldierSeparation.push_for(p[0], Vector3.ZERO), Vector3.ZERO, "0,7 m im Stand: kein Rücken")
	assert_ne(SoldierSeparation.push_for(p[0], WALK), Vector3.ZERO, "0,7 m im Lauf: ausweichen (Radius 0,9 m)")


func test_overlapping_idle_soldiers_push_apart() -> void:
	var p := await _pair(Vector3(0, 0, 0), Vector3(0.3, 0, 0))
	var push_a := SoldierSeparation.push_for(p[0], Vector3.ZERO)
	var push_b := SoldierSeparation.push_for(p[1], Vector3.ZERO)
	assert_true(push_a.x < 0.0 and push_b.x > 0.0, "beide weg voneinander: %s / %s" % [push_a, push_b])
	assert_almost(push_a.y, 0.0, 0.0001, "nur waagerecht")
	assert_true(push_a.length() <= SoldierSeparation.MAX_IDLE_SPEED + 0.0001, "höchstens 0,6 m/s im Stand")


func test_soldiers_on_the_same_spot_separate() -> void:
	var p := await _pair(Vector3(0, 0, 0), Vector3(0, 0, 0))
	var push_a := SoldierSeparation.push_for(p[0], Vector3.ZERO)
	assert_ne(push_a, Vector3.ZERO, "auch am selben Punkt gibt es eine Richtung")
	assert_true(await wait_until(func() -> bool:
		return Vector2(p[0].global_position.x - p[1].global_position.x, p[0].global_position.z - p[1].global_position.z).length() >= SoldierSeparation.IDLE_RADIUS * 0.8, 5.0),
		"nach kurzer Zeit auseinander")


func test_walker_passes_standing_comrade_only_sideways() -> void:
	var p := await _pair(Vector3(0, 0, 0), Vector3(0.2, 0, -0.5))
	var push := SoldierSeparation.push_for(p[0], WALK)
	assert_ne(push, Vector3.ZERO, "weicht aus")
	assert_true(push.dot(FORWARD) >= -0.0001, "nie zurück hinter den Stehenden: %s" % push)
	assert_true(push.x < 0.0, "zur freien Seite (links)")
	assert_true(push.length() <= SoldierSeparation.MAX_SPEED + 0.0001, "höchstens 1,4 m/s")


func test_walker_finds_a_side_when_comrade_is_dead_ahead() -> void:
	var p := await _pair(Vector3(0, 0, 0), Vector3(0, 0, -0.5))
	var push := SoldierSeparation.push_for(p[0], WALK)
	assert_true(absf(push.x) > 0.1, "seitlich vorbei: %s" % push)
	assert_almost(push.dot(FORWARD), 0.0, 0.0001, "weder vor noch zurück")


func test_different_floors_do_not_interfere() -> void:
	var p := await _pair(Vector3(0, 0, 0), Vector3(0.2, 0, 0))
	sandbox.place(p[1], Vector3(0.2, SoldierSeparation.MAX_HEIGHT_DIFFERENCE + 0.2, 0))
	assert_eq(SoldierSeparation.push_for(p[0], Vector3.ZERO), Vector3.ZERO, "1,4 m Höhenunterschied (Grabenrand): kein Ausweichen")


func test_dead_soldiers_neither_push_nor_get_pushed() -> void:
	var p := await _pair(Vector3(0, 0, 0), Vector3(0.2, 0, 0))
	kill(p[1])
	await wait_frames(1)
	sandbox.place(p[0], Vector3(0, 0, 0))
	sandbox.place(p[1], Vector3(0.2, 0, 0))
	assert_eq(SoldierSeparation.push_for(p[0], Vector3.ZERO), Vector3.ZERO, "Gefallener stört nicht")
	assert_eq(SoldierSeparation.push_for(p[1], Vector3.ZERO), Vector3.ZERO, "Gefallener wird nicht geschoben")


func test_soldier_in_cover_holds_his_place() -> void:
	var cover := sandbox.add_cover(Vector3(0, 0, 0), FORWARD)
	var p := await _pair(Vector3(0, 0, 0), Vector3(0.2, 0, 0))
	put_in_cover(p[0], cover)
	await wait_frames(1)
	sandbox.place(p[1], Vector3(0.2, 0, 0))
	assert_eq(SoldierSeparation.push_for(p[0], Vector3.ZERO), Vector3.ZERO, "in Deckung: bleibt")
	assert_ne(SoldierSeparation.push_for(p[1], Vector3.ZERO), Vector3.ZERO, "der andere rückt")


func test_crowd_push_is_capped() -> void:
	var soldiers: Array[Soldier] = []
	for i in 6:
		soldiers.append(lone_soldier(Faction.Id.GERMAN, Vector3(0.05 * i, 0, 0)))
	await wait_frames(2)
	for i in 6:
		sandbox.place(soldiers[i], Vector3(0.1 + 0.05 * i, 0, 0.02 * i))
	sandbox.place(soldiers[0], Vector3(0, 0, 0))
	assert_true(SoldierSeparation.push_for(soldiers[0], Vector3.ZERO).length() <= SoldierSeparation.MAX_IDLE_SPEED + 0.0001, "im Stand gedeckelt")
	assert_true(SoldierSeparation.push_for(soldiers[0], WALK).length() <= SoldierSeparation.MAX_SPEED + 0.0001, "im Lauf gedeckelt")


func test_squad_move_ends_without_overlap() -> void:
	var squad := sandbox.spawn_squad("Trupp", Faction.Id.GERMAN, Vector3(0, 0, 60), FORWARD, 10)
	await wait_frames(2)
	squad.execute_move(Vector3(0, 0, 20), FORWARD, false)
	var arrived := await wait_until(func() -> bool:
		for s in squad.alive_soldiers():
			if s.is_moving():
				return false
		return true, 60.0)
	assert_true(arrived, "Vorbedingung: angekommen")
	await wait_seconds(1.0)
	var members := squad.alive_soldiers()
	var closest := INF
	for i in members.size():
		for j in range(i + 1, members.size()):
			var d := members[i].global_position - members[j].global_position
			closest = minf(closest, Vector2(d.x, d.z).length())
	assert_true(closest >= SoldierSeparation.IDLE_RADIUS * 0.8, "kleinster Abstand %.2f m" % closest)
