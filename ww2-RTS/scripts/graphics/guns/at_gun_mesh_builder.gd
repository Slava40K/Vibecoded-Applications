class_name AtGunMeshBuilder
extends RefCounted
## Baut die Bauteile einer Panzerabwehrkanone aus ihrem Bauplan
## (Graphics-Modelling, Entwurfsmuster [b]Builder[/b]).
##
## Das Geschütz besteht aus vier Teilen, die sich gegeneinander bewegen
## ([AtGunParts]): Unterlafette (Räder, Achse, gespreizte Holme mit Spornen),
## Oberlafette (Schild, Lafettenwände, Zielfernrohr, Handräder), Rohrwiege und
## Rohr (Bodenstück, Mündungsbremse). Was die Typen unterscheidet (doppelter
## abgewinkelter Schild der Pak 40, hoher Schild mit gewellter Oberkante und
## Rohrholme der ZiS-3), steht im [AtGunBlueprint].
##
## Die Geometrie sammelt der [PropMeshBuilder], die Materialien kommen aus
## [TankMaterials] (derselbe Lack wie bei den Panzern der Partei).

## Materialien von Gummi, blankem Stahl und Holz.
const RUBBER: StringName = &"tank_rubber"
const STEEL: StringName = &"tank_steel"
## Dicke einer Schildplatte und Abstand der zweiten Platte (Meter).
const PLATE: float = 0.03
const PLATE_GAP: float = 0.05
## Breite des Schlitzes im Schild für das Rohr (Meter).
const SLOT_WIDTH: float = 0.3
## Lage des Schilds vor dem Drehpunkt (Meter, nach vorn negativ).
const SHIELD_Z: float = -0.3
## Segmente der Räder und des Rohrs.
const WHEEL_SEGMENTS: int = 14
const BARREL_SEGMENTS: int = 10

## Bauplan des Geschützes.
var _bp: AtGunBlueprint


## Legt den Bauplan [param blueprint] fest.
func _init(blueprint: AtGunBlueprint) -> void:
	_bp = blueprint


## Baut alle Bauteile und liefert sie.
func build() -> AtGunParts:
	var parts := AtGunParts.new()
	parts.blueprint = _bp
	for part: Array in [[&"carriage", _build_carriage()], [&"upper", _build_upper()],
			[&"cradle", _build_cradle()], [&"barrel", _build_barrel()]]:
		var builder := part[1] as PropMeshBuilder
		parts.triangle_count += builder.triangle_count()
		parts.set(part[0], builder.commit(TankMaterials.get_material))
	return parts


# ---------------------------------------------------------------- Unterlafette

## Räder, Achse, Lafettenkasten und Holme (Koordinaten des Geschützes).
func _build_carriage() -> PropMeshBuilder:
	var b := PropMeshBuilder.new()
	var axle_y := _bp.wheel_radius
	for side: float in [-1.0, 1.0]:
		_build_wheel(b, side)
		_build_trail(b, side)
	b.cylinder(STEEL, Vector3(-_bp.wheel_track, axle_y, 0.0), Vector3(_bp.wheel_track, axle_y, 0.0), 0.055, 0.055, 8, 0.9)
	# Lafettenkasten zwischen Achse und Drehpunkt
	var top := _bp.traverse_pivot.y
	b.box(_bp.paint_top, Vector3(0.0, (axle_y - 0.1 + top) * 0.5, 0.05), Vector3(0.56, top - axle_y + 0.1, 0.62), Transform3D.IDENTITY, 0.92)
	b.cylinder(_bp.paint_top, Vector3(0.0, top - 0.04, 0.0), Vector3(0.0, top, 0.0), 0.3, 0.3, 12, 0.85, false, true)
	return b


## Ein Rad mit Reifen, Radscheibe und Nabe auf der Seite [param side] (−1 links, +1 rechts).
func _build_wheel(b: PropMeshBuilder, side: float) -> void:
	var y := _bp.wheel_radius
	var inner := side * (_bp.wheel_track - _bp.wheel_width * 0.5)
	var outer := side * (_bp.wheel_track + _bp.wheel_width * 0.5)
	b.cylinder(RUBBER, Vector3(inner, y, 0.0), Vector3(outer, y, 0.0), _bp.wheel_radius, _bp.wheel_radius, WHEEL_SEGMENTS, 1.0, true, true)
	var disc := _bp.wheel_radius * 0.7
	b.cylinder(_bp.paint_low, Vector3(inner - side * 0.012, y, 0.0), Vector3(outer + side * 0.012, y, 0.0), disc, disc, WHEEL_SEGMENTS, 0.95, true, true)
	b.cylinder(STEEL, Vector3(outer, y, 0.0), Vector3(outer + side * 0.07, y, 0.0), 0.1, 0.07, 8, 1.0, false, true)


