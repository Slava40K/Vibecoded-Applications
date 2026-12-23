class_name FieldHQLayout
extends RefCounted
## Grundriss des befestigten Feldquartiers: Haus, Sandsackwälle, Stellungen
## und Plätze der Besatzung.
##
## Entwurf des Nutzers vom 22.12.2026, vergrößert am 23.12.2026: ein langes Haus
## mit zwei Flügeln und Fahne auf dem Dach, Sandsäcke direkt an der Hauswand,
## zwei MG-Nester im Dach, darum ein Viereck aus brusthohen Sandsäcken (vorn
## halb so hoch) mit vier MG-Nestern, an den vorderen Ecken zwei erhöhte
## Drehstände für Panzerabwehrkanonen, außen herum Stacheldraht.
##
## Diese Klasse ist die [b]gemeinsame Quelle[/b] für die Optik
## ([FieldHQVisual], Graphics-Modelling) und für Kollision, Deckung und
## Besatzung ([HQFortification], [HQDefenseBuilder], Gameplay-Logic): Beide
## lesen dieselben Wälle und Plätze, damit Bild und Spielwelt nie
## auseinanderlaufen. Sie wird nie instanziiert.
##
## Koordinaten: lokal im Feldquartier, 1 Einheit = 1 m. Vorn (zum Feind) ist
## −Z, der Eingang liegt hinten (+Z). Das Haus steht quer: Sein First läuft
## entlang X, die Tür ist am Ostgiebel (+X).

## Rolle eines Platzes der Besatzung.
enum Role {
	MACHINE_GUN,  ## MG-Schütze im Nest
	GUN_CREW,     ## Bedienung der Panzerabwehrkanone
	RIFLE,        ## Schütze an der Brustwehr oder zweiter Mann im Nest
}

## Länge des Hauses in Abschnitten ([method HouseMeshBuilder.with_length]),
## Bauweise ([method HouseStyle.all], 2 = Backstein) und Startwert des Modells.
const HOUSE_BAYS: int = 3
const HOUSE_STYLE: int = 2
const HOUSE_SEED: int = 7
## Drehung des Hauses im Feldquartier: First entlang X, Tür nach Osten.
const HOUSE_YAW: float = PI * 0.5
## Halbe Länge (x) und halbe Breite (z) des Hauses in Metern.
const HOUSE_HALF_LENGTH: float = HouseMeshBuilder.DEPTH * HOUSE_BAYS * 0.5
const HOUSE_HALF_WIDTH: float = HouseMeshBuilder.WIDTH * 0.5
## Höhe des Dachbodens über dem Boden (Oberkante der Mauern).
const ATTIC_HEIGHT: float = HouseMeshBuilder.WALL_HEIGHT
## Dachöffnungen für die MG-Nester: Dachseite des Hausmodells (+1 = vorn),
## Felder von der Traufe und entlang des Firsts (jeweils von, bis).
const ROOF_OPENING_SIDE: int = 1
const ROOF_OPENING_EAVE: Vector2i = Vector2i(1, 3)
const ROOF_OPENINGS_RIDGE: Array[Vector2i] = [Vector2i(7, 10), Vector2i(19, 22)]
## Zwei Flügel nach hinten (je ein normales Haus, First entlang Z): Mitte (x, z).
const WINGS: Array[Vector2] = [Vector2(-9.0, 4.4), Vector2(9.0, 4.4)]
## Halbe Ausdehnung des äußeren Sandsack-Vierecks (x, z) in Metern.
const RING: Vector2 = Vector2(22.0, 17.0)
## Maße eines Sandsacks im Wall: Abstand in der Lage, Höhe einer Lage, Tiefe.
const BAG_SPACING: float = 0.6
const LAYER_HEIGHT: float = 0.288
const BAG_DEPTH: float = 0.56
## Versatz der zweiten Reihe bei doppelt dicken Lagen (Meter, nach innen).
const DOUBLE_OFFSET: float = 0.45
## Lagen: brusthoch (Seiten, Rückseite), halb so hoch (Vorderseite), am Haus.
const CHEST_LAYERS: int = 5
const LOW_LAYERS: int = 3
const SKIRT_LAYERS: int = 3
## Abstand der Sandsäcke am Haus von der Hauswand (Meter).
const SKIRT_GAP: float = 0.34
## Halbe Breite des Eingangs in der Rückseite und Abstand des Splitterwalls
## dahinter (Meter).
const GATE_HALF_WIDTH: float = 1.8
const GATE_SCREEN_INSET: float = 2.4
## MG-Nester am Ring: je Mitte (x, z) und Richtung nach außen (x, z); dazu Radius
## des Bogens und Lagen.
const NESTS: Array[Vector4] = [Vector4(-7.0, -17.0, 0.0, -1.0), Vector4(7.0, -17.0, 0.0, -1.0), Vector4(-22.0, 3.0, -1.0, 0.0), Vector4(22.0, 3.0, 1.0, 0.0)]
const NEST_RADIUS: float = 2.2
const NEST_LAYERS: int = 4
## Erhöhte runde Geschützstände an den vorderen Ecken: Das Geschütz sieht über
## die Bodenwellen vor dem Feldquartier und dreht sich im ganzen Kreis.
const PLATFORM_LAYERS: int = 5
const PLATFORM_HEIGHT: float = 1.44
const PLATFORM_RADIUS: float = 4.2
const PLATFORM_SEGMENTS: int = 14
const AT_GUN_POSITIONS: Array[Vector3] = [Vector3(-20.5, PLATFORM_HEIGHT, -15.5), Vector3(20.5, PLATFORM_HEIGHT, -15.5)]
## Drahtverhau um den äußeren Ring: halbe Ausdehnung (x, z), abgeschrägte Ecken,
## halbe Breite der Lücke hinten und höchste Länge eines Abschnitts ([BarbedWire]).
const WIRE: Vector2 = Vector2(26.0, 21.0)
const WIRE_CHAMFER: float = 3.0
const WIRE_GATE_HALF: float = 2.6
const WIRE_SECTION: float = 5.2
## Einnahmebereich: halbe Ausdehnung (x, z), reicht bis an die Innenseite des Drahts.
const ZONE: Vector2 = Vector2(25.0, 20.0)
## Fahnenmast auf dem First: Ort entlang des Firsts (x) und Höhe (Meter).
const FLAG_X: float = 0.0
const FLAG_MAST_HEIGHT: float = 6.0
## Abstand eines Deckungsplatzes von der Mitte eines Walls (Meter): einfach
## und mit doppelt dicken unteren Lagen.
const POST_INSET: float = 0.75
const POST_INSET_DOUBLE: float = 1.15
## Schutzwirkung der Sandsäcke (siehe [member CoverPoint.protection]).
const PROTECTION: float = 0.7
## Zahl der Abteilungen der Besatzung (je Abteilung ein Trupp).
const SECTIONS: int = 6


