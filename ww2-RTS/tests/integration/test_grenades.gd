extends "res://tests/framework/integration_case.gd"
## Runde 5: Integrationstests für Handgranaten (Gameplay, 20.12.2026) in der Sandbox.
##
## Vorgabe: Klassenbeschreibungen von GrenadeBlast (Wirkung), GrenadeAlarm (Warnung),
## GrenadeEscape (Flucht), SoldierGrenadier (Wurfentscheidung), Grenade (Ablauf),
## HANDOFF.md „Handgranaten" (Signale in GameEvents).


func get_timeout_seconds() -> float:
	return 60.0


func _space() -> PhysicsDirectSpaceState3D:
	return sandbox.get_world_3d().direct_space_state


func _blast(point: Vector3, id: StringName = &"f1", seed: int = 1) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	GrenadeBlast.new(_space(), rng).apply(point, Grenades.get_data(id), get_tree())


func _unhurt(s: Soldier) -> bool:
	return s.is_alive() and not s.is_wounded()


## Soldaten eines Trupps (alle lebend) im Kreis mit Radius [param r] um [param center].
func _ring(count: int, center: Vector3, r: float, faction: Faction.Id = Faction.Id.SOVIET) -> Array[Soldier]:
	var squad := sandbox.spawn_squad("Ring%d" % randi(), faction, center + Vector3(0, 0, 30), Vector3.FORWARD, count)
	var result: Array[Soldier] = []
	for i in count:
		var s: Soldier = squad._soldiers[i]
		sandbox.place(s, center + Vector3(cos(TAU * i / count), 0, sin(TAU * i / count)) * r)
		result.append(s)
	return result


# ================================================================ Wirkung (GrenadeBlast)

func test_far_soldier_is_untouched() -> void:
	var d := Grenades.get_data(&"f1")
	var s := lone_soldier(Faction.Id.SOVIET, Vector3(d.wound_radius * GrenadeBlast.SUPPRESSION_FACTOR + 2.0, 0, 0))
	await wait_frames(2)
	_blast(Vector3(0, 0.15, 0))
	assert_true(_unhurt(s), "jenseits der Niederhaltungs-Reichweite unversehrt")
	assert_almost(s.get_suppression(), 0.0, 0.0001, "und nicht niedergehalten")


func test_suppression_ring_without_fragments() -> void:
	var d := Grenades.get_data(&"f1")
	var s := lone_soldier(Faction.Id.SOVIET, Vector3(d.wound_radius + 1.5, 0, 0))
	await wait_frames(2)
	_blast(Vector3(0, 0.15, 0))
	assert_true(_unhurt(s), "zwischen Splitterradius und 1,6-fachem: unversehrt")
	assert_true(s.get_suppression() > 0.0, "aber niedergehalten (%.2f)" % s.get_suppression())


func test_kill_radius_is_mostly_lethal_in_the_open() -> void:
	var d := Grenades.get_data(&"f1")
	var ring := _ring(12, Vector3.ZERO, d.kill_radius - 1.0)
	await wait_frames(2)
	_blast(Vector3(0, 0.15, 0), &"f1", 7)
	var dead := 0
	for s in ring:
		if not s.is_alive():
			dead += 1
		else:
			assert_true(s.is_wounded(), "wer im Todesradius überlebt, ist verwundet (%s)" % s.name)
	# KILL_CHANCE 0,85 → im Mittel 10 von 12; unter 7 ist praktisch ausgeschlossen.
	assert_true(dead >= 7, "im Todesradius fallen die meisten (%d von 12)" % dead)


func test_wall_blocks_blast_but_not_suppression() -> void:
	var d := Grenades.get_data(&"f1")
	var s := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, d.kill_radius - 1.0))
	sandbox.add_wall(Vector3(0, 0, (d.kill_radius - 1.0) / 2.0), Vector3(6, 3, 0.3))
	await wait_frames(2)
	for seed in 5:
		_blast(Vector3(0, 0.15, 0), &"f1", seed)
	assert_true(_unhurt(s), "Mauer schützt ganz (fünf Explosionen im Todesradius)")
	assert_true(s.get_suppression() > 0.0, "Niederhaltung wirkt auch hinter Deckung")