## Ein gespreizter Holm mit Sporn auf der Seite [param side].
func _build_trail(b: PropMeshBuilder, side: float) -> void:
	var spread := deg_to_rad(_bp.trail_spread)
	var from := Vector3(side * 0.2, _bp.traverse_pivot.y - 0.14, 0.22)
	var to := Vector3(side * (0.2 + sin(spread) * _bp.trail_length), 0.12, 0.22 + cos(spread) * _bp.trail_length)
	if _bp.trail_tubular:
		b.cylinder(_bp.paint_top, from, to, 0.075, 0.06, 8, 0.9, true, true)
	else:
		_strut(b, _bp.paint_top, from, to, 0.13, 0.17, 0.9)
	# Sporn: Platte, die sich in den Boden gräbt, und Griff zum Schwenken
	var along := (to - from).normalized()
	var flat := Vector3(along.x, 0.0, along.z).normalized()
	var spade := Transform3D(Basis.looking_at(-flat, Vector3.UP), to + flat * 0.02 + Vector3.DOWN * 0.04)
	b.box(_bp.paint_low, Vector3.ZERO, Vector3(0.34, 0.3, 0.04), spade, 0.85)
	b.cylinder(STEEL, to + Vector3(0.0, 0.1, 0.0) - flat * 0.25, to + Vector3(0.0, 0.2, 0.0) - flat * 0.05, 0.018, 0.018, 5, 1.0, true, true)


# ---------------------------------------------------------------- Oberlafette

## Schild, Lafettenwände, Zielfernrohr und Handräder (um den Drehpunkt).
func _build_upper() -> PropMeshBuilder:
	var b := PropMeshBuilder.new()
	var trunnion := _bp.trunnion
	# Lafettenwände links und rechts des Rohrs, die den Schildzapfen tragen
	for side: float in [-1.0, 1.0]:
		b.box(_bp.paint_top, Vector3(side * 0.17, trunnion.y * 0.5, trunnion.z), Vector3(0.035, trunnion.y + 0.16, 0.5), Transform3D.IDENTITY, 0.9)
		b.cylinder(STEEL, Vector3(side * 0.15, trunnion.y, trunnion.z), Vector3(side * 0.21, trunnion.y, trunnion.z), 0.06, 0.06, 8, 1.0, true, true)
	b.box(_bp.paint_top, Vector3(0.0, 0.03, trunnion.z), Vector3(0.4, 0.06, 0.5), Transform3D.IDENTITY, 0.85)
	_build_shield(b, SHIELD_Z, 1.0)
	if _bp.shield_double:
		_build_shield(b, SHIELD_Z + PLATE_GAP, 0.82)
	# Zielfernrohr und Richträder auf der linken Seite (Platz des Richtschützen)
	b.box(STEEL, Vector3(-0.3, trunnion.y + 0.2, trunnion.z + 0.05), Vector3(0.07, 0.1, 0.3), Transform3D.IDENTITY, 0.9)
	b.cylinder(STEEL, Vector3(-0.3, trunnion.y + 0.2, trunnion.z - 0.1), Vector3(-0.3, trunnion.y + 0.2, trunnion.z - 0.24), 0.03, 0.03, 6)
	b.cylinder(STEEL, Vector3(-0.2, trunnion.y - 0.02, trunnion.z + 0.34), Vector3(-0.2, trunnion.y - 0.02, trunnion.z + 0.37), 0.11, 0.11, 10, 1.0, true, true)
	b.cylinder(STEEL, Vector3(-0.36, trunnion.y - 0.12, trunnion.z + 0.2), Vector3(-0.39, trunnion.y - 0.12, trunnion.z + 0.2), 0.1, 0.1, 10, 1.0, true, true)
	return b


