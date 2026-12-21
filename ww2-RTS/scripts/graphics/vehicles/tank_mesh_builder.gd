class_name TankMeshBuilder
extends RefCounted
## Baut die Bauteile eines Panzers (Graphics-Modelling).
##
## Entwurfsmuster: [b]Builder[/b] mit [b]Template Method[/b]. [method build]
## legt die Reihenfolge fest (Wanne, Laufwerk, Anbauteile, Turm, Blende, Rohr,
## Ketten); die Unterklassen [T34MeshBuilder] und [PanzerMeshBuilder] liefern
## die Formen ihres Typs über die Hooks [method _build_hull],
## [method _build_hull_details], [method _build_turret], [method _build_mantlet]
## und [method _build_barrel]. Räder und Ketten baut diese Klasse für alle Typen
## aus dem [TankBlueprint].
##
## Bauplan, Ausführung ([constant VARIANTS] Stück: andere Anbauteile und
## Schäden an den Kettenblechen) und Zustand (fahrbereit oder ausgebrannt)
## bestimmen das Ergebnis vollständig: derselbe Panzer sieht bei jedem Start
## gleich aus.

## Ausführungen je Typ.
const VARIANTS: int = 3
## Phasen der laufenden Kette (Verschiebung um je ein Viertel Glied).
const TRACK_PHASES: int = 4
## Ecken großer und kleiner Räder.
const WHEEL_SEGMENTS: int = 14
const ROLLER_SEGMENTS: int = 10

## Bauplan des Typs.
var _bp: TankBlueprint
## Ausführung (0 … [constant VARIANTS] − 1).
var _variant: int = 0
## Ausgebranntes Wrack statt fahrbereitem Panzer.
var _wrecked: bool = false
## Zufall mit festem Startwert aus Typ, Ausführung und Zustand.
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Mündungen der Maschinengewehre: Die Hooks tragen sie ein, wenn sie das
## Bug-MG (in der Wanne) und das achsparallele MG (am Schildzapfen) bauen.
var _bow_mg_muzzle: Vector3 = Vector3.ZERO
var _coax_muzzle: Vector3 = Vector3.ZERO


## Legt den Baumeister für [param blueprint] in der Ausführung [param variant] an.
func _init(blueprint: TankBlueprint, variant: int = 0, wrecked: bool = false) -> void:
	_bp = blueprint
	_variant = posmod(variant, VARIANTS)
	_wrecked = wrecked
	_rng.seed = hash(Vector3i(blueprint.kind, _variant, 1 if wrecked else 0)) + 1943


## Baut alle Teile des Panzers (Template Method).
func build() -> TankParts:
	var parts := TankParts.new()
	parts.blueprint = _bp
	parts.variant = _variant
	parts.wrecked = _wrecked
	var hull := PropMeshBuilder.new()
	_build_hull(hull)
	_build_running_gear(hull)
	_build_hull_details(hull)
	var turret := PropMeshBuilder.new()
	_build_turret(turret)
	var mantlet := PropMeshBuilder.new()
	_build_mantlet(mantlet)
	var barrel := PropMeshBuilder.new()
	_build_barrel(barrel)
	parts.hull = hull.commit(_material)
	parts.turret = turret.commit(_material)
	parts.mantlet = mantlet.commit(_material)
	parts.barrel = barrel.commit(_material)
	parts.bow_mg_muzzle = _bow_mg_muzzle
	parts.coax_muzzle = _coax_muzzle
	parts.triangle_count = hull.triangle_count() + turret.triangle_count() + mantlet.triangle_count() \
			+ barrel.triangle_count()
	var layout := _bp.track_layout()
	parts.track_pitch = layout.link_pitch()
	for phase in TRACK_PHASES:
		var track := PropMeshBuilder.new()
		layout.build_links(track, &"tank_track", _bp.track_width, float(phase) / float(TRACK_PHASES))
		if phase == 0:
			parts.triangle_count += track.triangle_count() * 2
		parts.track_phases.append(track.commit(_material))
	if _wrecked:
		var broken := PropMeshBuilder.new()
		layout.build_links(broken, &"tank_track", _bp.track_width, 0.0, _bp.road_wheel_height())
		parts.track_broken = broken.commit(_material)
		parts.rest_turret_yaw = deg_to_rad(_rng.randf_range(25.0, 80.0) * (1.0 if _rng.randf() < 0.5 else -1.0))
		parts.rest_gun_elevation = deg_to_rad(_bp.elevation_min)
	return parts


