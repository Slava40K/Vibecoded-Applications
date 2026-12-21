class_name PanzerMeshBuilder
extends TankMeshBuilder
## Baut die deutschen Kampfpanzer III und IV (Graphics-Modelling).
##
## Beide haben dieselbe Bauweise, die Maße kommen aus [PanzerShape]:
## kastenförmige Wanne mit fast senkrechten Platten, Aufbau mit Fahrersehklappe
## und Kugelblende, Kettenbleche mit Werkzeug, kleine Laufrollen mit
## Stützrollen, Treibrad vorn. Der Turm trägt Seitentüren,
## Kommandantenkuppel und Gepäckkasten; die Kanone sitzt in einer Außenblende.
##
## Alle Maße in Metern; vorn ist −Z, links (Fahrerseite) ist −X.

## Dicke der Kettenbleche.
const FENDER_THICKNESS: float = 0.02
## Punkt im Inneren des Turms (richtet Platten nach außen aus).
const TURRET_INSIDE: Vector3 = Vector3(0.0, 0.25, 0.0)

## Formmaße des Typs.
var _shape: PanzerShape


## Legt den Baumeister an und holt die Formmaße des Typs.
func _init(blueprint: TankBlueprint, variant: int = 0, wrecked: bool = false) -> void:
	super(blueprint, variant, wrecked)
	_shape = PanzerShape.for_blueprint(blueprint)


# ---------------------------------------------------------------- Wanne

## Unterwanne, Aufbau, Motorabdeckung und Kettenbleche.
func _build_hull(b: PropMeshBuilder) -> void:
	var key := _bp.paint_hull
	b.set_variation(0.5)
	_extrude(b, key, _shape.tub_profile, _shape.tub_half, 0.7)
	b.set_variation(0.58)
	_extrude(b, key, _shape.body_profile, _shape.body_half, 1.0)
	b.set_variation(0.44)
	_extrude(b, key, _shape.deck_profile, _shape.deck_half, 0.95)
	b.set_variation(0.5)
	for side: float in [-1.0, 1.0]:
		_fender(b, side)


## Zieht eine Seitenansicht (z, y) quer über die Wanne: Körper von −[param half] bis +[param half].
func _extrude(b: PropMeshBuilder, key: StringName, profile: PackedVector2Array, half: float, tone: float) -> void:
	var left := PackedVector3Array()
	var right := PackedVector3Array()
	for p in profile:
		left.append(Vector3(-half, p.y, p.x))
		right.append(Vector3(half, p.y, p.x))
	ArmorKit.loft(b, key, [left, right], true, true, PackedFloat32Array([tone, tone]))


## Kettenblech einer Seite in drei Abschnitten mit Schmutzfängern; je nach
## Ausführung fehlt ein Stück oder hängt verbogen herab.
func _fender(b: PropMeshBuilder, side: float) -> void:
	var key := _bp.paint_hull
	var y := _shape.fender_y
	var inner := side * (_shape.tub_half - 0.02)
	var outer := side * _shape.fender_half
	var cuts: Array[float] = [_shape.fender_front, -0.9, 0.9, _shape.fender_rear]
	for i in 3:
		var lost := (_variant == 2 and side > 0.0 and i == 2) or (_wrecked and side < 0.0 and i == 0)
		if lost:
			continue
		var sag := 0.0
		if _variant == 1 and side > 0.0 and i == 0:
			sag = 0.07   # verbogenes Blech vorn rechts
		b.set_variation(_rng.randf_range(0.4, 0.6))
		ArmorKit.slab(b, key, PackedVector3Array([Vector3(inner, y, cuts[i]), Vector3(outer, y - sag, cuts[i]),
				Vector3(outer, y, cuts[i + 1] - 0.012), Vector3(inner, y, cuts[i + 1] - 0.012)]), FENDER_THICKNESS, 0.95, 0.45)
	b.set_variation(0.5)
	var flap_inner := side * (_bp.track_center - _bp.track_width * 0.5 - 0.03)
	if not ((_variant == 1 and side < 0.0) or (_wrecked and side < 0.0)):
		ArmorKit.slab(b, key, PackedVector3Array([Vector3(flap_inner, y, _shape.fender_front), Vector3(outer, y, _shape.fender_front),
				Vector3(outer, y - 0.2, _shape.fender_front - 0.2), Vector3(flap_inner, y - 0.2, _shape.fender_front - 0.2)]),
				FENDER_THICKNESS, 0.9, 0.45)
	if not ((_variant == 2 and side > 0.0) or _wrecked):
		ArmorKit.slab(b, key, PackedVector3Array([Vector3(flap_inner, y, _shape.fender_rear), Vector3(outer, y, _shape.fender_rear),
				Vector3(outer, y - 0.3, _shape.fender_rear + 0.1), Vector3(flap_inner, y - 0.3, _shape.fender_rear + 0.1)]),
				FENDER_THICKNESS, 0.9, 0.45)


