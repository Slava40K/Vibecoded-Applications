class_name TrenchSite
extends EngineeringWork
## Pioniere heben einen kurzen Schützengraben aus, gerade lang genug für einen
## Pioniertrupp (sechs Mann). Er liegt quer zur Feindrichtung, hat vorne eine
## Brustwehr, hinten eine Rückenwehr und in der Mitte eine Rampe nach hinten
## zum Ein- und Aussteigen. Gegraben wird ins Gelände selbst ([method
## Terrain.excavate]), so wie die Gräben der Karte: Die Grabenwände sperren
## Sicht und Schüsse, die [CoverPoint] an der Vorderwand geben hohe Deckung.
##
## Doppelt so lange Bauzeit wie die Sandsackstellung ([FortificationSite]),
## dafür bessere Deckung. Nur auf offenem Gelände ([method can_dig_at]): nicht
## in Gräben und Stellungen der Karte, nicht an Häusern, Bäumen, Zäunen oder
## Sandsäcken und nicht am steilen Hang.
##
## Der Graben wird mit dem Fortschritt in [constant STAGES] Stufen tiefer; die
## Wegfindung wird erst am Ende neu berechnet. Bricht der Trupp ab, bleibt das
## halbe Loch liegen (ohne Deckungsplätze).

## Bauzeit in Sekunden: doppelt so lang wie Sandsäcke.
const BUILD_TIME: float = FortificationSite.BUILD_TIME * 2.0
## Tiefe der Grabensohle (m), wie die Gräben der Karte.
const DEPTH: float = 1.2
## Halbe Länge der Grabenachse (m); mit den runden Enden gut 8,5 m lang.
const HALF_LENGTH: float = 3.6
## Halbe Breite der Sohle (m).
const HALF_WIDTH: float = 0.9
## Waagerechte Breite der Grabenwand (m).
const WALL: float = 0.45
## Breite (m) und Höhe vorne/hinten (m) des aufgeworfenen Erdwalls.
const MOUND_WIDTH: float = 2.6
const PARAPET_HEIGHT: float = 0.42
const PARADOS_HEIGHT: float = 0.25
## Rampe nach hinten: halbe Breite, Länge und Stück mit voller Tiefe (m).
const RAMP_HALF_WIDTH: float = 1.0
const RAMP_LENGTH: float = 8.5
const RAMP_FLAT: float = 2.5
## Deckungsplätze: Abstand entlang der Vorderwand (m), Zahl, Schutzwirkung.
const COVER_SPACING: float = 1.3
const COVER_COUNT: int = 6
const COVER_PROTECTION: float = 0.9
## So viele Stufen wird der Graben beim Ausheben tiefer.
const STAGES: int = 6
## Abstand (m) der Pioniere hinter der Grabenachse während der Arbeit (hinter dem Erdwall).
const WORK_STANDOFF: float = 4.5
## Größter Höhenunterschied (m) im Grabenbereich: steiler ist kein offenes Gelände.
const MAX_HEIGHT_DIFFERENCE: float = 1.0
## Gruppe der fertigen Gräben.
const GROUP: StringName = &"dug_trenches"

## Fortlaufende Kennung je Baustelle (Schlüssel der Aushebung im Gelände).
static var _next_key: int = 1

## Richtung zum Feind (waagerecht, normiert).
var _facing: Vector3
## Gelände, in das gegraben wird.
var _terrain: Terrain
## Bodenhöhe der Grabenmitte vor dem Ausheben (Welt).
var _ground: float = 0.0
## Kennung der Aushebung.
var _key: int = 0
## Bisher ausgehobene Stufen.
var _stage: int = 0


## Erzeugt die Baustelle für [param squad] mit Front nach [param facing].
func _init(squad: Squad, facing: Vector3) -> void:
	super(squad)
	duration = BUILD_TIME
	var flat := Vector3(facing.x, 0.0, facing.z)
	_facing = flat.normalized() if flat.length_squared() > 0.001 else Vector3.FORWARD
	_key = _next_key
	_next_key += 1


## Setzt die Baustelle auf den Boden.
func _ready() -> void:
	_terrain = Terrain.find_for(self)
	if _terrain:
		_ground = _terrain.height_at(global_position.x, global_position.z)
		global_position.y = _ground
	look_at(global_position + _facing, Vector3.UP)
	super()
	abandoned.connect(_on_abandoned)


## Liefert die Richtung zum Feind.
func get_facing() -> Vector3:
	return _facing


## Liefert die Zahl der bisher ausgehobenen Stufen (0 bis [constant STAGES]).
func get_stage() -> int:
	return _stage


## Siehe [method EngineeringWork._get_title].
func _get_title() -> String:
	return "Schützengraben"


