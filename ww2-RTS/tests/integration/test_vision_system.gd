extends "res://tests/integration/qa_scene_case.gd"
## Integrationstests für den Autoload VisionService (VisionSystem) im Zusammenspiel mit
## LineOfSight, RealisticDetection, SquadKnowledge und GameEvents.enemy_spotted.
##
## Alle Erwartungen sind so gewählt, dass die Entdeckungschance genau 1 oder genau 0 ist;
## der Zufallsgenerator des Dienstes bekommt zusätzlich einen festen Seed.
##
## Spezifikation: HANDOFF.md („Sichtsystem“, Signal enemy_spotted), docs/ARCHITEKTUR.md
## („Sicht“ Punkte 1–5).

## Frist, in der ein sicher entdeckbares Ziel gemeldet sein muss (4 Prüfungen je Sekunde).
const SPOT_DEADLINE: float = 0.6
## Beobachtungsdauer für „wird nie entdeckt“.
const NEVER: float = 2.0

## Beobachter für GameEvents.enemy_spotted.
var spotted: Dictionary


## Entdeckungsmodell mit festen Werten (Strategie-Austausch).
class FixedDetection extends DetectionModel:
	var reach: float
	var chance: float

	func _init(p_reach: float, p_chance: float) -> void:
		reach = p_reach
		chance = p_chance

	func max_reach(_target: Soldier) -> float:
		return reach

	func detection_chance(_distance: float, _target: Soldier, _visibility: float) -> float:
		return chance

	func tracking_reach(_target: Soldier) -> float:
		return reach


func before_each() -> void:
	await super()
	VisionService.set_detection_model(RealisticDetection.new())
	VisionService._rng.seed = 20261219
	spotted = watch(GameEvents.enemy_spotted)


func after_each() -> void:
	VisionService.set_detection_model(RealisticDetection.new())
	await super()


# ---------------------------------------------------------------- Hilfen

func _german(position: Vector3, stance: Stance.Id = Stance.Id.STAND) -> Soldier:
	var soldier := lone_soldier(Faction.Id.GERMAN, position, Vector3.FORWARD)
	soldier.set_stance_override(stance)
	return soldier


func _soviet(position: Vector3, stance: Stance.Id = Stance.Id.STAND) -> Soldier:
	var soldier := lone_soldier(Faction.Id.SOVIET, position, Vector3.BACK)
	soldier.set_stance_override(stance)
	return soldier


## Wand auf Ebene 1. Anders als Sandbox.add_wall wird die Position vor dem Einfügen
## gesetzt, damit der Körper nicht einen Physikschritt lang am Ursprung steht und dort
## stehende Soldaten wegschiebt.
func _wall(center: Vector3, size: Vector3, group: StringName = &"buildings") -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = PhysicsLayers.WORLD
	body.add_to_group(group)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position.y = size.y / 2.0
	body.add_child(shape)
	body.position = center
	sandbox.add_child(body)
	return body


## Baum (Gruppe trees) oder Zaun (Gruppe fences), Position vor dem Einfügen gesetzt.
func _destructible(group: StringName, position: Vector3, size: Vector3 = Vector3(0.5, 6.0, 0.5)) -> Destructible:
	var object := Destructible.new()
	object.add_to_group(group)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position.y = size.y / 2.0
	object.add_child(shape)
	object.position = position
	sandbox.add_child(object)
	return object


## Sieht der Trupp von [param viewer] gerade [param target]?
func _sees(viewer: Soldier, target: Soldier) -> bool:
	return viewer.get_squad().get_knowledge().is_current(target, VisionService.now())


## Wartet, bis der Trupp von [param viewer] das Ziel sieht.
func _wait_seen(viewer: Soldier, target: Soldier, timeout: float = SPOT_DEADLINE) -> bool:
	return await wait_until(func() -> bool: return _sees(viewer, target), timeout)


