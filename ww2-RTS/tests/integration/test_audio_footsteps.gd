extends "res://tests/framework/integration_case.gd"
## Integrationstests für FootstepMonitor: Schritt- und Kriechgeräusche aus der
## Bewegung echter Soldaten.
##
## Spezifikation (HANDOFF, Abschnitt Audio): "Schritte: Audio fragt pro Bild
## SquadRegistry.get_all() → squad.alive_soldiers() → get_real_velocity(),
## get_stance() ab (nur lesend)." Dazu der Doc-Kommentar von FootstepMonitor:
## nach einer Schrittlänge je Haltung ein Geräusch, Soldaten außerhalb der
## Hörweite werden übersprungen.
##
## Der Monitor bekommt eine Attrappe der Fassade und wird je Physik-Bild von
## Hand weitergeschaltet, damit Zeit und Weg genau bekannt sind.

const DT: float = 1.0 / 60.0


## Attrappe der Fassade: zeichnet auf, statt zu spielen.
class SpyService extends AudioFacade:
	var calls: Array[Dictionary] = []
	var ear: Vector3 = Vector3.ZERO

	func play_at(id: StringName, position: Vector3, _extra_db: float = 0.0) -> void:
		calls.append({"id": id, "position": position})

	func get_listener_position() -> Vector3:
		return ear


var spy: SpyService
var monitor: FootstepMonitor


func before_each() -> void:
	# Wie integration_case.before_each, aber mit längerem Warten auf das Navigationsnetz:
	# Godot überträgt es in einem eigenen Thread; unter Last reichen die 60 Bilder von
	# Sandbox.ready_for_tests() nicht immer (Bilder vergehen headless schneller als Zeit).
	assert_eq(SquadRegistry.get_all().size(), 0, "Vorbedingung: keine Trupps aus anderen Tests übrig")
	sandbox = Sandbox.new()
	add_child(sandbox)
	assert_true(await _navigation_ready(), "Vorbedingung: Navigationsnetz der Testwelt bereit")
	seed(20261219)
	spy = SpyService.new()
	monitor = FootstepMonitor.new()
	monitor.setup(spy)


func after_each() -> void:
	if is_instance_valid(monitor):
		monitor.free()
	if is_instance_valid(spy):
		spy.free()
	randomize()
	await super.after_each()


## Wartet bis zu 5 s echte Zeit, bis das Navigationsnetz der Sandbox benutzbar ist.
func _navigation_ready() -> bool:
	var map := sandbox.get_world_3d().navigation_map
	var probe := Vector3(17, 0, -23)
	var deadline := Time.get_ticks_msec() + 5000
	var frames := 0
	while true:
		await get_tree().physics_frame
		frames += 1
		if NavigationServer3D.map_get_iteration_id(map) != 0 and NavigationServer3D.map_get_closest_point(map, probe).distance_to(probe) < 0.1:
			return true
		if Time.get_ticks_msec() > deadline:
			return false
		if frames > 30:
			OS.delay_msec(2)
	return false


## Schaltet Spiel und Monitor [param frames] Physik-Bilder weiter und liefert den
## Weg, den die lebenden Soldaten von [param squad] dabei laut
## get_real_velocity() zurückgelegt haben (nur oberhalb der Mindestgeschwindigkeit).
func _run(frames: int, squad: Squad = null) -> float:
	var walked := 0.0
	for i in frames:
		await get_tree().physics_frame
		if squad:
			for s in squad.alive_soldiers():
				var speed := s.get_real_velocity().length()
				if speed >= monitor.min_speed:
					walked += speed * DT
		monitor._process(DT)
	return walked


func _count(id: StringName) -> int:
	var n := 0
	for c in spy.calls:
		if c["id"] == id:
			n += 1
	return n


# ================================================================ Tests

func test_defaults() -> void:
	assert_almost(monitor.hearing_range, 60.0, 0.0001, "Hörweite 60 m")
	assert_almost(monitor.min_speed, 0.3, 0.0001, "Mindestgeschwindigkeit 0,3 m/s")
	assert_eq(FootstepMonitor.STEP_ID, &"foley/footstep", "Schritt-Klang")
	assert_eq(FootstepMonitor.CRAWL_ID, &"foley/crawl", "Kriech-Klang")
	for stance: int in [Stance.Id.STAND, Stance.Id.CROUCH, Stance.Id.PRONE]:
		assert_true(FootstepMonitor.STRIDE.has(stance), "Schrittlänge für Haltung %d" % stance)
		assert_true(FootstepMonitor.STRIDE[stance] > 0.2, "Schrittlänge für Haltung %d ist plausibel" % stance)
	assert_true(AudioService.has_sound(FootstepMonitor.STEP_ID), "Schritt-Klang existiert")
	assert_true(AudioService.has_sound(FootstepMonitor.CRAWL_ID), "Kriech-Klang existiert")


