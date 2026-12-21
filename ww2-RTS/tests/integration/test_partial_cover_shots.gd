extends "res://tests/framework/integration_case.gd"
## Integrationstests für Schüsse auf teilweise verdeckte Ziele und für den Weg
## der Fehlschüsse (Fehlerbericht 21.12.2026: Gegner im Krater unverwundbar,
## Kugeln flogen sichtbar durch die Soldaten, ohne zu treffen).
##
## Ein Gegner ohne Deckungspunkt hinter einer Kante (Kraterrand, Hügelkuppe,
## niedrige Mauer) sieht und beschießt den Schützen vom Auge aus. Die Kugeln
## des Schützen zielen auf die Körpermitte. Bisher blieben alle in der Kante
## stecken; jetzt trifft ein Teil den Kopf ([constant ShotResolver.EXPOSED_HEAD_HIT]).

class FixedChance extends HitChanceModel:
	var value: float
	func _init(v: float) -> void:
		value = v
	func chance(_s: Soldier, _t: Soldier) -> float:
		return value

const TARGET_SPOT := Vector3(0, 0, 0)
const SHOOTER_SPOT := Vector3(0, 0, 60)

var shooter: Soldier
var rng: RandomNumberGenerator
## Ersatzsoldaten für das Ziel: Jeder Treffer kann töten, ein Toter liegt und
## hätte eine andere Zielhöhe. Deshalb steht nach jedem Treffer ein frischer
## Soldat an derselben Stelle.
var _pool: Array[Soldier] = []
var _target: Soldier


func before_each() -> void:
	await super()
	shooter = lone_soldier(Faction.Id.GERMAN, SHOOTER_SPOT, Vector3.FORWARD, 2)
	rng = RandomNumberGenerator.new()
	rng.seed = 11
	_pool.clear()
	_target = null
	await wait_frames(10)


func _resolver(chance: float) -> ShotResolver:
	return ShotResolver.new(FixedChance.new(chance), LineOfSight.new(sandbox.get_world_3d().direct_space_state), rng)


func _los() -> LineOfSight:
	return LineOfSight.new(sandbox.get_world_3d().direct_space_state)


## Füllt den Vorrat mit [param squads] Trupps zu je 8 Soldaten (weit weg geparkt).
func _fill_pool(squads: int) -> void:
	for i in squads:
		var squad := sandbox.spawn_squad("Ziel%d" % i, Faction.Id.SOVIET, Vector3(120 + 20 * i, 0, -120), Vector3.BACK)
		for s in squad._soldiers:
			sandbox.place(s, Vector3(120 + 20 * i + randf() * 8, 0, -120 - randf() * 8))
			_pool.append(s)
	await wait_frames(5)


## Liefert das aktuelle Ziel; ist es tot, tritt der nächste Ersatzsoldat in
## Haltung [param stance] an seine Stelle ([code]null[/code] = Vorrat leer).
func _live_target(stance: int) -> Soldier:
	if _target and _target.is_alive():
		return _target
	if _target:
		sandbox.place(_target, Vector3(-150, 0, -150))
	_target = null
	while not _pool.is_empty():
		var next: Soldier = _pool.pop_front()
		if next.is_alive():
			_target = next
			break
	if _target == null:
		return null
	sandbox.place(_target, TARGET_SPOT)
	await set_stance(_target, stance)
	await wait_frames(2)
	return _target


## Niedrige Mauer 4 m vor dem Ziel: verdeckt die Brust (1,3 m) eines Stehenden,
## nicht aber seinen Kopf (Augen 1,6 m).
func _chest_high_wall() -> void:
	sandbox.add_wall(Vector3(0, 0, 4), Vector3(6, 1.45, 0.4))
	await wait_frames(2)


func test_head_above_edge_is_visible_and_can_shoot_back() -> void:
	await _chest_high_wall()
	await _fill_pool(1)
	var target := await _live_target(Stance.Id.STAND)
	var los := _los()
	assert_true(los.can_see(shooter, target), "Vorbedingung: der Schütze sieht den Kopf über der Mauer")
	assert_true(los.can_see(target, shooter), "und das Ziel sieht den Schützen (kann zurückschießen)")
	var chest := los.trace_between(LineOfSight.eye_of(shooter), LineOfSight.aim_point_of(target), 0.0, 0.0)
	assert_true(chest.is_hit, "Vorbedingung: die Brust liegt hinter der Mauer")


func test_sure_hits_reach_exposed_head() -> void:
	await _chest_high_wall()
	await _fill_pool(3)
	var impact := watch(GameEvents.bullet_impact)
	var r := _resolver(1.0)
	var shots := 0
	var head_hits := 0
	var stuck := 0
	while shots < 40:
		var target := await _live_target(Stance.Id.STAND)
		if target == null:
			break
		var head := LineOfSight.eye_of(target)
		var before: int = impact["count"]
		r.fire(shooter, target, shots + 1)
		shots += 1
		for i in range(before, impact["count"]):
			var a: Array = impact["args"][i]
			if a[1] == Surface.FLESH:
				head_hits += 1
				assert_almost(a[0], head, 0.01, "Treffer sitzt am Kopf, nicht an der verdeckten Brust")
			elif a[1] == Surface.STONE:
				stuck += 1
	assert_true(shots >= 20, "genug Schüsse (%d)" % shots)
	assert_true(head_hits > 0, "das Ziel ist nicht unverwundbar (%d Kopftreffer aus %d)" % [head_hits, shots])
	assert_true(stuck > 0, "ein Teil bleibt in der Mauer stecken (%d)" % stuck)
	assert_between(float(head_hits) / shots, 0.25, 0.75, "etwa die Hälfte trifft den Kopf (EXPOSED_HEAD_HIT)")


