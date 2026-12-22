extends "res://tests/framework/integration_case.gd"
## Abgerissene Gliedmaßen, zerrissene Körper und die größere Blutlache
## (Vorgabe des Nutzers vom 22.12.2026):
## - Explosion höchstens 1 m vom Körper: immer Gliedmaßen ab, doppelte Blutlache.
## - Direkter Treffer einer Panzer- oder Artilleriegranate: Körper zerreißt in Teile.


func after_each() -> void:
	# Teile und Flecken hängen an der laufenden Szene, nicht an der Sandbox.
	for gib in SoldierModel._gibs:
		if is_instance_valid(gib):
			gib.free()
	SoldierModel._gibs.clear()
	for node in get_tree().current_scene.find_children("*", "Decal", true, false):
		node.free()
	await super()


func _blast(point: Vector3, id: StringName = &"f1", seed: int = 1) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	GrenadeBlast.new(sandbox.get_world_3d().direct_space_state, rng).apply(point, Grenades.get_data(id), get_tree())


func _parts(record: Dictionary) -> Array:
	return record["args"].map(func(args: Array) -> StringName: return args[2])


## Größte Blutlache (bleibende Bodenflecken) in der Welt.
func _pool_size() -> float:
	var size := 0.0
	for node in get_tree().current_scene.find_children("*", "Decal", true, false):
		if not PixelFX._decals.has(node):
			size = maxf(size, (node as Decal).size.x)
	return size


func _shell(from: Vector3, to: Vector3, effect: ShellEffect, faction: int = Faction.Id.GERMAN) -> TankShell:
	return TankShell.launch(sandbox, from, to, 0.1, effect, faction)


func _high_explosive() -> ShellBlastEffect:
	return ShellBlastEffect.new(TankGuns.get_gun(&"kwk40").blast)


# ================================================================ Explosion bis 1 m

func test_limbs_tear_off_up_to_one_metre_from_the_body() -> void:
	for seed in 8:
		var center := Vector3(seed * 20.0 - 80.0, 0, 0)
		var s := lone_soldier(Faction.Id.SOVIET, center)
		await wait_frames(2)
		var record := watch(GameEvents.soldier_dismembered)
		_blast(center + Vector3(Soldier.BODY_RADIUS + 0.95, 0.35, 0), &"f1", seed)
		assert_false(s.is_alive(), "1 m neben dem Körper: tot")
		assert_between(record["count"], 1, 3, "immer ein bis drei Teile ab")
		assert_true(_parts(record).any(func(p: StringName) -> bool: return p != &"head"), "mindestens ein Arm oder Bein")


func test_no_limbs_beyond_one_metre() -> void:
	var s := lone_soldier(Faction.Id.SOVIET, Vector3.ZERO)
	await wait_frames(2)
	var record := watch(GameEvents.soldier_dismembered)
	for seed in 10:
		_blast(Vector3(Soldier.BODY_RADIUS + 1.15, 0.35, 0), &"f1", seed)
	assert_false(s.is_alive(), "Vorbedingung: an der Explosion gestorben")
	assert_eq(record["count"], 0, "weiter als 1 m: der Körper bleibt ganz")


func test_explosion_at_chest_height_counts_too() -> void:
	# Eine Panzerfaust explodiert auf Brusthöhe, nicht am Boden.
	var s := lone_soldier(Faction.Id.SOVIET, Vector3.ZERO)
	await wait_frames(2)
	var record := watch(GameEvents.soldier_dismembered)
	_blast(LineOfSight.aim_point_of(s) + Vector3(0, 0, 0.6), &"panzerfaust")
	assert_true(record["count"] >= 1, "auch auf Brusthöhe reißen Gliedmaßen ab")


func test_blood_pool_is_twice_as_big_after_a_close_explosion() -> void:
	var shot := lone_soldier(Faction.Id.SOVIET, Vector3.ZERO)
	kill(shot)
	await wait_seconds(1.5)
	assert_between(_pool_size(), SoldierModel.POOL_SIZE.x, SoldierModel.POOL_SIZE.y, "übliche Blutlache")
	var torn := lone_soldier(Faction.Id.SOVIET, Vector3(20, 0, 0))
	await wait_frames(2)
	_blast(Vector3(20.5, 0.15, 0))
	assert_false(torn.is_alive(), "Vorbedingung: tot")
	await wait_seconds(1.5)
	assert_between(_pool_size(), SoldierModel.POOL_SIZE.x * 2.0, SoldierModel.POOL_SIZE.y * 2.0, "doppelt so große Blutlache")


# ================================================================ Direkter Treffer