## Ein gerader Sandsackwall.
class Wall:
	extends RefCounted
	## Name (für Knoten und Tests).
	var name: StringName = &""
	## Anfang und Ende der Mittellinie am Fuß des Walls.
	var from: Vector3 = Vector3.ZERO
	var to: Vector3 = Vector3.ZERO
	## Zahl der Lagen und wie viele der unteren Lagen doppelt dick sind.
	var layers: int = 3
	var double_layers: int = 0
	## Waagerechte Richtung zur geschützten Seite (dort liegt die zweite Reihe).
	var inward: Vector3 = Vector3.BACK
	## Hat der Wall einen Körper (sperrt Sicht, Kugeln und Wege)?
	var solid: bool = true

	## Liefert die Länge des Walls in Metern.
	func length() -> float:
		return from.distance_to(to)

	## Liefert die Höhe des Walls in Metern.
	func height() -> float:
		return float(layers) * FieldHQLayout.LAYER_HEIGHT

	## Liefert die Richtung des Walls (normiert).
	func direction() -> Vector3:
		return (to - from).normalized()


## Ein Platz der Besatzung oder ein freier Deckungsplatz.
class Post:
	extends RefCounted
	## Name (für Knoten und Tests).
	var name: StringName = &""
	## Ort (Füße des Soldaten) und Richtung zum Feind.
	var position: Vector3 = Vector3.ZERO
	var facing: Vector3 = Vector3.FORWARD
	## Aufgabe am Platz.
	var role: Role = Role.RIFLE
	## Abteilung der Besatzung (0 … [constant SECTIONS] − 1); −1 = freier
	## Deckungsplatz ohne feste Besatzung.
	var section: int = -1
	## Hohe Deckung (stehend hinter dem brusthohen Wall) statt niedriger.
	var standing: bool = false


