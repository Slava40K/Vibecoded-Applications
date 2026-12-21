extends "res://tests/framework/map_case.gd"
## Systemtest zum Fehlerbericht vom 21.12.2026 auf der echten Karte: Ein
## Schützentrupp in den Häusern an der mittleren Flagge beschoss Gegner, die
## ohne Deckungspunkt im Krater lagen. Die Gegner sahen und beschossen die
## Häuser, die Kugeln der Verteidiger blieben aber alle im Kraterrand stecken
## (nachgestellt: 1 Treffer aus 327 Schüssen) und flogen sichtbar durch die
## Liegenden. Geprüft wird die Lage genau so: Fenster des Dorfs gegen die
## Mitte eines Kraters, Ziel liegend, Brust hinter dem Rand, Kopf sichtbar.

## Suchradius um die mittlere Flagge (Kartenmitte) für Krater und Fenster (m).
const SEARCH_RADIUS: float = 130.0
## Höchstabstand Fenster–Krater (m), innerhalb der wirksamen Gewehrreichweite.
const MAX_DISTANCE: float = 110.0

class FixedChance extends HitChanceModel:
	func chance(_s: Soldier, _t: Soldier) -> float:
		return 1.0

var _pool: Array[Soldier] = []
var _shooter: Soldier
var _terrain: Terrain
var _los: LineOfSight


func before_all() -> void:
	await super()
	_terrain = Terrain.find_for(scene)
	_los = LineOfSight.new(scene.get_world_3d().direct_space_state)
	var units := scene.get_node("Units")
	var park := _ground(Vector3(-420, 0, 0))
	var germans := SquadBuilder.new().named("Fenster").of_faction(Faction.Id.GERMAN).player_controlled(false) \
		.facing(Vector3.FORWARD).of_type(SquadTypes.get_type(&"rifle")).at(park).build(units)
	germans.execute_fire_mode(true)
	_shooter = germans._soldiers[0]
	for i in 2:
		var squad := SquadBuilder.new().named("Krater%d" % i).of_faction(Faction.Id.SOVIET).player_controlled(false) \
			.facing(Vector3.BACK).of_type(SquadTypes.get_type(&"rifle")).at(_ground(Vector3(-420, 0, 30 + 20 * i))).build(units)
		squad.execute_fire_mode(true)
		_pool.append_array(squad._soldiers)
	await wait_frames(10)


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, _terrain.height_at(p.x, p.z) + 0.05, p.z)


func _place(s: Soldier, p: Vector3) -> void:
	s.global_position = p
	s.velocity = Vector3.ZERO


## Setzt [param s] in den Deckungspunkt [param cover] (wie integration_case.put_in_cover).
func _put_in_cover(s: Soldier, cover: CoverPoint) -> void:
	_place(s, cover.global_position)
	s.get_cover_reservation().reserve(cover)
	s.get_cover_reservation().occupy()
	s.change_state(SoldierInCoverState.new(s, cover))


## Mittelpunkte der Krater mit Deckungspunkten nahe der mittleren Flagge
## (je Krater zwei Punkte gegenüber auf derselben x-Linie).
func _crater_centers() -> Array[Vector3]:
	var points: Array[CoverPoint] = []
	for node in get_tree().get_nodes_in_group(&"cover_points"):
		var cp := node as CoverPoint
		if cp.get_parent().name == "Craters" and Vector2(cp.global_position.x, cp.global_position.z).length() < SEARCH_RADIUS:
			points.append(cp)
	var centers: Array[Vector3] = []
	for a in points:
		for b in points:
			if a.global_position.z < b.global_position.z and absf(a.global_position.x - b.global_position.x) < 0.01 \
					and b.global_position.z - a.global_position.z < 12.0:
				centers.append(_ground((a.global_position + b.global_position) * 0.5))
	return centers


func _windows() -> Array[CoverPoint]:
	var result: Array[CoverPoint] = []
	for node in get_tree().get_nodes_in_group(&"cover_points"):
		var cp := node as CoverPoint
		if cp.cover_type == CoverPoint.CoverType.WINDOW and Vector2(cp.global_position.x, cp.global_position.z).length() < SEARCH_RADIUS:
			result.append(cp)
	return result


## Nächster lebender Ersatzsoldat liegend an [param spot] ([code]null[/code] = Vorrat leer).
func _fresh_target(spot: Vector3) -> Soldier:
	while not _pool.is_empty():
		var s: Soldier = _pool.pop_front()
		if s.is_alive():
			_place(s, spot)
			s.set_stance_override(Stance.Id.PRONE)
			await wait_frames(3)
			_place(s, spot)
			return s
	return null


func test_map_has_craters_and_windows_near_middle_flag() -> void:
	assert_true(_crater_centers().size() >= 3, "Krater mit Deckungspunkten nahe der mittleren Flagge (%d)" % _crater_centers().size())
	assert_true(_windows().size() >= 8, "Fenster im Dorf (%d)" % _windows().size())


func test_prone_enemy_peeking_over_crater_rim_can_be_hit_from_window() -> void:
	# Lage suchen: Ziel liegt in der Kratermitte, der Schütze am Fenster sieht
	# seinen Kopf (er würde schießen), die Brust ist hinter dem Rand verborgen.
	var target := await _fresh_target(Vector3.ZERO)
	var found := false
	var spot := Vector3.ZERO
	for center in _crater_centers():
		_place(target, center)
		await wait_frames(1)
		_place(target, center)
		for window in _windows():
			if window.global_position.distance_to(center) > MAX_DISTANCE or not window.is_free():
				continue
			_put_in_cover(_shooter, window)
			var eye := LineOfSight.eye_of(_shooter)
			var chest_hidden := _los.trace_between(eye, LineOfSight.aim_point_of(target), LineOfSight.peek_radius_of(_shooter), 0.0).is_hit
			if chest_hidden and _los.can_see(_shooter, target) and _los.can_see(target, _shooter):
				found = true
				spot = center
				break
			_shooter.get_cover_reservation().release()
		if found:
			break
	if not found:
		skip("Karte hat keine Stelle, an der nur der Kopf über den Kraterrand ragt")
		return
	_place(target, Vector3(-430, _terrain.height_at(-430, -40), -40))
	_pool.push_front(target)

	var resolver := ShotResolver.new(FixedChance.new(), _los, RandomNumberGenerator.new())
	var impact := watch(GameEvents.bullet_impact)
	var shots := 0
	var flesh := 0
	while shots < 16:
		var t := await _fresh_target(spot)
		if t == null:
			break
		var before: int = impact["count"]
		resolver.fire(_shooter, t, shots + 1)
		shots += 1
		for i in range(before, impact["count"]):
			if impact["args"][i][1] == Surface.FLESH:
				flesh += 1
		_place(t, _ground(Vector3(-440, 0, -60 - shots * 3)))
	assert_true(shots >= 12, "genug Schüsse (%d)" % shots)
	assert_true(flesh > 0, "Gegner im Krater ist nicht unverwundbar (%d Treffer aus %d sicheren Schüssen)" % [flesh, shots])
	assert_true(flesh < shots, "der Kraterrand schützt trotzdem (%d von %d)" % [flesh, shots])