func test_direct_hit_tears_the_body_apart() -> void:
	var s := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -20))
	await wait_frames(2)
	var parts := watch(GameEvents.soldier_dismembered)
	var died := watch(GameEvents.soldier_died)
	var explosion := watch(GameEvents.explosion)
	_shell(Vector3(0, 2, 60), Vector3(0, 0, -20), _high_explosive())
	await wait_seconds(0.3)
	assert_false(s.is_alive(), "direkter Treffer tötet")
	assert_eq(_parts(parts), [&"body"], "einmal als ganzer Körper gemeldet")
	assert_eq(died["count"], 1, "ein Tod")
	assert_eq(explosion["count"], 1, "die Granate explodiert einmal")
	assert_eq(SoldierModel._gibs.size(), 8, "Kopf, zwei Arme, zwei Beine, Rumpf, Becken und Waffe")
	assert_false(s._model._hips.visible, "am Ort bleibt kein Körper stehen")
	for gib: RigidBody3D in SoldierModel._gibs:
		assert_true(gib.find_children("*", "MeshInstance3D", true, false).size() >= 1, "jedes Teil ist sichtbar")
		assert_true(gib.global_position.is_finite(), "gültige Lage")
	await wait_seconds(1.5)
	assert_true(_pool_size() >= SoldierModel.POOL_SIZE.x * 2.0, "große Blutlache")


func test_torn_pieces_come_to_rest_on_the_ground() -> void:
	var s := lone_soldier(Faction.Id.SOVIET, Vector3.ZERO)
	await wait_frames(2)
	s.receive_direct_hit(Vector3.FORWARD)
	var gibs := SoldierModel._gibs.duplicate()
	await wait_seconds(SoldierModel.GIB_REST_TIME + 1.0)
	for gib: RigidBody3D in gibs:
		assert_true(gib.freeze, "eingefroren")
		assert_between(gib.global_position.y, -0.3, 1.0, "liegt am Boden")
		assert_eq(gib.find_children("*", "MeshInstance3D", true, false).filter(
				func(m: Node) -> bool: return not m.is_queued_for_deletion()).size(), 1, "ein Zeichenaufruf je Teil")
		gib.free()


func test_shell_explodes_at_the_soldier_in_its_path() -> void:
	# Ziel weit dahinter: Die Sprenggranate explodiert schon am Körper.
	var s := lone_soldier(Faction.Id.SOVIET, Vector3.ZERO)
	await wait_frames(2)
	var explosion := watch(GameEvents.explosion)
	_shell(Vector3(0, 1.2, 60), Vector3(0, 1.2, -60), _high_explosive())
	await wait_seconds(0.3)
	assert_false(s.is_alive(), "Soldat in der Flugbahn getroffen")
	assert_eq(explosion["count"], 1, "eine Explosion")
	if explosion["count"] == 1:
		assert_true((explosion["args"][0][0] as Vector3).distance_to(Vector3(0, 1.2, 0)) < 1.0, "am Körper, nicht am Ziel")


func test_armor_piercing_shell_passes_through_bodies() -> void:
	var first := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 10))
	var second := lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, -10))
	await wait_frames(2)
	var parts := watch(GameEvents.soldier_dismembered)
	var impact := watch(GameEvents.bullet_impact)
	_shell(Vector3(0, 1.2, 60), Vector3(0, 1.2, -60), ShellImpactEffect.new(null))
	await wait_seconds(0.3)
	assert_false(first.is_alive() or second.is_alive(), "beide in der Flugbahn zerrissen")
	assert_eq(_parts(parts), [&"body", &"body"], "je einmal gemeldet")
	assert_eq(impact["count"], 1, "die Granate schlägt danach am Ziel ein")


func test_near_miss_is_no_direct_hit() -> void:
	var s := lone_soldier(Faction.Id.SOVIET, Vector3(0.8, 0, 0))
	await wait_frames(2)
	_shell(Vector3(0, 1.2, 60), Vector3(0, 1.2, -60), ShellImpactEffect.new(null))
	await wait_seconds(0.3)
	assert_true(s.is_alive(), "0,8 m daneben: kein direkter Treffer")


func test_prone_soldier_is_missed_by_a_shell_overhead() -> void:
	var s := lone_soldier(Faction.Id.SOVIET, Vector3.ZERO)
	await set_stance(s, Stance.Id.PRONE)
	_shell(Vector3(0, 1.2, 60), Vector3(0, 1.2, -60), ShellImpactEffect.new(null))
	await wait_seconds(0.3)
	assert_true(s.is_alive(), "die Granate fliegt über den Liegenden hinweg")


func test_own_soldiers_in_the_path_are_spared() -> void:
	var friend := lone_soldier(Faction.Id.GERMAN, Vector3.ZERO)
	await wait_frames(2)
	_shell(Vector3(0, 1.2, 60), Vector3(0, 1.2, -60), ShellImpactEffect.new(null))
	await wait_seconds(0.3)
	assert_true(friend.is_alive(), "eigene Soldaten trifft die Granate im Flug nicht (wie bei Kugeln)")


func test_shell_without_faction_hits_everyone() -> void:
	# So trifft später ein Artilleriegeschoss, das von oben kommt.
	var s := lone_soldier(Faction.Id.GERMAN, Vector3.ZERO)
	await wait_frames(2)
	var parts := watch(GameEvents.soldier_dismembered)
	_shell(Vector3(5, 80, 0), Vector3.ZERO, _high_explosive(), TankShell.NO_FACTION)
	await wait_seconds(0.3)
	assert_eq(_parts(parts), [&"body"], "von oben direkt getroffen: zerrissen")
	assert_false(s.is_alive(), "tot")