## Liefert [code]true[/code], wenn an [param spot] mit Front nach [param facing]
## ein Graben ausgehoben werden darf (offenes Gelände, siehe Klassenbeschreibung).
static func can_dig_at(context: Node, spot: Vector3, facing: Vector3) -> bool:
	var terrain := Terrain.find_for(context)
	if terrain == null:
		return false
	var frame := _frame(facing)
	var area := footprint(spot, facing)
	if not terrain.can_excavate(area):
		return false
	# Hang: Höhen über dem ganzen Graben samt Erdwall
	var low := INF
	var high := -INF
	for u in [-1.0, -0.5, 0.0, 0.5, 1.0]:
		for f in [-1.0, 0.0, 1.0]:
			var p: Vector3 = spot + frame[0] * u * (HALF_LENGTH + HALF_WIDTH + WALL) + frame[1] * f * (HALF_WIDTH + WALL + MOUND_WIDTH * 0.5)
			var h := terrain.height_at(p.x, p.z)
			low = minf(low, h)
			high = maxf(high, h)
	var ramp_end: Vector3 = spot - frame[1] * RAMP_LENGTH
	var h_end := terrain.height_at(ramp_end.x, ramp_end.z)
	low = minf(low, h_end)
	high = maxf(high, h_end)
	if high - low > MAX_HEIGHT_DIFFERENCE:
		return false
	return not _has_obstacles(context, terrain, spot, facing)


## Rechteck (Welt x/z), in dem der Graben das Gelände verändert.
static func footprint(spot: Vector3, facing: Vector3) -> Rect2:
	var frame := _frame(facing)
	var along: float = HALF_LENGTH + HALF_WIDTH + WALL + MOUND_WIDTH + 0.5
	var front: float = HALF_WIDTH + WALL + MOUND_WIDTH + 0.5
	var back: float = maxf(front, RAMP_LENGTH + RAMP_HALF_WIDTH + WALL + 0.5)
	var rect := Rect2(Vector2(spot.x, spot.z), Vector2.ZERO)
	for u in [-along, along]:
		for f in [-back, front]:
			var p: Vector3 = spot + frame[0] * u + frame[1] * f
			rect = rect.expand(Vector2(p.x, p.z))
	return rect


## Zeigt kurz über dem Trupp, dass hier nicht gegraben werden kann (nur eigene Trupps).
static func show_refusal(squad: Squad) -> void:
	if not is_instance_valid(squad) or not squad.is_inside_tree() or not squad.is_player_controlled():
		return
	var label := Label3D.new()
	label.text = "Graben nur auf offenem Gelände"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 40
	label.pixel_size = 0.01
	label.outline_size = 10
	label.modulate = Color(1.0, 0.75, 0.5)
	squad.get_tree().current_scene.add_child(label)
	label.global_position = squad.get_center() + Vector3.UP * 2.8
	var tween := label.create_tween()
	tween.tween_interval(1.5)
	tween.tween_property(label, "modulate:a", 0.0, 0.8)
	tween.tween_callback(label.queue_free)


## Hebt Stufe für Stufe aus, wie es der Fortschritt verlangt.
func _update_progress_visual() -> void:
	var wanted := clampi(ceili(_progress * STAGES - 0.0001), 0, STAGES)
	if wanted <= _stage or _terrain == null:
		return
	_stage = wanted
	var amount := float(_stage) / float(STAGES)
	_terrain.excavate(_key, footprint(global_position, _facing), _profile.bind(amount))


## Graben fertig: Deckungsplätze anlegen, Wegfindung neu berechnen.
func _complete() -> void:
	if _terrain == null:
		return
	if _stage < STAGES:
		_stage = STAGES
		_terrain.excavate(_key, footprint(global_position, _facing), _profile.bind(1.0))
	var nav := get_tree().get_first_node_in_group(NavRegion.GROUP) as Node3D
	var parent: Node = nav if nav else get_parent()
	var trench := Node3D.new()
	trench.name = "Schuetzengraben"
	trench.add_to_group(GROUP)
	var world := Transform3D(Basis.looking_at(_facing, Vector3.UP), Vector3(global_position.x, _ground - DEPTH, global_position.z))
	var parent_3d := parent as Node3D
	trench.transform = parent_3d.global_transform.affine_inverse() * world if parent_3d else world
	for index in COVER_COUNT:
		var cover := CoverPoint.new()
		cover.name = "Cover%d" % index
		cover.cover_type = CoverPoint.CoverType.HIGH
		cover.protection = COVER_PROTECTION
		# lokal: X entlang des Grabens, −Z zum Feind; dicht an der Vorderwand
		cover.position = Vector3((float(index) - float(COVER_COUNT - 1) * 0.5) * COVER_SPACING, 0.0, -(HALF_WIDTH - 0.4))
		trench.add_child(cover)
	parent.add_child(trench, true)
	_announce_geometry()


## Abgebrochen: das halbe Loch bleibt, die Wegfindung soll es kennen.
func _on_abandoned() -> void:
	if _stage > 0 and is_inside_tree():
		_announce_geometry()


## Meldet der Wegfindung den veränderten Bereich.
func _announce_geometry() -> void:
	var area := footprint(global_position, _facing)
	GameEvents.world_geometry_changed_at.emit(AABB(Vector3(area.position.x, _ground - DEPTH - 1.0, area.position.y),
			Vector3(area.size.x, DEPTH + 3.0, area.size.y)))