func test_service_has_a_running_monitor() -> void:
	var real := AudioService.get_node_or_null("FootstepMonitor") as FootstepMonitor
	assert_not_null(real, "AudioService hat einen FootstepMonitor")
	if real:
		assert_true(real.is_processing(), "er läuft jedes Bild")
		assert_eq(real._service, AudioService, "und spielt über die Fassade")


func test_without_service_nothing_happens() -> void:
	var lonely := FootstepMonitor.new()
	sandbox.spawn_squad("A", Faction.Id.GERMAN, Vector3.ZERO, Vector3.FORWARD)
	lonely._process(DT)
	assert_eq(lonely._walked.size(), 0, "ohne Fassade wird nichts geprüft (kein Fehler)")
	lonely.free()


func test_without_squads_nothing_plays() -> void:
	await _run(30)
	assert_eq(spy.calls.size(), 0, "keine Trupps, keine Schritte")


func test_standing_soldiers_make_no_steps() -> void:
	var squad := sandbox.spawn_squad("A", Faction.Id.GERMAN, Vector3.ZERO, Vector3.FORWARD)
	await wait_frames(30)
	await _run(120, squad)
	assert_eq(spy.calls.size(), 0, "stehende Soldaten machen kein Schrittgeräusch")


func test_walking_squad_makes_footsteps() -> void:
	var squad := sandbox.spawn_squad("A", Faction.Id.GERMAN, Vector3.ZERO, Vector3.FORWARD)
	await wait_frames(10)
	squad.execute_stance(Stance.Id.STAND)
	squad.execute_move(Vector3(0, 0, -25), Vector3.FORWARD, false)
	var walked := await _run(240, squad)
	assert_true(walked > 40.0, "der Trupp ist gelaufen (%.1f m zusammen)" % walked)
	assert_true(spy.calls.size() > 0, "Schritte sind zu hören")
	assert_eq(_count(FootstepMonitor.STEP_ID), spy.calls.size(), "aufrecht Gehende machen nur Schrittgeräusche, kein Kriechen")
	var stride: float = FootstepMonitor.STRIDE[Stance.Id.STAND]
	var soldiers := squad.alive_soldiers().size()
	# Je Soldat: Startversatz höchstens 0,5 m, Rest höchstens eine Schrittlänge.
	assert_between(float(spy.calls.size()), floorf(walked / stride) - soldiers, ceilf((walked + 0.5 * soldiers) / stride),
		"ein Schritt je %.2f m Weg (%.1f m gelaufen)" % [stride, walked])


func test_steps_play_at_the_soldiers_position() -> void:
	var squad := sandbox.spawn_squad("A", Faction.Id.GERMAN, Vector3.ZERO, Vector3.FORWARD)
	await wait_frames(10)
	squad.execute_stance(Stance.Id.STAND)
	squad.execute_move(Vector3(0, 0, -25), Vector3.FORWARD, false)
	var checked := 0
	for i in 180:
		await get_tree().physics_frame
		var before := spy.calls.size()
		monitor._process(DT)
		for k in range(before, spy.calls.size()):
			var position: Vector3 = spy.calls[k]["position"]
			var nearest := INF
			for s in squad.alive_soldiers():
				nearest = minf(nearest, s.global_position.distance_to(position))
			assert_true(nearest < 0.01, "Schritt genau an der Position eines Soldaten (Abstand %.3f m)" % nearest)
			checked += 1
	assert_true(checked > 10, "Schritte geprüft (%d)" % checked)