## Beobachtet [param seconds] lang und liefert, ob das Ziel in dieser Zeit je gesehen wurde.
func _ever_seen(viewer: Soldier, target: Soldier, seconds: float = NEVER) -> bool:
	var frames := int(seconds * 60.0)
	for i in frames:
		if _sees(viewer, target):
			return true
		await get_tree().physics_frame
	return _sees(viewer, target)


## Anzahl Meldungen enemy_spotted für genau diesen Trupp und diesen Gegner.
func _count(spotter: Squad, enemy: Soldier) -> int:
	var n := 0
	for args: Array in spotted["args"]:
		if args[0] == spotter and args[1] == enemy:
			n += 1
	return n


# ---------------------------------------------------------------- Zeit

func test_now_counts_physics_steps() -> void:
	var start := VisionService.now()
	await wait_frames(60)
	assert_almost(VisionService.now() - start, 1.0, 0.02, "60 Physikschritte = 1 s Spielzeit")
	var before := VisionService.now()
	await wait_frames(1)
	assert_true(VisionService.now() > before, "Zeit läuft weiter")


# ---------------------------------------------------------------- Aufdecken

func test_standing_enemy_in_sure_range_is_spotted() -> void:
	var viewer := _german(Vector3(0, 0, 110))
	var enemy := _soviet(Vector3(0, 0, 0))  # 110 m, sicher bis 120 m
	assert_false(_sees(viewer, enemy), "vor der ersten Prüfung unbekannt")
	assert_true(await _wait_seen(viewer, enemy), "Stehender auf 110 m wird innerhalb von %.1f s entdeckt" % SPOT_DEADLINE)
	assert_true(VisionService.is_known_to_faction(enemy, Faction.Id.GERMAN), "der deutschen Partei bekannt")
	assert_has(viewer.get_squad().get_knowledge().current_contacts(VisionService.now()), enemy, "im Lagebild des Trupps")
	assert_false(VisionService.is_known_to_faction(enemy, Faction.Id.SOVIET), "die eigene Partei „entdeckt“ ihn nicht")


func test_detection_is_mutual_when_both_stand() -> void:
	var german := _german(Vector3(0, 0, 100))
	var soviet := _soviet(Vector3(0, 0, 0))
	assert_true(await _wait_seen(german, soviet), "Deutscher sieht Sowjet")
	assert_true(await _wait_seen(soviet, german), "Sowjet sieht Deutschen")
	assert_true(VisionService.is_known_to_faction(german, Faction.Id.SOVIET), "Deutscher der sowjetischen Partei bekannt")


func test_all_soldiers_of_two_squads_are_checked_within_deadline() -> void:
	var germans := sandbox.spawn_squad("Deutsche", Faction.Id.GERMAN, Vector3(0, 0, 60), Vector3.FORWARD)
	var soviets := sandbox.spawn_squad("Sowjets", Faction.Id.SOVIET, Vector3(0, 0, 0), Vector3.BACK)
	await wait_seconds(SPOT_DEADLINE)
	var now := VisionService.now()
	assert_eq(germans.get_knowledge().current_contacts(now).size(), 8, "alle 8 Sowjets entdeckt")
	assert_eq(soviets.get_knowledge().current_contacts(now).size(), 8, "alle 8 Deutschen entdeckt")
	for soldier in soviets.alive_soldiers():
		assert_true(VisionService.is_known_to_faction(soldier, Faction.Id.GERMAN), "%s bekannt" % soldier.name)


# ---------------------------------------------------------------- Signal enemy_spotted

func test_enemy_spotted_signal_arguments() -> void:
	var viewer := _german(Vector3(0, 0, 100))
	var enemy := _soviet(Vector3(7, 0, 3))
	await _wait_seen(viewer, enemy)
	assert_eq(_count(viewer.get_squad(), enemy), 1, "genau eine Meldung")
	for args: Array in spotted["args"]:
		if args[0] == viewer.get_squad() and args[1] == enemy:
			assert_true(args[0] is Squad, "erstes Argument ist der entdeckende Trupp")
			assert_eq((args[0] as Squad).get_faction(), Faction.Id.GERMAN, "Partei über spotter_squad.get_faction()")
			assert_true(args[1] is Soldier, "zweites Argument ist der Gegner")
			assert_almost(args[2], enemy.global_position, 0.01, "drittes Argument ist die Position des Gegners")