## Höhe des Geländes an (x, z) nach dem Ausheben von [param amount] (0–1) der
## Tiefe; [param base] ist die Höhe vorher. Liefert (Höhe, ausgehoben, Grabenwand).
func _profile(x: float, z: float, base: float, amount: float) -> Vector3:
	var frame := _frame(_facing)
	var offset := Vector3(x - global_position.x, 0.0, z - global_position.z)
	var u := offset.dot(frame[0])
	var f := offset.dot(frame[1])
	var depth := DEPTH * amount
	# Hauptgraben: Abstand zur Achse (runde Enden)
	var along := clampf(u, -HALF_LENGTH, HALF_LENGTH)
	var d_main := Vector2(u - along, f).length()
	var carved := _carve(d_main, HALF_WIDTH, _ground - depth, base)
	var wall := d_main > HALF_WIDTH - 0.15 and d_main < HALF_WIDTH + WALL + 0.1
	# Rampe nach hinten (−f), zum Ende hin flacher
	var back := clampf(-f, 0.0, RAMP_LENGTH)
	var d_ramp := Vector2(u, -f - back).length()
	var ramp_depth := depth * clampf((RAMP_LENGTH - back) / (RAMP_LENGTH - RAMP_FLAT), 0.0, 1.0)
	var ramp := _carve(d_ramp, RAMP_HALF_WIDTH, base - ramp_depth, base)
	if ramp < carved:
		carved = ramp
		wall = d_ramp > RAMP_HALF_WIDTH - 0.15 and d_ramp < RAMP_HALF_WIDTH + WALL + 0.1
	if carved < base - 0.005:
		return Vector3(carved, 1.0, 1.0 if wall else 0.0)
	# Erdwall: vorne Brustwehr, hinten Rückenwehr, wächst mit dem Aushub
	var k := (d_main - HALF_WIDTH - WALL) / MOUND_WIDTH
	var mound := 0.0
	if k > 0.0 and k < 1.0:
		mound = sin(k * PI) * (PARAPET_HEIGHT if f > 0.0 else PARADOS_HEIGHT) * amount
	return Vector3(base + mound, 0.0, 0.0)


## Sohle [param bottom] innerhalb [param half_width], dann weich ansteigende Wand
## bis zur alten Höhe; außerhalb unverändert ([param base]).
static func _carve(distance: float, half_width: float, bottom: float, base: float) -> float:
	if bottom >= base:
		return base
	if distance <= half_width:
		return bottom
	if distance >= half_width + WALL:
		return base
	return bottom + (base - bottom) * smoothstep(0.0, 1.0, (distance - half_width) / WALL)


## Waagerechte Achsen des Grabens: [entlang, zum Feind].
static func _frame(facing: Vector3) -> Array[Vector3]:
	var front := Vector3(facing.x, 0.0, facing.z)
	front = front.normalized() if front.length_squared() > 0.001 else Vector3.FORWARD
	return [front.cross(Vector3.UP).normalized(), front]


## Sucht Häuser, Bäume, Zäune, Sandsäcke und Fahrzeuge im Grabenbereich.
static func _has_obstacles(context: Node, terrain: Terrain, spot: Vector3, facing: Vector3) -> bool:
	if not context.is_inside_tree():
		return false
	var space := (context as Node3D).get_world_3d().direct_space_state if context is Node3D else null
	if space == null:
		return false
	var frame := _frame(facing)
	var shape := BoxShape3D.new()
	var back := RAMP_LENGTH + RAMP_HALF_WIDTH
	var front := HALF_WIDTH + WALL + MOUND_WIDTH
	shape.size = Vector3((HALF_LENGTH + HALF_WIDTH + WALL + 1.0) * 2.0, 2.0, back + front + 1.0)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = PhysicsLayers.WORLD | PhysicsLayers.DESTRUCTIBLE
	var middle := spot + frame[1] * (front - back) * 0.5
	middle.y = terrain.height_at(middle.x, middle.z) + 1.4
	query.transform = Transform3D(Basis.looking_at(facing, Vector3.UP), middle)
	var exclude: Array[RID] = []
	for node in context.get_tree().get_nodes_in_group(&"terrain"):
		if node is CollisionObject3D:
			exclude.append((node as CollisionObject3D).get_rid())
	query.exclude = exclude
	if not space.intersect_shape(query, 1).is_empty():
		return true
	# Deckungsplätze der Karte (Gräben, Häuser, Stellungen) gelten als bebaut
	for node in context.get_tree().get_nodes_in_group(&"cover_points"):
		var point := node as Node3D
		if point == null:
			continue
		var local := point.global_position - spot
		var u := absf(local.dot(frame[0]))
		var f := local.dot(frame[1])
		if u < HALF_LENGTH + HALF_WIDTH + WALL + 0.5 and f > -back and f < front:
			return true
	return false
