extends "res://tests/framework/test_case.gd"
## Panzermodelle in der Szene: [TankVisual] baut sich aus den geteilten
## Bauteilen zusammen, Turm und Rohr lassen sich richten, die Ketten laufen,
## das Rohr läuft beim Schuss zurück; die Vorschauszene lädt ohne Fehler.
## Spezifikation: PANZER_MODELLE.md.

const SCENES: Dictionary = {
	TankBlueprint.Kind.T34: "res://scenes/vehicles/tank_t34.tscn",
	TankBlueprint.Kind.PANZER_3: "res://scenes/vehicles/tank_panzer3.tscn",
	TankBlueprint.Kind.PANZER_4: "res://scenes/vehicles/tank_panzer4.tscn",
}
const PREVIEW: String = "res://scenes/vehicles/tank_preview.tscn"

var _nodes: Array[Node] = []


func after_each() -> void:
	for node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()
	await get_tree().physics_frame


## Hängt einen Panzer des Typs [param kind] an der Stelle [param at] in die Testszene.
func _tank(kind: TankBlueprint.Kind, at: Vector3 = Vector3.ZERO, variant: int = 0, wrecked: bool = false) -> TankVisual:
	var tank := (load(SCENES[kind]) as PackedScene).instantiate() as TankVisual
	tank.position = at
	tank.variant = variant
	tank.wrecked = wrecked
	add_child(tank)
	_nodes.append(tank)
	return tank


func test_scenes_build_the_documented_node_tree() -> void:
	for kind: TankBlueprint.Kind in SCENES:
		var packed := load(SCENES[kind]) as PackedScene
		assert_not_null(packed, "%s lädt" % SCENES[kind])
		var tank := _tank(kind, Vector3(float(kind) * 12.0, 0.0, 0.0))
		assert_not_null(tank, "Wurzel ist ein TankVisual")
		assert_eq(tank.kind, kind, "die Szene trägt ihren Typ")
		for path: NodePath in [^"Hull", ^"TrackLeft", ^"TrackRight", ^"Turret/TurretMesh", ^"Turret/Gun/Mantlet", ^"Turret/Gun/Barrel"]:
			var part := tank.get_node_or_null(path) as MeshInstance3D
			assert_not_null(part, "%s: Knoten %s" % [tank.name, path])
			if part:
				assert_not_null(part.mesh, "%s: %s hat ein Mesh" % [tank.name, path])
		assert_true(tank.get_node_or_null(^"Turret/Gun/Muzzle") is Marker3D, "%s: Mündungsmarke" % tank.name)
		assert_true(tank.get_node_or_null(^"Turret/Gun/CoaxMuzzle") is Marker3D, "%s: Marke des achsparallelen MG" % tank.name)
		assert_true(tank.get_node_or_null(^"BowMg") is Marker3D, "%s: Marke des Bug-MG" % tank.name)
		var bp := tank.get_blueprint()
		assert_eq((tank.get_node(^"Turret") as Node3D).position, bp.turret_pivot, "%s: Turm sitzt auf dem Drehkranz" % tank.name)
		assert_eq((tank.get_node(^"Turret/Gun") as Node3D).position, bp.gun_pivot, "%s: Kanone sitzt im Schildzapfen" % tank.name)
		assert_almost((tank.get_node(^"TrackLeft") as Node3D).position.x, -bp.track_center, 0.0001, "%s: linke Kette links" % tank.name)
		assert_almost((tank.get_node(^"TrackRight") as Node3D).position.x, bp.track_center, 0.0001, "%s: rechte Kette rechts" % tank.name)
		assert_true(tank.get_triangle_count() >= 4000, "%s: %d Dreiecke" % [tank.name, tank.get_triangle_count()])
		assert_eq(tank.find_children("*", "CollisionObject3D", true, false).size(), 0, "%s: reine Optik ohne Kollision" % tank.name)


func test_tanks_of_one_kind_share_their_meshes() -> void:
	var a := _tank(TankBlueprint.Kind.PANZER_3, Vector3(0, 0, 0), 1)
	var b := _tank(TankBlueprint.Kind.PANZER_3, Vector3(20, 0, 5), 1)
	var other := _tank(TankBlueprint.Kind.PANZER_3, Vector3(40, 0, 5), 2)
	assert_eq((a.get_node(^"Hull") as MeshInstance3D).mesh, (b.get_node(^"Hull") as MeshInstance3D).mesh, "gleiche Ausführung, dasselbe Mesh")
	assert_ne((a.get_node(^"Hull") as MeshInstance3D).mesh, (other.get_node(^"Hull") as MeshInstance3D).mesh, "andere Ausführung, anderes Mesh")
	assert_eq(a.get_variant(), 1, "feste Ausführung wird übernommen")