func test_enemy_spotted_only_once_while_tracking() -> void:
	var viewer := _german(Vector3(0, 0, 100))
	var enemy := _soviet(Vector3(0, 0, 0))
	await _wait_seen(viewer, enemy)
	await wait_seconds(3.0)
	assert_true(_sees(viewer, enemy), "Vorbedingung: weiterhin gesehen")
	assert_eq(_count(viewer.get_squad(), enemy), 1, "keine weitere Meldung, solange der Kontakt besteht")
	assert_eq(_count(enemy.get_squad(), viewer), 1, "Gegenseite ebenfalls genau eine Meldung")


func test_enemy_spotted_once_per_enemy() -> void:
	var viewer := _german(Vector3(0, 0, 100))
	var first := _soviet(Vector3(-10, 0, 0))
	var second := _soviet(Vector3(10, 0, 0))
	await wait_seconds(1.5)
	assert_eq(_count(viewer.get_squad(), first), 1, "eine Meldung für den ersten Gegner")
	assert_eq(_count(viewer.get_squad(), second), 1, "eine Meldung für den zweiten Gegner")


func test_enemy_spotted_once_per_squad_not_per_soldier() -> void:
	var germans := sandbox.spawn_squad("Deutsche", Faction.Id.GERMAN, Vector3(0, 0, 60), Vector3.FORWARD)
	var enemy := _soviet(Vector3(0, 0, 0))
	await wait_seconds(2.0)
	assert_eq(germans.get_alive_strength(), 8, "Vorbedingung: 8 Beobachter")
	assert_eq(_count(germans, enemy), 1, "acht Soldaten sehen den Gegner, der Trupp meldet einmal")


func test_each_squad_reports_its_own_sighting() -> void:
	var first := sandbox.spawn_squad("Erster", Faction.Id.GERMAN, Vector3(-30, 0, 60), Vector3.FORWARD)
	var second := sandbox.spawn_squad("Zweiter", Faction.Id.GERMAN, Vector3(30, 0, 60), Vector3.FORWARD)
	var enemy := _soviet(Vector3(0, 0, 0))
	await wait_seconds(1.5)
	assert_eq(_count(first, enemy), 1, "erster Trupp meldet einmal")
	assert_eq(_count(second, enemy), 1, "zweiter Trupp meldet einmal")


func test_no_signal_without_sighting() -> void:
	var viewer := _german(Vector3(0, 0, 100))
	var enemy := _soviet(Vector3(0, 0, 0))
	_wall(Vector3(0, 0, 50), Vector3(30, 6, 1))
	await wait_seconds(NEVER)
	assert_eq(_count(viewer.get_squad(), enemy), 0, "hinter der Wand: keine Meldung")
	assert_eq(spotted["count"], 0, "überhaupt keine Meldung")


func test_no_signal_for_own_faction() -> void:
	var first := _german(Vector3(0, 0, 50))
	var second := _german(Vector3(0, 0, 0))
	await wait_seconds(1.0)
	assert_eq(spotted["count"], 0, "Kameraden werden nicht als Feind gemeldet")
	assert_false(_sees(first, second), "Kamerad ist kein Kontakt")
	assert_false(VisionService.is_known_to_faction(second, Faction.Id.GERMAN), "eigene Soldaten sind keine Kontakte")


# ---------------------------------------------------------------- Vergessen und Wiederentdecken

