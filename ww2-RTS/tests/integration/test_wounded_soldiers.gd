extends "res://tests/framework/integration_case.gd"
## Integrationstests für schwer Verwundete: liegen bleiben, sich winden,
## verbluten, versorgt werden (Anschluss für die späteren Sanitätstrupps).


## Verbluten dauert in Spielzeit länger als die übliche Grenze.
func get_timeout_seconds() -> float:
	return SoldierHealth.BLEED_OUT_TIME + 30.0


func test_downed_side_effects() -> void:
	var squad := sandbox.spawn_squad("T", Faction.Id.GERMAN, Vector3(0, 0, 50), Vector3.FORWARD, 8, true)
	var s: Soldier = squad.alive_soldiers()[3]
	var cover := sandbox.add_cover(s.global_position, Vector3.FORWARD)
	put_in_cover(s, cover)
	s.set_selected(true)
	var hit := watch(GameEvents.soldier_hit)
	var downed := watch(GameEvents.soldier_downed)
	var died := watch(GameEvents.soldier_died)
	var roster := watch(squad.roster_changed)
	bring_down(s)
	assert_true(s.is_downed(), "schwer verwundet")
	assert_false(s.is_alive() or s.is_dead() or s.is_wounded(), "nicht einsatzfähig, aber nicht tot")
	assert_true(s.get_state() is SoldierDownedState, "Zustand")
	assert_eq(s.get_bleed_time_left(), SoldierHealth.BLEED_OUT_TIME, "volle Zeit")
	assert_eq(s.collision_layer, 0, "nicht mehr anklickbar")
	assert_false(s.is_in_group(&"soldiers"), "aus Gruppe soldiers")
	assert_true(s.is_in_group(Soldier.DOWNED_GROUP), "für Sanitäter auffindbar")
	assert_false(s._ring.visible, "Auswahlring aus")
	assert_true(cover.is_free(), "Deckung freigegeben")
	assert_eq([hit["count"], downed["count"], died["count"]], [1, 1, 0], "Ereignisse Treffer, schwer verwundet, gefallen")
	assert_true(roster["count"] >= 1, "Truppleiste aktualisiert")
	assert_eq(squad.get_alive_strength(), 7, "zählt nicht zur Iststärke")
	assert_not_has(squad.alive_soldiers(), s, "nimmt keine Befehle an")


func test_downed_lies_still_and_writhes() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3.ZERO)
	await wait_frames(5)
	bring_down(s)
	await wait_seconds(2.5)
	var model := s.get_model()
	var pos := s.global_position
	var yaw := s.rotation.y
	var low := INF
	var high := -INF
	for i in 60:
		await wait_frames(5)
		low = minf(low, model._wounded_pose.roll)
		high = maxf(high, model._wounded_pose.roll)
		if model._head.global_position.y > 0.8 or model._torso.global_position.y < -0.05:
			fail("liegt nicht am Boden: Kopf %.2f m, Rumpf %.2f m" % [model._head.global_position.y, model._torso.global_position.y])
			return
	assert_true(high - low > 0.3, "windet sich (%.2f rad)" % (high - low))
	assert_true(s.global_position.distance_to(pos) < 0.05, "bleibt an Ort und Stelle")
	assert_almost(s.rotation.y, yaw, 0.01, "dreht sich nicht mit")
	assert_between(model._weapon_holder.global_position.y, 0.0, 0.15, "Waffe liegt am Boden")
	assert_between(model._weapon_holder.global_position.distance_to(pos), 0.4, 1.2, "neben ihm")


func test_every_fall_ends_on_the_back() -> void:
	# Von vorn, von hinten und im Liegen getroffen: immer liegt er danach mit der Brust nach oben.
	var cases := {"von vorn": [Vector3.BACK, Stance.Id.STAND], "von hinten": [Vector3.FORWARD, Stance.Id.STAND],
		"im Liegen": [Vector3.BACK, Stance.Id.PRONE]}
	for name: String in cases:
		var s := lone_soldier(Faction.Id.SOVIET, Vector3.ZERO)
		await set_stance(s, cases[name][1])
		await wait_seconds(1.5)
		bring_down(s, cases[name][0])
		await wait_seconds(2.5)
		var chest := -s.get_model()._body.global_basis.z
		assert_true(chest.y > cos(WoundedPose.MAX_ROLL) - 0.05, "%s: Brust oben (%.2f)" % [name, chest.y])
		s.get_squad().free()


