class_name HQFortification
extends Node3D
## Die Befestigung eines Feldquartiers in der Spielwelt: Körper von Haus und
## Sandsackwällen, Deckungsplätze und die Panzerabwehrkanone (Gameplay-Logic).
##
## Das Bild dazu zeichnet [FieldHQVisual]; beide lesen denselben Grundriss
## ([FieldHQLayout]). Diese Klasse sorgt dafür, dass man die Befestigung auch
## spürt: Mauern und Wälle sperren Sicht, Kugeln und Wege, hinter den Wällen
## liegen Deckungsplätze, im Dachstuhl trägt ein Boden das MG-Nest, und an
## der Vorderseite steht die Panzerabwehrkanone der Partei.
##
## Aufbau (entsteht beim Betreten der Szene):
## [codeblock]
## HQFortification (Node3D, Gruppe "hq_fortifications")
## ├─ House (StaticBody3D)      Mauern mit Fenstern und Tür, Dachboden; Stein
## ├─ Sandbags (StaticBody3D)   ein Kasten je Wall; Gruppe "sandbags" (Erde)
## ├─ Posts                     Plätze der Besatzung und freie Deckung (CoverPoint)
## ├─ AtGun0, AtGun1            Pak 40 bzw. ZiS-3 auf erhöhten Ständen, drehen sich im Kreis
## └─ Wire … (BarbedWire)       Drahtverhau um den Ring, Lücke am Eingang hinten
## [/codeblock]
## Der Knoten gehört unter die Wegfindung ([NavRegion]), damit die Wege um
## Haus und Wälle herumführen; [method announce] meldet die neue Geometrie.
## Aufgestellt wird er vom [HQDefenseBuilder].
##
## Das Haus steht nicht in der Gruppe [code]buildings[/code]: Es ist kein
## Haus, das Trupps über die Oberfläche besetzen.

## Szenengruppe aller Befestigungen.
const GROUP: StringName = &"hq_fortifications"
## Dicke des Dachbodens in Metern.
const ATTIC_THICKNESS: float = 0.1
## Schutzwirkung eines Fensterplatzes im Haus (wie in [code]house.tscn[/code]).
const WINDOW_PROTECTION: float = 0.8

## Partei des Feldquartiers.
var faction: Faction.Id = Faction.Id.GERMAN

## Körper von Haus und Wällen.
var _house: StaticBody3D
var _sandbags: StaticBody3D
## Die Panzerabwehrkanonen.
var _at_guns: Array[AntiTankGun] = []
## Deckungsplätze nach Name des Platzes im Grundriss.
var _covers: Dictionary = {}


## Erzeugt die Befestigung für die Partei [param owner_faction]
## (Fabrikmethode). Sie muss danach noch in die Szene gehängt und wie das
## Feldquartier ausgerichtet werden.
static func create(owner_faction: Faction.Id) -> HQFortification:
	var fortification := HQFortification.new()
	fortification.name = "HQFortification"
	fortification.faction = owner_faction
	return fortification


## Baut Körper, Deckungsplätze und die Panzerabwehrkanone.
func _ready() -> void:
	add_to_group(GROUP)
	_build_house()
	_build_sandbags()
	_build_posts()
	_build_platforms()
	_build_at_guns()
	_build_wire()


## Meldet der Wegfindung die neue Geometrie, damit sie den Bereich neu rechnet.
func announce() -> void:
	GameEvents.world_geometry_changed_at.emit(global_transform * FieldHQLayout.bounds())


## Liefert die Panzerabwehrkanonen (West, Ost).
func get_at_guns() -> Array[AntiTankGun]:
	return _at_guns.duplicate()


## Liefert den Körper des Hauses bzw. der Sandsackwälle (für Tests).
func get_house_body() -> StaticBody3D:
	return _house


func get_sandbag_body() -> StaticBody3D:
	return _sandbags


## Liefert den Deckungsplatz zum Platz [param post_name] des Grundrisses oder
## [code]null[/code].
func get_cover(post_name: StringName) -> CoverPoint:
	return _covers.get(post_name) as CoverPoint


## Liefert die Deckungsplätze der Abteilung [param section] in der
## Reihenfolge, in der sie besetzt werden.
func get_section_covers(section: int) -> Array[CoverPoint]:
	var result: Array[CoverPoint] = []
	for post in FieldHQLayout.posts_of(section):
		result.append(get_cover(post.name))
	return result


# ================================================================ Haus