func test_contact_is_lost_behind_wall_and_signalled_again() -> void:
	var viewer := _german(Vector3(0, 0, 100))
	var enemy := _soviet(Vector3(0, 0, 0))
	assert_true(await _wait_seen(viewer, enemy), "zuerst entdeckt")
	var wall := _wall(Vector3(0, 0, 50), Vector3(30, 6, 1))
	await wait_seconds(0.5)
	assert_true(_sees(viewer, enemy), "0,5 s nach dem Verschwinden gilt der Kontakt noch (verfällt nach 1 s)")
	await wait_seconds(1.0)
	assert_false(_sees(viewer, enemy), "1,5 s ohne Sicht: Kontakt verfallen")
	assert_false(VisionService.is_known_to_faction(enemy, Faction.Id.GERMAN), "der Partei nicht mehr bekannt")
	var remembered := viewer.get_squad().get_knowledge().last_known_positions(VisionService.now())
	assert_eq(remembered.size(), 1, "letzte Position gemerkt")
	if remembered.size() == 1:
		assert_almost(remembered[0], enemy.global_position, 0.1, "gemerkte Position")
	assert_eq(_count(viewer.get_squad(), enemy), 1, "bisher eine Meldung")
	wall.free()
	assert_true(await _wait_seen(viewer, enemy), "nach dem Wegfall der Wand wieder entdeckt")
	assert_eq(_count(viewer.get_squad(), enemy), 2, "Wiederentdecken nach Verlust wird erneut gemeldet")


func test_tracking_keeps_contact_up_to_one_and_a_half_times_reach() -> void:
	var viewer := _german(Vector3(0, 0, 100))
	var enemy := _soviet(Vector3(0, 0, 0))
	assert_true(await _wait_seen(viewer, enemy), "stehend auf 100 m entdeckt")
	# Liegend: Entdecken bis 80 m (auf 100 m Chance 0), Verfolgen bis 120 m.
	enemy.set_stance_override(Stance.Id.PRONE)
	var lost := false
	for i in 180:
		await get_tree().physics_frame
		if not _sees(viewer, enemy):
			lost = true
	assert_false(lost, "entdecktes Ziel bleibt 3 s lang bekannt, obwohl es sich hinlegt (100 m < 120 m)")
	sandbox.place(enemy, Vector3(0, 0, -30))  # 130 m > 120 m
	await wait_seconds(1.5)
	assert_false(_sees(viewer, enemy), "jenseits des 1,5-Fachen geht der Kontakt verloren")
	assert_eq(_count(viewer.get_squad(), enemy), 1, "keine zweite Meldung")


func test_firing_reveals_and_contact_fades_afterwards() -> void:
	var viewer := _german(Vector3(0, 0, 150))
	var enemy := _soviet(Vector3(0, 0, -150), Stance.Id.PRONE)  # 300 m, liegend: 80 m
	assert_false(await _ever_seen(viewer, enemy, 1.0), "Liegender auf 300 m bleibt unentdeckt")
	enemy.get_combat()._since_fired = 0.0
	assert_true(await _wait_seen(viewer, enemy), "Mündungsfeuer verrät ihn sofort")
	assert_eq(_count(viewer.get_squad(), enemy), 1, "eine Meldung")
	await wait_seconds(2.5)
	assert_true(_sees(viewer, enemy), "3 s nach dem Schuss noch bekannt (verrät 4 s lang)")
	await wait_seconds(3.5)
	assert_false(_sees(viewer, enemy), "6,5 s nach dem Schuss wieder verborgen (4 s + 1 s Kontaktdauer)")
	assert_eq(_count(viewer.get_squad(), enemy), 1, "weiterhin nur eine Meldung")


# ---------------------------------------------------------------- Sichtweite

func test_nobody_sees_beyond_500_m() -> void:
	# Diagonale der Testwelt: 356 m je Achse = 503,5 m.
	var viewer := _german(Vector3(178, 0, 178))
	var enemy := _soviet(Vector3(-178, 0, -178))
	await wait_frames(2)
	assert_true(viewer.global_position.distance_to(enemy.global_position) > 500.0, "Vorbedingung: über 500 m")
	enemy.get_combat()._since_fired = 0.0  # selbst Mündungsfeuer reicht nicht weiter
	assert_false(await _ever_seen(viewer, enemy), "über 500 m sieht niemand, auch kein Mündungsfeuer")
	assert_eq(_count(viewer.get_squad(), enemy), 0, "keine Meldung")