## Kleine Laufrollen mit Gummibandage und Nabenkappe.
func _road_wheel(b: PropMeshBuilder, side: float, z: float) -> void:
	_wheel(b, side, Vector2(z, _bp.road_wheel_height()), _bp.road_wheel_radius, _bp.road_wheel_width, 0.03, 0.34,
			ROLLER_SEGMENTS + 2)


# ---------------------------------------------------------------- Anbauteile der Wanne

## Fahrerfront, Bug, Motorabdeckung, Heck, Werkzeug und Abzeichen.
func _build_hull_details(b: PropMeshBuilder) -> void:
	_suspension(b)
	_front_details(b)
	_deck_details(b)
	_rear_details(b)
	_fender_stowage(b)
	_markings(b)


## Aufhängung der Laufrollen an der Wannenwand: Schwingarme (Panzer III) oder
## Rollenwagen mit Blattfeder für je zwei Rollen (Panzer IV).
func _suspension(b: PropMeshBuilder) -> void:
	var key := _bp.paint_hull
	var axle := _bp.road_wheel_height()
	var wheels := _bp.road_wheels
	for side: float in [-1.0, 1.0]:
		var x := side * (_shape.tub_half + 0.07)
		if _shape.paired_bogies:
			for i in range(0, wheels.size() - 1, 2):
				var z := (wheels[i] + wheels[i + 1]) * 0.5
				b.box(key, Vector3(x, axle + 0.07, z), Vector3(0.14, 0.17, 0.3), Transform3D.IDENTITY, 0.75, 0, 0.5)
				b.box(&"tank_steel", Vector3(x + side * 0.03, axle - 0.04, z), Vector3(0.1, 0.05, wheels[i + 1] - wheels[i]),
						Transform3D.IDENTITY, 0.6)
		else:
			for z in wheels:
				var arm := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-28.0)), Vector3(x, axle + 0.07, z + 0.14))
				b.box(key, Vector3.ZERO, Vector3(0.09, 0.08, 0.36), arm, 0.7, 0, 0.5)
			for z: float in [wheels[0], wheels[wheels.size() - 1]]:
				# Stoßdämpfer an der ersten und letzten Rolle
				b.cylinder(&"tank_steel", Vector3(x, axle + 0.1, z), Vector3(x, _shape.fender_y - 0.08, z + (0.3 if z < 0.0 else -0.3)),
						0.04, 0.04, 6, 0.7, false, false)