## Liefert alle Sandsackwälle: Viereck, Eingang mit Splitterwall, MG-Nester,
## Geschützstände, Sandsäcke am Haus und die Brüstungen der Dachnester (ohne Körper).
static func walls() -> Array[Wall]:
	var result: Array[Wall] = []
	var x := RING.x
	var z := RING.y
	# Rückseite mit Eingang, dahinter der Splitterwall
	result.append(_wall(&"BackWest", Vector2(-x, z), Vector2(-GATE_HALF_WIDTH, z), CHEST_LAYERS, 3))
	result.append(_wall(&"BackEast", Vector2(GATE_HALF_WIDTH, z), Vector2(x, z), CHEST_LAYERS, 3))
	result.append(_wall(&"GateScreen", Vector2(-GATE_HALF_WIDTH * 1.5, z - GATE_SCREEN_INSET),
			Vector2(GATE_HALF_WIDTH * 1.5, z - GATE_SCREEN_INSET), CHEST_LAYERS, 0))
	# Seiten und Front enden an den Geschützständen, unterbrochen von den MG-Nestern
	var reach := sqrt(PLATFORM_RADIUS * PLATFORM_RADIUS - 2.25)
	for side: float in [-1.0, 1.0]:
		var label := "West" if side < 0.0 else "East"
		var nest_z := NESTS[2].y
		result.append(_wall(StringName(label + "Front"), Vector2(side * x, AT_GUN_POSITIONS[0].z + reach), Vector2(side * x, nest_z - NEST_RADIUS), CHEST_LAYERS, 3))
		result.append(_wall(StringName(label + "Back"), Vector2(side * x, nest_z + NEST_RADIUS), Vector2(side * x, z), CHEST_LAYERS, 3))
		result.append(_wall(StringName("Front" + label), Vector2(side * (absf(AT_GUN_POSITIONS[0].x) - reach), -z), Vector2(side * (NESTS[1].x + NEST_RADIUS), -z), LOW_LAYERS, 2))
	result.append(_wall(&"FrontMiddle", Vector2(NESTS[0].x + NEST_RADIUS, -z), Vector2(NESTS[1].x - NEST_RADIUS, -z), LOW_LAYERS, 2))
	result.append_array(_nest_walls())
	result.append_array(_platform_walls())
	result.append_array(_skirt_walls())
	result.append_array(_roof_nest_walls())
	return result


## Liefert die Plätze der festen Besatzung, je Abteilung in der Reihenfolge,
## in der sie besetzt werden: 0 und 1 MG-Nest vorn und ein Geschütz, 2 und 3
## MG-Nest und Wall der Flanke, 4 und 5 Dachnest, Brustwehr und Eingang.
static func posts() -> Array[Post]:
	var front := Vector3.FORWARD
	var crew := AtGunBlueprint.for_kind(AtGunBlueprint.Kind.PAK40).crew_posts
	var sentry_z := -RING.y + POST_INSET_DOUBLE
	var result: Array[Post] = []
	# Abteilungen 0 bis 3: je ein MG-Nest am Ring; 0 und 1 dazu die Geschütze, 2 und 3 die Flanken
	for i in NESTS.size():
		var out := Vector3(NESTS[i].z, 0.0, NESTS[i].w)
		var center := Vector3(NESTS[i].x, 0.0, NESTS[i].y)
		var across := out.cross(Vector3.UP)
		result.append(_post(StringName("Nest%dMg" % i), center + out * (NEST_RADIUS - 0.85), out, Role.MACHINE_GUN, i))
		result.append(_post(StringName("Nest%dLoader" % i), center + out * (NEST_RADIUS - 1.15) + across * 0.85, out, Role.RIFLE, i))
		for k in 2:
			if i < AT_GUN_POSITIONS.size():
				result.append(_post(StringName("Gun%dCrew%d" % [i, k]), AT_GUN_POSITIONS[i] + crew[k], front, Role.GUN_CREW, i))
			else:
				result.append(_post(StringName("Flank%d_%d" % [i, k]), Vector3(out.x * (RING.x - POST_INSET_DOUBLE), 0.0, -5.0 + 15.0 * k), out, Role.RIFLE, i, true))
	# Abteilungen 4 und 5: MG-Nester im Dach, Brustwehr vorn und Eingang hinten
	for i in ROOF_OPENINGS_RIDGE.size():
		var opening := roof_opening(i)
		var x := opening.get_center().x
		var section := NESTS.size() + i
		var side := -1.0 if x < 0.0 else 1.0
		result.append(_post(StringName("Roof%dMg" % i), Vector3(x, ATTIC_HEIGHT, -1.55), front, Role.MACHINE_GUN, section))
		result.append(_post(StringName("Roof%dLoader" % i), Vector3(x + 0.8, ATTIC_HEIGHT, -1.35), front, Role.RIFLE, section))
		result.append(_post(StringName("Breastwork%d" % i), Vector3(side * 2.5, 0.0, sentry_z), front, Role.RIFLE, section))
		result.append(_post(StringName("Gate%d" % i), Vector3(side * 4.0, 0.0, RING.y - POST_INSET_DOUBLE), Vector3.BACK, Role.RIFLE, section, true))
	return result