func test_muzzle_flash_is_seen_just_inside_500_m() -> void:
	# 352 m je Achse = 497,8 m.
	var viewer := _german(Vector3(176, 0, 176))
	var enemy := _soviet(Vector3(-176, 0, -176), Stance.Id.PRONE)
	await wait_frames(2)
	var distance := viewer.global_position.distance_to(enemy.global_position)
	assert_true(distance < 500.0 and distance > 495.0, "Vorbedingung: knapp unter 500 m (%f)" % distance)
	assert_false(await _ever_seen(viewer, enemy, 1.0), "ohne Schuss unentdeckt")
	enemy.get_combat()._since_fired = 0.0
	assert_true(await _wait_seen(viewer, enemy), "Mündungsfeuer auf 498 m wird gesehen")


# ---------------------------------------------------------------- Haltung und Deckung

func test_crouching_enemy_beyond_200_m_stays_hidden() -> void:
	var viewer := _german(Vector3(0, 0, 125))
	var enemy := _soviet(Vector3(0, 0, -125), Stance.Id.CROUCH)  # 250 m > 200 m
	assert_false(await _ever_seen(viewer, enemy), "Hockender auf 250 m bleibt unentdeckt")
	enemy.set_stance_override(Stance.Id.STAND)
	assert_true(await _wait_seen(viewer, enemy, 6.0), "steht er auf, wird er entdeckt (Reichweite 400 m)")


func test_prone_enemy_beyond_80_m_stays_hidden() -> void:
	var viewer := _german(Vector3(0, 0, 100))
	var enemy := _soviet(Vector3(0, 0, 0), Stance.Id.PRONE)
	assert_false(await _ever_seen(viewer, enemy), "Liegender auf 100 m bleibt unentdeckt")
	assert_true(await _wait_seen(enemy, viewer), "er selbst sieht den Stehenden sehr wohl")


func test_prone_enemy_is_spotted_up_close() -> void:
	var viewer := _german(Vector3(0, 0, 20))
	var enemy := _soviet(Vector3(0, 0, 0), Stance.Id.PRONE)  # 20 m < 24 m (30 % von 80 m)
	assert_true(await _wait_seen(viewer, enemy), "Liegender auf 20 m wird sicher entdeckt")


func test_enemy_in_cover_is_harder_to_spot() -> void:
	var viewer := _german(Vector3(0, 0, 130))
	var enemy := _soviet(Vector3(0, 0, 0))
	put_in_cover(enemy, sandbox.add_cover(Vector3(0, 0, 0), Vector3.BACK))
	enemy.set_stance_override(Stance.Id.CROUCH)  # 200 × 0,6 = 120 m
	assert_false(await _ever_seen(viewer, enemy), "Hockender in Deckung auf 130 m bleibt unentdeckt")
	sandbox.place(viewer, Vector3(0, 0, 30))  # 30 m < 36 m (30 % von 120 m)
	assert_true(await _wait_seen(viewer, enemy), "auf 30 m wird auch er sicher entdeckt")


# ---------------------------------------------------------------- Sichtlinie

func test_building_blocks_sight() -> void:
	var viewer := _german(Vector3(0, 0, 50))
	var enemy := _soviet(Vector3(0, 0, 0))
	_wall(Vector3(0, 0, 25), Vector3(30, 6, 1))
	assert_false(await _ever_seen(viewer, enemy), "Gebäude sperrt die Sicht")
	assert_false(_sees(enemy, viewer), "in beide Richtungen")


func test_terrain_blocks_sight() -> void:
	var viewer := _german(Vector3(0, 0, 50))
	var enemy := _soviet(Vector3(0, 0, 0))
	_wall(Vector3(0, 0, 25), Vector3(60, 4, 15), &"ground")  # Hügel auf Ebene 1
	assert_false(await _ever_seen(viewer, enemy), "Gelände sperrt die Sicht")