## Baut den Körper des Hauses: Mauerstücke zwischen den Öffnungen, Brüstungen
## unter und Stürze über den Fenstern, dazu der Dachboden. Das Dach selbst
## hat wie bei allen Häusern keinen Körper.
func _build_house() -> void:
	_house = StaticBody3D.new()
	_house.name = "House"
	_house.collision_layer = PhysicsLayers.WORLD
	_house.collision_mask = 0
	_house.set_meta(&"surface", Surface.STONE)
	add_child(_house)
	var turn := Transform3D(Basis(Vector3.UP, FieldHQLayout.HOUSE_YAW), Vector3.ZERO)
	var index := 0
	for wall in HouseMeshBuilder.walls_for(FieldHQLayout.HOUSE_BAYS):
		for piece in _wall_pieces(wall):
			_add_box(_house, "Wall%d" % index, turn * wall.frame() * Transform3D(Basis.IDENTITY, piece.get_center()), piece.size)
			index += 1
	for wing in FieldHQLayout.WINGS:
		var place := Transform3D(Basis.IDENTITY, Vector3(wing.x, 0.0, wing.y))
		for wall in HouseMeshBuilder.walls_for(1):
			for piece in _wall_pieces(wall):
				var xf := place * wall.frame() * Transform3D(Basis.IDENTITY, piece.get_center())
				if xf.origin.z > FieldHQLayout.HOUSE_HALF_WIDTH:  # der vordere Teil steckt im Haupthaus
					_add_box(_house, "Wall%d" % index, xf, piece.size)
					index += 1
	var attic := Vector3(FieldHQLayout.HOUSE_HALF_LENGTH * 2.0 - 0.6, ATTIC_THICKNESS, FieldHQLayout.HOUSE_HALF_WIDTH * 2.0 - 0.6)
	_add_box(_house, "Attic", Transform3D(Basis.IDENTITY, Vector3(0.0, FieldHQLayout.ATTIC_HEIGHT - ATTIC_THICKNESS * 0.5, 0.0)), attic)


## Liefert die massiven Stücke der Wand [param wall] als Quader in
## Wandkoordinaten (x entlang der Wand, y nach oben, z nach außen).
static func _wall_pieces(wall: HouseMeshBuilder.Wall) -> Array[AABB]:
	var pieces: Array[AABB] = []
	var thickness := HouseMeshBuilder.WALL_THICKNESS
	var height := HouseMeshBuilder.WALL_HEIGHT
	var openings := wall.openings.duplicate()
	openings.sort_custom(func(a: HouseMeshBuilder.Opening, b: HouseMeshBuilder.Opening) -> bool: return a.center < b.center)
	var cursor := -wall.length * 0.5
	for opening: HouseMeshBuilder.Opening in openings:
		var left := opening.center - opening.width * 0.5
		if left > cursor + 0.01:
			pieces.append(AABB(Vector3(cursor, 0.0, -thickness * 0.5), Vector3(left - cursor, height, thickness)))
		if opening.sill > 0.01:
			pieces.append(AABB(Vector3(left, 0.0, -thickness * 0.5), Vector3(opening.width, opening.sill, thickness)))
		if opening.top < height - 0.01:
			pieces.append(AABB(Vector3(left, opening.top, -thickness * 0.5), Vector3(opening.width, height - opening.top, thickness)))
		cursor = left + opening.width
	if wall.length * 0.5 > cursor + 0.01:
		pieces.append(AABB(Vector3(cursor, 0.0, -thickness * 0.5), Vector3(wall.length * 0.5 - cursor, height, thickness)))
	return pieces


# ================================================================ Wälle

## Baut je massivem Wall des Grundrisses einen Kasten. Doppelt dicke Wälle
## bekommen die volle Tiefe beider Reihen.
func _build_sandbags() -> void:
	_sandbags = StaticBody3D.new()
	_sandbags.name = "Sandbags"
	_sandbags.collision_layer = PhysicsLayers.WORLD
	_sandbags.collision_mask = 0
	_sandbags.add_to_group(&"sandbags")
	add_child(_sandbags)
	for wall in FieldHQLayout.walls():
		if not wall.solid:
			continue
		var along := wall.direction()
		var extra := FieldHQLayout.DOUBLE_OFFSET if wall.double_layers > 0 else 0.0
		var size := Vector3(wall.length() + FieldHQLayout.BAG_SPACING * 0.5, wall.height(), FieldHQLayout.BAG_DEPTH + extra)
		var center := (wall.from + wall.to) * 0.5 + wall.inward * extra * 0.5 + Vector3.UP * wall.height() * 0.5
		# Kasten: x entlang des Walls, z quer dazu
		_add_box(_sandbags, String(wall.name), Transform3D(Basis(along, Vector3.UP, along.cross(Vector3.UP)), center), size)