func test_wall_protects_even_within_dismember_distance() -> void:
	# Vorgabe GrenadeBlast: „Gelände, Gräben und Mauern schützen ganz." Die Regel für
	# abgerissene Körperteile (näher als 1 m) prüft die Deckung aber gar nicht.
	var s := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0.8))
	sandbox.add_wall(Vector3(0, 0, 0.35), Vector3(6, 3, 0.2))
	await wait_frames(2)
	_blast(Vector3(0, 0.15, 0), &"f1", 3)
	assert_true(s.is_alive(), "Granate 0,8 m entfernt hinter einer Mauer: der Soldat überlebt")


func test_dismemberment_reported_before_death() -> void:
	var log: Array[String] = []
	var parts: Array[StringName] = []
	var on_part := func(_s: Soldier, _p: Vector3, part: StringName) -> void:
		log.append("teil")
		parts.append(part)
	var on_died := func(_s: Soldier, _p: Vector3) -> void:
		log.append("tot")
	GameEvents.soldier_dismembered.connect(on_part)
	GameEvents.soldier_died.connect(on_died)
	var attempts := 0
	while parts.is_empty() and attempts < 10:
		attempts += 1
		log.clear()
		var s := lone_soldier(Faction.Id.SOVIET, Vector3(attempts * 20.0, 0, 0.3))
		await wait_frames(2)
		log.clear()  # Tote aus lone_soldier nicht mitzählen
		_blast(Vector3(attempts * 20.0, 0.15, 0), &"f1", attempts)
		assert_false(s.is_alive(), "unter 1 m: immer tot (Versuch %d)" % attempts)
	GameEvents.soldier_dismembered.disconnect(on_part)
	GameEvents.soldier_died.disconnect(on_died)
	assert_false(parts.is_empty(), "in 10 Versuchen mindestens einmal Körperteile (Chance je 75 %)")
	assert_eq(log.back(), "tot", "soldier_died kommt nach allen soldier_dismembered (%s)" % [log])
	assert_eq(log.count("tot"), 1, "genau ein Tod")
	for part in parts:
		assert_has(GrenadeBlast.BODY_PARTS, part, "bekanntes Teil")


func test_fragments_hit_own_side_too() -> void:
	var ring := _ring(8, Vector3.ZERO, 2.0, Faction.Id.GERMAN)
	await wait_frames(2)
	_blast(Vector3(0, 0.15, 0), &"m24", 11)
	var hurt := 0
	for s in ring:
		if not _unhurt(s):
			hurt += 1
	assert_true(hurt >= 5, "deutsche Granate trifft deutsche Soldaten (%d von 8)" % hurt)


func test_dead_soldiers_are_not_affected_again() -> void:
	var s := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 1.5))
	await wait_frames(2)
	kill(s)
	var died := watch(GameEvents.soldier_died)
	var parts := watch(GameEvents.soldier_dismembered)
	_blast(Vector3(0, 0.15, 0))
	assert_eq(died["count"], 0, "kein zweiter Tod")
	assert_eq(parts["count"], 0, "keine Körperteile von Toten")


func test_trees_and_fences_near_blast_fall() -> void:
	var near_tree := sandbox.add_destructible(&"trees", Vector3(2, 0, 0))
	var near_fence := sandbox.add_destructible(&"fences", Vector3(0, 0, -2.5), Vector3(2, 1, 0.1))
	var far_tree := sandbox.add_destructible(&"trees", Vector3(GrenadeBlast.DESTRUCTION_RADIUS + 1.5, 0, 0))
	await wait_frames(2)
	_blast(Vector3(0, 0.15, 0))
	assert_true(near_tree.is_destroyed, "Baum im Umkreis fällt")
	assert_true(near_fence.is_destroyed, "Zaun im Umkreis fällt")
	assert_false(far_tree.is_destroyed, "Baum außerhalb bleibt stehen")


func test_stance_factor() -> void:
	var s := lone_soldier(Faction.Id.SOVIET, Vector3.ZERO)
	await set_stance(s, Stance.Id.STAND)
	assert_eq(GrenadeBlast._stance_factor(s), 1.0, "stehend volle Fläche")
	await set_stance(s, Stance.Id.CROUCH)
	assert_eq(GrenadeBlast._stance_factor(s), GrenadeBlast.CROUCH_FACTOR, "hockend")
	await set_stance(s, Stance.Id.PRONE)
	assert_eq(GrenadeBlast._stance_factor(s), GrenadeBlast.PRONE_FACTOR, "liegend")


