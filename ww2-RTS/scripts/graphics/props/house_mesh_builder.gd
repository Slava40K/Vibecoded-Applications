class_name HouseMeshBuilder
extends RefCounted
## Baut das sichtbare Modell eines Hauses für [code]house.tscn[/code]
## (Graphics-Modelling).
##
## Entwurfsmuster: [b]Builder[/b]. [method build] setzt das Haus Schritt für
## Schritt zusammen (Sockel, Boden, Wände mit Öffnungen, Fenster, Tür, Dach,
## Schornstein, Trümmer). Bauweise ([HouseStyle]), Schadensstufe
## ([enum Damage]) und Startwert bestimmen das Ergebnis vollständig: dasselbe
## Haus sieht bei jedem Start gleich aus.
##
## Die Maße ([constant WIDTH], [constant DEPTH], [constant WALL_HEIGHT],
## Lage der Öffnungen) entsprechen genau der Kollision und den Deckungspunkten
## des Bausteins (siehe [code]tools/scene_gen/prefabs.py[/code]). Das Modell ist
## reine Optik: Auch bei einer Ruine bleibt die Kollision der Wände 3 m hoch,
## deshalb reißen die Mauern nie tiefer als [constant MIN_RUIN_HEIGHT] ein.
## Vorderseite mit Tür ist +Z, der First läuft entlang Z.

## Schadensstufen. Die Reihenfolge ist Teil der Schnittstelle (siehe Tests).
enum Damage {
	INTACT,    ## unbeschädigt
	WORN,      ## verwittert: einzelne Ziegel fehlen, Scheiben gesprungen
	SHELLED,   ## Granattreffer: Loch im Dach, eingerissene Mauerecke, Schutt
	BURNT,     ## ausgebrannt: kein Dach, verkohlte Balken, rußige Mauerreste
}

## Breite (x), Tiefe (z) und Wandhöhe des Hauses in Metern.
const WIDTH: float = 6.0
const DEPTH: float = 8.0
const WALL_HEIGHT: float = 3.0
## Wandstärke in Metern.
const WALL_THICKNESS: float = 0.3
## Dachüberstand und Firsthöhe über der Traufe in Metern.
const ROOF_OVERHANG: float = 0.3
const RIDGE_HEIGHT: float = 2.2
## Tür (Vorderseite, Mitte) und Fenster in Metern.
const DOOR_WIDTH: float = 1.6
const DOOR_HEIGHT: float = 2.1
const WINDOW_WIDTH: float = 1.0
const WINDOW_SILL: float = 0.9
const WINDOW_TOP: float = 1.9
## Tiefster Punkt einer eingerissenen Mauer in Metern.
const MIN_RUIN_HEIGHT: float = 1.5
## Breite der senkrechten Streifen, aus denen eine Wand besteht (Meter).
const STRIP: float = 0.5
## Dachfelder je Dachseite: von der Traufe zum First und entlang des Firsts.
const ROOF_CELLS_X: int = 5
const ROOF_CELLS_Z: int = 10

## Öffnung in einer Wand (Tür oder Fenster), in Wandkoordinaten.
class Opening:
	extends RefCounted
	## Mitte entlang der Wand, Breite, Unter- und Oberkante (Meter).
	var center: float = 0.0
	var width: float = 1.0
	var sill: float = 0.0
	var top: float = 2.0
	## Tür statt Fenster.
	var is_door: bool = false

	func _init(at: float, opening_width: float, bottom: float, upper: float, door: bool = false) -> void:
		center = at
		width = opening_width
		sill = bottom
		top = upper
		is_door = door

## Eine der vier Außenwände.
class Wall:
	extends RefCounted
	## Richtung nach außen (Einheitsvektor, waagerecht).
	var out: Vector3 = Vector3.BACK
	## Abstand der Wandmitte von der Hausmitte entlang [member out] (Meter).
	var offset: float = 0.0
	## Länge der Wand (Meter).
	var length: float = 6.0
	## Giebelwand (läuft bis unter den First) oder Traufwand.
	var is_gable: bool = false
	## Öffnungen der Wand.
	var openings: Array[Opening] = []

	## Lage der Wand: x entlang der Wand, y nach oben, z nach außen.
	func frame() -> Transform3D:
		return Transform3D(Basis(Vector3.UP.cross(out), Vector3.UP, out), out * offset)

## Bauweise, Schadensstufe und Startwert dieses Hauses.
var _style: HouseStyle
var _damage: Damage = Damage.INTACT
var _seed: int = 0
## Zufall (fester Startwert) und Geometrie-Sammler.
var _rng := RandomNumberGenerator.new()
var _b: PropMeshBuilder
## Treffer: Stelle im Grundriss, Reichweite und Tiefe des Einrisses (Meter).
var _hit: Vector2 = Vector2.ZERO
var _hit_radius: float = 0.0
var _hit_depth: float = 0.0
## Vorhandene Dachfelder: Vector3i(Seite, Feld zur Traufe, Feld entlang First) -> true.
var _roof_cells: Dictionary = {}
## Länge des Hauses in Abschnitten von [constant DEPTH] Metern (1 = normales
## Haus), daraus die Tiefe in Metern und die Dachfelder entlang des Firsts.
var _bays: int = 1
var _depth: float = DEPTH
var _roof_cells_z: int = ROOF_CELLS_Z
## Dachfelder, die für eine Dachöffnung ausgespart werden (wie [member _roof_cells]).
var _roof_opening: Dictionary = {}


