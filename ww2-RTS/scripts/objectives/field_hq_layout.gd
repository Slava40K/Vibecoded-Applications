class_name FieldHQLayout
extends RefCounted
## Grundriss des befestigten Feldquartiers: Haus, Sandsackwälle, Stellungen
## und Plätze der Besatzung.
##
## Entwurf des Nutzers vom 22.12.2026: ein Haus doppelter Länge mit Fahne auf
## dem Dach, Sandsäcke direkt an der Hauswand, ein MG-Nest in einem Loch im
## Dach, darum ein Viereck aus brusthohen Sandsäcken; an der Vorderseite sind
## die Sandsäcke nur halb so hoch, dort stehen ein weiteres MG-Nest und eine
## Panzerabwehrkanone.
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
const HOUSE_BAYS: int = 2
const HOUSE_STYLE: int = 2
const HOUSE_SEED: int = 7
## Drehung des Hauses im Feldquartier: First entlang X, Tür nach Osten.
const HOUSE_YAW: float = PI * 0.5
## Halbe Länge (x) und halbe Breite (z) des Hauses in Metern.
const HOUSE_HALF_LENGTH: float = HouseMeshBuilder.DEPTH * HOUSE_BAYS * 0.5
const HOUSE_HALF_WIDTH: float = HouseMeshBuilder.WIDTH * 0.5
## Höhe des Dachbodens über dem Boden (Oberkante der Mauern).
const ATTIC_HEIGHT: float = HouseMeshBuilder.WALL_HEIGHT
## Dachöffnung für das MG-Nest: Dachseite des Hausmodells (+1 = vorn),
## Felder von der Traufe und entlang des Firsts (jeweils von, bis).
const ROOF_OPENING_SIDE: int = 1
const ROOF_OPENING_EAVE: Vector2i = Vector2i(1, 3)
const ROOF_OPENING_RIDGE: Vector2i = Vector2i(8, 11)
## Halbe Ausdehnung des äußeren Sandsack-Vierecks (x, z) in Metern.
const RING: Vector2 = Vector2(13.5, 9.0)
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
## MG-Nest an der Vorderseite: Mitte (x, z), Radius des Bogens und Lagen.
const NEST_CENTER: Vector2 = Vector2(-7.0, -9.0)
const NEST_RADIUS: float = 2.0
const NEST_LAYERS: int = 4
## Stellung der Panzerabwehrkanone: Ort des Geschützes (es schaut nach −Z)
## und die Lücke im vorderen Wall (x von, bis).
const AT_GUN_POSITION: Vector3 = Vector3(6.0, 0.0, -7.6)
const AT_GUN_BAY: Vector2 = Vector2(4.2, 7.8)
## Fahnenmast auf dem First: Ort entlang des Firsts (x) und Höhe (Meter).
const FLAG_X: float = 4.6
const FLAG_MAST_HEIGHT: float = 4.2
## Abstand eines Deckungsplatzes von der Mitte eines Walls (Meter): einfach
## und mit doppelt dicken unteren Lagen.
const POST_INSET: float = 0.75
const POST_INSET_DOUBLE: float = 1.15
## Schutzwirkung der Sandsäcke (siehe [member CoverPoint.protection]).
const PROTECTION: float = 0.7
## Zahl der Abteilungen der Besatzung (je Abteilung ein Trupp).
const SECTIONS: int = 2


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


