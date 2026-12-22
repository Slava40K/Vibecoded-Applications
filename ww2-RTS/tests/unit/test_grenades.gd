extends "res://tests/framework/test_case.gd"
## Runde 5: Unit-Tests für Handgranaten ohne Szene (Gameplay, 20.12.2026).
##
## Vorgabe: scripts/data/grenades.gd (Werte), HANDOFF.md „Handgranaten" (Signale, Modell-
## Hooks), Klassenbeschreibungen von GrenadeData, GrenadeBlast, SoldierGrenadier.


# ---------------------------------------------------------------- Katalog (Flyweight)

func test_contract_grenade_values() -> void:
	var m24 := Grenades.get_data(&"m24")
	assert_eq(m24.fuse_time, 4.5, "M24 Zünder 4,5 s")
	assert_eq(m24.max_throw_range, 35.0, "M24 Wurfweite 35 m")
	assert_eq(m24.kill_radius, 3.0, "M24 Todesradius 3 m")
	assert_eq(m24.wound_radius, 9.0, "M24 Splitterradius 9 m")
	assert_eq(m24.power, 1.0, "M24 Stärke 1,0")
	var f1 := Grenades.get_data(&"f1")
	assert_eq(f1.fuse_time, 3.8, "F-1 Zünder 3,8 s")
	assert_eq(f1.max_throw_range, 30.0, "F-1 Wurfweite 30 m")
	assert_eq(f1.kill_radius, 4.0, "F-1 Todesradius 4 m")
	assert_eq(f1.wound_radius, 12.0, "F-1 Splitterradius 12 m")
	assert_eq(f1.power, 1.0, "F-1 Stärke 1,0")


func test_faction_mapping_and_flyweight_identity() -> void:
	assert_eq(Grenades.for_faction(Faction.Id.GERMAN).id, &"m24", "Wehrmacht: M24")
	assert_eq(Grenades.for_faction(Faction.Id.SOVIET).id, &"f1", "Rote Armee: F-1")
	assert_true(Grenades.get_data(&"m24") == Grenades.get_data(&"m24"), "derselbe Typ ist dasselbe Objekt")
	assert_true(Grenades.for_faction(Faction.Id.GERMAN) == Grenades.get_data(&"m24"), "auch über die Partei")


func test_grenade_values_are_consistent() -> void:
	for id: StringName in [&"m24", &"f1"]:
		var d := Grenades.get_data(id)
		assert_false(d.display_name.is_empty(), "%s hat einen Namen" % id)
		assert_true(d.kill_radius > 0.0 and d.kill_radius < d.wound_radius, "%s: 0 < Todesradius < Splitterradius" % id)
		assert_true(d.max_throw_range > d.kill_radius + SoldierGrenadier.SELF_SAFETY_MARGIN,
				"%s: Wurfweite größer als die kleinste Wurfweite (sonst wirft niemand)" % id)
		assert_true(d.fuse_time > GrenadeAlarm.REACTION_MAX + GrenadeEscape.TIME_RESERVE,
				"%s: Zünder länger als Schrecksekunde plus Reserve (sonst kann niemand ausweichen)" % id)
		assert_true(d.fuse_time > SoldierGrenadier.DEFAULT_RELEASE, "%s: Zünder läuft nach dem Loslassen" % id)
		assert_true(ResourceLoader.exists(d.visual_scene), "%s: Optik %s vorhanden" % [id, d.visual_scene])


# ---------------------------------------------------------------- Wurfparabel

## Simuliert die Wurfparabel (ohne Luftwiderstand) und liefert die Höhe, wenn der Körper
## waagerecht am Ziel ankommt, sowie die Flugzeit.
func _arrival(from: Vector3, to: Vector3, v: Vector3, g: float) -> Vector2:
	var flat_v := Vector2(v.x, v.z).length()
	var flat_d := Vector2(to.x - from.x, to.z - from.z).length()
	var t := flat_d / maxf(flat_v, 0.0001)
	return Vector2(from.y + v.y * t - 0.5 * g * t * t, t)


func test_launch_velocity_lands_on_target() -> void:
	var g := 9.8
	var from := Vector3(0, 1.6, 0)
	for to: Vector3 in [Vector3(10, 0, 0), Vector3(0, 0, -30), Vector3(20, 0, 20), Vector3(-8, 3.0, 4), Vector3(15, -2.5, -5), Vector3(30, 0, 0)]:
		var v := SoldierGrenadier.launch_velocity(from, to, SoldierGrenadier.THROW_ANGLE_DEG, g)
		assert_true(v.is_finite(), "endlich für Ziel %s" % to)
		var arrival := _arrival(from, to, v, g)
		assert_almost(arrival.x, to.y, 0.05, "Parabel trifft die Zielhöhe bei %s" % to)
		assert_true(arrival.y > 0.0 and arrival.y < 10.0, "plausible Flugzeit %.2f s bei %s" % [arrival.y, to])
		var flat := Vector3(to.x - from.x, 0.0, to.z - from.z).normalized()
		assert_almost(Vector3(v.x, 0.0, v.z).normalized().dot(flat), 1.0, 0.001, "fliegt in Zielrichtung bei %s" % to)