## Legt den Bauplan fest. [param style] leer = erste Bauweise.
func _init(style: HouseStyle = null, damage: Damage = Damage.INTACT, seed_value: int = 1) -> void:
	_style = style if style else HouseStyle.all()[0]
	_damage = damage
	_seed = seed_value
	_rng.seed = seed_value
	if _damage >= Damage.SHELLED:
		# Treffer an einer Ecke oder Wand; bei der Ruine als zusätzliche Bresche
		var side_x := -1.0 if _rng.randf() < 0.5 else 1.0
		var side_z := -1.0 if _rng.randf() < 0.5 else 1.0
		_hit = Vector2(side_x * WIDTH * 0.5 * _rng.randf_range(0.45, 1.0), side_z * _depth * 0.5 * _rng.randf_range(0.35, 1.0))
		_hit_radius = _rng.randf_range(2.3, 3.0)
		_hit_depth = _rng.randf_range(1.3, 1.9)


## Verlängert das Haus auf [param bays] Abschnitte von je [constant DEPTH]
## Metern entlang des Firsts (2 = doppelt so lang). Fenster und Dachfelder
## wiederholen sich je Abschnitt; die Giebel mit der Tür bleiben gleich.
## Die Kollision dazu baut, wer das lange Haus aufstellt ([method walls_for]).
func with_length(bays: int) -> HouseMeshBuilder:
	_bays = maxi(bays, 1)
	_depth = DEPTH * float(_bays)
	_roof_cells_z = ROOF_CELLS_Z * _bays
	return self


## Spart eine Öffnung im Dach aus (z. B. für ein MG-Nest im Dachstuhl): auf
## der Seite [param side] (−1 = −X, +1 = +X) die Felder [param from_eave] bis
## [param to_eave] von der Traufe aus und [param from_ridge] bis
## [param to_ridge] entlang des Firsts (jeweils einschließlich).
func with_roof_opening(side: int, from_eave: int, to_eave: int, from_ridge: int, to_ridge: int) -> HouseMeshBuilder:
	for i in range(from_eave, to_eave + 1):
		for j in range(from_ridge, to_ridge + 1):
			_roof_opening[Vector3i(side, i, j)] = true
	return self


## Liefert die Tiefe des Hauses in Metern (entlang des Firsts).
func get_depth() -> float:
	return _depth


## Liefert die Zahl der Dachfelder entlang des Firsts.
func get_roof_cells_z() -> int:
	return _roof_cells_z


## Liefert die Ecke [param i], [param j] des Dachrasters der Seite
## [param side] ohne Durchhang (i = 0 an der Traufe, j entlang des Firsts).
func roof_grid_point(side: int, i: int, j: int) -> Vector3:
	var half_w := WIDTH * 0.5 + ROOF_OVERHANG
	var half_d := _depth * 0.5 + ROOF_OVERHANG
	var x := float(side) * half_w * (1.0 - float(i) / float(ROOF_CELLS_X))
	return Vector3(x, roof_height_at(x), -half_d + 2.0 * half_d * float(j) / float(_roof_cells_z))


## Baut das ganze Haus und liefert den Geometrie-Sammler
## (Mesh daraus: [code]commit(PropMaterials.get_material)[/code]).
func build() -> PropMeshBuilder:
	_b = PropMeshBuilder.new()
	_decide_roof_cells()
	_build_floor()
	for wall in walls_for(_bays):
		_build_wall(wall)
		_build_plinth(wall)
		for opening in wall.openings:
			if opening.is_door:
				_dress_door(wall, opening)
			else:
				_dress_window(wall, opening)
	_build_roof()
	_build_timbers()
	if _style.has_chimney:
		_build_chimney()
	if _damage >= Damage.SHELLED:
		_build_rubble()
	return _b


## Baut das Haus und liefert das fertige Mesh.
func build_mesh() -> ArrayMesh:
	return build().commit(PropMaterials.get_material)


## Liefert die vier Wände mit ihren Öffnungen (wie die Kollision des Bausteins).
static func walls() -> Array[Wall]:
	return walls_for(1)


## Liefert die vier Wände eines Hauses mit [param bays] Abschnitten Länge
## (siehe [method with_length]). Die Traufwände bekommen je Abschnitt zwei
## Fenster, die Giebel bleiben wie beim normalen Haus.
static func walls_for(bays: int) -> Array[Wall]:
	var depth := DEPTH * float(maxi(bays, 1))
	var inner := WALL_THICKNESS * 0.5
	var front := Wall.new()
	front.out = Vector3.BACK
	front.offset = depth * 0.5 - inner
	front.length = WIDTH
	front.is_gable = true
	front.openings = [Opening.new(0.0, DOOR_WIDTH, 0.0, DOOR_HEIGHT, true), _window(-1.8), _window(1.8)]
	var back := Wall.new()
	back.out = Vector3.FORWARD
	back.offset = depth * 0.5 - inner
	back.length = WIDTH
	back.is_gable = true
	back.openings = [_window(-1.4), _window(1.4)]
	var result: Array[Wall] = [front, back]
	for out: Vector3 in [Vector3.LEFT, Vector3.RIGHT]:
		var side := Wall.new()
		side.out = out
		side.offset = WIDTH * 0.5 - inner
		side.length = depth - 2.0 * WALL_THICKNESS
		for bay in maxi(bays, 1):
			var center := (float(bay) - float(maxi(bays, 1) - 1) * 0.5) * DEPTH
			side.openings.append(_window(center - 2.0))
			side.openings.append(_window(center + 2.0))
		result.append(side)
	return result