func test_crawling_soldiers_make_crawl_sounds() -> void:
	var squad := sandbox.spawn_squad("A", Faction.Id.GERMAN, Vector3.ZERO, Vector3.FORWARD)
	squad.execute_stance(Stance.Id.PRONE)
	await wait_frames(30)
	for s in squad.alive_soldiers():
		assert_eq(s.get_stance(), Stance.Id.PRONE, "Vorbedingung: liegt")
	squad.execute_move(Vector3(0, 0, -15), Vector3.FORWARD, false)
	var walked := await _run(300, squad)
	assert_true(walked > 8.0, "der Trupp ist gekrochen (%.1f m zusammen)" % walked)
	assert_true(spy.calls.size() > 0, "Kriechen ist zu hören")
	assert_eq(_count(FootstepMonitor.CRAWL_ID), spy.calls.size(), "Liegende machen nur Kriechgeräusche, keine Schritte")


func test_crouching_soldiers_take_shorter_steps() -> void:
	var squad := sandbox.spawn_squad("A", Faction.Id.GERMAN, Vector3.ZERO, Vector3.FORWARD)
	squad.execute_stance(Stance.Id.CROUCH)
	await wait_frames(30)
	squad.execute_move(Vector3(0, 0, -20), Vector3.FORWARD, false)
	var walked := await _run(240, squad)
	assert_true(walked > 15.0, "der Trupp ist gelaufen (%.1f m zusammen)" % walked)
	assert_eq(_count(FootstepMonitor.STEP_ID), spy.calls.size(), "Hockende machen Schrittgeräusche")
	var stride: float = FootstepMonitor.STRIDE[Stance.Id.CROUCH]
	var soldiers := squad.alive_soldiers().size()
	assert_between(float(spy.calls.size()), floorf(walked / stride) - soldiers, ceilf((walked + 0.5 * soldiers) / stride),
		"ein Schritt je %.2f m Weg (%.1f m gelaufen)" % [stride, walked])


func test_running_soldiers_step_more_often_per_second() -> void:
	var walkers := sandbox.spawn_squad("Geher", Faction.Id.GERMAN, Vector3(-40, 0, 0), Vector3.FORWARD)
	await wait_frames(10)
	walkers.execute_stance(Stance.Id.STAND)
	walkers.execute_move(Vector3(-40, 0, -60), Vector3.FORWARD, false)
	await _run(30)
	spy.calls.clear()
	await _run(180)
	var walking_steps := spy.calls.size()
	walkers.execute_move(Vector3(-40, 0, -160), Vector3.FORWARD, false, true)
	await _run(30)
	spy.calls.clear()
	await _run(180)
	var running_steps := spy.calls.size()
	assert_true(walking_steps > 0, "Gehen ist zu hören (%d Schritte in 3 s)" % walking_steps)
	assert_true(running_steps > walking_steps * 1.2, "Rennen (4,5 m/s) erzeugt mehr Schritte je Sekunde als Gehen (3 m/s): %d gegen %d" % [running_steps, walking_steps])


func test_soldiers_outside_hearing_range_are_silent() -> void:
	var squad := sandbox.spawn_squad("A", Faction.Id.GERMAN, Vector3.ZERO, Vector3.FORWARD)
	await wait_frames(10)
	squad.execute_stance(Stance.Id.STAND)
	squad.execute_move(Vector3(0, 0, -30), Vector3.FORWARD, false)
	spy.ear = Vector3(150, 0, 0)
	var walked := await _run(180, squad)
	assert_true(walked > 20.0, "der Trupp läuft (%.1f m)" % walked)
	assert_eq(spy.calls.size(), 0, "150 m entfernt (Hörweite 60 m): keine Schritte")


func test_soldiers_inside_hearing_range_are_heard() -> void:
	var squad := sandbox.spawn_squad("A", Faction.Id.GERMAN, Vector3.ZERO, Vector3.FORWARD)
	await wait_frames(10)
	squad.execute_stance(Stance.Id.STAND)
	squad.execute_move(Vector3(0, 0, -20), Vector3.FORWARD, false)
	spy.ear = Vector3(35, 0, -10)
	await _run(180, squad)
	assert_true(spy.calls.size() > 0, "35 m entfernt (Hörweite 60 m): Schritte zu hören")


func test_hearing_range_is_configurable() -> void:
	var squad := sandbox.spawn_squad("A", Faction.Id.GERMAN, Vector3.ZERO, Vector3.FORWARD)
	await wait_frames(10)
	squad.execute_stance(Stance.Id.STAND)
	squad.execute_move(Vector3(0, 0, -30), Vector3.FORWARD, false)
	spy.ear = Vector3(150, 0, 0)
	monitor.hearing_range = 400.0
	await _run(120, squad)
	assert_true(spy.calls.size() > 0, "mit größerer Hörweite sind die Schritte zu hören")