## Fahrersehklappe, Kugelblende, Bremsluken, Ersatzkettenglieder und Schleppösen.
func _front_details(b: PropMeshBuilder) -> void:
	var key := _bp.paint_hull
	var body := _shape.body_profile
	var front := _profile_mount(body[0], body[1], -0.46, 0.55, true)
	# Fahrersehklappe links
	b.set_variation(0.62)
	_box_on(b, key, front, Vector3(0.36, 0.06, 0.15))
	_box_on(b, &"void", front, Vector3(0.22, 0.062, 0.03), Vector3(0.0, 0.0, 0.01))
	b.set_variation(0.5)
	# Kugelblende mit MG rechts
	var ball := _profile_mount(body[0], body[1], 0.48, 0.5, true)
	_box_on(b, key, ball, Vector3(0.36, 0.03, 0.34), Vector3.ZERO, 0.9)
	b.blob(key, Vector3(0.0, 0.03, 0.0), Vector3(0.13, 0.1, 0.13), _rng, 0.0, 8, 4, 1.0, 0.8, false, ball)
	var muzzle := ball.origin + ball.basis.y * 0.1
	_bow_mg_muzzle = muzzle + Vector3(0.0, -0.01, -0.34)
	b.cylinder(&"tank_steel", muzzle, _bow_mg_muzzle, 0.022, 0.018, 6, 0.9, false, true)
	# Bremsluken auf der Bugoberseite
	var tub := _shape.tub_profile
	for x: float in [-0.44, 0.44]:
		var hatch := _profile_mount(tub[2], tub[3], x, 0.45, true)
		b.set_variation(_rng.randf_range(0.45, 0.65))
		_box_on(b, key, hatch, Vector3(0.44, 0.025, 0.4))
		_box_on(b, key, hatch, Vector3(0.1, 0.05, 0.08), Vector3(0.0, 0.0, 0.1), 0.85)
	b.set_variation(0.5)
	# Ersatzkettenglieder quer über die Bugplatte
	if _variant != 2:
		var nose := _profile_mount(tub[1], tub[2], 0.0, 0.5, true)
		_spare_links(b, nose.rotated_local(Vector3.UP, PI * 0.5), 9 if _variant == 0 else 6, 0.3)
	else:
		_spare_links(b, _profile_mount(body[0], body[1], 0.0, 0.3, true).rotated_local(Vector3.UP, PI * 0.5), 5, 0.26)
	# Schleppösen
	for x: float in [-0.62, 0.62]:
		_box_on(b, key, _profile_mount(tub[0], tub[1], x, 0.75, true), Vector3(0.06, 0.12, 0.16), Vector3.ZERO, 0.8)


## Motorluken, Lüftungsgitter, Antenne und Zuladung auf dem Heck.
func _deck_details(b: PropMeshBuilder) -> void:
	var key := _bp.paint_hull
	var deck := _shape.deck_profile
	var length := deck[1].distance_to(deck[2])
	for x: float in [-0.45, 0.45]:
		var hatch := _profile_mount(deck[1], deck[2], x, 0.42, true)
		b.set_variation(_rng.randf_range(0.42, 0.66))
		_box_on(b, key, hatch, Vector3(0.72, 0.03, length * 0.62))
		if not _shape.side_louvres:
			_box_on(b, &"tank_grille", hatch, Vector3(0.5, 0.05, length * 0.26), Vector3(0.0, 0.0, -length * 0.1), 0.9)
		_box_on(b, key, hatch, Vector3(0.1, 0.06, 0.05), Vector3(0.0, 0.0, length * 0.24), 0.85)
	b.set_variation(0.5)
	if _shape.side_louvres:
		for side: float in [-1.0, 1.0]:
			b.box(&"tank_grille", Vector3(side * (_shape.deck_half + 0.02), (deck[0].y + deck[1].y) * 0.5 + 0.04,
					(deck[1].x + deck[2].x) * 0.5), Vector3(0.05, 0.28, length * 0.6), Transform3D.IDENTITY, 0.9)
			b.box(key, Vector3(side * (_shape.deck_half + 0.035), deck[1].y - 0.03, (deck[1].x + deck[2].x) * 0.5),
					Vector3(0.09, 0.03, length * 0.66), Transform3D.IDENTITY, 1.0)
	# Stabantenne rechts hinten am Aufbau
	var body := _shape.body_profile
	var foot := Vector3(_shape.body_half + 0.03, body[1].y - 0.12, body[2].x - 0.25)
	b.box(key, foot, Vector3(0.07, 0.1, 0.07), Transform3D.IDENTITY, 0.85)
	if not _wrecked:
		b.tube(&"tank_steel", PackedVector3Array([foot, foot + Vector3(0.01, 0.9, 0.1), foot + Vector3(0.02, 1.9, 0.3)]),
				PackedFloat32Array([0.014, 0.011, 0.006]), 4, PackedFloat32Array(), false, true)
	if _wrecked:
		return
	if _variant == 1:
		# Kanister quer auf dem Heck
		var rack := _profile_mount(deck[1], deck[2], 0.0, 0.86, true)
		for i in 4:
			_jerrycan(b, rack, Vector3(-0.3 + 0.2 * float(i), 0.0, 0.0))
	elif _variant == 0:
		# Schleppseil in zwei Schlaufen
		var path := PackedVector3Array()
		var radii := PackedFloat32Array()
		for i in 13:
			var angle := TAU * float(i) / 12.0
			var at := _profile_mount(deck[1], deck[2], 0.0, 0.84, true)
			path.append(at * Vector3(cos(angle) * 0.52, 0.035, sin(angle) * 0.1))
			radii.append(0.02)
		b.tube(&"tank_steel", path, radii, 5, PackedFloat32Array(), false, false)
	else:
		# Plane als Rolle
		var roll := _profile_mount(deck[1], deck[2], 0.0, 0.86, true)
		b.blob(&"burlap_dark", Vector3(0.0, 0.11, 0.0), Vector3(0.62, 0.12, 0.15), _rng, 0.08, 8, 5, 1.0, 0.6, false, roll)