## Höhe der Dachfläche über dem Punkt x (Hauskoordinaten), ohne Durchhang.
static func roof_height_at(x: float) -> float:
	return WALL_HEIGHT + RIDGE_HEIGHT * (1.0 - absf(x) / (WIDTH * 0.5 + ROOF_OVERHANG))


## Oberkante der Mauer über dem Punkt (x, z) des Grundrisses. [param base] ist
## die Höhe ohne Schaden. Derselbe Punkt liefert immer denselben Wert, deshalb
## passen die Mauern an den Ecken zusammen.
func wall_top_at(x: float, z: float, base: float) -> float:
	if _damage < Damage.SHELLED:
		return base
	var height := base
	if _damage == Damage.BURNT:
		var wave := PropRandom.noise(x + float(_seed % 97), z, 1.5, 7)
		height = minf(height, lerpf(2.05, 3.9, wave))
	var bite := clampf(1.0 - Vector2(x, z).distance_to(_hit) / _hit_radius, 0.0, 1.0)
	height -= bite * _hit_depth
	if height < base - 0.01:
		height -= PropRandom.cell_value(roundi(x * 20.0), roundi(z * 20.0), _seed % 1000) * 0.32
	return clampf(height, MIN_RUIN_HEIGHT, base)


## Ist das Dachfeld vorhanden? [param side] −1 (x < 0) oder +1.
func has_roof_cell(side: int, i: int, j: int) -> bool:
	return _roof_cells.has(Vector3i(side, i, j))


# ---------------------------------------------------------------- Wände

## Fenster mit den Standardmaßen an der Stelle [param at] der Wand.
static func _window(at: float) -> Opening:
	return Opening.new(at, WINDOW_WIDTH, WINDOW_SILL, WINDOW_TOP)


## Höhe der unbeschädigten Mauer an der Stelle [param u] der Wand.
func _wall_base(wall: Wall, u: float) -> float:
	if wall.is_gable:
		return roof_height_at(u) - 0.06
	return roof_height_at(WIDTH * 0.5) - 0.06


## Mauerhöhe an der Stelle [param u] der Wand, mit Schaden.
func _wall_top(wall: Wall, u: float) -> float:
	var p := wall.frame() * Vector3(u, 0.0, 0.0)
	return wall_top_at(p.x, p.z, _wall_base(wall, u))


## Materialien der Wand je nach Schaden.
func _wall_material() -> StringName:
	return _style.wall_burnt if _damage == Damage.BURNT else _style.wall


func _inner_material() -> StringName:
	return &"wall_plaster_soot" if _damage == Damage.BURNT else &"interior"


func _trim_material() -> StringName:
	return &"charred" if _damage == Damage.BURNT else _style.trim


## Baut eine Wand aus senkrechten Streifen; Öffnungen bleiben frei.
func _build_wall(wall: Wall) -> void:
	var xf := wall.frame()
	var half := wall.length * 0.5
	var t := WALL_THICKNESS * 0.5
	# Schnittstellen: Wandenden, Giebelspitze, Kanten der Öffnungen, dazu ein gleichmäßiges Raster
	var fixed: Array[float] = [-half, half, 0.0]
	for opening in wall.openings:
		fixed.append(opening.center - opening.width * 0.5)
		fixed.append(opening.center + opening.width * 0.5)
	var cuts: Array[float] = fixed.duplicate()
	var steps := int(ceil(wall.length / STRIP))
	for i in range(1, steps):
		var u := -half + wall.length * float(i) / float(steps)
		var free := true
		for f in fixed:
			if absf(f - u) < 0.14:
				free = false
				break
		if free:
			cuts.append(u)
	cuts.sort()
	var us: Array[float] = []
	for c in cuts:
		if us.is_empty() or c - us[us.size() - 1] > 0.001:
			us.append(c)
	var tops: Array[float] = []
	for u in us:
		tops.append(_wall_top(wall, u))
	for i in us.size() - 1:
		var u0 := us[i]
		var u1 := us[i + 1]
		var middle := (u0 + u1) * 0.5
		var opening: Opening = null
		for candidate in wall.openings:
			if absf(middle - candidate.center) < candidate.width * 0.5:
				opening = candidate
				break
		if opening == null:
			_wall_piece(xf, wall, u0, u1, 0.0, tops[i], tops[i + 1], false)
			continue
		if opening.sill > 0.01:
			_wall_piece(xf, wall, u0, u1, 0.0, minf(opening.sill, tops[i]), minf(opening.sill, tops[i + 1]), false)
		if tops[i] > opening.top + 0.02 or tops[i + 1] > opening.top + 0.02:
			_wall_piece(xf, wall, u0, u1, opening.top, maxf(tops[i], opening.top), maxf(tops[i + 1], opening.top), true)
	# Laibungen der Öffnungen
	var inner := _inner_material()
	for opening in wall.openings:
		var left := opening.center - opening.width * 0.5
		var right := opening.center + opening.width * 0.5
		var left_top := minf(opening.top, _wall_top(wall, left))
		var right_top := minf(opening.top, _wall_top(wall, right))
		if left_top > opening.sill + 0.02:
			_b.quad(inner, xf * Vector3(left, opening.sill, t), xf * Vector3(left, opening.sill, -t),
					xf * Vector3(left, left_top, -t), xf * Vector3(left, left_top, t), 0.8)
		if right_top > opening.sill + 0.02:
			_b.quad(inner, xf * Vector3(right, opening.sill, -t), xf * Vector3(right, opening.sill, t),
					xf * Vector3(right, right_top, t), xf * Vector3(right, right_top, -t), 0.8)
	# Stirnseiten der Giebelwände (die Traufwände stoßen innen dagegen)
	if wall.is_gable:
		var outer := _wall_material()
		var low := tops[0]
		var high := tops[tops.size() - 1]
		_b.quad(outer, xf * Vector3(-half, 0.0, -t), xf * Vector3(-half, 0.0, t),
				xf * Vector3(-half, low, t), xf * Vector3(-half, low, -t), 0.9)
		_b.quad(outer, xf * Vector3(half, 0.0, t), xf * Vector3(half, 0.0, -t),
				xf * Vector3(half, high, -t), xf * Vector3(half, high, t), 0.9)