## Liefert die freien Deckungsplätze hinter den Wällen (für Trupps, die das
## Feldquartier verstärken): Brustwehr vorn, Seiten und Rückseite.
static func cover_spots() -> Array[Post]:
	var result: Array[Post] = []
	var front_z := -RING.y + POST_INSET_DOUBLE
	for x: float in [-14.0, -11.0, 0.0, 11.0, 14.0]:
		result.append(_post(StringName("Front%d" % result.size()), Vector3(x, 0.0, front_z), Vector3.FORWARD, Role.RIFLE, -1))
	for side: float in [-1.0, 1.0]:
		for z: float in [-8.0, -2.0, 7.0, 13.0]:
			var spot := _post(StringName("Side%d" % result.size()), Vector3(side * (RING.x - POST_INSET_DOUBLE), 0.0, z),
					Vector3(side, 0.0, 0.0), Role.RIFLE, -1)
			spot.standing = true
			result.append(spot)
	for x: float in [-18.0, -13.0, -8.0, 8.0, 13.0, 18.0]:
		var spot := _post(StringName("Back%d" % result.size()), Vector3(x, 0.0, RING.y - POST_INSET_DOUBLE), Vector3.BACK, Role.RIFLE, -1)
		spot.standing = true
		result.append(spot)
	return result


## Liefert die Plätze der Abteilung [param section] in Besetzungsreihenfolge.
static func posts_of(section: int) -> Array[Post]:
	var result: Array[Post] = []
	for post in posts():
		if post.section == section:
			result.append(post)
	return result


## Liefert die Höhe der Dachfläche über dem Boden an der Stelle [param z]
## (quer zum First; 0 = First).
static func roof_height_at(z: float) -> float:
	return HouseMeshBuilder.roof_height_at(z)


## Liefert die Kanten der Dachöffnung im Feldquartier: [code]position[/code]
## = (x, z) der Ecke vorn links, [code]size[/code] = Ausdehnung in x und z.
static func roof_opening(index: int) -> Rect2:
	var half_w := HouseMeshBuilder.WIDTH * 0.5 + HouseMeshBuilder.ROOF_OVERHANG
	var half_d := HOUSE_HALF_LENGTH + HouseMeshBuilder.ROOF_OVERHANG
	var cells_z := float(HouseMeshBuilder.ROOF_CELLS_Z * HOUSE_BAYS)
	var cells_x := float(HouseMeshBuilder.ROOF_CELLS_X)
	var x0 := -half_d + 2.0 * half_d * float(ROOF_OPENINGS_RIDGE[index].x) / cells_z
	var x1 := -half_d + 2.0 * half_d * float(ROOF_OPENINGS_RIDGE[index].y + 1) / cells_z
	var z_eave := -half_w * (1.0 - float(ROOF_OPENING_EAVE.x) / cells_x)
	var z_ridge := -half_w * (1.0 - float(ROOF_OPENING_EAVE.y + 1) / cells_x)
	return Rect2(x0, z_eave, x1 - x0, z_ridge - z_eave)


## Liefert den Quader, der das ganze Feldquartier umschließt (lokal), z. B.
## um die Wegfindung an dieser Stelle neu zu rechnen.
static func bounds() -> AABB:
	var margin := WIRE.x - RING.x + 1.0
	return AABB(Vector3(-RING.x - margin, -1.0, -RING.y - margin),
			Vector3((RING.x + margin) * 2.0, ATTIC_HEIGHT + HouseMeshBuilder.RIDGE_HEIGHT + FLAG_MAST_HEIGHT + 2.0, (RING.y + margin) * 2.0))