func test_variant_follows_the_position_when_not_fixed() -> void:
	var at := Vector3(63.0, 0.0, -41.0)
	var first := _tank(TankBlueprint.Kind.T34, at, -1)
	var twin := _tank(TankBlueprint.Kind.T34, at, -1)
	assert_eq(first.get_variant(), TankMeshLibrary.choose_variant(at), "Ausführung aus der Position")
	assert_eq(twin.get_variant(), first.get_variant(), "gleiche Stelle, gleiche Ausführung")


func test_turret_turns_left_for_positive_angles() -> void:
	for kind: TankBlueprint.Kind in SCENES:
		var tank := _tank(kind, Vector3(5.0, 0.0, -3.0))
		var bp := tank.get_blueprint()
		var ahead := tank.to_local(tank.get_muzzle_position())
		assert_true(ahead.z < -2.0, "%s: Mündung vorn (−Z)" % tank.name)
		assert_almost(ahead.x, 0.0, 0.01, "%s: Rohr mittig" % tank.name)
		assert_almost(ahead.z, bp.turret_pivot.z + bp.gun_pivot.z - bp.muzzle_distance, 0.01, "%s: Mündung laut Bauplan" % tank.name)
		tank.set_turret_yaw(PI * 0.5)
		var left := tank.to_local(tank.get_muzzle_position())
		assert_true(left.x < -1.5, "%s: +90° dreht das Rohr nach links (−X)" % tank.name)
		assert_almost(tank.get_turret_yaw(), PI * 0.5, 0.001, "%s: Winkel wird gemerkt" % tank.name)
		assert_almost(tank.get_muzzle_direction().dot(-tank.global_basis.x), 1.0, 0.01, "%s: Schussrichtung nach links" % tank.name)
		assert_almost((tank.get_node(^"Hull") as Node3D).rotation.y, 0.0, 0.0001, "%s: die Wanne dreht nicht mit" % tank.name)
		tank.set_turret_yaw(-PI * 0.5)
		assert_true(tank.to_local(tank.get_muzzle_position()).x > 1.5, "%s: −90° dreht nach rechts" % tank.name)


func test_gun_elevation_is_clamped_to_the_blueprint() -> void:
	for kind: TankBlueprint.Kind in SCENES:
		var tank := _tank(kind)
		var bp := tank.get_blueprint()
		var level := tank.get_muzzle_position().y
		tank.set_gun_elevation(deg_to_rad(80.0))
		assert_almost(rad_to_deg(tank.get_gun_elevation()), bp.elevation_max, 0.01, "%s: Anschlag oben" % tank.name)
		assert_true(tank.get_muzzle_position().y > level + 0.5, "%s: Mündung hebt sich" % tank.name)
		assert_true(tank.get_muzzle_direction().y > 0.25, "%s: Schussrichtung zeigt nach oben" % tank.name)
		tank.set_gun_elevation(deg_to_rad(-80.0))
		assert_almost(rad_to_deg(tank.get_gun_elevation()), bp.elevation_min, 0.01, "%s: Anschlag unten" % tank.name)
		assert_true(tank.get_muzzle_position().y < level, "%s: Mündung senkt sich" % tank.name)


func test_aim_at_points_the_gun_at_the_target() -> void:
	for kind: TankBlueprint.Kind in SCENES:
		var tank := _tank(kind, Vector3(10.0, 0.0, 4.0))
		tank.rotation.y = deg_to_rad(40.0)
		var target := Vector3(-60.0, 9.0, -35.0)
		assert_true(tank.aim_at(target), "%s: Ziel liegt im Richtbereich" % tank.name)
		var gun := tank.get_node(^"Turret/Gun") as Node3D
		var wanted := (target - gun.global_position).normalized()
		assert_true(tank.get_muzzle_direction().dot(wanted) > 0.999, "%s: das Rohr zeigt auf das Ziel" % tank.name)
		assert_false(tank.aim_at(tank.global_position + Vector3(3.0, 40.0, 0.0)), "%s: senkrecht nach oben geht nicht" % tank.name)
		assert_almost(rad_to_deg(tank.get_gun_elevation()), tank.get_blueprint().elevation_max, 0.01, "%s: Rohr bleibt am Anschlag" % tank.name)