func test_fully_hidden_target_is_never_hit() -> void:
	sandbox.add_wall(Vector3(0, 0, 4), Vector3(6, 2.2, 0.4))
	await wait_frames(2)
	await _fill_pool(1)
	var target := await _live_target(Stance.Id.STAND)
	assert_false(_los().can_see(shooter, target), "Vorbedingung: Mauer verdeckt auch den Kopf")
	var hit := watch(GameEvents.soldier_hit)
	var died := watch(GameEvents.soldier_died)
	var r := _resolver(1.0)
	for i in 30:
		r.fire(shooter, target, i + 1)
	assert_eq(hit["count"] + died["count"], 0, "ganz verdeckt: kein Treffer")


func test_target_in_open_still_hit_in_chest() -> void:
	await _fill_pool(1)
	var target := await _live_target(Stance.Id.PRONE)
	var impact := watch(GameEvents.bullet_impact)
	_resolver(1.0).fire(shooter, target, 1)
	assert_eq(impact["args"][0][1], Surface.FLESH, "freie Sicht: Treffer")
	assert_almost(impact["args"][0][0], LineOfSight.aim_point_of(target), 0.01, "an der Körpermitte")


## Kürzester Abstand der Strecke [param from]–[param to] zum Körper von
## [param target] (dieselbe Kapsel wie im ShotResolver, unabhängig nachgebaut).
func _distance_to_body(from: Vector3, to: Vector3, target: Soldier) -> float:
	var base := target.global_position
	var a := base + Vector3.UP * ShotResolver.BODY_RADIUS
	var b := base + Vector3.UP * (float(LineOfSight.EYE_HEIGHT[target.get_stance()]) + 0.1)
	if target.get_stance() == Stance.Id.PRONE:
		var along := target.global_basis.z
		along.y = 0.0
		along = along.normalized() * ShotResolver.PRONE_HALF_LENGTH
		a = base + Vector3.UP * 0.2 - along
		b = base + Vector3.UP * 0.2 + along
	var p := Geometry3D.get_closest_points_between_segments(from, to, a, b)
	return p[0].distance_to(p[1])


func _assert_misses_clear_body(stance: int, yaw: float, label: String) -> void:
	var target := await _live_target(stance)
	target.rotation.y = yaw  # gleich feuern: im selben Bild dreht sich der Soldat nicht zurück
	var path := watch(GameEvents.bullet_path)
	var impact := watch(GameEvents.bullet_impact)
	var r := _resolver(0.0)
	for i in 150:
		r.fire(shooter, target, i + 1)
	assert_eq(path["count"], 150, "%s: jede Kugel hat eine Bahn" % label)
	var closest := INF
	for a in path["args"]:
		closest = minf(closest, _distance_to_body(a[0], a[1], target))
	assert_true(closest >= ShotResolver.BODY_RADIUS - 0.01,
			"%s: keine Leuchtspur durch den Körper (kleinster Abstand %.2f m)" % [label, closest])
	for a in impact["args"]:
		assert_ne(a[1], Surface.FLESH, "%s: Fehlschuss trifft nicht" % label)
	assert_true(target.is_alive() and not target.is_wounded(), "%s: Ziel unverletzt" % label)


func test_misses_never_pass_through_standing_body() -> void:
	await _fill_pool(1)
	await _assert_misses_clear_body(Stance.Id.STAND, 0.0, "stehend")


func test_misses_never_pass_through_crouching_body() -> void:
	await _fill_pool(1)
	await _assert_misses_clear_body(Stance.Id.CROUCH, 0.0, "hockend")


func test_misses_never_pass_through_prone_body_facing_shooter() -> void:
	await _fill_pool(1)
	await _assert_misses_clear_body(Stance.Id.PRONE, 0.0, "liegend, Kopf zum Schützen")


func test_misses_never_pass_through_prone_body_lying_across() -> void:
	await _fill_pool(1)
	await _assert_misses_clear_body(Stance.Id.PRONE, PI / 2.0, "liegend, quer zur Schussbahn")


func test_misses_still_land_near_target() -> void:
	await _fill_pool(1)
	var target := await _live_target(Stance.Id.STAND)
	var path := watch(GameEvents.bullet_path)
	var r := _resolver(0.0)
	for i in 100:
		r.fire(shooter, target, i + 1)
	var near := 0
	for a in path["args"]:
		# Kugeln, die vor dem Ziel im Boden einschlagen, enden früher; gezählt
		# werden nur die vorbeifliegenden.
		if _distance_to_body(a[0], a[1], target) < 1.5:
			near += 1
	assert_true(near > 50, "die meisten Fehlschüsse fliegen knapp vorbei (%d von 100 unter 1,5 m)" % near)
