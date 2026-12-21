class_name T34MeshBuilder
extends TankMeshBuilder
## Baut den sowjetischen T-34/76 Modell 1943 (Graphics-Modelling).
##
## Kennzeichen: rundum geneigte Panzerung, breite Ketten auf fünf großen
## Laufrollen ohne Stützrollen, Treibrad hinten, weit vorn sitzender
## Sechskant-Turm mit zwei runden Luken, Kanone F-34. Dazu Fahrerluke und
## Bug-MG im Bug, Zusatztanks und Griffstangen für aufgesessene Infanterie an
## den Seiten, Lüftungsgitter und Auspuffrohre am Heck.
##
## Alle Maße in Metern, Seitenansicht als (z, y); vorn ist −Z.

## Halbe Breite der Unterwanne zwischen den Ketten.
const TUB: float = 0.9
## Halbe Breite am Fuß und am Dach der schrägen Seitenwand.
const SIDE_FOOT: float = 1.33
const ROOF: float = 0.86
## Halbe Breite über die Kettenabdeckung.
const LEDGE: float = 1.5
## Höhe von Wannenboden, Kettenabdeckung und Wannendach.
const BELLY: float = 0.4
const SPONSON: float = 1.0
const ROOF_Y: float = 1.6
## Bugkante, Vorder- und Hinterkante des Dachs.
const NOSE_Z: float = -2.95
const ROOF_FRONT_Z: float = -1.9
const ROOF_REAR_Z: float = 1.5
## Oberkante und Unterkante der Heckplatte (z, y).
const DECK_REAR: Vector2 = Vector2(2.42, 1.28)
const TAIL: Vector2 = Vector2(2.9, 0.7)
## Vorder- und Hinterkante des Wannenbodens.
const BELLY_FRONT_Z: float = -2.4
const BELLY_REAR_Z: float = 2.55
## Höhe der Turmwände.
const TURRET_HEIGHT: float = 0.7
## Punkt im Inneren der Wanne (richtet die Platten nach außen aus).
const INSIDE: Vector3 = Vector3(0.0, 1.0, 0.0)

## Halber Grundriss des Turms unten und am Dach (x, z), von vorn nach hinten.
const TURRET_BASE: Array[Vector2] = [Vector2(0.4, -0.8), Vector2(0.86, -0.28), Vector2(0.82, 0.55), Vector2(0.42, 0.95)]
const TURRET_TOP: Array[Vector2] = [Vector2(0.33, -0.62), Vector2(0.66, -0.2), Vector2(0.64, 0.42), Vector2(0.34, 0.76)]


# ---------------------------------------------------------------- Wanne