# ================================================================ Warnung (GrenadeAlarm)

## Granate, die still an [param pos] liegt und erst in [param fuse] Sekunden explodiert.
func _resting_grenade(pos: Vector3, fuse: float = 100.0, id: StringName = &"f1") -> Grenade:
	var g := Grenade.new()
	g.setup(Grenades.get_data(id), Faction.Id.SOVIET)
	sandbox.add_child(g)
	g.global_position = pos
	g.freeze = true
	g._fuse_left = fuse
	g._landed = true
	return g


## Liefert, wie oft [param soldier] in [param record] (grenade_warning) vorkommt.
func _warned(record: Dictionary, soldier: Soldier) -> int:
	var count := 0
	for args: Array in record["args"]:
		if args[0] == soldier:
			count += 1
	return count


func test_alarm_warns_soldier_who_sees_the_grenade() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 6))
	var g := _resting_grenade(Vector3.ZERO)
	await wait_frames(2)
	var warned := watch(GameEvents.grenade_warning)
	GrenadeAlarm.new(_space()).raise(g)
	await wait_seconds(GrenadeAlarm.REACTION_MAX + 0.2)
	assert_eq(_warned(warned, s), 1, "Soldat in Sicht wird nach der Schrecksekunde gewarnt")
	g.free()


func test_alarm_respects_reach_and_walls() -> void:
	var d := Grenades.get_data(&"f1")
	var far := lone_soldier(Faction.Id.GERMAN, Vector3(d.wound_radius + GrenadeAlarm.NOTICE_MARGIN + 2.0, 0, 0))
	var hidden := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 7))
	var close_hidden := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, -2.5))
	sandbox.add_wall(Vector3(0, 0, 4), Vector3(8, 3, 0.3))
	sandbox.add_wall(Vector3(0, 0, -1.2), Vector3(8, 3, 0.3))
	var g := _resting_grenade(Vector3.ZERO)
	await wait_frames(2)
	var warned := watch(GameEvents.grenade_warning)
	GrenadeAlarm.new(_space()).raise(g)
	await wait_seconds(GrenadeAlarm.REACTION_MAX + 0.2)
	assert_eq(_warned(warned, far), 0, "jenseits von Splitterradius + 4 m keine Warnung")
	assert_eq(_warned(warned, hidden), 0, "hinter einer Mauer (7 m) nicht bemerkt")
	assert_eq(_warned(warned, close_hidden), 1, "aus nächster Nähe (2,5 m) auch hinter der Mauer gehört")
	g.free()


func test_alarm_ignores_dead_and_short_fuse() -> void:
	var dead := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 5))
	var alive := lone_soldier(Faction.Id.GERMAN, Vector3(5, 0, 0))
	kill(dead)
	var g := _resting_grenade(Vector3.ZERO, GrenadeAlarm.REACTION_MIN * 0.5)
	await wait_frames(1)
	var warned := watch(GameEvents.grenade_warning)
	GrenadeAlarm.new(_space()).raise(g)
	await wait_seconds(GrenadeAlarm.REACTION_MAX + 0.2)
	assert_eq(_warned(warned, dead), 0, "Tote werden nicht gewarnt")
	assert_eq(_warned(warned, alive), 0, "Zünder kürzer als die Schrecksekunde: keine Reaktion mehr")
	if is_instance_valid(g):
		g.free()


func test_second_grenade_at_same_spot_is_noticed_again() -> void:
	# Soldier merkt sich bemerkte Granaten über die gerundete Landestelle und vergisst sie nie.
	# Landet später eine zweite Granate an derselben Stelle, darf er sie nicht übersehen.
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 6))
	var data := Grenades.get_data(&"f1")
	await wait_frames(2)
	var warned := watch(GameEvents.grenade_warning)
	s.notice_grenade(Vector3.ZERO, data, 3.0, 0.1)
	await wait_seconds(5.0)  # erste Granate ist längst explodiert
	assert_eq(_warned(warned, s), 1, "erste Granate bemerkt")
	sandbox.place(s, Vector3(0, 0, 6))
	s.notice_grenade(Vector3.ZERO, data, 3.0, 0.1)
	await wait_seconds(0.4)
	assert_eq(_warned(warned, s), 2, "zweite Granate an derselben Stelle (5 s später) wird ebenfalls bemerkt")