func test_tree_does_not_block() -> void:
	var viewer := _german(Vector3(0, 0, 55))
	var enemy := _soviet(Vector3(0, 0, 0))  # 55 m < 60 m (30 % von 400 × 0,5)
	_destructible(&"trees", Vector3(0, 0, 25))
	assert_true(await _wait_seen(viewer, enemy), "hinter einem Baum wird der Stehende auf 55 m sicher entdeckt")


func test_tree_halves_detection_range() -> void:
	var viewer := _german(Vector3(0, 0, 125))
	var enemy := _soviet(Vector3(0, 0, -125))  # 250 m > 400 × 0,5 = 200 m
	var tree := _destructible(&"trees", Vector3(0, 0, 0))
	assert_false(await _ever_seen(viewer, enemy), "hinter einem Baum auf 250 m unentdeckt")
	tree.knock_down(Vector3.RIGHT)
	assert_true(await _wait_seen(viewer, enemy, 6.0), "fällt der Baum, wird er entdeckt (Reichweite 400 m)")


func test_fence_dampens_only_slightly() -> void:
	var viewer := _german(Vector3(0, 0, 175))
	var enemy := _soviet(Vector3(0, 0, -175))  # 350 m > 400 × 0,85 = 340 m
	_destructible(&"fences", Vector3(0, 0, 0), Vector3(4.0, 2.0, 0.2))
	assert_false(await _ever_seen(viewer, enemy), "hinter einem Zaun auf 350 m unentdeckt")
	sandbox.place(viewer, Vector3(0, 0, -75))  # 100 m < 102 m (30 % von 340 m)
	assert_true(await _wait_seen(viewer, enemy), "hinter einem Zaun auf 100 m sicher entdeckt")


func test_four_trees_block() -> void:
	var viewer := _german(Vector3(0, 0, 40))
	var enemy := _soviet(Vector3(0, 0, 0))
	for z: float in [8.0, 16.0, 24.0, 32.0]:
		_destructible(&"trees", Vector3(0, 0, z))
	assert_false(await _ever_seen(viewer, enemy), "vier Bäume hintereinander sperren (6,25 % < 10 %)")


func test_soldiers_do_not_block_sight() -> void:
	var viewer := _german(Vector3(0, 0, 60))
	var comrade := _german(Vector3(0, 0, 30))
	var enemy := _soviet(Vector3(0, 0, 0))
	await wait_frames(2)
	assert_almost(comrade.global_position.x, 0.0, 0.05, "Vorbedingung: Kamerad steht auf der Linie")
	assert_true(await _wait_seen(viewer, enemy), "Kamerad auf der Linie versperrt die Sicht nicht")


func test_eye_to_eye_over_low_wall() -> void:
	# 1,2 m hohe Mauer 2 m vor dem Liegenden: Auge (0,35 m) → Auge (1,6 m) ist gesperrt.
	var behind := _german(Vector3(0, 0, 0), Stance.Id.PRONE)
	var enemy := _soviet(Vector3(0, 0, -50))
	_wall(Vector3(0, 0, -2), Vector3(8, 1.2, 0.4))
	assert_false(await _ever_seen(enemy, behind), "wer hinter der Mauer liegt, wird nicht gesehen")
	assert_false(_sees(behind, enemy), "und sieht selbst nicht darüber")
	behind.set_stance_override(Stance.Id.STAND)
	assert_true(await _wait_seen(behind, enemy), "steht er auf, sieht er über die Mauer")
	assert_true(await _wait_seen(enemy, behind), "und wird dann auch gesehen (Auge zu Auge)")