## Die MG-Nester am Ring: je ein Halbkreis aus kurzen Wällen, in der Mitte eine
## Scharte (eine Lage niedriger).
static func _nest_walls() -> Array[Wall]:
	var result: Array[Wall] = []
	var steps := 6
	for i in NESTS.size():
		var center := Vector2(NESTS[i].x, NESTS[i].y)
		var middle := Vector2(NESTS[i].z, NESTS[i].w).angle()
		for k in steps:
			var from := center + Vector2.from_angle(middle - PI * 0.5 + PI * float(k) / float(steps)) * NEST_RADIUS
			var to := center + Vector2.from_angle(middle - PI * 0.5 + PI * float(k + 1) / float(steps)) * NEST_RADIUS
			var is_notch := k == 2 or k == 3
			result.append(_wall(StringName("Nest%d_%d" % [i, k]), from, to, NEST_LAYERS - (1 if is_notch else 0), 0, center))
	return result


## Die runden Stützmauern der Geschützstände: 5 Lagen bis zur Standfläche, 2 darüber
## als Brustwehr. Zum Hof hin bleibt die Brustwehr für die Rampe offen.
static func _platform_walls() -> Array[Wall]:
	var result: Array[Wall] = []
	for gun in AT_GUN_POSITIONS:
		var center := Vector2(gun.x, gun.z)
		var ramp := ramp_direction(gun)
		for k in PLATFORM_SEGMENTS:
			var a := ramp.angle() + TAU * (float(k) - 1.0) / float(PLATFORM_SEGMENTS)
			var from := center + Vector2.from_angle(a) * PLATFORM_RADIUS
			var to := center + Vector2.from_angle(a + TAU / float(PLATFORM_SEGMENTS)) * PLATFORM_RADIUS
			result.append(_wall(StringName("Platform%s_%d" % ["West" if gun.x < 0.0 else "East", k]), from, to,
					PLATFORM_LAYERS + (0 if k < 2 else 2), PLATFORM_LAYERS, center))
	return result


## Liefert die waagerechte Richtung (x, z), in der die Rampe eines Geschützstands in den Hof führt.
static func ramp_direction(gun: Vector3) -> Vector2:
	return Vector2(-signf(gun.x), 1.0).normalized()


## Maße der Rampe (Länge, Dicke, Breite) und ihre Lage am Geschützstand [param gun].
const RAMP_SIZE: Vector3 = Vector3(4.2, 0.12, 2.4)

static func ramp_frame(gun: Vector3) -> Transform3D:
	var flat := ramp_direction(gun)
	var run := sqrt(RAMP_SIZE.x * RAMP_SIZE.x - PLATFORM_HEIGHT * PLATFORM_HEIGHT)
	var top := Vector3(gun.x + flat.x * PLATFORM_RADIUS, PLATFORM_HEIGHT, gun.z + flat.y * PLATFORM_RADIUS)
	var foot := top + Vector3(flat.x * run, -PLATFORM_HEIGHT, flat.y * run)
	var along := (foot - top).normalized()
	var across := along.cross(Vector3.UP).normalized()
	return Transform3D(Basis(along, across.cross(along), across), (top + foot) * 0.5)


## Liefert die Abschnitte des Drahtverhaus: im Uhrzeigersinn von der Lücke hinten
## bis wieder zur Lücke, jeder höchstens [constant WIRE_SECTION] lang.
static func wire_sections() -> Array[Wall]:
	var x := WIRE.x
	var z := WIRE.y
	var c := WIRE_CHAMFER
	var line := PackedVector2Array([Vector2(-WIRE_GATE_HALF, z), Vector2(-x + c, z), Vector2(-x, z - c), Vector2(-x, -z + c),
			Vector2(-x + c, -z), Vector2(x - c, -z), Vector2(x, -z + c), Vector2(x, z - c), Vector2(x - c, z), Vector2(WIRE_GATE_HALF, z)])
	var result: Array[Wall] = []
	for i in line.size() - 1:
		var count := ceili(line[i].distance_to(line[i + 1]) / WIRE_SECTION)
		for k in count:
			result.append(_wall(&"Wire", line[i].lerp(line[i + 1], float(k) / count), line[i].lerp(line[i + 1], float(k + 1) / count), 0, 0))
	return result