func test_soldier_freed_during_reaction_delay_is_safe() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 6))
	await wait_frames(2)
	s.notice_grenade(Vector3.ZERO, Grenades.get_data(&"f1"), 3.0, 0.5)
	s.get_squad().free()
	await wait_seconds(1.0)  # jeder Laufzeitfehler zählt als Fehlschlag
	assert_true(true, "kein Fehler")


# ================================================================ Flucht (GrenadeEscape)

func test_is_safe_rules() -> void:
	var d := Grenades.get_data(&"f1")
	var esc := GrenadeEscape.new(_space())
	sandbox.add_wall(Vector3(0, 0, -(d.kill_radius + 1.5)), Vector3(10, 2, 0.3))
	await wait_frames(2)
	var mid := d.kill_radius + 2.5
	assert_true(esc.is_safe(Vector3(d.wound_radius, 0, 0), Vector3.ZERO, d), "am Splitterradius sicher")
	assert_false(esc.is_safe(Vector3(mid, 0, 0), Vector3.ZERO, d), "offen innerhalb des Splitterradius unsicher")
	assert_true(esc.is_safe(Vector3(0, 0, -mid), Vector3.ZERO, d), "hinter der Mauer außerhalb Todesradius + 1 m sicher")
	assert_false(esc.is_safe(Vector3(0, 0, -(d.kill_radius + GrenadeEscape.COVER_MIN_MARGIN - 0.2)), Vector3.ZERO, d),
			"zu nah: Deckung allein reicht nicht")


func test_escape_decisions() -> void:
	var d := Grenades.get_data(&"f1")
	var esc := GrenadeEscape.new(_space())
	var outside := lone_soldier(Faction.Id.GERMAN, Vector3(d.wound_radius + 1.0, 0, 0))
	var close := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 1.0))
	var mid := lone_soldier(Faction.Id.GERMAN, Vector3(-5.0, 0, 0))
	await wait_frames(2)
	assert_eq(esc.find(outside, Vector3.ZERO, d, 3.0)["action"], GrenadeEscape.Action.STAY, "außerhalb: bleiben")
	assert_eq(esc.find(close, Vector3.ZERO, d, 0.1)["action"], GrenadeEscape.Action.DIVE, "keine Zeit: hinwerfen")
	var flee := esc.find(mid, Vector3.ZERO, d, 3.0)
	assert_eq(flee["action"], GrenadeEscape.Action.MOVE, "Zeit genug: weglaufen")
	if flee["action"] == GrenadeEscape.Action.MOVE:
		var dest: Vector3 = flee["destination"]
		assert_true(Vector2(dest.x, dest.z).length() > 5.0, "Ziel weiter weg als der Soldat (%s)" % dest)
		assert_true(dest.x < -5.0, "vom Granatenort weg (%s)" % dest)
		assert_null(flee["cover"], "ohne Deckungsplatz")


func test_escape_prefers_safe_cover() -> void:
	var d := Grenades.get_data(&"f1")
	var esc := GrenadeEscape.new(_space())
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(5, 0, 0))
	# Mauer zwischen Granate und Deckungsplatz (6,5 m vom Granatenort, 2,1 m vom Soldaten).
	sandbox.add_wall(Vector3(6, 0, -1.5), Vector3(0.3, 2, 4))
	var cover := sandbox.add_cover(Vector3(6.5, 0, -1.5), Vector3.LEFT)
	await wait_frames(2)
	assert_true(esc.is_safe(cover.global_position, Vector3.ZERO, d), "Vorbedingung: Deckungsplatz ist sicher")
	var result := esc.find(s, Vector3.ZERO, d, 3.0)
	assert_eq(result["action"], GrenadeEscape.Action.MOVE, "läuft")
	assert_eq(result.get("cover"), cover, "zum sicheren Deckungsplatz")


func test_evading_soldier_ends_up_safe() -> void:
	var d := Grenades.get_data(&"m24")
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 4))
	await wait_frames(5)
	s.notice_grenade(Vector3.ZERO, d, d.fuse_time, 0.3)
	await wait_seconds(d.fuse_time)
	var dist := Vector2(s.global_position.x, s.global_position.z).length()
	assert_true(dist > d.kill_radius or s.get_stance() == Stance.Id.PRONE,
			"bei der Explosion außerhalb des Todesradius oder flach (%.1f m, Haltung %d)" % [dist, s.get_stance()])
	assert_true(dist > 4.0, "hat sich entfernt (%.1f m)" % dist)


