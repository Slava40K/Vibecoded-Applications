extends "res://tests/framework/integration_case.gd"
## Integrationstests für ShotResolver mit festen Trefferchancen (Attrappen) und festem Seed.

class FixedChance extends HitChanceModel:
	var value: float
	func _init(v: float) -> void:
		value = v
	func chance(_s: Soldier, _t: Soldier) -> float:
		return value

var shooter: Soldier
var target: Soldier
var rng: RandomNumberGenerator


func before_each() -> void:
	await super()
	shooter = lone_soldier(Faction.Id.GERMAN, Vector3(0, 0, 60), Vector3.FORWARD, 2)
	target = lone_soldier(Faction.Id.SOVIET, Vector3(0, 0, 0), Vector3.BACK, 2)
	rng = RandomNumberGenerator.new()
	rng.seed = 7
	await wait_frames(20)


func _resolver(chance: float) -> ShotResolver:
	return ShotResolver.new(FixedChance.new(chance), LineOfSight.new(sandbox.get_world_3d().direct_space_state), rng)


func test_sure_hit_in_open() -> void:
	var fired := watch(GameEvents.shot_fired)
	var impact := watch(GameEvents.bullet_impact)
	var path := watch(GameEvents.bullet_path)
	var hit := watch(GameEvents.soldier_hit)
	var died := watch(GameEvents.soldier_died)
	_resolver(1.0).fire(shooter, target, 1)
	assert_eq(fired["count"], 1, "shot_fired")
	assert_eq(fired["args"][0][0], &"kar98k", "Waffe")
	assert_eq(fired["args"][0][3], Faction.Id.GERMAN, "Partei")
	assert_almost((fired["args"][0][2] as Vector3).length(), 1.0, 0.001, "Richtung normiert")
	assert_eq(impact["count"], 1, "ein Einschlag")
	assert_eq(impact["args"][0][1], Surface.FLESH, "Fleisch")
	assert_eq(hit["count"] + died["count"], 1, "verwundet oder tot")
	assert_almost(path["args"][0][1], LineOfSight.aim_point_of(target), 0.01, "Bahn endet am Ziel")


func test_tracer_flag() -> void:
	shooter._weapon = Weapons.get_weapon(&"mg34")  # Leuchtspur jede 3. Kugel
	var path := watch(GameEvents.bullet_path)
	var r := _resolver(0.0)
	for i in range(1, 7):
		r.fire(shooter, target, i)
	var flags := []
	for a in path["args"]:
		flags.append(a[3])
	assert_eq(flags, [false, false, true, false, false, true], "jede dritte Kugel Leuchtspur")


func test_wall_stops_sure_hit() -> void:
	sandbox.add_wall(Vector3(0, 0, 30), Vector3(10, 4, 1))
	await wait_frames(2)
	var impact := watch(GameEvents.bullet_impact)
	_resolver(1.0).fire(shooter, target, 1)
	assert_true(target.is_alive() and not target.is_wounded(), "Ziel unverletzt")
	assert_eq(impact["count"], 1, "ein Einschlag")
	assert_eq(impact["args"][0][1], Surface.STONE, "in der Mauer")


func test_miss_suppresses_target_and_neighbors_but_not_allies() -> void:
	var near_enemy := lone_soldier(Faction.Id.SOVIET, Vector3(2, 0, 0))
	var far_enemy := lone_soldier(Faction.Id.SOVIET, Vector3(8, 0, 0))
	var near_ally := lone_soldier(Faction.Id.GERMAN, Vector3(-2, 0, 0))
	await wait_frames(2)
	var power := shooter.get_weapon().suppression_power
	_resolver(0.0).fire(shooter, target, 1)
	assert_almost(target.get_suppression(), power, 0.001, "Ziel niedergehalten")
	assert_almost(near_enemy.get_suppression(), power * 0.5, 0.001, "Nachbar < 3 m halb")
	assert_eq(far_enemy.get_suppression(), 0.0, "Nachbar 8 m nicht")
	assert_eq(near_ally.get_suppression(), 0.0, "eigene Leute neben dem Ziel nicht")
	assert_true(target.is_alive() and not target.is_wounded(), "Fehlschuss verletzt nicht")