## Auspufftöpfe, Schleppösen und Heckleuchte.
func _rear_details(b: PropMeshBuilder) -> void:
	var key := _bp.paint_hull
	var tub := _shape.tub_profile
	var rear := tub[4].lerp(tub[5], 0.55)
	for muffler in _shape.mufflers:
		var from := Vector3(muffler.x, rear.y, rear.x + muffler.z + 0.03)
		var to := Vector3(muffler.y, rear.y, rear.x + muffler.z + 0.03)
		b.cylinder(&"tank_exhaust", from, to, muffler.z, muffler.z, 9, 0.95, true, true)
		for end: Vector3 in [from.lerp(to, 0.15), from.lerp(to, 0.85)]:
			b.box(key, end + Vector3(0.0, 0.0, -muffler.z * 0.6), Vector3(0.05, muffler.z * 2.2, muffler.z * 1.4),
					Transform3D.IDENTITY, 0.75)
		var pipe := from.lerp(to, 0.8) + Vector3(0.0, -muffler.z * 0.6, 0.0)
		b.cylinder(&"tank_exhaust", pipe, pipe + Vector3(0.0, -0.1, 0.16), 0.035, 0.035, 6, 0.85, false, false)
	for x: float in [-0.62, 0.62]:
		_box_on(b, key, _profile_mount(tub[5], tub[6], x, 0.3, false), Vector3(0.06, 0.12, 0.16), Vector3.ZERO, 0.8)
	# überhängendes Heck der Motorabdeckung
	var deck := _shape.deck_profile
	b.box(key, Vector3(0.0, deck[2].y - 0.05, deck[2].x + 0.09), Vector3(_shape.deck_half * 1.7, 0.05, 0.22),
			Transform3D.IDENTITY, 0.9, 0, 0.5)