## Wanne aus geneigten Platten.
func _build_hull(b: PropMeshBuilder) -> void:
	var key := _bp.paint_hull
	var rear_foot := _rear_z(SPONSON)
	var deck_x := _side_x(DECK_REAR.y)
	b.set_variation(0.55)
	# Bugplatte, Dach, Motorabdeckung
	ArmorKit.plate(b, key, _across(SIDE_FOOT, SPONSON, NOSE_Z, ROOF, ROOF_Y, ROOF_FRONT_Z), INSIDE)
	b.set_variation(0.45)
	ArmorKit.plate(b, key, _across(ROOF, ROOF_Y, ROOF_FRONT_Z, ROOF, ROOF_Y, ROOF_REAR_Z), INSIDE)
	ArmorKit.plate(b, key, _across(ROOF, ROOF_Y, ROOF_REAR_Z, deck_x, DECK_REAR.y, DECK_REAR.x), INSIDE, 0.95)
	# Heck
	b.set_variation(0.4)
	ArmorKit.plate(b, key, _across(deck_x, DECK_REAR.y, DECK_REAR.x, SIDE_FOOT, SPONSON, rear_foot), INSIDE, 0.9)
	ArmorKit.plate(b, key, _across(TUB, SPONSON, rear_foot, TUB, TAIL.y, TAIL.x), INSIDE, 0.85)
	ArmorKit.plate(b, key, _across(TUB, TAIL.y, TAIL.x, TUB, BELLY, BELLY_REAR_Z), INSIDE, 0.6)
	# untere Bugplatte und Boden
	ArmorKit.plate(b, key, _across(TUB, SPONSON, NOSE_Z, TUB, BELLY, BELLY_FRONT_Z), INSIDE, 0.75)
	ArmorKit.plate(b, key, _across(TUB, BELLY, BELLY_FRONT_Z, TUB, BELLY, BELLY_REAR_Z), INSIDE, 0.4)
	# Seitenwände: oben schräg, unten senkrecht hinter den Laufrollen
	b.set_variation(0.5)
	ArmorKit.plate_pair(b, key, PackedVector3Array([Vector3(SIDE_FOOT, SPONSON, NOSE_Z), Vector3(ROOF, ROOF_Y, ROOF_FRONT_Z),
			Vector3(ROOF, ROOF_Y, ROOF_REAR_Z), Vector3(deck_x, DECK_REAR.y, DECK_REAR.x), Vector3(SIDE_FOOT, SPONSON, rear_foot)]), INSIDE)
	ArmorKit.plate_pair(b, key, PackedVector3Array([Vector3(TUB, BELLY, BELLY_FRONT_Z), Vector3(TUB, SPONSON, NOSE_Z),
			Vector3(TUB, SPONSON, rear_foot), Vector3(TUB, TAIL.y, TAIL.x), Vector3(TUB, BELLY, BELLY_REAR_Z)]), INSIDE, 0.5)
	# Kettenabdeckung mit Schmutzfängern vorn und hinten
	for side: float in [-1.0, 1.0]:
		b.box(key, Vector3(side * (TUB + LEDGE) * 0.5, SPONSON + 0.0125, (NOSE_Z + rear_foot) * 0.5),
				Vector3(LEDGE - TUB, 0.025, rear_foot - NOSE_Z), Transform3D.IDENTITY, 0.95, 0, 0.45)
		var front_lost := (_variant == 1 and side < 0.0) or (_wrecked and side > 0.0)
		if not front_lost:
			_mudguard(b, side, NOSE_Z, -1.0, 0.16, 0.2)
		if not (_variant == 2 and side > 0.0):
			_mudguard(b, side, rear_foot, 1.0, 0.32, 0.26)
	b.set_variation(0.5)


## Schmutzfänger: Blech, das von der Kettenabdeckung bei [param z] in Richtung
## [param forward] (−1 vorn, +1 hinten) schräg nach unten führt.
func _mudguard(b: PropMeshBuilder, side: float, z: float, forward: float, reach: float, drop: float) -> void:
	var y := SPONSON + 0.025
	var bend := _rng.randf_range(-0.03, 0.03)
	var inner := side * (TUB + 0.04)
	var outer := side * LEDGE
	var flat_end := z + forward * reach * 0.45
	var tip := z + forward * reach
	ArmorKit.slab(b, _bp.paint_hull, PackedVector3Array([Vector3(inner, y, z), Vector3(outer, y, z),
			Vector3(outer, y - 0.03 + bend, flat_end), Vector3(inner, y - 0.03, flat_end)]), 0.02, 0.95, 0.5)
	ArmorKit.slab(b, _bp.paint_hull, PackedVector3Array([Vector3(inner, y - 0.03, flat_end), Vector3(outer, y - 0.03 + bend, flat_end),
			Vector3(outer, y - drop + bend, tip), Vector3(inner, y - drop, tip)]), 0.02, 0.9, 0.5)


## Fünf große, gewölbte Laufrollen je Seite.
func _road_wheel(b: PropMeshBuilder, side: float, z: float) -> void:
	_wheel(b, side, Vector2(z, _bp.road_wheel_height()), _bp.road_wheel_radius, _bp.road_wheel_width, 0.06, 0.24,
			WHEEL_SEGMENTS)
	# Nabendeckel
	var hub := Vector3(side * (_bp.track_center + _bp.road_wheel_width * 0.5 + 0.09), _bp.road_wheel_height(), z)
	b.cylinder(_bp.paint_hull, hub, hub + Vector3(side * 0.03, 0.0, 0.0), 0.07, 0.05, 6, 0.85, false, true)