func test_misses_land_somewhere_plausible() -> void:
	var impact := watch(GameEvents.bullet_impact)
	var path := watch(GameEvents.bullet_path)
	var r := _resolver(0.0)
	for i in 50:
		r.fire(shooter, target, i + 1)
	for a in impact["args"]:
		assert_ne(a[1], Surface.FLESH, "kein Fleisch-Einschlag bei Fehlschuss")
	for a in path["args"]:
		var end: Vector3 = a[1]
		assert_finite(end, "Endpunkt endlich")
		var lateral := Vector2(end.x, 0).length()
		assert_true(lateral < 10.0, "Fehlschuss fliegt nahe vorbei, nicht quer übers Feld (x=%.1f)" % end.x)


func _stop_ratio(group: StringName) -> float:
	var obstacle := sandbox.add_destructible(group, Vector3(0, 0, 30), Vector3(4, 4, 0.3))
	obstacle.bullet_hits_to_fell = 0  # kugelfest, damit es stehen bleibt
	await wait_frames(2)
	var impact := watch(GameEvents.bullet_impact)
	var r := _resolver(1.0)
	var n := 400
	for i in n:
		r.fire(shooter, target, i + 1)
	var wood := 0
	for a in impact["args"]:
		if a[1] == Surface.WOOD:
			wood += 1
	return float(wood) / n


func test_trees_stop_about_70_percent() -> void:
	assert_between(await _stop_ratio(&"trees"), 0.63, 0.77, "Baum fängt ≈70 %")


func test_fences_stop_about_30_percent() -> void:
	assert_between(await _stop_ratio(&"fences"), 0.23, 0.37, "Zaun fängt ≈30 %")


func test_bullets_wear_down_obstacle() -> void:
	var fence := sandbox.add_destructible(&"fences", Vector3(0, 0, 30), Vector3(4, 4, 0.3))
	await wait_frames(2)
	var r := _resolver(1.0)
	for i in 200:
		r.fire(shooter, target, i + 1)
		if fence.is_destroyed:
			break
	assert_true(fence.is_destroyed, "Zaun fällt durch Beschuss")


func test_target_in_cover_can_be_hit_but_misses_hit_sandbags() -> void:
	sandbox.add_wall(Vector3(0, 0, 1.2), Vector3(4, 1.0, 0.6), &"sandbags")
	var cover := sandbox.add_cover(Vector3(0, 0, 0), Vector3.BACK)
	put_in_cover(target, cover)
	await set_stance(target, Stance.Id.CROUCH)
	var impact := watch(GameEvents.bullet_impact)
	_resolver(1.0).fire(shooter, target, 1)
	assert_eq(impact["args"][0][1], Surface.FLESH, "Treffer geht über die eigene Deckung")
	var r := _resolver(0.0)
	for i in 60:
		r.fire(shooter, target, i + 2)
	var earth := 0
	for a in impact["args"]:
		if a[1] == Surface.EARTH:
			earth += 1
	assert_true(earth > 0, "Fehlschüsse schlagen auch in den Sandsäcken ein (%d)" % earth)


func test_blocked_shot_near_shooter_does_not_suppress_far_target() -> void:
	# Fragwürdig: Eine Kugel, die 1 m vor dem Schützen in einer Mauer steckt, hält das 60 m
	# entfernte Ziel trotzdem nieder (ShotResolver ruft _suppress_near immer auf).
	sandbox.add_wall(Vector3(0, 0, 59), Vector3(4, 3, 0.3))
	await wait_frames(2)
	_resolver(0.0).fire(shooter, target, 1)
	assert_eq(target.get_suppression(), 0.0, "Ziel nicht niedergehalten, wenn die Kugel nie ankam")


func test_dead_target_not_hit_again() -> void:
	kill(target)
	var died := watch(GameEvents.soldier_died)
	var hit := watch(GameEvents.soldier_hit)
	_resolver(1.0).fire(shooter, target, 1)
	assert_eq(died["count"] + hit["count"], 0, "Tote sterben nicht zweimal")