## Die Sandsäcke direkt an der Hauswand, mit Lücke vor der Tür am Ostgiebel.
## Sie haben keinen eigenen Körper: Die Hauswand dahinter sperrt bereits.
static func _skirt_walls() -> Array[Wall]:
	var x := HOUSE_HALF_LENGTH + SKIRT_GAP
	var z := HOUSE_HALF_WIDTH + SKIRT_GAP
	var door := HouseMeshBuilder.DOOR_WIDTH * 0.5 + 0.3
	var wing := WINGS[1]
	var end := wing.y + HouseMeshBuilder.DEPTH * 0.5 + SKIRT_GAP
	var court := wing.x - HOUSE_HALF_WIDTH - SKIRT_GAP
	var result: Array[Wall] = [
		_wall(&"SkirtFront", Vector2(-x, -z), Vector2(x, -z), SKIRT_LAYERS, 0),
		_wall(&"SkirtWest", Vector2(-x, -z), Vector2(-x, end), SKIRT_LAYERS, 0),
		_wall(&"SkirtEastNorth", Vector2(x, -z), Vector2(x, -door), SKIRT_LAYERS, 0),
		_wall(&"SkirtEastSouth", Vector2(x, door), Vector2(x, end), SKIRT_LAYERS, 0),
		_wall(&"SkirtCourt", Vector2(-court, z), Vector2(court, z), SKIRT_LAYERS, 0),
	]
	for side: float in [-1.0, 1.0]:
		result.append(_wall(&"SkirtWingInner", Vector2(side * court, z), Vector2(side * court, end), SKIRT_LAYERS, 0))
		result.append(_wall(&"SkirtWingEndOuter", Vector2(side * x, end), Vector2(side * (wing.x + door), end), SKIRT_LAYERS, 0))
		result.append(_wall(&"SkirtWingEndInner", Vector2(side * (wing.x - door), end), Vector2(side * court, end), SKIRT_LAYERS, 0))
	for wall in result:
		wall.solid = false
	return result


## Die Brüstungen der MG-Nester im Dach: vorn an der Unterkante der Öffnung,
## an den Seiten mit der Dachschräge ansteigend. Ohne Körper, damit das MG
## frei über sie hinweg schießt.
static func _roof_nest_walls() -> Array[Wall]:
	var result: Array[Wall] = []
	for i in ROOF_OPENINGS_RIDGE.size():
		var opening := roof_opening(i)
		var x0 := opening.position.x + 0.28
		var x1 := opening.end.x - 0.28
		var front := opening.position.y + 0.36
		var inside := Vector2((x0 + x1) * 0.5, -1.0)
		result.append(_wall(&"RoofNestFront", Vector2(x0, front), Vector2(x1, front), 4, 0, inside))
		for side_x: float in [x0, x1]:
			result.append(_wall(&"RoofNestSideLow", Vector2(side_x, front + 0.3), Vector2(side_x, front + 0.9), 5, 0, inside))
			result.append(_wall(&"RoofNestSideHigh", Vector2(side_x, front + 0.9), Vector2(side_x, front + 1.5), 6, 0, inside))
	for wall in result:
		wall.solid = false
		wall.from.y = ATTIC_HEIGHT
		wall.to.y = ATTIC_HEIGHT
	return result


## Legt einen Wall von [param from] nach [param to] (x, z) an. Die geschützte
## Seite ist die, auf der [param inside] liegt (Vorgabe: die Mitte).
static func _wall(wall_name: StringName, from: Vector2, to: Vector2, layers: int, double_layers: int,
		inside: Vector2 = Vector2.ZERO) -> Wall:
	var wall := Wall.new()
	wall.name = wall_name
	wall.from = Vector3(from.x, 0.0, from.y)
	wall.to = Vector3(to.x, 0.0, to.y)
	wall.layers = layers
	wall.double_layers = double_layers
	var normal := Vector3(-(to.y - from.y), 0.0, to.x - from.x).normalized()
	var middle := (from + to) * 0.5
	var to_inside := Vector3(inside.x - middle.x, 0.0, inside.y - middle.y)
	wall.inward = normal if normal.dot(to_inside) >= 0.0 else -normal
	return wall


## Legt einen Platz an.
static func _post(post_name: StringName, position: Vector3, facing: Vector3, role: Role, section: int, standing: bool = false) -> Post:
	var post := Post.new()
	post.name = post_name
	post.position = position
	post.facing = facing
	post.role = role
	post.section = section
	post.standing = standing
	return post