# ================================================================ Werfen (SoldierGrenadier)

## Werfer (feuert selbst) bei [param thrower_pos], Gegner bei [param enemy_pos] hinter einer
## Mauer (1,5 m vor ihm, damit Gewehrfeuer ihn nicht vorher tötet). Hält den Gegner jedes
## Bild im Lagebild des Werfer-Trupps.
func _throw_setup(thrower_pos: Vector3, enemy_pos: Vector3) -> Array[Soldier]:
	var thrower := lone_soldier(Faction.Id.GERMAN, thrower_pos, Vector3.FORWARD, 2, false)
	var enemy := lone_soldier(Faction.Id.SOVIET, enemy_pos, Vector3.BACK, 2, true)
	var to_thrower := (thrower_pos - enemy_pos).normalized()
	var wall := sandbox.add_wall(enemy_pos + to_thrower * 1.5, Vector3(6, 2.2, 0.3))
	wall.look_at(wall.global_position + to_thrower, Vector3.UP)
	return [thrower, enemy]


func _keep_revealed(viewer: Soldier, target: Soldier, seconds: float, until: Callable = func() -> bool: return false) -> void:
	var frames := int(seconds * 60.0)
	for i in frames:
		if is_instance_valid(target) and target.is_alive():
			reveal_to(viewer, target)
		if until.call():
			return
		await get_tree().physics_frame


func test_grenadier_basics() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3.ZERO)
	assert_eq(s.get_grenade_count(), SoldierGrenadier.START_COUNT, "Startvorrat")
	assert_almost(s.get_grenadier().min_throw_distance(), Grenades.get_data(&"m24").kill_radius + SoldierGrenadier.SELF_SAFETY_MARGIN, 0.001, "kleinste Wurfweite")
	assert_false(s.get_grenadier().is_throwing(), "wirft nicht von selbst ohne Gegner")


func test_throws_at_known_enemy_in_range() -> void:
	var pair := _throw_setup(Vector3(0, 0, 20), Vector3.ZERO)
	var thrower := pair[0]
	await wait_frames(3)
	var thrown := watch(GameEvents.grenade_thrown)
	var landed := watch(GameEvents.grenade_landed)
	var exploded := watch(GameEvents.explosion)
	await _keep_revealed(thrower, pair[1], 4.0, func() -> bool: return thrown["count"] > 0)
	assert_eq(thrown["count"], 1, "Wurf auf den bekannten Gegner in 20 m")
	if thrown["count"] == 0:
		return
	assert_eq(thrown["args"][0][0], thrower, "Werfer gemeldet")
	assert_eq(thrower.get_grenade_count(), SoldierGrenadier.START_COUNT - 1, "Vorrat sinkt")
	var target: Vector3 = thrown["args"][0][2]
	assert_true(Vector2(target.x, target.z).length() < 1.0 + 0.06 * 20.0 + 0.5, "Zielpunkt innerhalb der Streuung (%s)" % target)
	await wait_until(func() -> bool: return exploded["count"] > 0, Grenades.get_data(&"m24").fuse_time + 1.0)
	assert_eq(landed["count"], 1, "genau ein Aufschlag")
	assert_eq(exploded["count"], 1, "genau eine Explosion")
	if exploded["count"] == 1:
		var p: Vector3 = exploded["args"][0][0]
		assert_true(Vector2(p.x - target.x, p.z - target.z).length() < 6.0, "Explosion nahe am Zielpunkt (%s, Ziel %s)" % [p, target])
		assert_eq(exploded["args"][0][1], 1.0, "Stärke Handgranate")
	assert_eq(get_tree().get_nodes_in_group(&"grenades").size(), 0, "Granate nach der Explosion entfernt")
	await wait_seconds(2.0)
	assert_eq(thrown["count"], 1, "ohne Vorrat kein weiterer Wurf")


func test_no_throw_when_enemy_too_close_or_too_far() -> void:
	var d := Grenades.get_data(&"m24")
	var near_pair := _throw_setup(Vector3(0, 0, d.kill_radius + SoldierGrenadier.SELF_SAFETY_MARGIN - 1.5), Vector3.ZERO)
	var far_pair := _throw_setup(Vector3(80, 0, d.max_throw_range + 5.0), Vector3(80, 0, 0))
	await wait_frames(3)
	var thrown := watch(GameEvents.grenade_thrown)
	for i in 180:
		reveal_to(near_pair[0], near_pair[1])
		reveal_to(far_pair[0], far_pair[1])
		await get_tree().physics_frame
	assert_eq(thrown["count"], 0, "zu nah (eigene Splitter) und zu weit: kein Wurf")