## Liefert alle Sandsackwälle: Viereck, Eingang mit Splitterwall, MG-Nest,
## Stellung der Panzerabwehrkanone, Sandsäcke am Haus und die Brüstung des
## Dachnests (ohne Körper).
static func walls() -> Array[Wall]:
	var result: Array[Wall] = []
	var x := RING.x
	var z := RING.y
	# Rückseite mit Eingang, dahinter der Splitterwall
	result.append(_wall(&"BackWest", Vector2(-x, z), Vector2(-GATE_HALF_WIDTH, z), CHEST_LAYERS, 3))
	result.append(_wall(&"BackEast", Vector2(GATE_HALF_WIDTH, z), Vector2(x, z), CHEST_LAYERS, 3))
	result.append(_wall(&"GateScreen", Vector2(-GATE_HALF_WIDTH * 1.5, z - GATE_SCREEN_INSET),
			Vector2(GATE_HALF_WIDTH * 1.5, z - GATE_SCREEN_INSET), CHEST_LAYERS, 0))
	# Seiten
	result.append(_wall(&"West", Vector2(-x, -z), Vector2(-x, z), CHEST_LAYERS, 3))
	result.append(_wall(&"East", Vector2(x, -z), Vector2(x, z), CHEST_LAYERS, 3))
	# Vorderseite: halb so hoch, unterbrochen von MG-Nest und Pak-Stellung
	result.append(_wall(&"FrontWest", Vector2(-x, -z), Vector2(NEST_CENTER.x - NEST_RADIUS, -z), LOW_LAYERS, 2))
	result.append(_wall(&"FrontMiddle", Vector2(NEST_CENTER.x + NEST_RADIUS, -z), Vector2(AT_GUN_BAY.x, -z), LOW_LAYERS, 2))
	result.append(_wall(&"FrontEast", Vector2(AT_GUN_BAY.y, -z), Vector2(x, -z), LOW_LAYERS, 2))
	result.append_array(_nest_walls())
	# Pak-Stellung: niedrige Brustwehr vor dem Rohr, höhere Wangen an den Seiten
	result.append(_wall(&"GunBreastwork", Vector2(AT_GUN_BAY.x, -z), Vector2(AT_GUN_BAY.y, -z), 2, 0))
	for side_x: float in [AT_GUN_BAY.x, AT_GUN_BAY.y]:
		result.append(_wall(StringName("GunWing%s" % ("West" if side_x == AT_GUN_BAY.x else "East")),
				Vector2(side_x, -z + 0.3), Vector2(side_x, -z + 2.4), NEST_LAYERS, 0, Vector2(AT_GUN_POSITION.x, AT_GUN_POSITION.z)))
	result.append_array(_skirt_walls())
	result.append_array(_roof_nest_walls())
	return result


## Liefert die Plätze der festen Besatzung, je Abteilung in der Reihenfolge,
## in der sie besetzt werden. Abteilung 0: MG-Nest vorn und Bedienung der
## Panzerabwehrkanone. Abteilung 1: MG-Nest im Dach und Brustwehr.
static func posts() -> Array[Post]:
	var front := Vector3.FORWARD
	var crew := AtGunBlueprint.for_kind(AtGunBlueprint.Kind.PAK40).crew_posts
	var roof_z := -1.55
	var sentry_z := -RING.y + POST_INSET_DOUBLE
	return [
		_post(&"FrontNestMg", Vector3(NEST_CENTER.x, 0.0, NEST_CENTER.y - NEST_RADIUS + 0.85), front, Role.MACHINE_GUN, 0),
		_post(&"FrontNestLoader", Vector3(NEST_CENTER.x + 0.85, 0.0, NEST_CENTER.y - NEST_RADIUS + 1.15), front, Role.RIFLE, 0),
		_post(&"GunCrew0", AT_GUN_POSITION + crew[0], front, Role.GUN_CREW, 0),
		_post(&"GunCrew1", AT_GUN_POSITION + crew[1], front, Role.GUN_CREW, 0),
		_post(&"RoofNestMg", Vector3(0.0, ATTIC_HEIGHT, roof_z), front, Role.MACHINE_GUN, 1),
		_post(&"RoofNestLoader", Vector3(0.8, ATTIC_HEIGHT, roof_z + 0.2), front, Role.RIFLE, 1),
		_post(&"BreastworkMiddle", Vector3(-1.5, 0.0, sentry_z), front, Role.RIFLE, 1),
		_post(&"BreastworkEast", Vector3(10.5, 0.0, sentry_z), front, Role.RIFLE, 1),
	]


## Liefert die freien Deckungsplätze hinter den Wällen (für Trupps, die das
## Feldquartier verstärken): Brustwehr vorn, Seiten und Rückseite.
static func cover_spots() -> Array[Post]:
	var result: Array[Post] = []
	var front_z := -RING.y + POST_INSET_DOUBLE
	for x: float in [-11.5, 1.5, 3.0, 12.0]:
		result.append(_post(StringName("Front%d" % result.size()), Vector3(x, 0.0, front_z), Vector3.FORWARD, Role.RIFLE, -1))
	for side: float in [-1.0, 1.0]:
		for z: float in [-6.0, -2.0, 2.0, 6.0]:
			var spot := _post(StringName("Side%d" % result.size()), Vector3(side * (RING.x - POST_INSET_DOUBLE), 0.0, z),
					Vector3(side, 0.0, 0.0), Role.RIFLE, -1)
			spot.standing = true
			result.append(spot)
	for x: float in [-10.0, -6.0, 6.0, 10.0]:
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
static func roof_opening() -> Rect2:
	var half_w := HouseMeshBuilder.WIDTH * 0.5 + HouseMeshBuilder.ROOF_OVERHANG
	var half_d := HOUSE_HALF_LENGTH + HouseMeshBuilder.ROOF_OVERHANG
	var cells_z := float(HouseMeshBuilder.ROOF_CELLS_Z * HOUSE_BAYS)
	var cells_x := float(HouseMeshBuilder.ROOF_CELLS_X)
	var x0 := -half_d + 2.0 * half_d * float(ROOF_OPENING_RIDGE.x) / cells_z
	var x1 := -half_d + 2.0 * half_d * float(ROOF_OPENING_RIDGE.y + 1) / cells_z
	var z_eave := -half_w * (1.0 - float(ROOF_OPENING_EAVE.x) / cells_x)
	var z_ridge := -half_w * (1.0 - float(ROOF_OPENING_EAVE.y + 1) / cells_x)
	return Rect2(x0, z_eave, x1 - x0, z_ridge - z_eave)