func test_tracks_run_with_the_distance_travelled() -> void:
	for kind: TankBlueprint.Kind in SCENES:
		var tank := _tank(kind)
		var left := tank.get_node(^"TrackLeft") as MeshInstance3D
		var right := tank.get_node(^"TrackRight") as MeshInstance3D
		var parts := TankMeshLibrary.get_parts(kind, tank.get_variant())
		assert_eq(left.mesh, parts.track_phases[0], "%s: Stand = Phase 0" % tank.name)
		assert_eq(right.mesh, left.mesh, "%s: beide Ketten teilen sich das Mesh" % tank.name)
		var pitch := parts.track_pitch
		var seen: Dictionary = {}
		for step in TankMeshBuilder.TRACK_PHASES:
			tank.set_track_travel((float(step) + 0.5) * pitch / float(TankMeshBuilder.TRACK_PHASES), 0.0)
			seen[left.mesh] = true
			assert_eq(left.mesh, parts.track_phases[step], "%s: Phase %d" % [tank.name, step])
			assert_eq(right.mesh, parts.track_phases[0], "%s: die rechte Kette steht" % tank.name)
		assert_eq(seen.size(), TankMeshBuilder.TRACK_PHASES, "%s: alle Phasen kommen vor" % tank.name)
		tank.set_track_travel(pitch * 7.0 + 0.001, -0.001)
		assert_eq(left.mesh, parts.track_phases[0], "%s: nach ganzen Gliedern wieder Phase 0" % tank.name)
		assert_eq(right.mesh, parts.track_phases[TankMeshBuilder.TRACK_PHASES - 1], "%s: rückwärts läuft die Phase rückwärts" % tank.name)


func test_firing_recoils_the_barrel_and_returns() -> void:
	var tank := _tank(TankBlueprint.Kind.PANZER_4)
	var barrel := tank.get_node(^"Turret/Gun/Barrel") as Node3D
	var mantlet := tank.get_node(^"Turret/Gun/Mantlet") as Node3D
	var muzzle := tank.get_muzzle_position()
	tank.play_fire()
	await wait_seconds(TankVisual.RECOIL_BACK_TIME + 0.03)
	assert_true(barrel.position.z > tank.get_blueprint().recoil * 0.5, "das Rohr läuft zurück (%.2f m)" % barrel.position.z)
	assert_almost(mantlet.position.z, 0.0, 0.0001, "die Blende bleibt stehen")
	assert_almost(tank.get_muzzle_position().distance_to(muzzle), 0.0, 0.0001, "die Mündungsmarke bleibt, wo geschossen wurde")
	await wait_seconds(TankVisual.RECOIL_RETURN_TIME + 0.2)
	assert_almost(barrel.position.z, 0.0, 0.001, "und wieder vor")


func test_wreck_is_frozen_scenery() -> void:
	for kind: TankBlueprint.Kind in SCENES:
		var wreck := _tank(kind, Vector3(float(kind) * 15.0, 0.0, 30.0), 0, true)
		var parts := TankMeshLibrary.get_parts(kind, 0, true)
		var turret := wreck.get_node(^"Turret") as Node3D
		var barrel := wreck.get_node(^"Turret/Gun/Barrel") as Node3D
		assert_eq((wreck.get_node(^"TrackLeft") as MeshInstance3D).mesh, parts.track_broken, "%s: linke Kette abgeworfen" % wreck.name)
		assert_eq((wreck.get_node(^"TrackRight") as MeshInstance3D).mesh, parts.track_phases[0], "%s: rechte Kette liegt auf" % wreck.name)
		assert_almost(turret.rotation.y, parts.rest_turret_yaw, 0.0001, "%s: Turm verdreht" % wreck.name)
		assert_true(absf(turret.rotation.z) > 0.01, "%s: Turm verrutscht" % wreck.name)
		wreck.set_turret_yaw(0.3)
		wreck.set_gun_elevation(0.2)
		assert_almost(turret.rotation.y, parts.rest_turret_yaw, 0.0001, "%s: ein Wrack richtet nicht mehr" % wreck.name)
		wreck.play_fire()
		await wait_frames(3)
		assert_almost(barrel.position.z, 0.0, 0.0001, "%s: und feuert nicht" % wreck.name)
		assert_ne((wreck.get_node(^"Hull") as MeshInstance3D).mesh, TankMeshLibrary.get_parts(kind, 0).hull, "%s: eigenes Wrack-Mesh" % wreck.name)