# ---------------------------------------------------------------- Anbauteile der Wanne

## Luken, Bug-MG, Scheinwerfer, Zusatztanks, Griffstangen, Gitter, Auspuff.
func _build_hull_details(b: PropMeshBuilder) -> void:
	_glacis_details(b)
	_deck_details(b)
	_rear_details(b)
	_side_details(b)


## Fahrerluke, Bug-MG, Schlepphaken und Ersatzkettenglieder auf der Bugplatte.
func _glacis_details(b: PropMeshBuilder) -> void:
	var key := _bp.paint_hull
	var hatch := _on_glacis(-0.42, 0.62)
	if _wrecked:
		_box_on(b, &"void", hatch, Vector3(0.6, 0.004, 0.54))
		# aufgeklappte Luke
		_box_on(b, key, hatch, Vector3(0.62, 0.52, 0.05), Vector3(0.0, 0.0, 0.3), 0.8)
	else:
		b.set_variation(0.62)
		_box_on(b, key, hatch, Vector3(0.62, 0.05, 0.56))
		for x: float in [-0.14, 0.14]:
			_box_on(b, key, hatch, Vector3(0.14, 0.05, 0.1), Vector3(x, 0.05, 0.2), 0.9)
			_box_on(b, &"glass", hatch, Vector3(0.1, 0.03, 0.012), Vector3(x, 0.06, 0.142))
		b.set_variation(0.5)
	# Bug-MG in Kugelblende
	var ball := _on_glacis(0.5, 0.56)
	b.blob(key, Vector3(0.0, 0.02, 0.0), Vector3(0.17, 0.12, 0.17), _rng, 0.0, 8, 4, 1.0, 0.8, false, ball)
	var muzzle := ball.origin + ball.basis.y * 0.1
	_bow_mg_muzzle = muzzle + Vector3(0.0, -0.03, -0.3)
	b.cylinder(&"tank_steel", muzzle, _bow_mg_muzzle, 0.022, 0.018, 6, 0.9, false, true)
	# Schlepphaken
	for x: float in [-0.78, 0.78]:
		_box_on(b, key, _on_glacis(x, 0.09), Vector3(0.07, 0.08, 0.17), Vector3.ZERO, 0.8)
	if _variant != 1:
		_spare_links(b, _on_glacis(0.05, 0.2).rotated_local(Vector3.UP, PI * 0.5), 4 if _variant == 0 else 3, 0.5)
	# Bugbalken über die ganze Breite
	b.box(key, Vector3(0.0, SPONSON - 0.01, NOSE_Z - 0.01), Vector3(SIDE_FOOT * 2.0, 0.09, 0.07), Transform3D.IDENTITY, 0.85)


## Motorabdeckung mit Lüftungslamellen und Gitter über dem Getriebe.
func _deck_details(b: PropMeshBuilder) -> void:
	var key := _bp.paint_hull
	b.set_variation(0.6)
	b.box(key, Vector3(0.0, ROOF_Y + 0.035, 0.92), Vector3(0.78, 0.07, 0.98), Transform3D.IDENTITY, 1.0)
	b.box(key, Vector3(0.0, ROOF_Y + 0.085, 0.72), Vector3(0.4, 0.03, 0.36), Transform3D.IDENTITY, 0.95)
	b.set_variation(0.5)
	for side: float in [-1.0, 1.0]:
		b.box(&"tank_grille", Vector3(side * 0.62, ROOF_Y + 0.02, 0.92), Vector3(0.38, 0.04, 1.02), Transform3D.IDENTITY, 0.9)
		b.box(key, Vector3(side * 0.62, ROOF_Y + 0.045, 0.92), Vector3(0.42, 0.012, 0.05), Transform3D.IDENTITY, 1.0)
	# Gitter auf der abfallenden Heckabdeckung
	var foot := Vector3(0.0, ROOF_Y, ROOF_REAR_Z)
	var head := Vector3(0.0, DECK_REAR.y, DECK_REAR.x)
	var along := (head - foot).normalized()
	var grid := ArmorKit.mount(foot.lerp(head, 0.5), along.cross(Vector3.RIGHT) * -1.0, along)
	_box_on(b, &"tank_grille", grid, Vector3(1.36, 0.035, foot.distance_to(head) * 0.78), Vector3.ZERO, 0.85)
	_box_on(b, key, grid, Vector3(1.46, 0.05, 0.05), Vector3(0.0, 0.0, -foot.distance_to(head) * 0.42))
	_box_on(b, key, grid, Vector3(1.46, 0.05, 0.05), Vector3(0.0, 0.0, foot.distance_to(head) * 0.42))