# ---------------------------------------------------------------- Hooks

## Hook: Wanne (Panzerplatten ohne Anbauteile).
func _build_hull(_b: PropMeshBuilder) -> void:
	pass


## Hook: Anbauteile der Wanne (Luken, Werkzeug, Auspuff, Abzeichen).
func _build_hull_details(_b: PropMeshBuilder) -> void:
	pass


## Hook: Turm ohne Kanone, Ursprung in der Mitte des Drehkranzes.
func _build_turret(_b: PropMeshBuilder) -> void:
	pass


## Hook: Blende und Rohrwiege, Ursprung am Schildzapfen, Rohr entlang −Z.
func _build_mantlet(_b: PropMeshBuilder) -> void:
	pass


## Hook: Rohr, Ursprung am Schildzapfen, Mündung bei −[member TankBlueprint.muzzle_distance].
func _build_barrel(_b: PropMeshBuilder) -> void:
	pass


## Hook: eine Laufrolle auf der Seite [param side] (−1 links, +1 rechts).
func _road_wheel(b: PropMeshBuilder, side: float, z: float) -> void:
	_wheel(b, side, Vector2(z, _bp.road_wheel_height()), _bp.road_wheel_radius, _bp.road_wheel_width, 0.045, 0.3,
			WHEEL_SEGMENTS)


# ---------------------------------------------------------------- Laufwerk

## Baut Laufrollen, Stützrollen, Treibrad und Leitrad beider Seiten.
func _build_running_gear(b: PropMeshBuilder) -> void:
	for side: float in [-1.0, 1.0]:
		for z in _bp.road_wheels:
			_road_wheel(b, side, z)
		for z in _bp.return_rollers:
			_wheel(b, side, Vector2(z, _bp.return_roller_height), _bp.return_roller_radius, _bp.track_width * 0.5,
					0.02, 0.4, ROLLER_SEGMENTS)
		_drive_wheel(b, side, _bp.sprocket, true)
		_drive_wheel(b, side, _bp.idler, false)


## Rad mit Gummibandage: zwei Scheiben mit Nut für die Führungszähne der
## Kette, außen eine gewölbte Radschüssel mit Nabe. [param at] ist die Achse
## als [code]Vector2(z, y)[/code], [param dish] die Wölbung der Schüssel und
## [param hub] der Nabenradius als Anteil des Radius.
func _wheel(b: PropMeshBuilder, side: float, at: Vector2, radius: float, width: float, dish: float, hub: float,
		segments: int) -> void:
	var axis := Vector3(side, 0.0, 0.0)
	var middle := Vector3(side * _bp.track_center, at.y, at.x)
	var disc := width * 0.4
	var inner := middle - axis * width * 0.5
	var outer := middle + axis * width * 0.5
	b.cylinder(&"tank_rubber", inner, inner + axis * disc, radius, radius, segments, 0.8, true, true)
	b.cylinder(&"tank_rubber", outer - axis * disc, outer, radius, radius, segments, 0.95, true, true)
	var rim := radius * 0.8
	b.tube(_bp.paint_hull, PackedVector3Array([outer, outer + axis * dish, outer + axis * (dish + 0.035)]),
			PackedFloat32Array([rim, radius * hub * 1.5, radius * hub]), segments, PackedFloat32Array([0.7, 1.0, 0.9]),
			false, true)
	# Achse zwischen den Scheiben
	b.cylinder(_bp.paint_hull, inner + axis * disc, outer - axis * disc, radius * 0.45, radius * 0.45, 6, 0.5, false, false)