## Liefert den Quader, der das ganze Feldquartier umschließt (lokal), z. B.
## um die Wegfindung an dieser Stelle neu zu rechnen.
static func bounds() -> AABB:
	var margin := NEST_RADIUS + 1.5
	return AABB(Vector3(-RING.x - margin, -1.0, -RING.y - margin),
			Vector3((RING.x + margin) * 2.0, ATTIC_HEIGHT + HouseMeshBuilder.RIDGE_HEIGHT + FLAG_MAST_HEIGHT + 2.0, (RING.y + margin) * 2.0))


## Das MG-Nest vorn: ein Halbkreis aus kurzen Wällen, in der Mitte eine
## Scharte (eine Lage niedriger).
static func _nest_walls() -> Array[Wall]:
	var result: Array[Wall] = []
	var steps := 6
	for k in steps:
		var a0 := PI + PI * float(k) / float(steps)
		var a1 := PI + PI * float(k + 1) / float(steps)
		var from := NEST_CENTER + Vector2(cos(a0), sin(a0)) * NEST_RADIUS
		var to := NEST_CENTER + Vector2(cos(a1), sin(a1)) * NEST_RADIUS
		var is_notch := k == 2 or k == 3
		result.append(_wall(StringName("Nest%d" % k), from, to, NEST_LAYERS - (1 if is_notch else 0), 0, NEST_CENTER))
	return result


## Die Sandsäcke direkt an der Hauswand, mit Lücke vor der Tür am Ostgiebel.
## Sie haben keinen eigenen Körper: Die Hauswand dahinter sperrt bereits.
static func _skirt_walls() -> Array[Wall]:
	var x := HOUSE_HALF_LENGTH + SKIRT_GAP
	var z := HOUSE_HALF_WIDTH + SKIRT_GAP
	var door := HouseMeshBuilder.DOOR_WIDTH * 0.5 + 0.3
	var result: Array[Wall] = [
		_wall(&"SkirtFront", Vector2(-x, -z), Vector2(x, -z), SKIRT_LAYERS, 0),
		_wall(&"SkirtBack", Vector2(-x, z), Vector2(x, z), SKIRT_LAYERS, 0),
		_wall(&"SkirtWest", Vector2(-x, -z), Vector2(-x, z), SKIRT_LAYERS, 0),
		_wall(&"SkirtEastNorth", Vector2(x, -z), Vector2(x, -door), SKIRT_LAYERS, 0),
		_wall(&"SkirtEastSouth", Vector2(x, door), Vector2(x, z), SKIRT_LAYERS, 0),
	]
	for wall in result:
		wall.solid = false
	return result


## Die Brüstung des MG-Nests im Dach: vorn an der Unterkante der Öffnung,
## an den Seiten mit der Dachschräge ansteigend. Ohne Körper, damit das MG
## frei über sie hinweg schießt.
static func _roof_nest_walls() -> Array[Wall]:
	var opening := roof_opening()
	var x0 := opening.position.x + 0.28
	var x1 := opening.end.x - 0.28
	var front := opening.position.y + 0.36
	var inside := Vector2(0.0, -1.0)
	var result: Array[Wall] = [
		_wall(&"RoofNestFront", Vector2(x0, front), Vector2(x1, front), 4, 0, inside),
	]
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
static func _post(post_name: StringName, position: Vector3, facing: Vector3, role: Role, section: int) -> Post:
	var post := Post.new()
	post.name = post_name
	post.position = position
	post.facing = facing
	post.role = role
	post.section = section
	return post