func test_bleeds_out_after_the_set_time() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3.ZERO)
	await wait_frames(5)
	bring_down(s)
	var died := watch(GameEvents.soldier_died)
	await wait_seconds(SoldierHealth.BLEED_OUT_TIME - 1.0)
	assert_true(s.is_downed(), "kurz vorher noch am Leben")
	await wait_seconds(1.5)
	assert_true(s.is_dead(), "verblutet")
	assert_true(s.get_state() is SoldierDeadState, "Zustand Gefallen")
	assert_false(s.is_in_group(Soldier.DOWNED_GROUP), "kein Patient mehr")
	assert_eq(died["count"], 1, "ein Tod gemeldet")
	# Danach wie jeder Gefallene: ein Mesh, kein Physikschritt, Körper und Waffe am Boden
	await wait_seconds(SoldierModel.CORPSE_BAKE_DELAY + 0.5)
	var corpse := s.get_model().get_node_or_null(^"Corpse") as MeshInstance3D
	assert_not_null(corpse, "zusammengefasst")
	if corpse:
		var box := corpse.global_transform * corpse.mesh.get_aabb()
		assert_true(box.end.y < 0.8 and box.position.y > -0.4, "liegt flach (%.2f bis %.2f m)" % [box.position.y, box.end.y])
	assert_false(s.is_physics_processing(), "Physikschritt beendet")


func test_enemies_ignore_downed_soldiers() -> void:
	var shooter := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 20), Vector3.FORWARD, 2, false)
	var victim := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -20), Vector3.BACK)
	bring_down(victim)
	reveal_to(shooter, victim)
	var shots := watch(GameEvents.shot_fired)
	await wait_seconds(4.0)
	assert_null(shooter.get_combat().get_target(), "kein Ziel")
	assert_eq(shots["count"], 0, "niemand schießt auf Verwundete")


func test_downed_ignores_orders() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3.ZERO)
	bring_down(s)
	s.move_to(Vector3(0, 0, -30), Vector3.FORWARD)
	s.halt()
	assert_false(s.order_grenade(Vector3(0, 0, -20)), "wirft keine Granate")
	await wait_seconds(1.0)
	assert_true(s.get_state() is SoldierDownedState, "bleibt liegen")
	assert_true(s.global_position.length() < 0.2, "bewegt sich nicht")


func test_further_hits_kill_downed_soldiers() -> void:
	var by_bullet := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 0))
	var by_grenade := lone_soldier(Faction.Id.GERMAN, Vector3(30, 0, 0))
	var by_shell := lone_soldier(Faction.Id.GERMAN, Vector3(60, 0, 0))
	for s: Soldier in [by_bullet, by_grenade, by_shell]:
		bring_down(s)
	await wait_seconds(1.0)
	var died := watch(GameEvents.soldier_died)
	by_bullet.receive_hit(Vector3.FORWARD)
	GrenadeBlast.new(sandbox.get_world_3d().direct_space_state).apply(Vector3(30.5, 0.1, 0), Grenades.get_data(&"m24"), get_tree())
	TankShell.launch(sandbox, Vector3(60, 0.3, 40), Vector3(60, 0.3, -40), 0.2, null)
	await wait_seconds(0.5)
	assert_true(by_bullet.is_dead(), "Kugel")
	assert_true(by_grenade.is_dead(), "Handgranate daneben")
	assert_true(by_shell.is_dead(), "Granate in der Flugbahn")
	assert_eq(died["count"], 3, "je ein Tod")


func test_treatment_brings_soldier_back() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3.ZERO)
	assert_false(s.treat(), "Gesunde: nichts zu tun")
	bring_down(s)
	await wait_seconds(3.0)
	var treated := watch(s.treated)
	assert_true(s.treat(), "versorgt")
	assert_eq(treated["count"], 1, "gemeldet")
	assert_true(s.is_alive() and s.is_wounded(), "leicht verwundet, einsatzfähig")
	assert_true(s.is_in_group(&"soldiers") and not s.is_in_group(Soldier.DOWNED_GROUP), "Gruppen")
	assert_eq(s.collision_layer, PhysicsLayers.UNITS, "wieder anklickbar und treffbar")
	await wait_seconds(2.0)
	var model := s.get_model()
	assert_true(model._head.global_position.y > 1.2, "steht wieder (Kopf %.2f m)" % model._head.global_position.y)
	assert_true(model._weapon_holder.position.length() < 0.8 and not model._weapon_holder.top_level, "Waffe in den Händen")
	s.move_to(Vector3(0, 0, -10), Vector3.FORWARD)
	await wait_seconds(2.0)
	assert_true(s.global_position.z < -1.5, "läuft wieder")
	await wait_seconds(SoldierHealth.BLEED_OUT_TIME)
	assert_true(s.is_alive(), "verblutet nicht mehr")
	kill(s)
	assert_false(s.treat(), "Gefallene: nichts zu tun")


func test_squad_of_downed_leaves_and_returns() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3.ZERO)
	var squad := s.get_squad()
	assert_has(SquadRegistry.get_all(), squad, "angemeldet")
	bring_down(s)
	assert_not_has(SquadRegistry.get_all(), squad, "niemand einsatzfähig: abgemeldet")
	s.treat()
	assert_has(SquadRegistry.get_all(), squad, "nach der Versorgung wieder da")
	assert_eq(squad.get_alive_strength(), 1, "ein Mann")
