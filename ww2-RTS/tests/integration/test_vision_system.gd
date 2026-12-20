extends "res://tests/framework/integration_case.gd"
## Integrationstests für VisionSystem (Autoload „VisionService“, Block A).
##
## Vorgabe (docs/ARCHITEKTUR.md, „Sicht“ Punkte 2 bis 5): 4 Prüfungen je Soldat und Sekunde,
## die Zeit zählt Physikschritte, was ein Soldat sieht, weiß der ganze Trupp, neue Sichtungen
## meldet GameEvents.enemy_spotted, Mündungsfeuer verrät 4 s lang, entdeckte Ziele werden
## verfolgt, solange die Sichtlinie besteht; ohne Sichtung verfällt der Kontakt nach 1 s.

## Entdeckungsmodell, das zählt, wie oft es gefragt wird (ein Aufruf je Betrachter und Ziel).
class CountingModel extends DetectionModel:
	var reach: float
	var chance: float
	## Ziel (Instanz-ID) → Anzahl Reichweiten-Abfragen (max_reach oder tracking_reach).
	var reach_calls: Dictionary = {}
	## Ziel (Instanz-ID) → Anzahl Chancen-Abfragen.
	var chance_calls: Dictionary = {}
	func _init(p_reach: float, p_chance: float) -> void:
		reach = p_reach
		chance = p_chance
	func max_reach(target: Soldier) -> float:
		reach_calls[target.get_instance_id()] = reach_calls.get(target.get_instance_id(), 0) + 1
		return reach
	func detection_chance(_distance: float, target: Soldier, _visibility: float) -> float:
		chance_calls[target.get_instance_id()] = chance_calls.get(target.get_instance_id(), 0) + 1
		return chance
	func tracking_reach(target: Soldier) -> float:
		reach_calls[target.get_instance_id()] = reach_calls.get(target.get_instance_id(), 0) + 1
		return reach
	func reach_count(target: Soldier) -> int:
		return reach_calls.get(target.get_instance_id(), 0)
	func chance_count(target: Soldier) -> int:
		return chance_calls.get(target.get_instance_id(), 0)


func get_timeout_seconds() -> float:
	return 60.0


func after_each() -> void:
	VisionService.set_detection_model(RealisticDetection.new())
	await super()


## Entfernung, auf der ein Ziel in Haltung [param stance] sicher entdeckt wird
## (90 % der Grenze „sicher“, damit seitlicher Versatz der Aufstellung nicht stört).
## Runde 5: Alle Entfernungen werden aus VisionConfig berechnet, weil der Nutzer die
## Sichtweiten oft neu abstimmt (zuletzt 120 m Sicht, stehend 85 m).
func _sure(stance: Stance.Id, factor: float = 1.0) -> float:
	return VisionConfig.DETECTION_RANGE[stance] * factor * VisionConfig.SURE_DETECTION_FRACTION * 0.9


func _reach(stance: Stance.Id, factor: float = 1.0) -> float:
	return minf(VisionConfig.DETECTION_RANGE[stance] * factor, VisionConfig.MAX_SIGHT_RANGE)


## Zählt die enemy_spotted-Meldungen des Trupps [param spotter] über [param enemy].
func _spotted(record: Dictionary, spotter: Squad, enemy: Soldier) -> int:
	var count := 0
	for args: Array in record["args"]:
		if args[0] == spotter and args[1] == enemy:
			count += 1
	return count


# ---------------------------------------------------------------- Zeit und Takt

func test_now_counts_physics_steps() -> void:
	var start := VisionService.now()
	await wait_frames(60)
	assert_almost(VisionService.now() - start, 60.0 / Engine.physics_ticks_per_second, 0.02, "60 Physikschritte = 1 s Spielzeit")
	var middle := VisionService.now()
	await wait_frames(30)
	assert_almost(VisionService.now() - middle, 30.0 / Engine.physics_ticks_per_second, 0.02, "30 Physikschritte = 0,5 s")
	assert_true(VisionService.now() > start, "Zeit läuft nur vorwärts")


func test_four_checks_per_soldier_and_second() -> void:
	var viewer := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 30))
	var target := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	await wait_frames(30)  # angefangene Runde aus dem Aufbau auslaufen lassen
	var counter := CountingModel.new(500.0, 1.0)
	VisionService.set_detection_model(counter)
	await wait_seconds(5.0)
	# Ein Betrachter, ein Ziel: je Prüfung genau eine Reichweiten-Abfrage für dieses Ziel.
	assert_between(counter.reach_count(target), 19, 21, "ein Betrachter: 4 Prüfungen je Sekunde über 5 s (≈ 20)")
	assert_between(counter.reach_count(viewer), 19, 21, "auch der Gegner prüft 4-mal je Sekunde")