## Runde Wartungsluke und zwei Auspuffrohre an der Heckplatte.
func _rear_details(b: PropMeshBuilder) -> void:
	var key := _bp.paint_hull
	var hatch := _on_rear(0.0, 0.47)
	b.set_variation(0.6)
	_disc_on(b, key, hatch, 0.3, 0.035, 12)
	_disc_on(b, key, Transform3D(hatch.basis, hatch.origin + hatch.basis.y * 0.035), 0.08, 0.03, 6, 0.85)
	b.set_variation(0.5)
	for x: float in [-0.52, 0.52]:
		var port := _on_rear(x, 0.58)
		_disc_on(b, key, port, 0.11, 0.06, 8, 0.85)
		var from := port.origin + port.basis.y * 0.05
		var to := from + (port.basis.y + Vector3.DOWN * 0.7).normalized() * 0.26
		b.cylinder(&"tank_exhaust", from, to, 0.062, 0.058, 8, 0.9, false, false)
		b.cylinder(&"void", to + (from - to).normalized() * 0.01, to, 0.05, 0.05, 6, 1.0, false, true)
	for x: float in [-0.75, 0.75]:
		_box_on(b, key, _on_rear(x, 0.12), Vector3(0.07, 0.08, 0.16), Vector3.ZERO, 0.8)


## Zusatztanks, Griffstangen, Werkzeugkasten, Scheinwerfer, Schleppseil,
## Balken zum Freifahren und Stern am Turm kommen je nach Ausführung dazu.
func _side_details(b: PropMeshBuilder) -> void:
	var key := _bp.paint_hull
	for side: float in [-1.0, 1.0]:
		for span: Vector2 in [Vector2(-1.55, -0.75), Vector2(-0.1, 0.7)]:
			var from := _on_side(side, span.x, 0.62)
			var to := _on_side(side, span.y, 0.62)
			ArmorKit.handrail(b, key, from.origin, to.origin, from.basis.y * 0.07)
	if not _wrecked:
		# Zusatztanks (Fässer) hinten auf der Kettenabdeckung
		var drums: Array[Vector2] = [Vector2(1.0, 1.72), Vector2(-1.0, 1.72)]
		if _variant == 0:
			drums.append(Vector2(1.0, 0.72))
		elif _variant == 1:
			drums.remove_at(1)
		for drum in drums:
			_fuel_drum(b, drum.x, drum.y)
	# Werkzeugkasten links vorn
	b.set_variation(0.65)
	b.box(key, Vector3(-1.4, SPONSON + 0.115, -1.2), Vector3(0.2, 0.18, 0.56), Transform3D.IDENTITY, 0.95)
	b.box(key, Vector3(-1.4, SPONSON + 0.21, -1.2), Vector3(0.22, 0.015, 0.58), Transform3D.IDENTITY, 1.0)
	b.set_variation(0.5)
	# Scheinwerfer links am Bug
	var lamp := _on_side(-1.0, -2.2, 0.5)
	var lamp_at := lamp.origin + lamp.basis.y * 0.11
	b.box(key, lamp.origin + lamp.basis.y * 0.04, Vector3(0.04, 0.1, 0.04), Transform3D.IDENTITY, 0.8)
	b.cylinder(key, lamp_at + Vector3(0.0, 0.0, 0.07), lamp_at + Vector3(0.0, 0.0, -0.07), 0.07, 0.09, 8, 0.9, true, false)
	b.cylinder(&"glass", lamp_at + Vector3(0.0, 0.0, -0.07), lamp_at + Vector3(0.0, 0.0, -0.075), 0.085, 0.085, 8, 1.0, false, true)
	if _variant == 1:
		# Balken zum Freifahren rechts
		b.set_variation(_rng.randf())
		b.cylinder(&"bark_dead", Vector3(1.41, SPONSON + 0.125, -2.0), Vector3(1.41, SPONSON + 0.125, -0.1), 0.1, 0.092, 7, 0.95, true, true)
		for z: float in [-1.7, -0.4]:
			b.box(&"tank_steel", Vector3(1.41, SPONSON + 0.13, z), Vector3(0.23, 0.24, 0.035), Transform3D.IDENTITY, 0.8)
		b.set_variation(0.5)
	else:
		# Schleppseil an der rechten Seitenwand
		var path := PackedVector3Array()
		var radii := PackedFloat32Array()
		for i in 7:
			var f := float(i) / 6.0
			var at := _on_side(1.0, lerpf(-1.6, -0.2, f), 0.34 - 0.12 * sin(PI * f))
			path.append(at.origin + at.basis.y * 0.03)
			radii.append(0.02)
		b.tube(&"tank_steel", path, radii, 5, PackedFloat32Array(), true, true)


