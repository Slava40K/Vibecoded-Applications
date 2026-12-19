extends "res://tests/framework/integration_case.gd"
## Integrationstests: Soldaten und zerstörbare Objekte (Zäune umlaufen, Bäume nicht).


func test_soldier_tramples_fence_on_path() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 10))
	var fence := sandbox.add_destructible(&"fences", Vector3(0, 0, 5), Vector3(4, 1.2, 0.15))
	var fallen := watch(GameEvents.tree_or_fence_fallen)
	await wait_frames(2)
	s.move_to(Vector3(0, 0, 0), Vector3.FORWARD)
	await wait_seconds(8.0)
	assert_true(fence.is_destroyed, "Zaun beim Durchlaufen umgeworfen")
	assert_eq(fallen["count"], 1, "einmal gemeldet")
	assert_true(s.global_position.distance_to(Vector3(0, 0, 0)) < 1.0, "Soldat kommt am Ziel an (%s)" % s.global_position)


func test_soldier_does_not_trample_tree() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 10))
	var tree := sandbox.add_destructible(&"trees", Vector3(0, 0, 5), Vector3(1.0, 6, 1.0))
	await wait_frames(2)
	s.move_to(Vector3(0, 0, 0), Vector3.FORWARD)
	await wait_seconds(8.0)
	assert_false(tree.is_destroyed, "Baum bleibt stehen")


func test_fallen_obstacle_no_longer_stops_bullets() -> void:
	var fence := sandbox.add_destructible(&"fences", Vector3(0, 0, 0), Vector3(4, 2, 0.2))
	await wait_frames(2)
	var los := LineOfSight.new(sandbox.get_world_3d().direct_space_state)
	assert_true(los.trace(Vector3(0, 1, 5), Vector3(0, 1, -5)).is_hit, "steht: trifft")
	fence.knock_down(Vector3.FORWARD)
	await wait_frames(3)
	assert_false(los.trace(Vector3(0, 1, 5), Vector3(0, 1, -5)).is_hit, "gefallen: keine Kollision mehr")


func test_dead_soldier_does_not_trample() -> void:
	var s := lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 5.3))
	var fence := sandbox.add_destructible(&"fences", Vector3(0, 0, 5), Vector3(4, 1.2, 0.15))
	await wait_frames(2)
	kill(s)
	await wait_seconds(2.0)
	assert_false(fence.is_destroyed, "Gefallener neben dem Zaun wirft ihn nicht um")