## Ein Mauerstück zwischen u0 und u1 von [param bottom] bis zu den Höhen
## [param top0] / [param top1]: Außen- und Innenseite, Mauerkrone und bei
## [param lintel] die Unterseite (Sturz über einer Öffnung).
func _wall_piece(xf: Transform3D, wall: Wall, u0: float, u1: float, bottom: float, top0: float, top1: float,
		lintel: bool) -> void:
	if top0 <= bottom + 0.001 and top1 <= bottom + 0.001:
		return
	var t := WALL_THICKNESS * 0.5
	var half := wall.length * 0.5
	var outer := _wall_material()
	var inner := _inner_material()
	var gable := _style.gable if (wall.is_gable and _damage != Damage.BURNT) else &""
	if gable != &"" and maxf(top0, top1) > WALL_HEIGHT + 0.01 and bottom < WALL_HEIGHT:
		# Unten Mauer, darüber das verbretterte Giebeldreieck
		var mid0 := minf(top0, WALL_HEIGHT)
		var mid1 := minf(top1, WALL_HEIGHT)
		_b.quad(outer, xf * Vector3(u0, bottom, t), xf * Vector3(u1, bottom, t), xf * Vector3(u1, mid1, t),
				xf * Vector3(u0, mid0, t), 0.9, Vector2(u0 + half, bottom), 1.0)
		_b.quad(gable, xf * Vector3(u0, mid0, t + 0.02), xf * Vector3(u1, mid1, t + 0.02), xf * Vector3(u1, maxf(top1, mid1), t + 0.02),
				xf * Vector3(u0, maxf(top0, mid0), t + 0.02), 0.95, Vector2(u0 + half, WALL_HEIGHT), 1.0)
	else:
		var key := gable if (gable != &"" and bottom >= WALL_HEIGHT) else outer
		_b.quad(key, xf * Vector3(u0, bottom, t), xf * Vector3(u1, bottom, t), xf * Vector3(u1, top1, t),
				xf * Vector3(u0, top0, t), 0.9, Vector2(u0 + half, bottom), 1.0)
	_b.quad(inner, xf * Vector3(u1, bottom, -t), xf * Vector3(u0, bottom, -t), xf * Vector3(u0, top0, -t),
			xf * Vector3(u1, top1, -t), 0.75, Vector2(half - u1, bottom), 0.95)
	# Mauerkrone (bei Ruinen sichtbar: Bruchkante)
	var crown := outer if _damage >= Damage.SHELLED else inner
	_b.quad(crown, xf * Vector3(u0, top0, t), xf * Vector3(u1, top1, t), xf * Vector3(u1, top1, -t),
			xf * Vector3(u0, top0, -t), 0.8)
	if lintel:
		_b.quad(inner, xf * Vector3(u0, bottom, -t), xf * Vector3(u1, bottom, -t), xf * Vector3(u1, bottom, t),
				xf * Vector3(u0, bottom, t), 0.6)


## Steinsockel außen an der Wand; an der Tür bleibt er offen.
func _build_plinth(wall: Wall) -> void:
	var xf := wall.frame()
	var half := wall.length * 0.5 + (0.06 if wall.is_gable else WALL_THICKNESS)
	var spans: Array[Vector2] = [Vector2(-half, half)]
	for opening in wall.openings:
		if opening.is_door:
			spans = [Vector2(-half, opening.center - opening.width * 0.5), Vector2(opening.center + opening.width * 0.5, half)]
			# Türschwelle aus Stein
			_b.box(&"foundation", Vector3(opening.center, 0.06, WALL_THICKNESS * 0.5 + 0.2),
					Vector3(opening.width + 0.4, 0.12, 0.55), xf, 1.0, PropMeshBuilder.FACE_BOTTOM, 0.8)
	for span in spans:
		_b.box(&"foundation", Vector3((span.x + span.y) * 0.5, 0.18, WALL_THICKNESS * 0.5 + 0.03),
				Vector3(span.y - span.x, 0.36, 0.1), xf, 1.0, PropMeshBuilder.FACE_BOTTOM, 0.7)