func test_soldier_in_cover_peeks_over_it() -> void:
	var covered := _german(Vector3(0, 0, 0), Stance.Id.CROUCH)
	var enemy := _soviet(Vector3(0, 0, -30))
	_wall(Vector3(0, 0, -1), Vector3(8, 2.5, 0.4))
	assert_false(await _ever_seen(covered, enemy, 1.0), "ohne Deckungsplatz sperrt die Wand")
	put_in_cover(covered, sandbox.add_cover(Vector3(0, 0, 0), Vector3.FORWARD))
	covered.set_stance_override(Stance.Id.CROUCH)
	assert_true(await _wait_seen(covered, enemy), "aus der Deckung späht er über die Wand")
	assert_true(await _wait_seen(enemy, covered), "und ist dabei selbst zu sehen (30 m < 36 m)")


# ---------------------------------------------------------------- geteiltes Lagebild

func test_one_soldier_sees_for_the_whole_squad() -> void:
	var germans := sandbox.spawn_squad("Deutsche", Faction.Id.GERMAN, Vector3(0, 0, 40), Vector3.FORWARD)
	var enemy := _soviet(Vector3(0, 0, 0))
	_wall(Vector3(0, 0, 30), Vector3(40, 6, 1))  # x von -20 bis 20
	var members := germans.alive_soldiers()
	for i in members.size():
		sandbox.place(members[i], Vector3(-12.0 + i * 3.0, 0, 40))
	var scout := members[7]
	sandbox.place(scout, Vector3(40, 0, 40))  # sieht an der Wand vorbei
	await wait_seconds(1.5)
	var los := LineOfSight.new(sandbox.get_world_3d().direct_space_state)
	assert_true(los.can_see(scout, enemy), "Vorbedingung: der Späher hat freie Sicht")
	assert_false(los.can_see(members[0], enemy), "Vorbedingung: die anderen stehen hinter der Wand")
	assert_true(germans.get_knowledge().is_current(enemy, VisionService.now()), "der ganze Trupp kennt den Gegner")
	assert_eq(_count(germans, enemy), 1, "eine Meldung für den Trupp")


func test_knowledge_is_per_squad() -> void:
	var seeing := _german(Vector3(0, 0, 60))
	var blind := _german(Vector3(60, 0, 60))
	var enemy := _soviet(Vector3(0, 0, 0))
	_wall(Vector3(30, 0, 30), Vector3(20, 6, 20))  # zwischen „blind“ und dem Gegner
	await wait_seconds(1.5)
	assert_true(_sees(seeing, enemy), "der eine Trupp sieht den Gegner")
	assert_false(_sees(blind, enemy), "der andere Trupp weiß nichts davon")
	assert_true(VisionService.is_known_to_faction(enemy, Faction.Id.GERMAN), "der Partei ist er bekannt")
	assert_eq(_count(blind.get_squad(), enemy), 0, "der blinde Trupp meldet nichts")


# ---------------------------------------------------------------- Tote und leere Trupps

func test_dead_enemy_is_never_spotted() -> void:
	var viewer := _german(Vector3(0, 0, 50))
	var enemy := _soviet(Vector3(0, 0, 0))
	kill(enemy)
	assert_false(await _ever_seen(viewer, enemy, 1.0), "Gefallene werden nicht entdeckt")
	assert_eq(_count(viewer.get_squad(), enemy), 0, "keine Meldung für Gefallene")


func test_killed_contact_is_dropped_at_once() -> void:
	var viewer := _german(Vector3(0, 0, 50))
	var enemy := _soviet(Vector3(0, 0, 0))
	assert_true(await _wait_seen(viewer, enemy), "zuerst entdeckt")
	kill(enemy)
	assert_false(_sees(viewer, enemy), "Gefallener ist sofort kein Kontakt mehr")
	assert_false(VisionService.is_known_to_faction(enemy, Faction.Id.GERMAN), "auch für die Partei nicht")
	await wait_seconds(1.5)
	assert_eq(_count(viewer.get_squad(), enemy), 1, "keine neue Meldung für den Gefallenen")
	assert_eq(viewer.get_squad().get_knowledge().last_known_positions(VisionService.now()).size(), 0,
			"für Gefallene wird keine letzte Position gemerkt")