## Treibrad ([param toothed]) oder Leitrad: zwei schmale Scheiben, zwischen
## denen die Führungszähne der Kette laufen, mit Nabe und Achsgehäuse zur Wanne.
func _drive_wheel(b: PropMeshBuilder, side: float, wheel: Vector3, toothed: bool) -> void:
	var axis := Vector3(side, 0.0, 0.0)
	var middle := Vector3(side * _bp.track_center, wheel.y, wheel.x)
	var half := _bp.track_width * 0.32
	var radius := wheel.z - 0.012
	var segments := 12 if toothed else WHEEL_SEGMENTS
	for offset: float in [-1.0, 1.0]:
		var from := middle + axis * (offset * half - 0.02)
		b.cylinder(_bp.paint_hull, from, from + axis * 0.04, radius, radius, segments, 0.75 if offset < 0.0 else 0.95,
				true, true)
	b.cylinder(_bp.paint_hull, middle - axis * half, middle + axis * half, radius * 0.5, radius * 0.5, 8, 0.55, false, false)
	var face := middle + axis * (half + 0.02)
	b.tube(_bp.paint_hull, PackedVector3Array([face, face + axis * 0.02, face + axis * 0.05]),
			PackedFloat32Array([radius * (0.62 if toothed else 0.8), radius * 0.36, radius * 0.24]), segments,
			PackedFloat32Array([0.75, 0.95, 0.85]), false, true)
	# Speichen als flache Stege
	var spokes := 6 if toothed else 5
	for i in spokes:
		var angle := TAU * float(i) / float(spokes)
		var spoke := Vector3(0.0, sin(angle), cos(angle))
		b.box(_bp.paint_hull, Vector3.ZERO, Vector3(0.03, radius * 0.5, 0.05),
				Transform3D(Basis(Vector3.RIGHT, PI * 0.5 - angle), face + spoke * radius * 0.62 + axis * 0.012), 0.9)
	# Achsgehäuse (Seitenvorgelege) bis an die Wannenwand
	var reach := _bp.track_width * 0.5 + 0.3
	b.cylinder(_bp.paint_hull, middle - axis * reach, middle - axis * half, radius * 0.45, radius * 0.45, 8, 0.6, false, false)


# ---------------------------------------------------------------- Gemeinsame Teile

## Rohr entlang −Z aus Abschnitten [code]Vector2(Abstand vom Schildzapfen, Radius)[/code],
## vorn mit dunkler Seele.
func _barrel_tube(b: PropMeshBuilder, key: StringName, profile: PackedVector2Array, segments: int = 10) -> void:
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	var tones := PackedFloat32Array()
	for i in profile.size():
		path.append(Vector3(0.0, 0.0, -profile[i].x))
		radii.append(profile[i].y)
		tones.append(lerpf(0.85, 1.0, float(i) / float(maxi(profile.size() - 1, 1))))
	b.tube(key, path, radii, segments, tones, true, true)
	var tip := path[path.size() - 1]
	b.cylinder(&"void", tip, tip + Vector3(0.0, 0.0, -0.004), _bp.caliber * 0.5, _bp.caliber * 0.5, 8, 1.0, false, true)


## Kasten, der mit seiner Unterseite auf der Lage [param xf] sitzt (y = von der
## Platte weg). [param offset] verschiebt ihn in der Platte.
func _box_on(b: PropMeshBuilder, key: StringName, xf: Transform3D, size: Vector3, offset: Vector3 = Vector3.ZERO,
		tone: float = 1.0) -> void:
	b.box(key, Vector3(offset.x, offset.y + size.y * 0.5, offset.z), size, xf, tone, 0, tone * 0.8)


## Flache runde Luke oder Deckel auf der Lage [param xf].
func _disc_on(b: PropMeshBuilder, key: StringName, xf: Transform3D, radius: float, height: float,
		segments: int = 10, tone: float = 1.0) -> void:
	b.cylinder(key, xf.origin, xf.origin + xf.basis.y * height, radius, radius, segments, tone, false, true)


## Ersatzkettenglieder nebeneinander auf der Lage [param xf] (quer zur lokalen z-Achse).
func _spare_links(b: PropMeshBuilder, xf: Transform3D, count: int, across: float) -> void:
	var pitch := _bp.track_pitch
	for i in count:
		b.set_variation(_rng.randf())
		_box_on(b, &"tank_track", xf, Vector3(across, 0.04, pitch * 0.85),
				Vector3(0.0, 0.0, (float(i) - float(count - 1) * 0.5) * pitch), 0.9 if i % 2 == 0 else 0.75)
	b.set_variation(0.5)


## Kanister (20 Liter) auf der Lage [param xf].
func _jerrycan(b: PropMeshBuilder, xf: Transform3D, offset: Vector3) -> void:
	b.set_variation(_rng.randf())
	_box_on(b, _bp.paint_top, xf, Vector3(0.16, 0.42, 0.34), offset, 0.95)
	_box_on(b, _bp.paint_top, xf, Vector3(0.05, 0.05, 0.18), offset + Vector3(0.0, 0.42, 0.0), 0.8)
	b.set_variation(0.5)


## Liefert das Material für [param key], bei einem Wrack die verbrannte Fassung.
func _material(key: StringName) -> ShaderMaterial:
	if _wrecked:
		return TankMaterials.get_wrecked_material(key)
	return TankMaterials.get_material(key)