## Dielenboden im Haus.
func _build_floor() -> void:
	var x := WIDTH * 0.5 - WALL_THICKNESS
	var z := _depth * 0.5 - WALL_THICKNESS
	var key: StringName = &"charred" if _damage == Damage.BURNT else &"wood_floor"
	_b.quad(key, Vector3(-x, 0.11, z), Vector3(x, 0.11, z), Vector3(x, 0.11, -z), Vector3(-x, 0.11, -z), 0.85)


# ---------------------------------------------------------------- Fenster und Tür

## Rahmen, Sprossen, Scheiben, Fensterbank und Läden eines Fensters.
func _dress_window(wall: Wall, opening: Opening) -> void:
	var xf := wall.frame()
	var t := WALL_THICKNESS * 0.5
	var width := opening.width
	var height := opening.top - opening.sill
	var mid_y := (opening.sill + opening.top) * 0.5
	var intact_above := _wall_top(wall, opening.center) > opening.top + 0.25 \
			and _wall_top(wall, opening.center - width * 0.5) > opening.top + 0.1 \
			and _wall_top(wall, opening.center + width * 0.5) > opening.top + 0.1
	if not intact_above:
		return   # Mauer über dem Fenster eingerissen: nur noch das Loch
	var trim := _trim_material()
	var frame := 0.07
	var depth := 0.1
	var z := t - 0.02
	# Rahmen
	for side: float in [-1.0, 1.0]:
		_b.box(trim, Vector3(opening.center + side * (width * 0.5 - frame * 0.5), mid_y, z), Vector3(frame, height, depth), xf, 1.0)
	_b.box(trim, Vector3(opening.center, opening.top - frame * 0.5, z), Vector3(width - 2.0 * frame, frame, depth), xf, 1.0)
	_b.box(trim, Vector3(opening.center, opening.sill + frame * 0.5, z), Vector3(width - 2.0 * frame, frame, depth), xf, 1.0)
	# Fensterbank außen
	_b.box(trim, Vector3(opening.center, opening.sill - 0.025, t + 0.05), Vector3(width + 0.16, 0.05, 0.16), xf, 1.05)
	if _damage == Damage.BURNT:
		return   # ausgebrannt: nur der verkohlte Rahmen
	# Sprossen
	var cross_y := opening.sill + height * 0.62
	_b.box(trim, Vector3(opening.center, mid_y, z), Vector3(0.04, height - 2.0 * frame, 0.05), xf, 1.0)
	_b.box(trim, Vector3(opening.center, cross_y, z), Vector3(width - 2.0 * frame, 0.04, 0.05), xf, 1.0)
	# Scheiben: vier Felder, bei Schaden fehlen einige
	var keep: float = [1.0, 0.65, 0.25, 0.0][_damage]
	var left := opening.center - width * 0.5 + frame
	var right := opening.center + width * 0.5 - frame
	var low := opening.sill + frame
	var high := opening.top - frame
	var glass_z := t - 0.05
	for pane: Rect2 in [Rect2(left, low, opening.center - left, cross_y - low), Rect2(opening.center, low, right - opening.center, cross_y - low),
			Rect2(left, cross_y, opening.center - left, high - cross_y), Rect2(opening.center, cross_y, right - opening.center, high - cross_y)]:
		if _rng.randf() >= keep:
			continue
		_b.quad(&"glass", xf * Vector3(pane.position.x, pane.position.y, glass_z), xf * Vector3(pane.end.x, pane.position.y, glass_z),
				xf * Vector3(pane.end.x, pane.end.y, glass_z), xf * Vector3(pane.position.x, pane.end.y, glass_z), _rng.randf_range(0.8, 1.1))
	# Fensterläden
	if _style.shutter == &"":
		return
	for side: float in [-1.0, 1.0]:
		if _rng.randf() < 0.22 * float(_damage):
			continue   # abgerissen
		var tilt := 0.0
		var drop := 0.0
		if _rng.randf() < 0.1 + 0.2 * float(_damage):
			tilt = _rng.randf_range(0.05, 0.16) * side   # hängt nur noch an einer Angel
			drop = _rng.randf_range(0.02, 0.08)
		var hinge := Transform3D(Basis(Vector3.BACK, tilt), Vector3(opening.center + side * width * 0.5, opening.top, t + 0.03))
		_b.box(_style.shutter, Vector3(side * 0.22, -height * 0.5 - drop, 0.0), Vector3(0.42, height + 0.06, 0.04), xf * hinge, 1.0, 0, 0.85)
		for bar: float in [0.22, 0.78]:
			_b.box(_style.shutter, Vector3(side * 0.22, -height * bar - drop, 0.025), Vector3(0.4, 0.06, 0.02), xf * hinge, 1.12)