## Zusatztank: liegendes Fass mit zwei Spannbändern auf der Kettenabdeckung.
func _fuel_drum(b: PropMeshBuilder, side: float, z: float) -> void:
	var middle := Vector3(side * 1.385, SPONSON + 0.215, z)
	var half := Vector3(0.0, 0.0, 0.42)
	b.set_variation(_rng.randf_range(0.3, 0.7))
	b.cylinder(_bp.paint_hull, middle - half, middle + half, 0.19, 0.19, 10, 0.95, true, true)
	for offset: float in [-0.24, 0.24]:
		var at := middle + Vector3(0.0, 0.0, offset)
		b.cylinder(&"tank_steel", at - Vector3(0.0, 0.0, 0.02), at + Vector3(0.0, 0.0, 0.02), 0.2, 0.2, 10, 0.8, false, false)
	b.set_variation(0.5)


# ---------------------------------------------------------------- Turm und Kanone

## Sechskant-Turm mit zwei runden Luken, Winkelspiegeln, Lüfter und Griffstangen.
func _build_turret(b: PropMeshBuilder) -> void:
	var key := _bp.paint_top
	var base := _ring(TURRET_BASE, 0.03)
	var top := _ring(TURRET_TOP, TURRET_HEIGHT)
	b.set_variation(0.55)
	b.cylinder(key, Vector3(0.0, -0.02, 0.0), Vector3(0.0, 0.04, 0.0), 0.74, 0.74, 14, 0.6, false, false)
	ArmorKit.loft(b, key, [base, top], true, true, PackedFloat32Array([0.85, 1.0]))
	b.set_variation(0.5)
	# Luken
	for x: float in [-0.3, 0.3]:
		var at := Vector3(x, TURRET_HEIGHT, 0.2)
		if _wrecked:
			b.cylinder(&"void", at, at + Vector3(0.0, 0.004, 0.0), 0.22, 0.22, 10, 1.0, false, true)
			var hinge := at + Vector3(0.0, 0.24, -0.25)
			b.cylinder(key, hinge, hinge + Vector3(0.0, 0.02, -0.04), 0.24, 0.24, 10, 0.8, true, true)
		else:
			b.set_variation(0.62)
			b.cylinder(key, at, at + Vector3(0.0, 0.04, 0.0), 0.24, 0.23, 10, 1.0, false, true)
			b.box(key, at + Vector3(0.0, 0.055, 0.0), Vector3(0.05, 0.03, 0.2), Transform3D.IDENTITY, 0.85)
			b.set_variation(0.5)
	# Winkelspiegel und Lüfter
	b.box(key, Vector3(-0.38, TURRET_HEIGHT + 0.06, -0.32), Vector3(0.15, 0.12, 0.14), Transform3D.IDENTITY, 0.95)
	b.box(&"glass", Vector3(-0.38, TURRET_HEIGHT + 0.075, -0.392), Vector3(0.11, 0.05, 0.01), Transform3D.IDENTITY)
	b.box(key, Vector3(0.38, TURRET_HEIGHT + 0.05, -0.2), Vector3(0.13, 0.1, 0.13), Transform3D.IDENTITY, 0.95)
	b.cylinder(key, Vector3(0.0, TURRET_HEIGHT, 0.58), Vector3(0.0, TURRET_HEIGHT + 0.07, 0.58), 0.14, 0.1, 8, 0.95, false, true)
	# Griffstangen, Kranösen, Abzeichen an den Seitenplatten
	for side: float in [-1.0, 1.0]:
		var rear_face := _turret_face(side, 2)
		ArmorKit.handrail(b, key, _on_face(rear_face, 0.2, 0.55), _on_face(rear_face, 0.85, 0.55),
				ArmorKit.plate_frame(rear_face, Vector3(0.0, 0.35, 0.0))[1] * 0.07)
		var front_face := _turret_face(side, 0)
		ArmorKit.handrail(b, key, _on_face(front_face, 0.3, 0.6), _on_face(front_face, 0.85, 0.6),
				ArmorKit.plate_frame(front_face, Vector3(0.0, 0.35, 0.0))[1] * 0.07)
		var side_face := _turret_face(side, 1)
		var frame := ArmorKit.plate_frame(side_face, Vector3(0.0, 0.35, 0.0))
		if _variant != 1:
			ArmorKit.star(b, &"tank_mark_red", _on_face(side_face, 0.55, 0.5), frame[1], Vector3.UP, 0.21)
		# Pistolenluke
		var plug := ArmorKit.mount(_on_face(side_face, 0.14, 0.45), frame[1], Vector3.UP)
		_disc_on(b, key, plug, 0.055, 0.03, 6, 0.85)
		for corner: Vector2 in [TURRET_TOP[1], TURRET_TOP[2]]:
			b.box(key, Vector3(side * (corner.x - 0.06), TURRET_HEIGHT + 0.03, corner.y), Vector3(0.04, 0.06, 0.09),
					Transform3D.IDENTITY, 0.8)