func test_build_switches_kind_and_emits_rebuilt() -> void:
	var tank := _tank(TankBlueprint.Kind.T34)
	var rebuilt := watch(tank.rebuilt)
	var before := (tank.get_node(^"Hull") as MeshInstance3D).mesh
	tank.build(TankBlueprint.Kind.PANZER_4, 2)
	assert_true(int(rebuilt["count"]) >= 1, "Signal rebuilt nach dem Umbau")
	assert_eq(tank.kind, TankBlueprint.Kind.PANZER_4, "neuer Typ")
	assert_eq(tank.get_variant(), 2, "neue Ausführung")
	assert_ne((tank.get_node(^"Hull") as MeshInstance3D).mesh, before, "neues Modell")
	assert_eq((tank.get_node(^"Turret") as Node3D).position, tank.get_blueprint().turret_pivot, "Drehkranz des neuen Typs")
	assert_eq(tank.find_children("Hull", "MeshInstance3D", true, false).size(), 1, "die Knoten werden wiederverwendet, nicht verdoppelt")


func test_preview_scene_runs_without_errors() -> void:
	var packed := load(PREVIEW) as PackedScene
	assert_not_null(packed, "Vorschauszene lädt")
	var preview := packed.instantiate() as TankPreview
	assert_not_null(preview, "Wurzel ist die TankPreview")
	add_child(preview)
	_nodes.append(preview)
	await wait_frames(5)
	var tanks := preview.find_children("*", "TankVisual", false, false)
	assert_eq(tanks.size(), 5, "drei Panzer und zwei Wracks")
	var kinds: Dictionary = {}
	var wrecks := 0
	for node in tanks:
		var tank := node as TankVisual
		kinds[tank.kind] = true
		wrecks += 1 if tank.wrecked else 0
		assert_not_null((tank.get_node(^"Hull") as MeshInstance3D).mesh, "%s ist gebaut" % tank.name)
	assert_eq(kinds.size(), 3, "alle drei Typen sind zu sehen")
	assert_eq(wrecks, 2, "zwei Wracks")
	var terrain := preview.get_node_or_null(^"Ground") as Terrain
	assert_not_null(terrain, "Gelände der Vorschau")
	for node in tanks:
		var tank := node as TankVisual
		assert_almost(tank.global_position.y, terrain.height_at(tank.global_position.x, tank.global_position.z), 0.01,
				"%s steht auf dem Boden" % tank.name)
	var driver := preview.get_node(^"T34") as TankVisual
	var start := driver.global_position
	var turret := driver.get_turret_yaw()
	await wait_seconds(1.0)
	assert_true(driver.global_position.distance_to(start) > 0.3, "der T-34 fährt")
	assert_ne(driver.get_turret_yaw(), turret, "und schwenkt den Turm")


func test_machine_gun_markers_sit_on_the_model() -> void:
	for kind: TankBlueprint.Kind in SCENES:
		var tank := _tank(kind, Vector3(float(kind) * 12.0, 0.0, 0.0))
		var bp := tank.get_blueprint()
		var bounds := bp.hull_bounds()
		var bow := tank.to_local(tank.get_bow_mg_position())
		assert_true(bow.z < 0.0, "%s: Bug-MG sitzt vorn" % tank.name)
		assert_true(absf(bow.x) < bp.hull_width * 0.5, "%s: Bug-MG innerhalb der Wannenbreite" % tank.name)
		assert_between(bow.y, bp.ground_clearance, bp.turret_pivot.y, "%s: Bug-MG in der Wannenfront" % tank.name)
		assert_true(bow.z > bounds.position.z - 0.6, "%s: Bug-MG ragt höchstens kurz über den Bug" % tank.name)
		var coax := tank.to_local(tank.get_coax_muzzle_position())
		var muzzle := tank.to_local(tank.get_muzzle_position())
		assert_true(coax.distance_to(muzzle) < bp.muzzle_distance + 1.0, "%s: achsparalleles MG sitzt an der Kanone" % tank.name)
		assert_true(absf(coax.x - muzzle.x) > 0.05, "%s: achsparalleles MG liegt neben dem Rohr" % tank.name)
		# Beide Marken drehen mit dem Turm, das Bug-MG nicht.
		tank.set_turret_yaw(deg_to_rad(90.0))
		assert_true(tank.to_local(tank.get_coax_muzzle_position()).distance_to(coax) > 0.3, "%s: achsparalleles MG schwenkt mit dem Turm" % tank.name)
		assert_almost(tank.to_local(tank.get_bow_mg_position()).distance_to(bow), 0.0, 0.0001, "%s: Bug-MG bleibt an der Wanne" % tank.name)