func test_only_squads_near_the_ear_are_heard() -> void:
	var near := sandbox.spawn_squad("Nah", Faction.Id.GERMAN, Vector3(0, 0, 0), Vector3.FORWARD)
	var far := sandbox.spawn_squad("Fern", Faction.Id.SOVIET, Vector3(150, 0, 150), Vector3.BACK)
	await wait_frames(10)
	near.execute_stance(Stance.Id.STAND)
	far.execute_stance(Stance.Id.STAND)
	near.execute_move(Vector3(0, 0, -25), Vector3.FORWARD, false)
	far.execute_move(Vector3(150, 0, 120), Vector3.BACK, false)
	await _run(180)
	assert_true(spy.calls.size() > 0, "Schritte zu hören")
	for c in spy.calls:
		assert_true((c["position"] as Vector3).distance_to(spy.ear) <= monitor.hearing_range + 0.01, "nur Schritte in Hörweite (%.0f m)" % (c["position"] as Vector3).distance_to(spy.ear))


func test_both_factions_make_the_same_step_sound() -> void:
	var soviet := sandbox.spawn_squad("Sowjets", Faction.Id.SOVIET, Vector3.ZERO, Vector3.BACK)
	await wait_frames(10)
	soviet.execute_stance(Stance.Id.STAND)
	soviet.execute_move(Vector3(0, 0, 25), Vector3.BACK, false)
	await _run(180)
	assert_true(spy.calls.size() > 0, "sowjetische Soldaten sind zu hören")
	assert_eq(_count(FootstepMonitor.STEP_ID), spy.calls.size(), "gleicher Schritt-Klang")


func test_dead_soldiers_are_forgotten() -> void:
	var squad := sandbox.spawn_squad("A", Faction.Id.GERMAN, Vector3.ZERO, Vector3.FORWARD)
	await wait_frames(10)
	await _run(5)
	assert_eq(monitor._walked.size(), squad.alive_soldiers().size(), "der Monitor führt Buch über jeden lebenden Soldaten")
	var victims := squad.alive_soldiers().slice(0, 3)
	for i in victims.size():
		sandbox.place(victims[i], Vector3(30 + i * 2, 0, 30))   # abseits, aber in Hörweite
		kill(victims[i])
	await _run(5)
	assert_eq(monitor._walked.size(), squad.alive_soldiers().size(), "Gefallene werden vergessen")
	for s in victims:
		assert_false(monitor._walked.has(s.get_instance_id()), "kein Eintrag mehr für den Gefallenen")
	squad.execute_stance(Stance.Id.STAND)
	squad.execute_move(Vector3(0, 0, -20), Vector3.FORWARD, false)
	spy.calls.clear()
	await _run(120)
	for c in spy.calls:
		for s in victims:
			assert_true((c["position"] as Vector3).distance_to(s.global_position) > 3.0, "kein Schritt an der Stelle eines Gefallenen")


func test_removed_squad_is_forgotten() -> void:
	var squad := sandbox.spawn_squad("A", Faction.Id.GERMAN, Vector3.ZERO, Vector3.FORWARD)
	await wait_frames(10)
	await _run(5)
	assert_true(monitor._walked.size() > 0, "Buch geführt")
	squad.free()
	await _run(5)
	assert_eq(monitor._walked.size(), 0, "entfernter Trupp wird vergessen (kein Zugriff auf gelöschte Soldaten)")


func test_monitor_does_not_change_soldiers() -> void:
	var squad := sandbox.spawn_squad("A", Faction.Id.GERMAN, Vector3.ZERO, Vector3.FORWARD)
	await wait_frames(30)
	var before: Array[Vector3] = []
	var stances: Array[int] = []
	for s in squad.alive_soldiers():
		before.append(s.global_position)
		stances.append(s.get_stance())
	for i in 200:
		monitor._process(DT)
	var k := 0
	for s in squad.alive_soldiers():
		assert_almost(s.global_position, before[k], 0.0001, "Position unverändert (nur lesend)")
		assert_eq(s.get_stance(), stances[k], "Haltung unverändert (nur lesend)")
		k += 1