## Eine Lage des Schilds bei [param z] (um den Drehpunkt): Mittelplatte mit
## Schlitz für das Rohr, dazu abgewinkelte Seitenflügel oder eine gewellte
## Oberkante. [param tone] dunkelt die hintere Lage ab.
func _build_shield(b: PropMeshBuilder, z: float, tone: float) -> void:
	var bottom := _bp.shield_bottom - _bp.traverse_pivot.y
	var top := _bp.shield_top - _bp.traverse_pivot.y
	var slot_bottom := _bp.trunnion.y - 0.13
	var rake := Basis(Vector3.RIGHT, deg_to_rad(_bp.shield_rake))
	var xf := Transform3D(rake, Vector3(0.0, bottom, z))
	var height := (top - bottom) / cos(deg_to_rad(_bp.shield_rake))
	var slot_from := (slot_bottom - bottom) / cos(deg_to_rad(_bp.shield_rake))
	var half := _bp.shield_half_width
	var side_width := half - SLOT_WIDTH * 0.5
	# Platte unter dem Rohr über die ganze Breite, darüber links und rechts des Schlitzes
	b.box(_bp.paint_top, Vector3(0.0, slot_from * 0.5, 0.0), Vector3(half * 2.0, slot_from, PLATE), xf, tone, 0, tone * 0.85)
	for side: float in [-1.0, 1.0]:
		var center_x := side * (SLOT_WIDTH * 0.5 + side_width * 0.5)
		b.box(_bp.paint_top, Vector3(center_x, (slot_from + height) * 0.5, 0.0), Vector3(side_width, height - slot_from, PLATE), xf, tone)
		if _bp.shield_wavy_top:
			# Gewellte Oberkante: zur Mitte hin ein höherer Bogen
			b.box(_bp.paint_top, Vector3(side * (SLOT_WIDTH * 0.5 + side_width * 0.3), height + 0.05, 0.0),
					Vector3(side_width * 0.6, 0.1, PLATE), xf, tone)
			b.box(_bp.paint_top, Vector3(side * (SLOT_WIDTH * 0.5 + side_width * 0.2), height + 0.13, 0.0),
					Vector3(side_width * 0.4, 0.07, PLATE), xf, tone)
		if _bp.shield_wing_width > 0.0:
			var sweep := Basis(Vector3.UP, -side * deg_to_rad(_bp.shield_wing_sweep))
			var wing := Transform3D(sweep * rake, xf * Vector3(side * half, 0.0, 0.0))
			b.box(_bp.paint_top, Vector3(side * _bp.shield_wing_width * 0.5, height * 0.46, 0.0),
					Vector3(_bp.shield_wing_width, height * 0.92, PLATE), wing, tone * 0.96)


# ---------------------------------------------------------------- Wiege und Rohr

## Rohrwiege unter dem Rohr und Rücklaufzylinder (um den Schildzapfen).
func _build_cradle() -> PropMeshBuilder:
	var b := PropMeshBuilder.new()
	var radius := _bp.barrel_radius_breech
	b.box(_bp.paint_top, Vector3(0.0, -radius - 0.07, -0.45), Vector3(0.2, 0.14, 1.9), Transform3D.IDENTITY, 0.9)
	b.cylinder(STEEL, Vector3(0.0, -radius - 0.07, -1.4), Vector3(0.0, -radius - 0.07, -1.62), 0.05, 0.045, 8, 1.0, false, true)
	if _bp.trail_tubular:
		# ZiS-3: Rohrvorholer in einem Kasten über dem Rohr
		b.box(_bp.paint_top, Vector3(0.0, radius + 0.07, -0.5), Vector3(0.16, 0.12, 1.3), Transform3D.IDENTITY, 0.94)
	return b


## Rohr mit Bodenstück und Mündungsbremse (um den Schildzapfen, Mündung bei −Z).
func _build_barrel() -> PropMeshBuilder:
	var b := PropMeshBuilder.new()
	var back := _bp.breech_distance
	var front := -_bp.muzzle_distance
	var path := PackedVector3Array([Vector3(0.0, 0.0, back), Vector3(0.0, 0.0, -0.55), Vector3(0.0, 0.0, front)])
	var radii := PackedFloat32Array([_bp.barrel_radius_breech, _bp.barrel_radius_breech, _bp.barrel_radius_muzzle])
	b.tube(_bp.paint_top, path, radii, BARREL_SEGMENTS, PackedFloat32Array([0.95, 1.0, 1.0]), true, true)
	# Bodenstück mit Verschlussblock
	b.box(_bp.paint_top, Vector3(0.0, 0.0, back - 0.02), Vector3(0.27, 0.27, 0.34), Transform3D.IDENTITY, 0.88)
	b.box(STEEL, Vector3(0.09, 0.0, back + 0.02), Vector3(0.12, 0.2, 0.2), Transform3D.IDENTITY, 0.9)
	if _bp.muzzle_brake:
		var r := _bp.barrel_radius_muzzle
		for chamber: float in [0.0, 0.2]:
			var z := front + chamber
			b.cylinder(_bp.paint_top, Vector3(0.0, 0.0, z + 0.14), Vector3(0.0, 0.0, z), r * 1.9, r * 1.9, BARREL_SEGMENTS, 0.9, true, true)
		b.cylinder(&"void", Vector3(0.0, 0.0, front + 0.01), Vector3(0.0, 0.0, front - 0.002), _bp.caliber * 0.5, _bp.caliber * 0.5, 8, 1.0, false, true)
	return b


# ---------------------------------------------------------------- Hilfen

## Kantiger Balken von [param from] nach [param to] mit Breite und Höhe.
func _strut(b: PropMeshBuilder, key: StringName, from: Vector3, to: Vector3, width: float, height: float, tone: float) -> void:
	var along := to - from
	var length := along.length()
	if length < 0.001:
		return
	var xf := Transform3D(Basis.looking_at(along / length, Vector3.UP), (from + to) * 0.5)
	b.box(key, Vector3.ZERO, Vector3(width, height, length), xf, tone)