## Stellt den Drahtverhau um den Ring auf. Er sperrt Soldaten den Weg bis auf die
## Lücke hinten; Panzer und Sprengladungen reißen neue Lücken ([BarbedWire]).
func _build_wire() -> void:
	for section in FieldHQLayout.wire_sections():
		var wire := BarbedWire.create(section.length())
		var along := section.inward.rotated(Vector3.UP, PI * 0.5)
		wire.transform = Transform3D(Basis(along, Vector3.UP, section.inward), (section.from + section.to) * 0.5)
		add_child(wire, true)


# ================================================================ Plätze

## Legt die Deckungsplätze an: die Plätze der Besatzung, freie Plätze hinter
## den Wällen und Fensterplätze im Haus. Die Plätze der Geschützbedienung
## bringt die Panzerabwehrkanone selbst mit ([method _build_at_gun]).
func _build_posts() -> void:
	var root := Node3D.new()
	root.name = "Posts"
	add_child(root)
	for post in FieldHQLayout.posts() + FieldHQLayout.cover_spots():
		if post.role == FieldHQLayout.Role.GUN_CREW:
			continue
		var type := CoverPoint.CoverType.HIGH if post.standing else CoverPoint.CoverType.LOW
		_covers[post.name] = _add_cover(root, String(post.name), post.position, post.facing, type, FieldHQLayout.PROTECTION)
	# Fensterplätze an der Vorderwand des Hauses (innen, Blick nach vorn)
	var inside_z := -FieldHQLayout.HOUSE_HALF_WIDTH + HouseMeshBuilder.WALL_THICKNESS + 0.45
	var number := 0
	for bay in FieldHQLayout.HOUSE_BAYS:
		var center := (float(bay) - float(FieldHQLayout.HOUSE_BAYS - 1) * 0.5) * HouseMeshBuilder.DEPTH
		for offset: float in [-2.0, 2.0]:
			var window_name := "Window%d" % number
			_covers[StringName(window_name)] = _add_cover(root, window_name, Vector3(center + offset, 0.1, inside_z),
					Vector3.FORWARD, CoverPoint.CoverType.WINDOW, WINDOW_PROTECTION)
			number += 1


## Hängt einen Deckungsplatz unter [param parent].
func _add_cover(parent: Node3D, cover_name: String, at: Vector3, facing: Vector3, type: CoverPoint.CoverType,
		protection: float) -> CoverPoint:
	var cover := CoverPoint.new()
	cover.name = cover_name
	cover.cover_type = type
	cover.protection = protection
	cover.transform = Transform3D(Basis.looking_at(facing, Vector3.UP), at)
	parent.add_child(cover)
	return cover


# ================================================================ Geschütze

## Baut die Standflächen der Geschützstände (Erde) und ihre Rampen in den Hof.
func _build_platforms() -> void:
	for gun in FieldHQLayout.AT_GUN_POSITIONS:
		var height := FieldHQLayout.PLATFORM_HEIGHT
		var shape := CollisionShape3D.new()
		var cylinder := CylinderShape3D.new()
		cylinder.height = height
		cylinder.radius = FieldHQLayout.PLATFORM_RADIUS
		shape.name = "Platform"
		shape.shape = cylinder
		shape.position = Vector3(gun.x, height * 0.5, gun.z)
		_sandbags.add_child(shape, true)
		_add_box(_sandbags, "Ramp", FieldHQLayout.ramp_frame(gun), FieldHQLayout.RAMP_SIZE)


## Stellt die Panzerabwehrkanonen der Partei auf ihre Stände und trägt die
## Plätze ihrer Bedienung ein.
func _build_at_guns() -> void:
	var crew: Array[CoverPoint] = []
	for spot in FieldHQLayout.AT_GUN_POSITIONS:
		var gun := AntiTankGun.create_for(faction)
		gun.name = "AtGun%d" % _at_guns.size()
		gun.full_circle = true
		gun.position = spot
		add_child(gun)
		_at_guns.append(gun)
		crew.append_array(gun.get_crew_posts())
	for post in FieldHQLayout.posts():
		if post.role == FieldHQLayout.Role.GUN_CREW and not crew.is_empty():
			_covers[post.name] = crew.pop_front()


# ================================================================ Hilfen

## Hängt einen Kasten der Größe [param size] mit der Lage [param xf] (Mitte)
## an den Körper [param body].
func _add_box(body: StaticBody3D, shape_name: String, xf: Transform3D, size: Vector3) -> void:
	var shape := CollisionShape3D.new()
	shape.name = shape_name
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.transform = xf
	body.add_child(shape, true)