## Türrahmen und zwei nach innen geöffnete Türflügel.
func _dress_door(wall: Wall, opening: Opening) -> void:
	var xf := wall.frame()
	var t := WALL_THICKNESS * 0.5
	var half := opening.width * 0.5
	if _wall_top(wall, opening.center) < opening.top + 0.25:
		return   # Mauer über der Tür eingerissen
	var trim := _trim_material()
	for side: float in [-1.0, 1.0]:
		_b.box(trim, Vector3(opening.center + side * (half - 0.045), opening.top * 0.5, 0.0),
				Vector3(0.09, opening.top, WALL_THICKNESS + 0.06), xf, 1.0, PropMeshBuilder.FACE_BOTTOM)
	_b.box(trim, Vector3(opening.center, opening.top - 0.045, 0.0), Vector3(opening.width - 0.18, 0.09, WALL_THICKNESS + 0.06), xf, 1.0)
	if _damage == Damage.BURNT:
		return
	for side: float in [-1.0, 1.0]:
		if _damage == Damage.SHELLED and _rng.randf() < 0.5:
			continue   # Flügel herausgerissen
		# Angel innen am Türpfosten; der Flügel steht fast rechtwinklig in den Raum
		var angle := deg_to_rad(_rng.randf_range(92.0, 118.0)) * -side
		var hinge := Transform3D(Basis(Vector3.UP, angle), Vector3(opening.center + side * (half - 0.09), 0.0, -t))
		var leaf := half - 0.1
		_b.box(_style.door, Vector3(-side * leaf * 0.5, opening.top * 0.5 + 0.02, 0.0), Vector3(leaf, opening.top - 0.1, 0.05),
				xf * hinge, 1.0, 0, 0.8)
		for bar: float in [0.35, 1.6]:
			_b.box(_style.door, Vector3(-side * leaf * 0.5, bar, 0.035), Vector3(leaf - 0.06, 0.1, 0.02), xf * hinge, 1.15)


# ---------------------------------------------------------------- Dach

## Legt fest, welche Dachfelder noch vorhanden sind.
func _decide_roof_cells() -> void:
	_roof_cells.clear()
	if _damage == Damage.BURNT:
		return
	var half_w := WIDTH * 0.5 + ROOF_OVERHANG
	var half_d := _depth * 0.5 + ROOF_OVERHANG
	var loose: float = [0.0, 0.05, 0.08, 1.0][_damage]
	for side: int in [-1, 1]:
		for i in ROOF_CELLS_X:
			for j in _roof_cells_z:
				var x := float(side) * half_w * (1.0 - (float(i) + 0.5) / float(ROOF_CELLS_X))
				var z := -half_d + 2.0 * half_d * (float(j) + 0.5) / float(_roof_cells_z)
				var roll := _rng.randf()
				if roll < loose:
					continue
				if _damage == Damage.SHELLED:
					var distance := Vector2(x, z).distance_to(_hit)
					if distance < _hit_radius or (distance < _hit_radius + 0.8 and roll < 0.55):
						continue
				if not _roof_opening.has(Vector3i(side, i, j)):
					_roof_cells[Vector3i(side, i, j)] = true


## Eckpunkt des Dachrasters: i = 0 an der Traufe, [constant ROOF_CELLS_X] am First.
func _roof_point(side: int, i: int, j: int) -> Vector3:
	var half_w := WIDTH * 0.5 + ROOF_OVERHANG
	var half_d := _depth * 0.5 + ROOF_OVERHANG
	var ti := float(i) / float(ROOF_CELLS_X)
	var tj := float(j) / float(_roof_cells_z)
	var x := float(side) * half_w * (1.0 - ti)
	var y := roof_height_at(x)
	if i < ROOF_CELLS_X:
		# Altes Dach: hängt zwischen den Sparren leicht durch und ist uneben
		var sag := 0.05 + 0.03 * float(_damage)
		y -= sag * sin(PI * ti) * sin(PI * tj)
		y += (PropRandom.cell_value(i * 2 + side, j, _seed % 811) - 0.5) * 0.05
	return Vector3(x, y, -half_d + 2.0 * half_d * tj)


## Dachhaut aus Feldern: Oberseite, Unterseite und Kanten an Rand und Löchern.
func _build_roof() -> void:
	if _roof_cells.is_empty():
		return
	var thick := Vector3(0.0, _style.roof_thickness, 0.0)
	var half_d := _depth * 0.5 + ROOF_OVERHANG
	var slope := Vector2(WIDTH * 0.5 + ROOF_OVERHANG, RIDGE_HEIGHT).length() / float(ROOF_CELLS_X)
	var edge_key: StringName = _style.roof if _style.roof_thickness > 0.15 else _style.trim
	for side: int in [-1, 1]:
		for i in ROOF_CELLS_X:
			for j in _roof_cells_z:
				if not has_roof_cell(side, i, j):
					continue
				var p00 := _roof_point(side, i, j)
				var p10 := _roof_point(side, i + 1, j)
				var p11 := _roof_point(side, i + 1, j + 1)
				var p01 := _roof_point(side, i, j + 1)
				var tone := 0.97 + 0.06 * PropRandom.cell_value(i + side * 7, j, _seed % 613)
				_b.set_variation(0.42 + 0.16 * PropRandom.cell_value(i + side * 3, j, _seed % 401))
				# u läuft entlang des Firsts, v die Dachschräge hinauf (Ziegelreihen waagerecht)
				if side < 0:
					_b.quad(_style.roof, p00, p01, p11, p10, tone, Vector2(p00.z + half_d, float(i) * slope))
					_b.quad(&"wood_dark", p01 - thick, p00 - thick, p10 - thick, p11 - thick, 0.6)
				else:
					_b.quad(_style.roof, p01, p00, p10, p11, tone, Vector2(half_d - p01.z, float(i) * slope))
					_b.quad(&"wood_dark", p00 - thick, p01 - thick, p11 - thick, p10 - thick, 0.6)
				# Kanten, wo kein Nachbarfeld anschließt
				var center := (p00 + p11) * 0.5
				if not has_roof_cell(side, i - 1, j):
					_roof_edge(edge_key, p00, p01, thick, center)
				var ridge_neighbour := has_roof_cell(-side, i, j) if i == ROOF_CELLS_X - 1 else has_roof_cell(side, i + 1, j)
				if not ridge_neighbour:
					_roof_edge(edge_key, p10, p11, thick, center)
				if not has_roof_cell(side, i, j - 1):
					_roof_edge(edge_key, p00, p10, thick, center)
				if not has_roof_cell(side, i, j + 1):
					_roof_edge(edge_key, p01, p11, thick, center)
	_b.set_variation(0.5)
	# Firstziegel, wo beide Dachseiten anschließen
	var ridge_size := Vector2(0.5, 0.16) if _style.roof_thickness > 0.15 else Vector2(0.3, 0.09)
	for j in _roof_cells_z:
		if has_roof_cell(-1, ROOF_CELLS_X - 1, j) and has_roof_cell(1, ROOF_CELLS_X - 1, j):
			var a := _roof_point(1, ROOF_CELLS_X, j)
			var c := _roof_point(1, ROOF_CELLS_X, j + 1)
			_b.box(_style.roof, (a + c) * 0.5 + Vector3(0.0, ridge_size.y * 0.25, 0.0),
					Vector3(ridge_size.x, ridge_size.y, absf(c.z - a.z) - 0.02), Transform3D.IDENTITY, 0.9, PropMeshBuilder.FACE_BOTTOM)