## Werkzeug, Scheinwerfer und Ersatzteile auf den Kettenblechen.
func _fender_stowage(b: PropMeshBuilder) -> void:
	var key := _bp.paint_hull
	var y := _shape.fender_y
	var lane := (_shape.body_half + _shape.fender_half) * 0.5 + 0.02
	# Scheinwerfer vorn
	for side: float in [-1.0, 1.0]:
		if _wrecked and side < 0.0:
			continue
		var lamp := Vector3(side * (lane - 0.08), y + 0.14, _shape.fender_front + 0.42)
		b.box(key, lamp + Vector3(0.0, -0.09, 0.0), Vector3(0.03, 0.1, 0.03), Transform3D.IDENTITY, 0.8)
		b.cylinder(key, lamp + Vector3(0.0, 0.0, 0.06), lamp + Vector3(0.0, 0.0, -0.05), 0.055, 0.075, 8, 0.9, true, false)
		b.cylinder(&"glass", lamp + Vector3(0.0, 0.0, -0.05), lamp + Vector3(0.0, 0.0, -0.055), 0.07, 0.07, 8, 1.0, false, true)
	if _wrecked:
		return
	# links: Schaufel, Wagenheber, Ersatzlaufrollen
	var shovel := Vector3(-lane, y + 0.035, -0.7)
	b.cylinder(&"wood_beam", shovel, shovel + Vector3(0.0, 0.0, 0.95), 0.02, 0.02, 5, 0.95, true, true)
	b.box(&"tank_steel", shovel + Vector3(0.0, 0.0, -0.12), Vector3(0.17, 0.02, 0.26), Transform3D.IDENTITY, 0.85)
	b.set_variation(0.64)
	b.box(key, Vector3(-lane, y + 0.09, _shape.fender_rear - 0.75), Vector3(0.15, 0.17, 0.5), Transform3D.IDENTITY, 0.9)
	b.cylinder(&"tank_steel", Vector3(-lane, y + 0.2, _shape.fender_rear - 0.95), Vector3(-lane, y + 0.2, _shape.fender_rear - 0.5),
			0.018, 0.018, 5, 0.85, true, true)
	b.set_variation(0.5)
	for i in _shape.spare_wheels:
		var radius := _bp.road_wheel_radius
		var hub := Vector3(-(_shape.body_half + 0.03), y + radius + 0.01, 0.42 + float(i) * (radius * 2.0 + 0.05))
		b.cylinder(&"tank_rubber", hub, hub + Vector3(-0.11, 0.0, 0.0), radius, radius, ROLLER_SEGMENTS + 2, 0.9, false, true)
		b.tube(key, PackedVector3Array([hub + Vector3(-0.11, 0.0, 0.0), hub + Vector3(-0.14, 0.0, 0.0), hub + Vector3(-0.17, 0.0, 0.0)]),
				PackedFloat32Array([radius * 0.8, radius * 0.5, radius * 0.34]), ROLLER_SEGMENTS + 2,
				PackedFloat32Array([0.7, 1.0, 0.9]), false, true)
	# rechts: Unterlegklotz, Brechstange, Feuerlöscher, Kasten
	b.set_variation(_rng.randf())
	b.box(&"wood_beam", Vector3(lane, y + 0.07, -1.35), Vector3(0.26, 0.13, 0.28), Transform3D.IDENTITY, 0.95)
	b.set_variation(0.5)
	b.cylinder(&"tank_steel", Vector3(lane + 0.07, y + 0.03, -0.9), Vector3(lane + 0.07, y + 0.03, 0.5), 0.016, 0.016, 5, 0.85, true, true)
	b.cylinder(&"tank_exhaust", Vector3(lane - 0.04, y + 0.065, 0.75), Vector3(lane - 0.04, y + 0.065, 1.1), 0.055, 0.055, 7, 0.9, true, true)
	b.set_variation(0.36)
	b.box(key, Vector3(lane, y + 0.11, _shape.fender_rear - 0.62), Vector3(0.24, 0.2, 0.62), Transform3D.IDENTITY, 0.95)
	b.box(key, Vector3(lane, y + 0.215, _shape.fender_rear - 0.62), Vector3(0.26, 0.015, 0.64), Transform3D.IDENTITY, 1.0)
	b.set_variation(0.5)


## Balkenkreuze an beiden Seiten des Aufbaus.
func _markings(b: PropMeshBuilder) -> void:
	var body := _shape.body_profile
	var y := (body[0].y + body[1].y) * 0.5
	var z := lerpf(body[1].x, body[2].x, 0.36)
	for side: float in [-1.0, 1.0]:
		ArmorKit.balkenkreuz(b, Vector3(side * _shape.body_half, y, z), Vector3(side, 0.0, 0.0), Vector3.UP, 0.32)


# ---------------------------------------------------------------- Turm und Kanone

## Turm mit Seitentüren, Kommandantenkuppel, Lüfter, Kranösen und Gepäckkasten.
func _build_turret(b: PropMeshBuilder) -> void:
	var key := _bp.paint_top
	var height := _shape.turret_height
	b.set_variation(0.55)
	b.cylinder(key, Vector3(0.0, -0.02, 0.0), Vector3(0.0, 0.03, 0.0), _shape.turret_base[1].x - 0.06,
			_shape.turret_base[1].x - 0.06, 14, 0.6, false, false)
	ArmorKit.loft(b, key, [_ring(_shape.turret_base, 0.02), _ring(_shape.turret_top, height)], true, true,
			PackedFloat32Array([0.85, 1.0]))
	b.set_variation(0.5)
	for side: float in [-1.0, 1.0]:
		_side_door(b, side)
		for corner: Vector2 in [_shape.turret_top[0], _shape.turret_top[3]]:
			b.box(key, Vector3(side * (corner.x - 0.07), height + 0.03, corner.y * 0.9), Vector3(0.04, 0.06, 0.1),
					Transform3D.IDENTITY, 0.8)
	_cupola(b)
	# Lüfter vorn rechts auf dem Dach
	b.cylinder(key, Vector3(0.2, height, -0.22), Vector3(0.2, height + 0.05, -0.22), 0.12, 0.09, 8, 0.95, false, true)
	# Gepäckkasten am Turmheck
	var rear := _shape.turret_base[3].y
	var bin := _shape.bin_size
	b.set_variation(0.38)
	b.box(key, Vector3(0.0, 0.1 + bin.y * 0.5, rear + bin.z * 0.5 - 0.06), bin, Transform3D.IDENTITY, 0.95, 0, 0.7)
	b.box(key, Vector3(0.0, 0.1 + bin.y + 0.012, rear + bin.z * 0.5 - 0.06), bin * Vector3(1.04, 0.0, 1.06) + Vector3(0.0, 0.024, 0.0),
			Transform3D.IDENTITY, 1.0)
	for x: float in [-bin.x * 0.3, bin.x * 0.3]:
		b.box(key, Vector3(x, 0.1 + bin.y * 0.75, rear + bin.z - 0.05), Vector3(0.05, 0.12, 0.03), Transform3D.IDENTITY, 0.8)
	b.set_variation(0.5)
	if _variant == 2 and not _wrecked:
		for i in 3:
			_jerrycan(b, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.1 + bin.y + 0.024, rear + bin.z * 0.5 - 0.06)),
					Vector3(-0.2 + 0.2 * float(i), 0.0, 0.0))