func test_no_throw_when_friend_near_target() -> void:
	var pair := _throw_setup(Vector3(0, 0, 20), Vector3.ZERO)
	var friend := lone_soldier(Faction.Id.GERMAN, Vector3(2.0, 0, -0.5))
	await wait_frames(3)
	var thrown := watch(GameEvents.grenade_thrown)
	await _keep_revealed(pair[0], pair[1], 3.0)
	assert_eq(thrown["count"], 0, "Kamerad 2 m neben dem Ziel: kein Wurf")
	assert_true(friend.is_alive(), "Kamerad lebt")


func test_no_throw_when_holding_fire() -> void:
	var pair := _throw_setup(Vector3(0, 0, 20), Vector3.ZERO)
	pair[0].set_hold_fire(true)
	await wait_frames(3)
	var thrown := watch(GameEvents.grenade_thrown)
	await _keep_revealed(pair[0], pair[1], 3.0)
	assert_eq(thrown["count"], 0, "Feuer halten: auch keine Granate")


func test_no_throw_through_roof() -> void:
	var pair := _throw_setup(Vector3(0, 0, 20), Vector3.ZERO)
	sandbox.add_wall(Vector3(0, 2.8, 20), Vector3(6, 0.3, 6))  # Dach über dem Werfer
	await wait_frames(3)
	var thrown := watch(GameEvents.grenade_thrown)
	await _keep_revealed(pair[0], pair[1], 3.0)
	assert_eq(thrown["count"], 0, "Dach über dem Werfer: Flugbahn nicht frei, kein Wurf")


func test_one_throw_per_squad_and_interval() -> void:
	var squad := sandbox.spawn_squad("Werfer", Faction.Id.GERMAN, Vector3(0, 0, 20), Vector3.FORWARD, 8, false, false)
	var enemy := lone_soldier(Faction.Id.SOVIET, Vector3.ZERO, Vector3.BACK)
	sandbox.add_wall(Vector3(0, 0, 1.5), Vector3(20, 2.2, 0.3))
	await wait_frames(3)
	var thrown := watch(GameEvents.grenade_thrown)
	await _keep_revealed(squad._soldiers[0], enemy, Squad.GRENADE_INTERVAL - 1.0)
	assert_eq(thrown["count"], 1, "acht Werfer, ein Wurf je %.0f s" % Squad.GRENADE_INTERVAL)


func test_death_before_release_keeps_grenade() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 20))
	await wait_frames(2)
	var thrown := watch(GameEvents.grenade_thrown)
	s.get_grenadier()._start_throw(Vector3.ZERO)
	assert_true(s.get_grenadier().is_throwing(), "Wurf läuft")
	await wait_frames(5)
	kill(s)
	await wait_seconds(1.5)
	assert_eq(thrown["count"], 0, "Tod vor dem Loslassen: keine Granate")
	assert_eq(get_tree().get_nodes_in_group(&"grenades").size(), 0, "keine Granate in der Welt")
	assert_false(s.get_grenadier().is_throwing(), "Wurf abgebrochen")


func test_claim_grenade_throw_interval() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3.ZERO)
	var squad := s.get_squad()
	assert_true(squad.claim_grenade_throw(100.0), "erster Wurf frei")
	assert_false(squad.claim_grenade_throw(100.0 + Squad.GRENADE_INTERVAL - 0.01), "kurz vor Ablauf gesperrt")
	assert_true(squad.claim_grenade_throw(100.0 + Squad.GRENADE_INTERVAL), "nach Ablauf wieder frei")


# ================================================================ Verträge Audio

func test_contract_grenade_sounds_exist() -> void:
	for id: StringName in [&"voices/de/grenade_throw", &"voices/ru/grenade_throw", &"voices/de/grenade_warning",
			&"voices/ru/grenade_warning", &"world/grenade_land", &"explosions/grenade/near", &"explosions/grenade/far"]:
		assert_true(AudioService.has_sound(id), "Klang %s vorhanden (GameEventSoundMapper)" % id)