## Schmale Kante der Dachhaut zwischen a und b, nach außen (weg von [param center]) gerichtet.
func _roof_edge(key: StringName, a: Vector3, b: Vector3, thick: Vector3, center: Vector3) -> void:
	var outward := (a + b) * 0.5 - center
	var normal := (b - a).cross(-thick)
	if normal.dot(outward) >= 0.0:
		_b.quad(key, a, b, b - thick, a - thick, 0.75)
	else:
		_b.quad(key, b, a, a - thick, b - thick, 0.75)


## Dachstuhl: Sparren, Firstbalken und Deckenbalken. Nur wo man hineinsehen
## kann (Loch im Dach oder Ruine); bei der Ruine verkohlt und lückenhaft.
func _build_timbers() -> void:
	if _damage < Damage.SHELLED:
		return
	var burnt := _damage == Damage.BURNT
	var key: StringName = &"charred" if burnt else &"wood_beam"
	var under := _style.roof_thickness + 0.1
	var eave_x := WIDTH * 0.5 - 0.05
	var ridge_y := roof_height_at(0.0) - under
	for j in range(1, _roof_cells_z, 2):
		var z := -(_depth * 0.5 + ROOF_OVERHANG) + 2.0 * (_depth * 0.5 + ROOF_OVERHANG) * float(j) / float(_roof_cells_z)
		for side: float in [-1.0, 1.0]:
			var foot := Vector3(side * eave_x, roof_height_at(eave_x) - under, z)
			var head := Vector3(0.0, ridge_y, z)
			if wall_top_at(foot.x, z, WALL_HEIGHT) < WALL_HEIGHT - 0.4:
				continue   # hier ist die Mauer eingerissen: kein Auflager mehr
			if burnt:
				if _rng.randf() < 0.5:
					continue
				head = foot.lerp(head, _rng.randf_range(0.35, 1.0))   # zum First hin abgebrannt
			elif Vector2(foot.x * 0.5, z).distance_to(_hit) < _hit_radius * 0.7:
				continue
			_beam(key, foot, head, 0.1, 0.15)
	if not burnt:
		_beam(key, Vector3(0.0, ridge_y - 0.04, -_depth * 0.5 + 0.2), Vector3(0.0, ridge_y - 0.04, _depth * 0.5 - 0.2), 0.12, 0.16)
	# Deckenbalken quer durchs Haus
	for z: float in [-2.6, -0.9, 0.9, 2.6]:
		var a := Vector3(-WIDTH * 0.5 + 0.1, WALL_HEIGHT - 0.1, z)
		var c := Vector3(WIDTH * 0.5 - 0.1, WALL_HEIGHT - 0.1, z)
		var a_ok := wall_top_at(a.x, z, WALL_HEIGHT) > WALL_HEIGHT - 0.35
		var c_ok := wall_top_at(c.x, z, WALL_HEIGHT) > WALL_HEIGHT - 0.35
		if burnt and _rng.randf() < 0.35:
			continue
		if a_ok and c_ok and not (burnt and _rng.randf() < 0.4):
			_beam(key, a, c, 0.14, 0.16)
		elif a_ok:
			_beam(key, a, Vector3(_rng.randf_range(-0.6, 1.8), 0.2, z + _rng.randf_range(-0.5, 0.5)), 0.14, 0.16)
		elif c_ok:
			_beam(key, c, Vector3(_rng.randf_range(-1.8, 0.6), 0.2, z + _rng.randf_range(-0.5, 0.5)), 0.14, 0.16)


## Balken mit rechteckigem Querschnitt von [param from] nach [param to].
func _beam(key: StringName, from: Vector3, to: Vector3, width: float, height: float) -> void:
	var along := to - from
	var length := along.length()
	if length < 0.1:
		return
	var x_axis := along / length
	var z_axis := x_axis.cross(Vector3.UP)
	if z_axis.length_squared() < 1e-6:
		z_axis = Vector3.BACK
	z_axis = z_axis.normalized()
	var y_axis := z_axis.cross(x_axis).normalized()
	_b.set_variation(_rng.randf())
	_b.box(key, Vector3.ZERO, Vector3(length, height, width), Transform3D(Basis(x_axis, y_axis, z_axis), (from + to) * 0.5),
			_rng.randf_range(0.85, 1.05))
	_b.set_variation(0.5)


