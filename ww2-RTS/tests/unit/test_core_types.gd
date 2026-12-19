extends "res://tests/framework/test_case.gd"
## Unit-Tests für Grundtypen: Faction, Stance, SoldierRole, PhysicsLayers, RayHit.


func test_faction_opponent_is_symmetric() -> void:
	assert_eq(Faction.opponent_of(Faction.Id.GERMAN), Faction.Id.SOVIET, "Gegner der Deutschen")
	assert_eq(Faction.opponent_of(Faction.Id.SOVIET), Faction.Id.GERMAN, "Gegner der Sowjets")
	for f in Faction.Id.values():
		assert_eq(Faction.opponent_of(Faction.opponent_of(f)), f, "doppelter Gegner = selbst")


func test_faction_display_names_distinct() -> void:
	assert_eq(Faction.display_name(Faction.Id.GERMAN), "Deutsch", "Name deutsch")
	assert_eq(Faction.display_name(Faction.Id.SOVIET), "Sowjetisch", "Name sowjetisch")


func test_stance_ids_match_contract() -> void:
	# Vertrag mit SoldierModel: 0 stehen, 1 hocken, 2 liegen.
	assert_eq(Stance.Id.STAND, 0, "STAND")
	assert_eq(Stance.Id.CROUCH, 1, "CROUCH")
	assert_eq(Stance.Id.PRONE, 2, "PRONE")
	assert_eq(Stance.AUTOMATIC, -1, "AUTOMATIC")
	assert_false(Stance.Id.values().has(Stance.AUTOMATIC), "AUTOMATIC ist keine echte Haltung")


func test_stance_speed_decreases_when_lower() -> void:
	assert_eq(Stance.speed_of(Stance.Id.STAND), 3.0, "Gehen")
	assert_eq(Stance.speed_of(Stance.Id.CROUCH), 1.6, "Hocken")
	assert_eq(Stance.speed_of(Stance.Id.PRONE), 0.6, "Kriechen")
	assert_true(Stance.speed_of(Stance.Id.STAND) > Stance.speed_of(Stance.Id.CROUCH), "stehen > hocken")
	assert_true(Stance.speed_of(Stance.Id.CROUCH) > Stance.speed_of(Stance.Id.PRONE), "hocken > liegen")


func test_slowest_movement_stays_above_stuck_threshold() -> void:
	# Ein verwundeter, kriechender Soldat darf nicht als „festgefahren“ gelten.
	var slowest := Stance.speed_of(Stance.Id.PRONE) * Soldier.WOUNDED_SPEED_FACTOR
	assert_true(slowest > SoldierMotor.STUCK_SPEED, "langsamstes Tempo %.2f > Festgefahren-Schwelle %.2f" % [slowest, SoldierMotor.STUCK_SPEED])


func test_role_ids_match_contract() -> void:
	assert_eq(SoldierRole.Id.RIFLEMAN, 0, "Schütze")
	assert_eq(SoldierRole.Id.LEADER, 1, "Truppführer")
	assert_eq(SoldierRole.Id.MACHINE_GUNNER, 2, "MG-Schütze")


func test_physics_layers_match_contract() -> void:
	assert_eq(PhysicsLayers.WORLD, 1, "Ebene 1 Welt")
	assert_eq(PhysicsLayers.UNITS, 2, "Ebene 2 Soldaten")
	assert_eq(PhysicsLayers.DESTRUCTIBLE, 4, "Ebene 3 (Wert 4) zerstörbar")
	assert_eq(PhysicsLayers.GROUND_PICK & PhysicsLayers.UNITS, 0, "Bodenklick trifft keine Soldaten")
	assert_eq(PhysicsLayers.SOLDIER_COLLISION & PhysicsLayers.UNITS, 0, "Soldaten kollidieren nicht miteinander")
	assert_eq(LineOfSight.BLOCKING_MASK & PhysicsLayers.UNITS, 0, "Soldaten blockieren keine Sicht")


func test_ray_hit_empty_is_no_hit() -> void:
	var hit := RayHit.new()
	assert_false(hit.is_hit, "leer")
	assert_null(hit.collider, "kein Collider")
	assert_eq(hit.direction, Vector3.ZERO, "Richtung")


func test_ray_hit_from_result() -> void:
	var obj := Node.new()
	var hit := RayHit.new({"position": Vector3(1, 2, 3), "collider": obj}, Vector3.FORWARD)
	assert_true(hit.is_hit, "Treffer")
	assert_eq(hit.position, Vector3(1, 2, 3), "Position")
	assert_eq(hit.direction, Vector3.FORWARD, "Richtung")
	assert_eq(hit.collider, obj, "Collider")
	obj.free()


func test_input_actions_registered() -> void:
	for action: String in InputSetup.KEY_ACTIONS:
		assert_true(InputMap.has_action(action), "Aktion %s angemeldet" % action)
	assert_eq(InputSetup.squad_hotkey_action(0), "select_squad_1", "Hotkey-Name")
	assert_true(InputMap.has_action(InputSetup.squad_hotkey_action(InputSetup.SQUAD_HOTKEY_COUNT - 1)), "letzter Hotkey existiert")


func test_input_keys_not_double_assigned() -> void:
	# Jede Taste darf nur einer Aktion gehören (F9/F10 gehören Audio).
	var seen := {}
	for action: String in InputSetup.KEY_ACTIONS:
		for key: int in InputSetup.KEY_ACTIONS[action]:
			assert_false(seen.has(key), "Taste %s doppelt (%s und %s)" % [OS.get_keycode_string(key), seen.get(key, ""), action])
			seen[key] = action
	assert_false(seen.has(KEY_F9) or seen.has(KEY_F10), "F9/F10 bleiben für Audio frei")


func test_input_setup_is_idempotent() -> void:
	# Ein zweites Anmelden (z. B. Szenenwechsel/erneutes _enter_tree) darf Tasten nicht doppelt binden.
	var before := InputMap.action_get_events("hold_fire").size()
	InputSetup._enter_tree()
	var after := InputMap.action_get_events("hold_fire").size()
	assert_eq(after, before, "Anzahl Tastenbelegungen für hold_fire nach erneutem _enter_tree")