func test_check_rate_independent_of_soldier_count() -> void:
	var squad := sandbox.spawn_squad("Viele", Faction.Id.GERMAN, Vector3(0, 0, 40), Vector3.FORWARD, 12)
	var target := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	await wait_frames(30)
	var counter := CountingModel.new(500.0, 1.0)
	VisionService.set_detection_model(counter)
	await wait_seconds(5.0)
	# 12 Betrachter prüfen je 4-mal je Sekunde dasselbe Ziel: 12 × 4 × 5 = 240.
	assert_between(counter.reach_count(target), 228, 252, "12 Betrachter × 4 Hz × 5 s ≈ 240 Prüfungen")
	assert_eq(squad.get_alive_strength(), 12, "Vorbedingung: 12 Betrachter")


func test_no_ray_and_no_roll_beyond_reach() -> void:
	var viewer := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 150))
	var target := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	var counter := CountingModel.new(100.0, 1.0)  # Ziel 150 m entfernt, Reichweite 100 m
	VisionService.set_detection_model(counter)
	await wait_seconds(2.0)
	assert_true(counter.reach_count(target) > 0, "Vorbedingung: geprüft wurde")
	assert_eq(counter.chance_count(target), 0, "jenseits der Reichweite wird nicht gewürfelt")
	assert_false(knows(viewer, target), "und nichts entdeckt")


# ---------------------------------------------------------------- Entdecken

func test_enemy_within_sure_range_is_detected_by_both_sides() -> void:
	var d := _sure(Stance.Id.STAND)
	var a := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, d))
	var b := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	assert_false(knows(a, b), "vor der ersten Prüfung unbekannt")
	await let_vision_run()
	assert_true(knows(a, b), "A entdeckt B (stehend, %.0f m: sicher)" % d)
	assert_true(knows(b, a), "B entdeckt A")


func test_prone_enemy_beyond_reach_stays_hidden() -> void:
	# Zwischen der Reichweite auf Liegende und der sicheren Entfernung auf Stehende.
	var prone_reach := _reach(Stance.Id.PRONE)
	var stand_sure := _sure(Stance.Id.STAND)
	if prone_reach + 2.0 >= stand_sure:
		skip("Werte erlauben keinen Abstand zwischen %.0f m und %.0f m" % [prone_reach, stand_sure])
		return
	var d := (prone_reach + stand_sure) / 2.0
	var a := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, d))
	var b := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	b.set_stance_override(Stance.Id.PRONE)
	await let_vision_run(3.0)
	assert_false(knows(a, b), "Liegender auf %.0f m (Reichweite %.0f m) bleibt unentdeckt" % [d, prone_reach])
	assert_true(knows(b, a), "der Liegende selbst sieht den Stehenden")


func test_wall_prevents_detection() -> void:
	var d := _sure(Stance.Id.STAND)
	var a := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, d))
	var b := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	sandbox.add_wall(Vector3(0, 0, d / 2.0), Vector3(30, 5, 1))
	await let_vision_run(2.0)
	assert_false(knows(a, b), "Mauer dazwischen: nicht entdeckt (ohne Mauer sicher)")
	assert_false(knows(b, a), "in keiner Richtung")


func test_four_trees_prevent_detection() -> void:
	var d := _sure(Stance.Id.STAND)
	var a := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, d))
	var b := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	# Breite Stämme: die Aufstellung versetzt Soldaten seitlich um bis zu 1 m.
	for f in [0.8, 0.6, 0.4, 0.2]:
		sandbox.add_destructible(&"trees", Vector3(0, 0, d * f), Vector3(4.0, 8.0, 1.0))
	await let_vision_run(2.0)
	assert_false(knows(a, b), "vier Bäume: Restsicht 6 %% → nicht entdeckt, obwohl nur %.0f m" % d)