# ---------------------------------------------------------------- Schornstein und Trümmer

## Gemauerter Schornstein innen an der Rückwand, mit Herdsockel und Kranz.
func _build_chimney() -> void:
	var z := -_depth * 0.5 + WALL_THICKNESS + 0.26
	var top := roof_height_at(0.0) + 0.7
	if _damage == Damage.BURNT and _rng.randf() < 0.45:
		top = _rng.randf_range(3.6, 5.2)   # oben abgebrochen
	_b.box(&"chimney", Vector3(0.0, 0.5, z + 0.1), Vector3(1.05, 1.0, 0.72), Transform3D.IDENTITY, 0.95, PropMeshBuilder.FACE_BOTTOM, 0.7)
	_b.box(&"chimney", Vector3(0.0, top * 0.5 + 0.5, z), Vector3(0.62, top - 1.0, 0.52), Transform3D.IDENTITY, 1.0,
			PropMeshBuilder.FACE_BOTTOM, 0.85)
	if top > roof_height_at(0.0):
		_b.box(&"chimney", Vector3(0.0, top + 0.05, z), Vector3(0.76, 0.1, 0.66), Transform3D.IDENTITY, 1.05)
		_b.box(&"void", Vector3(0.0, top + 0.105, z), Vector3(0.36, 0.01, 0.28), Transform3D.IDENTITY, 1.0,
				PropMeshBuilder.FACE_BOTTOM | PropMeshBuilder.FACE_SIDES)


## Schutthaufen, lose Steine und herabgestürzte Balken.
func _build_rubble() -> void:
	var spots: Array[Vector3] = []
	# Am Treffer: ein Haufen innen, einer außen
	var inward := Vector2(_hit.x, _hit.y).normalized()
	spots.append(Vector3(_hit.x - inward.x * 0.9, 0.1, _hit.y - inward.y * 0.9))
	spots.append(Vector3(clampf(_hit.x + inward.x * 0.9, -WIDTH * 0.5 - 0.9, WIDTH * 0.5 + 0.9), 0.0,
			clampf(_hit.y + inward.y * 0.9, -_depth * 0.5 - 0.9, _depth * 0.5 + 0.9)))
	if _damage == Damage.BURNT:
		for i in 5:
			var along_x := _rng.randf() < 0.5
			var sign_value := -1.0 if _rng.randf() < 0.5 else 1.0
			if along_x:
				spots.append(Vector3(_rng.randf_range(-2.0, 2.0), 0.1, sign_value * (_depth * 0.5 - WALL_THICKNESS - 0.5)))
			else:
				spots.append(Vector3(sign_value * (WIDTH * 0.5 - WALL_THICKNESS - 0.5), 0.1, _rng.randf_range(-3.0, 3.0)))
		for i in 3:
			var sign_value := -1.0 if _rng.randf() < 0.5 else 1.0
			spots.append(Vector3(sign_value * (WIDTH * 0.5 + 0.55), 0.0, _rng.randf_range(-3.4, 3.4)))
	var wall_key := _wall_material()
	for spot in spots:
		var radius := _rng.randf_range(0.6, 1.1)
		var height := _rng.randf_range(0.22, 0.42)
		_b.set_variation(_rng.randf())
		_b.blob(&"rubble", Vector3.ZERO, Vector3(radius, height, radius * _rng.randf_range(0.6, 0.95)), _rng, 0.28, 9, 4, 1.0, 0.6, true,
				Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), spot))
		# Lose Mauerbrocken auf und neben dem Haufen
		for k in _rng.randi_range(5, 8):
			var at := spot + Vector3(_rng.randf_range(-radius, radius) * 1.1, _rng.randf_range(0.04, height * 0.8),
					_rng.randf_range(-radius, radius) * 0.9)
			var turn := Basis(Vector3(_rng.randf_range(-1.0, 1.0), 1.0, _rng.randf_range(-1.0, 1.0)).normalized(), _rng.randf() * TAU)
			_b.box(wall_key if k % 2 == 0 else &"rubble", Vector3.ZERO,
					Vector3(_rng.randf_range(0.14, 0.34), _rng.randf_range(0.08, 0.16), _rng.randf_range(0.1, 0.22)),
					Transform3D(turn, at), _rng.randf_range(0.8, 1.1))
	# Herabgestürzte Balken im Haus
	var beams := 5 if _damage == Damage.BURNT else 2
	var beam_key: StringName = &"charred" if _damage == Damage.BURNT else &"wood_beam"
	for i in beams:
		var from := Vector3(_rng.randf_range(-2.2, 2.2), _rng.randf_range(0.14, 0.3), _rng.randf_range(-3.0, 3.0))
		var direction := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(0.0, 0.5), _rng.randf_range(-1.0, 1.0)).normalized()
		var to := from + direction * _rng.randf_range(1.4, 3.0)
		to.x = clampf(to.x, -2.5, 2.5)
		to.z = clampf(to.z, -3.5, 3.5)
		_beam(beam_key, from, to, 0.13, 0.15)
	_b.set_variation(0.5)