## Walzenblende mit kantiger Rohrwiege und achsparallelem MG.
func _build_mantlet(b: PropMeshBuilder) -> void:
	var key := _bp.paint_top
	b.set_variation(0.58)
	b.cylinder(key, Vector3(-0.37, 0.0, -0.15), Vector3(0.37, 0.0, -0.15), 0.26, 0.26, 10, 0.95, true, true)
	var rear := PackedVector3Array([Vector3(-0.21, -0.17, -0.3), Vector3(0.21, -0.17, -0.3), Vector3(0.21, 0.19, -0.3), Vector3(-0.21, 0.19, -0.3)])
	var front := PackedVector3Array([Vector3(-0.13, -0.11, -0.86), Vector3(0.13, -0.11, -0.86), Vector3(0.13, 0.12, -0.86), Vector3(-0.13, 0.12, -0.86)])
	ArmorKit.loft(b, key, [rear, front], false, true, PackedFloat32Array([0.85, 1.0]))
	b.set_variation(0.5)
	_coax_muzzle = Vector3(0.28, 0.03, -0.52)
	b.cylinder(&"tank_steel", Vector3(0.28, 0.03, -0.3), _coax_muzzle, 0.024, 0.02, 6, 0.9, false, true)


## Rohr der 76-mm-Kanone F-34.
func _build_barrel(b: PropMeshBuilder) -> void:
	var muzzle := _bp.muzzle_distance
	_barrel_tube(b, _bp.paint_top, PackedVector2Array([Vector2(0.55, 0.076), Vector2(0.95, 0.068),
			Vector2(muzzle - 0.06, 0.055), Vector2(muzzle - 0.05, 0.06), Vector2(muzzle, 0.06)]))


# ---------------------------------------------------------------- Hilfen