func test_one_tree_halves_detection_range() -> void:
	# Hockend: Reichweite × 0,5 hinter einem Baum. Ziel zwischen halber und ganzer Reichweite.
	var tree := VisionConfig.FOLIAGE_VISIBILITY
	var full := _reach(Stance.Id.CROUCH)
	var far := full * (1.0 + tree) / 2.0
	var near := _sure(Stance.Id.CROUCH, tree)
	var a := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, far))
	var b := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	b.set_stance_override(Stance.Id.CROUCH)
	a.set_stance_override(Stance.Id.PRONE)
	sandbox.add_destructible(&"trees", Vector3(0, 0, near / 2.0), Vector3(3.0, 8.0, 0.5))
	await let_vision_run(4.0)
	assert_false(knows(a, b), "hinter einem Baum auf %.0f m nicht entdeckt (ohne Baum Reichweite %.0f m)" % [far, full])
	sandbox.place(a, Vector3(0, 0, near))
	await let_vision_run()
	assert_true(knows(a, b), "hinter einem Baum auf %.1f m sicher entdeckt" % near)


func test_dead_soldiers_neither_see_nor_are_seen() -> void:
	var a := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, _sure(Stance.Id.STAND)))
	var b := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	await let_vision_run()
	assert_true(knows(a, b), "Vorbedingung: entdeckt")
	var spotted := watch(GameEvents.enemy_spotted)
	kill(b)
	assert_false(knows(a, b), "Gefallener ist sofort kein Kontakt mehr")
	assert_false(VisionService.is_known_to_faction(b, Faction.Id.GERMAN), "auch nicht für die Partei")
	await let_vision_run(2.0)
	assert_eq(spotted["count"], 0, "ein Gefallener meldet und wird nicht gemeldet")
	assert_false(knows(b, a), "der Trupp des Gefallenen sieht nichts mehr (niemand lebt)")


# ---------------------------------------------------------------- Lagebild des Trupps

func test_whole_squad_knows_what_one_soldier_sees() -> void:
	var squad := sandbox.spawn_squad("Trupp", Faction.Id.GERMAN, Vector3(0, 0, 60), Vector3.FORWARD, 8)
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	sandbox.add_wall(Vector3(0, 0, 50), Vector3(40, 5, 1))  # der Trupp steht hinter einer Mauer
	var scout: Soldier = squad.alive_soldiers()[2]
	sandbox.place(scout, Vector3(0, 0, _sure(Stance.Id.STAND)))  # nur der Späher steht davor (sicher entdeckt)
	await let_vision_run()
	assert_true(squad.get_knowledge().is_current(enemy, VisionService.now()), "der Trupp kennt den Gegner")
	var los := LineOfSight.new(sandbox.get_world_3d().direct_space_state)
	var selector := NearestVisibleTargetSelector.new(los)
	for member in squad.alive_soldiers():
		assert_true(knows(member, enemy), "%s kennt den Gegner über den Trupp" % member.name)
		if member == scout:
			assert_eq(selector.select(member, null), enemy, "der Späher kann ihn bekämpfen")
		else:
			assert_false(los.can_see(member, enemy), "Vorbedingung: %s hat keine eigene Sichtlinie" % member.name)
			assert_null(selector.select(member, null), "%s kennt ihn, kann ihn aber nicht beschießen" % member.name)


func test_knowledge_is_per_squad_but_faction_query_covers_all() -> void:
	var seeing := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, _sure(Stance.Id.STAND)))
	var blind := lone_soldier(Faction.Id.GERMAN, Vector3(60, 0, 40))
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	sandbox.add_wall(Vector3(40, 0, 20), Vector3(1, 6, 60))  # Mauer zwischen "blind" und dem Gegner
	await let_vision_run()
	assert_true(knows(seeing, enemy), "Trupp 1 sieht den Gegner")
	assert_false(knows(blind, enemy), "Trupp 2 (hinter der Mauer) nicht: Lagebild gilt je Trupp")
	assert_true(VisionService.is_known_to_faction(enemy, Faction.Id.GERMAN), "für die Partei ist er bekannt")
	assert_false(VisionService.is_known_to_faction(enemy, Faction.Id.SOVIET), "die eigene Partei „entdeckt“ ihn nicht")
	assert_false(VisionService.is_known_to_faction(seeing, Faction.Id.GERMAN), "eigene Soldaten stehen in keinem Lagebild")


func test_is_known_to_faction_before_and_after() -> void:
	var far := VisionConfig.MAX_SIGHT_RANGE + 20.0
	var a := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, far / 2.0))
	var b := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -far / 2.0))
	b.set_stance_override(Stance.Id.PRONE)
	a.set_stance_override(Stance.Id.PRONE)
	await let_vision_run(1.0)
	assert_false(VisionService.is_known_to_faction(b, Faction.Id.GERMAN), "%.0f m, liegend: unbekannt" % far)
	assert_false(VisionService.is_known_to_faction(a, Faction.Id.SOVIET), "in beide Richtungen")
	sandbox.place(a, Vector3(0, 0, -far / 2.0 + _sure(Stance.Id.PRONE)))
	await let_vision_run()
	assert_true(VisionService.is_known_to_faction(b, Faction.Id.GERMAN), "nah: bekannt")
	assert_true(VisionService.is_known_to_faction(a, Faction.Id.SOVIET), "in beide Richtungen")