## Zweiflügelige Seitentür mit Sehklappe; am Wrack steht sie offen.
func _side_door(b: PropMeshBuilder, side: float) -> void:
	var key := _bp.paint_top
	var face := _turret_face(side, 1)
	var frame := ArmorKit.plate_frame(face, TURRET_INSIDE)
	var across := face[1].distance_to(face[0])
	var tall := face[0].lerp(face[1], 0.5).distance_to(face[3].lerp(face[2], 0.5))
	var door := ArmorKit.mount(frame[0], frame[1], face[1] - face[0])
	var size := Vector3(tall * 0.7, 0.025, across * 0.64)
	if _wrecked:
		_box_on(b, &"void", door, Vector3(size.x, 0.004, size.z))
		_box_on(b, key, door, Vector3(size.x, size.z * 0.5, 0.025), Vector3(0.0, 0.0, -size.z * 0.5), 0.8)
		return
	b.set_variation(0.64)
	for half: float in [-1.0, 1.0]:
		_box_on(b, key, door, Vector3(size.x, size.y, size.z * 0.5 - 0.012), Vector3(0.0, 0.0, half * size.z * 0.25),
				1.0 if half < 0.0 else 0.92)
	_box_on(b, key, door, Vector3(0.07, 0.05, 0.13), Vector3(side * -0.02, 0.0, -size.z * 0.25), 0.85)
	b.set_variation(0.5)


## Kommandantenkuppel mit Sehschlitzen und geteiltem Lukendeckel.
func _cupola(b: PropMeshBuilder) -> void:
	var key := _bp.paint_top
	var radius := _shape.cupola_radius
	var foot := Vector3(0.0, _shape.turret_height, _shape.cupola_z)
	var top := foot + Vector3(0.0, _shape.cupola_height, 0.0)
	b.set_variation(0.6)
	b.tube(key, PackedVector3Array([foot, foot + Vector3(0.0, _shape.cupola_height * 0.45, 0.0), top]),
			PackedFloat32Array([radius, radius * 1.04, radius * 0.94]), 12, PackedFloat32Array([0.85, 1.0, 0.95]), false, true)
	for i in 6:
		var angle := TAU * (float(i) + 0.5) / 6.0
		var out := Vector3(cos(angle), 0.0, sin(angle))
		var slit := ArmorKit.mount(foot + Vector3(0.0, _shape.cupola_height * 0.6, 0.0) + out * radius * 0.99, out, Vector3.UP)
		_box_on(b, key, slit, Vector3(0.17, 0.02, 0.07), Vector3.ZERO, 0.9)
		_box_on(b, &"void", slit, Vector3(0.12, 0.022, 0.03))
	if _wrecked:
		b.cylinder(&"void", top, top + Vector3(0.0, 0.004, 0.0), radius * 0.72, radius * 0.72, 10, 1.0, false, true)
		for x: float in [-1.0, 1.0]:
			b.box(key, top + Vector3(x * radius * 0.8, radius * 0.36, 0.0), Vector3(0.03, radius * 0.72, radius * 1.3),
					Transform3D.IDENTITY, 0.8)
	else:
		b.cylinder(key, top, top + Vector3(0.0, 0.035, 0.0), radius * 0.78, radius * 0.74, 10, 1.0, false, true)
		b.box(&"void", top + Vector3(0.0, 0.036, 0.0), Vector3(0.015, 0.004, radius * 1.45), Transform3D.IDENTITY)
	b.set_variation(0.5)