func test_dead_soldier_does_not_spot() -> void:
	var viewer := _german(Vector3(0, 0, 50))
	var enemy := _soviet(Vector3(0, 0, 0))
	kill(viewer)
	assert_false(await _ever_seen(viewer, enemy, 1.0), "ein Gefallener entdeckt niemanden")
	assert_false(VisionService.is_known_to_faction(enemy, Faction.Id.GERMAN), "Gegner bleibt unbekannt")
	assert_eq(_count(viewer.get_squad(), enemy), 0, "keine Meldung")


func test_wiped_out_squads_cause_no_errors() -> void:
	var germans := sandbox.spawn_squad("Tote Deutsche", Faction.Id.GERMAN, Vector3(0, 0, 40), Vector3.FORWARD)
	var soviets := sandbox.spawn_squad("Tote Sowjets", Faction.Id.SOVIET, Vector3(0, 0, 0), Vector3.BACK)
	for soldier in germans.alive_soldiers() + soviets.alive_soldiers():
		kill(soldier)
	await wait_seconds(1.0)
	assert_eq(germans.get_alive_strength() + soviets.get_alive_strength(), 0, "Vorbedingung: alle gefallen")
	assert_eq(spotted["count"], 0, "leere Trupps melden nichts")
	assert_eq(germans.get_knowledge().current_contacts(VisionService.now()).size(), 0, "kein Lagebild")


func test_no_squads_at_all() -> void:
	assert_eq(SquadRegistry.get_all().size(), 0, "Vorbedingung: keine Trupps")
	await wait_seconds(0.5)
	var lonely := _german(Vector3(0, 0, 0))
	await wait_seconds(0.5)
	assert_false(VisionService.is_known_to_faction(lonely, Faction.Id.SOVIET), "ohne gegnerische Trupps kennt ihn niemand")
	assert_eq(spotted["count"], 0, "keine Meldung")


func test_freeing_a_spotted_squad_is_safe() -> void:
	var viewer := _german(Vector3(0, 0, 50))
	var soviets := sandbox.spawn_squad("Sowjets", Faction.Id.SOVIET, Vector3(0, 0, 0), Vector3.BACK)
	await wait_seconds(1.0)
	assert_eq(viewer.get_squad().get_knowledge().current_contacts(VisionService.now()).size(), 8, "Vorbedingung: alle entdeckt")
	soviets.free()
	await wait_seconds(1.0)  # Engine-Fehler in dieser Zeit lassen den Test scheitern
	assert_eq(viewer.get_squad().get_knowledge().current_contacts(VisionService.now()).size(), 0, "keine Kontakte mehr")
	assert_eq(viewer.get_squad().get_knowledge().last_known_positions(VisionService.now()).size(), 0, "nichts gemerkt")


# ---------------------------------------------------------------- austauschbares Modell

func test_detection_model_can_be_replaced() -> void:
	VisionService.set_detection_model(FixedDetection.new(50.0, 1.0))
	var viewer := _german(Vector3(0, 0, 40))
	var near := _soviet(Vector3(0, 0, 0), Stance.Id.PRONE)      # 40 m
	var far := _soviet(Vector3(0, 0, -20))                      # 60 m, stehend
	assert_true(await _wait_seen(viewer, near), "eigenes Modell: Liegender auf 40 m sicher entdeckt")
	assert_false(await _ever_seen(viewer, far, 1.0), "eigenes Modell: jenseits von 50 m niemand")


func test_detection_model_with_zero_chance_sees_nothing() -> void:
	VisionService.set_detection_model(FixedDetection.new(500.0, 0.0))
	var viewer := _german(Vector3(0, 0, 20))
	var enemy := _soviet(Vector3(0, 0, 0))
	assert_false(await _ever_seen(viewer, enemy), "Chance 0: nie entdeckt")
	assert_eq(spotted["count"], 0, "keine Meldung")