func test_launch_angle_at_least_throw_angle() -> void:
	var from := Vector3(0, 1.6, 0)
	for to: Vector3 in [Vector3(10, 0, 0), Vector3(25, 0, 0), Vector3(10, 4.0, 0)]:
		var v := SoldierGrenadier.launch_velocity(from, to, SoldierGrenadier.THROW_ANGLE_DEG, 9.8)
		var angle := rad_to_deg(atan2(v.y, Vector2(v.x, v.z).length()))
		assert_true(angle >= SoldierGrenadier.THROW_ANGLE_DEG - 0.01, "Abwurfwinkel %.1f° ≥ 40° (Ziel %s)" % [angle, to])


func test_launch_velocity_steeper_for_high_targets() -> void:
	# Liegt das Ziel höher als der 40°-Wurf erreicht, wird steiler geworfen und trotzdem getroffen.
	var from := Vector3(0, 1.6, 0)
	var to := Vector3(3, 6.0, 0)  # 4,4 m höher auf 3 m Entfernung: über 55°
	var v := SoldierGrenadier.launch_velocity(from, to, SoldierGrenadier.THROW_ANGLE_DEG, 9.8)
	assert_true(v.is_finite(), "endlich")
	assert_almost(_arrival(from, to, v, 9.8).x, to.y, 0.05, "trifft auch das hohe Ziel")


func test_launch_velocity_degenerate_inputs() -> void:
	var from := Vector3(1, 1.6, 1)
	for to: Vector3 in [from, from + Vector3(0, -1.6, 0), from + Vector3(0.001, 0, 0), from + Vector3(0, 5, 0)]:
		var v := SoldierGrenadier.launch_velocity(from, to, SoldierGrenadier.THROW_ANGLE_DEG, 9.8)
		assert_true(v.is_finite(), "endlich auch bei Ziel ≈ Abwurfpunkt (%s)" % (to - from))
		assert_true(v.y > 0.0, "fliegt nach oben (%s)" % (to - from))


# ---------------------------------------------------------------- Körperteile

func test_rolled_parts_are_unique_and_known() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var blast := GrenadeBlast.new(null, rng)
	var seen := {}
	var three := 0
	for i in 400:
		var flat := rng.randf_range(0.0, GrenadeBlast.DISMEMBER_DISTANCE)
		var parts := blast._roll_parts(flat)
		assert_between(parts.size(), 1, 3, "ein bis drei Teile")
		assert_ne(parts[0], &"head", "das erste Teil ist immer ein Arm oder Bein")
		var unique := {}
		for part in parts:
			assert_has(GrenadeBlast.BODY_PARTS, part, "bekanntes Körperteil")
			unique[part] = true
			seen[part] = true
		assert_eq(unique.size(), parts.size(), "kein Teil doppelt (%s)" % [parts])
		if parts.size() == 3:
			three += 1
			assert_true(flat < GrenadeBlast.DISMEMBER_DISTANCE * 0.5, "drittes Teil nur ganz nah (%.2f m)" % flat)
	assert_eq(seen.size(), GrenadeBlast.BODY_PARTS.size(), "alle Körperteile kommen vor")
	assert_true(three > 0, "drei Teile kommen vor")


func test_part_weights_match_parts() -> void:
	assert_eq(GrenadeBlast.PART_WEIGHTS.size(), GrenadeBlast.BODY_PARTS.size(), "je Teil ein Gewicht")
	for w in GrenadeBlast.PART_WEIGHTS:
		assert_true(w > 0.0, "Gewicht positiv")


func test_blast_constants_are_consistent() -> void:
	assert_between(GrenadeBlast.KILL_CHANCE, 0.0, 1.0, "Todeschance")
	assert_between(GrenadeBlast.FRAGMENT_CHANCE, 0.0, 1.0, "Splitterchance")
	assert_true(GrenadeBlast.PRONE_FACTOR < GrenadeBlast.CROUCH_FACTOR and GrenadeBlast.CROUCH_FACTOR < 1.0, "liegend < hockend < stehend")
	assert_true(GrenadeBlast.SUPPRESSION_FACTOR > 1.0, "Niederhaltung reicht weiter als Splitter")
	assert_true(GrenadeBlast.DISMEMBER_DISTANCE < Grenades.get_data(&"m24").kill_radius, "Abreißen nur innerhalb des Todesradius")


# ---------------------------------------------------------------- Graphics-Vertrag (Modell)

func test_contract_soldier_model_grenade_hooks() -> void:
	var model := SoldierModel.new()
	for method: StringName in [&"play_throw", &"get_hand_position", &"dismember", &"play_hit"]:
		assert_true(model.has_method(method), "SoldierModel.%s vorhanden (HANDOFF, Abschnitt Handgranaten)" % method)
	assert_true(model.get_method_argument_count(&"play_hit") >= 1, "play_hit(direction) nimmt die Richtung")
	assert_eq(model.get_method_argument_count(&"dismember"), 2, "dismember(part, direction)")
	assert_true(SoldierModel.THROW_RELEASE > 0.0 and SoldierModel.THROW_RELEASE < SoldierGrenadier.THROW_DURATION,
			"Loslassen innerhalb der Wurfdauer")
	model.free()


func test_contract_grenade_scenes_instantiate() -> void:
	for path: String in [Grenades.get_data(&"m24").visual_scene, Grenades.get_data(&"f1").visual_scene,
			"res://scenes/effects/grenade_explosion.tscn"]:
		var packed := load(path) as PackedScene
		assert_not_null(packed, "%s lädt" % path)
		if packed:
			var node := packed.instantiate()
			assert_true(node is Node3D, "%s ist ein Node3D" % path)
			node.free()