## Außenblende mit Rohrwiege und achsparallelem MG.
func _build_mantlet(b: PropMeshBuilder) -> void:
	var key := _bp.paint_top
	var size := _shape.mantlet_size
	b.set_variation(0.6)
	# leicht gewölbte Blende: in der Mitte dicker als am Rand
	var rear := PackedVector3Array()
	var front := PackedVector3Array()
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		rear.append(Vector3(corner.x * size.x * 0.5, corner.y * size.y * 0.5, -0.06))
		front.append(Vector3(corner.x * size.x * 0.42, corner.y * size.y * 0.4, -0.06 - size.z))
	ArmorKit.loft(b, key, [rear, front], true, true, PackedFloat32Array([0.85, 1.0]))
	b.set_variation(0.5)
	b.tube(key, PackedVector3Array([Vector3(0.0, 0.0, -0.06 - size.z), Vector3(0.0, 0.0, -_shape.sleeve.z)]),
			PackedFloat32Array([_shape.sleeve.x, _shape.sleeve.y]), 10, PackedFloat32Array([0.9, 1.0]), false, true)
	var mg := Vector3(size.x * 0.3, 0.02, -0.06 - size.z)
	_coax_muzzle = mg + Vector3(0.0, 0.0, -0.2)
	b.cylinder(&"tank_steel", mg, _coax_muzzle, 0.024, 0.02, 6, 0.9, false, true)
	# Sehöffnung des Richtschützen
	b.box(&"void", Vector3(-size.x * 0.3, size.y * 0.12, -0.06 - size.z - 0.002), Vector3(0.07, 0.05, 0.004), Transform3D.IDENTITY)


## Rohr, bei Panzer IV mit Kugel-Mündungsbremse.
func _build_barrel(b: PropMeshBuilder) -> void:
	_barrel_tube(b, _bp.paint_top, _shape.barrel)
	if _shape.muzzle_brake_steps > 0:
		var at := _bp.muzzle_distance - 0.16
		for side: float in [-1.0, 1.0]:
			b.box(&"void", Vector3(side * 0.106, 0.0, -at), Vector3(0.008, 0.07, 0.09), Transform3D.IDENTITY)


# ---------------------------------------------------------------- Hilfen

## Liefert die Lage eines Anbauteils auf der Platte zwischen zwei Punkten einer
## Seitenansicht (z, y): quer bei [param x], entlang bei [param t] (0 … 1).
## Lokale y-Achse = von der Platte weg ([param upward]: die Seite, die nach
## oben oder vorn zeigt), z = von [param from] nach [param to].
func _profile_mount(from: Vector2, to: Vector2, x: float, t: float, upward: bool) -> Transform3D:
	var a := Vector3(x, from.y, from.x)
	var c := Vector3(x, to.y, to.x)
	var along := (c - a).normalized()
	var out := along.cross(Vector3.RIGHT)
	var wanted := Vector3(0.0, 1.0, -0.35) if upward else Vector3(0.0, -0.2, 1.0)
	if out.dot(wanted) < 0.0:
		out = -out
	return ArmorKit.mount(a.lerp(c, t), out, along)


## Liefert den geschlossenen Umriss des Turms auf der Höhe [param y].
func _ring(half: Array[Vector2], y: float) -> PackedVector3Array:
	var ring := PackedVector3Array()
	for p in ArmorKit.symmetric_outline(PackedVector2Array(half)):
		ring.append(Vector3(p.x, y, p.y))
	return ring


## Liefert die Ecken der Turmplatte [param index] (0 vorn-seitlich, 1 seitlich,
## 2 hinten-seitlich): unten vorn, unten hinten, oben hinten, oben vorn.
func _turret_face(side: float, index: int) -> PackedVector3Array:
	var a := _shape.turret_base[index]
	var c := _shape.turret_base[index + 1]
	var d := _shape.turret_top[index + 1]
	var e := _shape.turret_top[index]
	return PackedVector3Array([Vector3(side * a.x, 0.02, a.y), Vector3(side * c.x, 0.02, c.y),
			Vector3(side * d.x, _shape.turret_height, d.y), Vector3(side * e.x, _shape.turret_height, e.y)])