# ---------------------------------------------------------------- enemy_spotted

func test_enemy_spotted_once_per_new_sighting() -> void:
	var spotted := watch(GameEvents.enemy_spotted)
	var a := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, _sure(Stance.Id.STAND)))
	var b := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	await let_vision_run(5.0)
	assert_eq(_spotted(spotted, a.get_squad(), b), 1, "A meldet B genau einmal in 5 s")
	assert_eq(_spotted(spotted, b.get_squad(), a), 1, "B meldet A genau einmal")
	assert_eq(spotted["count"], 2, "keine weiteren Meldungen")
	for args: Array in spotted["args"]:
		var enemy: Soldier = args[1]
		assert_almost(args[2], enemy.global_position, 0.5, "gemeldete Position = Ort des Gegners")
		assert_ne((args[0] as Squad).get_faction(), enemy.get_faction(), "Melder und Gemeldeter sind Gegner")


func test_enemy_spotted_once_per_squad_not_per_soldier() -> void:
	var spotted := watch(GameEvents.enemy_spotted)
	var squad := sandbox.spawn_squad("Trupp", Faction.Id.GERMAN, Vector3(0, 0, _sure(Stance.Id.STAND)), Vector3.FORWARD, 10)
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	await let_vision_run(3.0)
	assert_eq(_spotted(spotted, squad, enemy), 1, "zehn Soldaten sehen ihn, der Trupp meldet einmal")


func test_enemy_spotted_again_after_contact_lost() -> void:
	var spotted := watch(GameEvents.enemy_spotted)
	var d := _sure(Stance.Id.STAND)
	var a := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, d))
	var b := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	await let_vision_run()
	assert_eq(_spotted(spotted, a.get_squad(), b), 1, "erste Sichtung")
	var wall := sandbox.add_wall(Vector3(0, 0, d / 2.0), Vector3(30, 5, 1))
	await wait_frames(2)
	var lost_at := VisionService.now()
	assert_true(knows(a, b), "direkt nach dem Sichtverlust noch bekannt (Kontakt hält 1 s)")
	await wait_until(func() -> bool: return not knows(a, b), 3.0)
	var lost_after := VisionService.now() - lost_at
	assert_between(lost_after, 0.7, 1.3, "Kontakt verfällt rund 1 s nach der letzten Sichtung (%.2f s)" % lost_after)
	assert_eq(a.get_squad().get_knowledge().last_known_positions(VisionService.now()).size(), 1, "letzte Position bleibt gemerkt")
	await wait_seconds(1.0)
	assert_eq(_spotted(spotted, a.get_squad(), b), 1, "hinter der Mauer keine neue Meldung")
	wall.free()
	await let_vision_run()
	assert_eq(_spotted(spotted, a.get_squad(), b), 2, "Wiederentdeckung wird erneut gemeldet")


# ---------------------------------------------------------------- Verfolgen

func test_detected_enemy_is_tracked_up_to_one_and_a_half_reach() -> void:
	# Hockend: Entdecken bis R, Verfolgen bis 1,5 × R (beides höchstens MAX_SIGHT_RANGE).
	var detect := _reach(Stance.Id.CROUCH)
	var track := _reach(Stance.Id.CROUCH, VisionConfig.TRACKING_FACTOR)
	var between := (detect + track) / 2.0
	var beyond := track + 5.0
	var a := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, _sure(Stance.Id.CROUCH)))
	var b := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	b.set_stance_override(Stance.Id.CROUCH)
	await let_vision_run()
	assert_true(knows(a, b), "Vorbedingung: nah entdeckt")
	sandbox.place(a, Vector3(0, 0, between))
	await let_vision_run(3.0)
	assert_true(knows(a, b), "auf %.0f m weiter verfolgt (Entdecken bis %.0f, Verfolgen bis %.0f m)" % [between, detect, track])
	sandbox.place(a, Vector3(0, 0, beyond))
	await let_vision_run(2.0)
	assert_false(knows(a, b), "jenseits von %.0f m verloren" % track)
	sandbox.place(a, Vector3(0, 0, between))
	await let_vision_run(2.0)
	assert_false(knows(a, b), "einmal verloren: auf %.0f m nicht neu entdeckt (Reichweite %.0f m)" % [between, detect])