## Liefert die halbe Breite der schrägen Seitenwand auf der Höhe [param y].
func _side_x(y: float) -> float:
	return lerpf(SIDE_FOOT, ROOF, (y - SPONSON) / (ROOF_Y - SPONSON))


## Liefert z der Heckplatte auf der Höhe [param y].
func _rear_z(y: float) -> float:
	return lerpf(DECK_REAR.x, TAIL.x, (DECK_REAR.y - y) / (DECK_REAR.y - TAIL.y))


## Liefert die vier Ecken einer Platte quer über die Wanne: Kante 1 mit halber
## Breite [param x0] bei (y0, z0), Kante 2 mit [param x1] bei (y1, z1).
func _across(x0: float, y0: float, z0: float, x1: float, y1: float, z1: float) -> PackedVector3Array:
	return PackedVector3Array([Vector3(-x0, y0, z0), Vector3(x0, y0, z0), Vector3(x1, y1, z1), Vector3(-x1, y1, z1)])


## Liefert die Lage eines Anbauteils auf der Bugplatte: [param t] läuft von der
## Bugkante (0) zum Dach (1). Lokale y-Achse = von der Platte weg, z = hangaufwärts.
func _on_glacis(x: float, t: float) -> Transform3D:
	var foot := Vector3(x, SPONSON, NOSE_Z)
	var head := Vector3(x, ROOF_Y, ROOF_FRONT_Z)
	var along := (head - foot).normalized()
	return ArmorKit.mount(foot.lerp(head, t), along.cross(Vector3.RIGHT), along)


## Liefert die Lage eines Anbauteils auf der Heckplatte: [param t] läuft von
## der Unterkante (0) zur Oberkante (1).
func _on_rear(x: float, t: float) -> Transform3D:
	var foot := Vector3(x, TAIL.y, TAIL.x)
	var head := Vector3(x, DECK_REAR.y, DECK_REAR.x)
	var along := (head - foot).normalized()
	return ArmorKit.mount(foot.lerp(head, t), Vector3.RIGHT.cross(along), along)


## Liefert die Lage eines Anbauteils auf der schrägen Seitenwand: [param t]
## läuft vom Fuß (0) zum Dach (1). Lokale z-Achse = nach hinten.
func _on_side(side: float, z: float, t: float) -> Transform3D:
	var foot := Vector3(side * SIDE_FOOT, SPONSON, z)
	var head := Vector3(side * ROOF, ROOF_Y, z)
	var up := (head - foot).normalized()
	return ArmorKit.mount(foot.lerp(head, t), Vector3(side * up.y, -side * up.x, 0.0), Vector3.BACK)


## Liefert den geschlossenen Umriss des Turms auf der Höhe [param y].
func _ring(half: Array[Vector2], y: float) -> PackedVector3Array:
	var ring := PackedVector3Array()
	for p in ArmorKit.symmetric_outline(PackedVector2Array(half)):
		ring.append(Vector3(p.x, y, p.y))
	return ring


## Liefert die Ecken der Turmplatte [param index] (0 vorn-seitlich, 1 seitlich,
## 2 hinten-seitlich) auf der Seite [param side]: unten vorn, unten hinten,
## oben hinten, oben vorn.
func _turret_face(side: float, index: int) -> PackedVector3Array:
	var a := TURRET_BASE[index]
	var c := TURRET_BASE[index + 1]
	var d := TURRET_TOP[index + 1]
	var e := TURRET_TOP[index]
	return PackedVector3Array([Vector3(side * a.x, 0.03, a.y), Vector3(side * c.x, 0.03, c.y),
			Vector3(side * d.x, TURRET_HEIGHT, d.y), Vector3(side * e.x, TURRET_HEIGHT, e.y)])


## Liefert den Punkt auf einer Platte bei [param u] (vorn 0 … hinten 1) und
## [param v] (unten 0 … oben 1).
func _on_face(face: PackedVector3Array, u: float, v: float) -> Vector3:
	return face[0].lerp(face[1], u).lerp(face[3].lerp(face[2], u), v)