# ---------------------------------------------------------------- Mündungsfeuer

func test_muzzle_flash_reveals_for_four_seconds() -> void:
	var d := minf(VisionConfig.FIRING_REVEAL_RANGE, VisionConfig.MAX_SIGHT_RANGE) * 0.8
	var a := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, d))
	var b := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	b.set_stance_override(Stance.Id.PRONE)
	a.set_stance_override(Stance.Id.PRONE)
	await let_vision_run(1.5)
	assert_false(knows(a, b), "Liegender auf %.0f m unentdeckt" % d)
	b.get_combat()._since_fired = 0.0  # Schuss
	var fired_at := VisionService.now()
	await let_vision_run()
	assert_true(knows(a, b), "Mündungsfeuer verrät den Schützen")
	await wait_seconds(2.9)
	assert_true(knows(a, b), "3,5 s nach dem Schuss noch bekannt")
	await wait_until(func() -> bool: return not knows(a, b), 5.0)
	var known_for := VisionService.now() - fired_at
	# 4 s verraten + Kontakt hält 1 s nach der letzten Sichtung.
	assert_between(known_for, 4.6, 5.4, "bekannt für 4 s + 1 s Nachlauf (%.2f s)" % known_for)


func test_muzzle_flash_does_not_reveal_through_walls() -> void:
	var d := minf(VisionConfig.FIRING_REVEAL_RANGE, VisionConfig.MAX_SIGHT_RANGE) * 0.8
	var a := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, d))
	var b := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	sandbox.add_wall(Vector3(0, 0, d / 2.0), Vector3(40, 6, 1))
	b.get_combat()._since_fired = 0.0
	await let_vision_run(1.0)
	assert_false(knows(a, b), "hinter einer Mauer verrät auch Mündungsfeuer nicht")


# ---------------------------------------------------------------- austauschbares Modell

func test_detection_model_is_replaceable() -> void:
	var a := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 20))
	var b := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	VisionService.set_detection_model(CountingModel.new(0.0, 1.0))  # „dichter Nebel“
	await let_vision_run(2.0)
	assert_false(knows(a, b), "Modell mit Reichweite 0: auf 20 m nichts entdeckt")
	VisionService.set_detection_model(CountingModel.new(500.0, 0.0))  # sieht weit, entdeckt nie
	await let_vision_run(2.0)
	assert_false(knows(a, b), "Modell mit Chance 0: nichts entdeckt")
	b.set_stance_override(Stance.Id.PRONE)
	var d := VisionConfig.MAX_SIGHT_RANGE * 0.9  # weit jenseits der echten Reichweite auf Liegende
	sandbox.place(a, Vector3(0, 0, d / 2.0))
	sandbox.place(b, Vector3(0, 0, -d / 2.0))
	VisionService.set_detection_model(CountingModel.new(500.0, 1.0))  # „klare Sicht“
	await let_vision_run()
	assert_true(knows(a, b), "Modell mit 500 m und Chance 1: Liegender auf %.0f m entdeckt" % d)


func test_replaced_model_still_respects_line_of_sight() -> void:
	var a := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 20))
	var b := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0))
	sandbox.add_wall(Vector3(0, 0, 10), Vector3(30, 5, 1))
	VisionService.set_detection_model(CountingModel.new(500.0, 1.0))
	await let_vision_run(1.5)
	assert_false(knows(a, b), "auch mit „allsehendem“ Modell sperrt die Mauer")


# ---------------------------------------------------------------- Robustheit

func test_squad_removed_during_round_causes_no_errors() -> void:
	var squad := sandbox.spawn_squad("Bleibt", Faction.Id.GERMAN, Vector3(0, 0, 40), Vector3.FORWARD, 8)
	var gone := sandbox.spawn_squad("Verschwindet", Faction.Id.SOVIET, Vector3(0, 0, 0), Vector3.BACK, 8)
	await wait_frames(5)  # Runde läuft, der Trupp steht noch darin
	gone.free()
	await wait_seconds(1.5)  # jeder Laufzeitfehler zählt als Fehlschlag
	assert_eq(squad.get_knowledge().current_contacts(VisionService.now()).size(), 0, "keine Kontakte zu gelöschten Soldaten")
	assert_eq(squad.get_alive_strength(), 8, "der verbliebene Trupp ist unversehrt")


func test_no_squads_at_all_is_fine() -> void:
	await wait_seconds(0.5)
	assert_true(VisionService.now() > 0.0, "läuft ohne Trupps weiter (kein Fehler)")
