class_name TreeMeshLibrary
extends RefCounted
## Baum-Modelle der Karte (Graphics-Modelling).
##
## Entwurfsmuster: [b]Flyweight[/b] und [b]Factory Method[/b]. Jede Kombination
## aus Baumart und Wuchsform wird einmal gebaut ([method get_mesh]) und von
## allen Bäumen der Karte geteilt; rund 900 Bäume brauchen so nur
## [constant VARIANTS] × sechs Meshes. Welche Art an welcher Stelle steht,
## entscheidet [method choose] allein aus der Position (reproduzierbar).
##
## Alle Modelle stehen mit dem Fuß im Ursprung und sind bei Maßstab 1 etwa so
## hoch wie der alte Platzhalter-Baum (9,5 m). Abgebrochene Bäume
## ([constant Species.SNAPPED]) sind mindestens 2,2 m hoch, damit die
## Kollision des Bausteins (Zylinder bis 4 m) weiter ungefähr passt.

## Baumarten. Die Reihenfolge ist Teil der Schnittstelle (siehe Tests).
enum Species { SPRUCE, PINE, BIRCH, DEAD, SNAPPED, BURNT }

## Wuchsformen je Baumart.
const VARIANTS: int = 3
## Anteil zerstörter Bäume auch ohne Krater in der Nähe.
const BASE_DAMAGE: float = 0.025
## Geringste Höhe eines abgebrochenen Stamms in Metern.
const MIN_SNAPPED_HEIGHT: float = 2.2

## Fertige Meshes: Schlüssel "Art_Form" -> [ArrayMesh].
static var _cache: Dictionary = {}


## Liefert das gemeinsame Mesh für [param species] in der Wuchsform [param variant].
static func get_mesh(species: Species, variant: int) -> ArrayMesh:
	var form := posmod(variant, VARIANTS)
	var key := "%d_%d" % [species, form]
	if not _cache.has(key):
		_cache[key] = build(species, form).commit(PropMaterials.get_material)
	return _cache[key]


## Wählt Art (x) und Wuchsform (y) für einen Baum an [param position].
## [param damage] 0..1 ist die Wahrscheinlichkeit, dass der Baum zerschossen
## oder verbrannt ist (z. B. Kratermaske des Geländes an dieser Stelle).
static func choose(position: Vector3, damage: float = 0.0) -> Vector2i:
	var rng := PropRandom.generator_at(position, 11)
	var variant := rng.randi_range(0, VARIANTS - 1)
	var roll := rng.randf()
	var kind := rng.randf()
	if roll < clampf(damage, 0.0, 1.0) + BASE_DAMAGE:
		return Vector2i(Species.SNAPPED if kind < 0.62 else Species.BURNT, variant)
	# Flecken von rund 70 m: mal Fichtenforst, mal Kiefern und Birken gemischt
	var patch := PropRandom.noise(position.x, position.z, 70.0, 3)
	var spruce_share := lerpf(0.82, 0.25, smoothstep(0.4, 0.7, patch))
	if kind < spruce_share:
		return Vector2i(Species.SPRUCE, variant)
	if kind < spruce_share + (1.0 - spruce_share) * 0.5:
		return Vector2i(Species.PINE, variant)
	if kind < 0.96:
		return Vector2i(Species.BIRCH, variant)
	return Vector2i(Species.DEAD, variant)


## Baut die Geometrie einer Baumart (ohne Zwischenspeicher; für Tests und Werkzeuge).
static func build(species: Species, variant: int) -> PropMeshBuilder:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(species, variant)) + 1944
	var b := PropMeshBuilder.new()
	match species:
		Species.SPRUCE:
			_spruce(b, rng, rng.randf_range(9.0, 10.6), 0.0)
		Species.PINE:
			_pine(b, rng, rng.randf_range(9.6, 11.4))
		Species.BIRCH:
			_broadleaf(b, rng, rng.randf_range(8.0, 9.6), &"bark_birch", 0.13, true)
		Species.DEAD:
			_broadleaf(b, rng, rng.randf_range(6.0, 7.8), &"bark_dead", 0.18, false)
		Species.SNAPPED:
			_snapped(b, rng, variant)
		Species.BURNT:
			_burnt(b, rng)
	return b


# ---------------------------------------------------------------- Arten

## Fichte: gerader Stamm, viele Etagen hängender Zweige, spitzer Wipfel.
## [param from_height] > 0 baut nur den Teil oberhalb (für die abgebrochene Krone).
static func _spruce(b: PropMeshBuilder, rng: RandomNumberGenerator, height: float, from_height: float) -> void:
	var trunk := _trunk(b, &"bark_spruce", height, 0.21, 0.03, rng, 0.05, from_height)
	var tiers := 10 + rng.randi_range(0, 2)
	var first := rng.randf_range(1.5, 2.3)
	var widest := rng.randf_range(1.9, 2.4)
	for t in tiers:
		var f := float(t) / float(tiers - 1)
		var y := lerpf(first, height - 0.4, pow(f, 0.85))
		if y < from_height + 0.3:
			continue
		var radius := lerpf(widest, 0.32, pow(f, 0.8)) * rng.randf_range(0.88, 1.1)
		var count := maxi(5, int(round(lerpf(11.0, 5.0, f))))
		var center := _at(trunk, y - from_height)
		_bough_ring(b, &"needles_spruce", center, radius, 0.42, count, rng, 1.0)
		_bough_ring(b, &"needles_spruce", center + Vector3.UP * lerpf(0.42, 0.2, f), radius * 0.6, 0.3, maxi(4, count - 3), rng, 0.78)
	# Wipfeltrieb
	var top := _at(trunk, height - from_height)
	b.set_sway(1.0, 0.5)
	b.tube(&"needles_spruce", PackedVector3Array([top + Vector3.DOWN * 0.7, top + Vector3.UP * 0.45]),
			PackedFloat32Array([0.2, 0.0]), 6, PackedFloat32Array([0.7, 1.0]), false, false, 0.5, 1.0)
	b.set_sway(0.0)
	if from_height <= 0.0:
		_stubs(b, &"bark_spruce", trunk, 0.6, first, rng.randi_range(2, 4), rng, 0.5)


## Kiefer: hoher, leicht krummer Stamm, wenige Äste mit flachen Nadelschirmen.
static func _pine(b: PropMeshBuilder, rng: RandomNumberGenerator, height: float) -> void:
	var trunk := _trunk(b, &"bark_pine", height, 0.2, 0.07, rng, 0.13, 0.0)
	var crown_start := height * rng.randf_range(0.55, 0.66)
	var branches := rng.randi_range(5, 7)
	var angle := rng.randf() * TAU
	for i in branches:
		var f := float(i) / float(branches - 1)
		var origin := _at(trunk, lerpf(crown_start, height - 0.7, f))
		angle += 2.4 + rng.randf_range(-0.5, 0.5)
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		var length := lerpf(2.5, 1.1, f) * rng.randf_range(0.8, 1.15)
		var mid := origin + dir * length * 0.5 + Vector3.UP * length * 0.1
		var tip := origin + dir * length + Vector3.UP * length * 0.3
		b.tube(&"bark_pine", PackedVector3Array([origin, mid, tip]), PackedFloat32Array([0.075, 0.05, 0.025]), 5,
				PackedFloat32Array([0.8, 0.9, 1.0]), false, false, 0.0, 0.4)
		b.set_sway(0.7, 0.5)
		var spread := length * 0.42 + 0.45
		b.blob(&"needles_pine", tip + Vector3.UP * 0.12, Vector3(spread, 0.42, spread) * rng.randf_range(0.9, 1.15), rng, 0.26, 8, 5, 1.0, 0.42)
		if rng.randf() < 0.6:
			b.blob(&"needles_pine", mid + Vector3.UP * 0.3, Vector3(spread, 0.36, spread) * 0.62, rng, 0.3, 7, 4, 0.92, 0.42)
		b.set_sway(0.0)
	b.set_sway(0.9, 0.5)
	b.blob(&"needles_pine", _at(trunk, height) + Vector3.UP * 0.1, Vector3(1.15, 0.62, 1.15) * rng.randf_range(0.9, 1.15), rng, 0.28, 8, 5, 1.0, 0.45)
	b.set_sway(0.0)
	_stubs(b, &"bark_pine", trunk, 2.5, crown_start, rng.randi_range(2, 4), rng, 0.8)


## Laubbaum im Spätherbst: verzweigte Äste, bei [param leafy] wenige braungelbe Blattbüschel.
static func _broadleaf(b: PropMeshBuilder, rng: RandomNumberGenerator, height: float, bark: StringName,
		base_radius: float, leafy: bool) -> void:
	var trunk := _trunk(b, bark, height, base_radius, 0.035 if leafy else 0.07, rng, 0.1, 0.0)
	var twig_bark: StringName = &"bark_spruce" if leafy else bark
	var branches := rng.randi_range(9, 12) if leafy else rng.randi_range(5, 7)
	var angle := rng.randf() * TAU
	for i in branches:
		var f := float(i) / float(branches - 1)
		var origin := _at(trunk, lerpf(height * 0.34, height * 0.96, f))
		angle += 2.4 + rng.randf_range(-0.6, 0.6)
		var rise := deg_to_rad(rng.randf_range(32.0, 60.0))
		var dir := Vector3(cos(angle) * cos(rise), sin(rise), sin(angle) * cos(rise))
		var length := lerpf(2.5, 0.8, f) * rng.randf_range(0.8, 1.2)
		var mid := origin + dir * length * 0.5 + Vector3(rng.randf_range(-0.15, 0.15), 0.0, rng.randf_range(-0.15, 0.15))
		var tip := origin + dir * length + Vector3.DOWN * length * (0.2 if leafy else 0.0)
		var thick := lerpf(base_radius * 0.42, base_radius * 0.2, f)
		b.tube(twig_bark, PackedVector3Array([origin, mid, tip]), PackedFloat32Array([thick, thick * 0.6, thick * 0.18]), 5,
				PackedFloat32Array([0.85, 0.95, 1.0]), false, false, 0.0, 0.5)
		var ends: Array[Vector3] = [tip]
		for twig in 2:
			var turn := Basis(Vector3.UP, rng.randf_range(0.5, 1.1) * (1.0 if twig == 0 else -1.0))
			var twig_tip := mid + turn * dir * length * rng.randf_range(0.35, 0.55)
			b.tube(twig_bark, PackedVector3Array([mid, twig_tip]), PackedFloat32Array([thick * 0.45, thick * 0.12]), 4,
					PackedFloat32Array([0.9, 1.0]), false, false, 0.2, 0.6)
			ends.append(twig_tip)
		if leafy:
			b.set_sway(1.0, 1.0)
			for end in ends:
				if rng.randf() < 0.8:
					b.blob(&"leaves_autumn", end, Vector3(0.6, 0.42, 0.6) * rng.randf_range(0.75, 1.2), rng, 0.3, 6, 4, 1.0, 0.5)
			b.set_sway(0.0)
	if not leafy:
		_splinters(b, &"wood_split", _at(trunk, height), 0.07, 4, 0.35, rng)


## Vom Beschuss abgebrochener Stamm mit Splittern; bei zwei von drei Formen
## liegt die Krone daneben.
static func _snapped(b: PropMeshBuilder, rng: RandomNumberGenerator, variant: int) -> void:
	var break_height := rng.randf_range(MIN_SNAPPED_HEIGHT + 0.1, 3.6)
	var trunk := _trunk(b, &"bark_spruce", break_height, 0.23, 0.17, rng, 0.03, 0.0)
	_splinters(b, &"wood_split", _at(trunk, break_height), 0.17, 8, 0.9, rng)
	_stubs(b, &"bark_spruce", trunk, 0.8, break_height, rng.randi_range(2, 4), rng, 0.7)
	if variant % VARIANTS == 2:
		return
	# Krone liegt abgeknickt neben dem Stumpf, das dicke Ende am Stamm
	var heading := rng.randf() * TAU
	var along := Vector3(cos(heading), -0.05, sin(heading)).normalized()
	var side := along.cross(Vector3.UP).normalized()
	var lying := Basis(side, along, side.cross(along).normalized())
	var foot := Vector3(cos(heading), 0.0, sin(heading)) * 0.7 + Vector3.UP * 0.5
	b.set_transform(Transform3D(lying, foot))
	_spruce(b, rng, rng.randf_range(8.6, 9.8), break_height + 0.6)
	b.set_transform(Transform3D.IDENTITY)


## Ausgebrannter Baum: schwarzer Stamm mit ein paar Aststummeln.
static func _burnt(b: PropMeshBuilder, rng: RandomNumberGenerator) -> void:
	var height := rng.randf_range(4.6, 7.0)
	var trunk := _trunk(b, &"bark_burnt", height, 0.2, 0.08, rng, 0.08, 0.0)
	_splinters(b, &"bark_burnt", _at(trunk, height), 0.08, 5, 0.6, rng)
	var stubs := rng.randi_range(4, 6)
	var angle := rng.randf() * TAU
	for i in stubs:
		var origin := _at(trunk, lerpf(height * 0.35, height * 0.92, float(i) / float(stubs - 1)))
		angle += 2.4 + rng.randf_range(-0.6, 0.6)
		var rise := deg_to_rad(rng.randf_range(10.0, 50.0))
		var dir := Vector3(cos(angle) * cos(rise), sin(rise), sin(angle) * cos(rise))
		var length := rng.randf_range(0.5, 1.5)
		b.tube(&"bark_burnt", PackedVector3Array([origin, origin + dir * length * 0.6, origin + dir * length + Vector3.DOWN * 0.1]),
				PackedFloat32Array([0.06, 0.04, 0.015]), 5, PackedFloat32Array([0.8, 0.9, 1.0]), false, true)


# ---------------------------------------------------------------- Bauteile

## Stamm entlang +Y mit Wurzelanlauf und leichtem Schwung; liefert den Pfad.
## [param from_height] > 0 lässt den unteren Teil weg (Pfad beginnt dann im Ursprung).
static func _trunk(b: PropMeshBuilder, key: StringName, height: float, base_radius: float, top_radius: float,
		rng: RandomNumberGenerator, crook: float, from_height: float) -> PackedVector3Array:
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	var tones := PackedFloat32Array()
	var drift := Vector3.ZERO
	var fractions: Array[float] = [0.0, 0.04, 0.22, 0.42, 0.62, 0.82, 1.0]
	for k in fractions.size():
		var f: float = fractions[k]
		var y := lerpf(from_height, height, f) if from_height > 0.0 else height * f
		if k > 1:
			drift += Vector3(rng.randf_range(-crook, crook), 0.0, rng.randf_range(-crook, crook)) * (height / 6.0)
		var whole := y / height
		var radius := lerpf(base_radius, top_radius, pow(whole, 0.85))
		if k == 0 and from_height <= 0.0:
			radius *= 1.5   # Wurzelanlauf
		path.append(Vector3(drift.x, y - from_height, drift.z))
		radii.append(radius)
		tones.append(lerpf(0.7, 1.0, clampf(whole * 3.0, 0.0, 1.0)))
	b.tube(key, path, radii, 8, tones, from_height > 0.0, true)
	return path


## Liefert den Punkt auf dem Stammpfad in der Höhe [param y].
static func _at(path: PackedVector3Array, y: float) -> Vector3:
	for k in path.size() - 1:
		if y <= path[k + 1].y or k == path.size() - 2:
			var span := maxf(path[k + 1].y - path[k].y, 0.001)
			return path[k].lerp(path[k + 1], clampf((y - path[k].y) / span, 0.0, 1.0))
	return path[path.size() - 1]


## Kranz hängender Nadelzweige um [param center]: je Zweig vier Dreiecke,
## innen dunkel und fest, an der Spitze hell, ausgefranst und im Wind.
static func _bough_ring(b: PropMeshBuilder, key: StringName, center: Vector3, radius: float, droop: float,
		count: int, rng: RandomNumberGenerator, brightness: float) -> void:
	var start := rng.randf() * TAU
	b.set_sway(1.0, 1.0)
	for i in count:
		var angle := start + TAU * (float(i) + rng.randf_range(-0.25, 0.25)) / float(count)
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var length := radius * rng.randf_range(0.8, 1.12)
		var width := length * 0.37
		var p0 := center + dir * 0.04
		var p1 := center + dir * length * 0.55 + Vector3.DOWN * length * droop * 0.3
		var p2 := center + dir * length + Vector3.DOWN * length * droop
		var left := p1 - side * width + Vector3.DOWN * width * 0.5
		var right := p1 + side * width + Vector3.DOWN * width * 0.5
		b.set_variation(rng.randf_range(0.3, 0.7))
		var inner := 0.4 * brightness
		var mid := 0.8 * brightness
		b.tri_weighted(key, p0, p1, left, Vector3(inner, mid, mid * 0.85), Vector3(0.0, 0.3, 0.8))
		b.tri_weighted(key, p0, right, p1, Vector3(inner, mid * 0.85, mid), Vector3(0.0, 0.8, 0.3))
		b.tri_weighted(key, p1, p2, left, Vector3(mid, brightness, mid * 0.85), Vector3(0.3, 1.0, 0.8))
		b.tri_weighted(key, p1, right, p2, Vector3(mid, mid * 0.85, brightness), Vector3(0.3, 0.8, 1.0))
	b.set_variation(0.5)
	b.set_sway(0.0)


## Dürre Aststummel am Stamm zwischen [param from_y] und [param to_y].
static func _stubs(b: PropMeshBuilder, key: StringName, trunk: PackedVector3Array, from_y: float, to_y: float,
		count: int, rng: RandomNumberGenerator, length: float) -> void:
	for i in count:
		var origin := _at(trunk, rng.randf_range(from_y, maxf(to_y, from_y + 0.1)))
		var angle := rng.randf() * TAU
		var dir := Vector3(cos(angle), rng.randf_range(-0.15, 0.35), sin(angle)).normalized()
		b.tube(key, PackedVector3Array([origin, origin + dir * length * rng.randf_range(0.5, 1.0)]),
				PackedFloat32Array([0.035, 0.012]), 4, PackedFloat32Array([0.75, 0.95]), false, true)


## Splitterkranz an einer Bruchstelle: spitze Holzfasern rund um den Rand.
static func _splinters(b: PropMeshBuilder, key: StringName, center: Vector3, radius: float, count: int,
		max_length: float, rng: RandomNumberGenerator) -> void:
	for i in count:
		var angle := TAU * float(i) / float(count) + rng.randf_range(-0.2, 0.2)
		var foot := center + Vector3(cos(angle), 0.0, sin(angle)) * radius * rng.randf_range(0.35, 0.8) + Vector3.DOWN * 0.12
		var lean := Vector3(rng.randf_range(-0.12, 0.12), 1.0, rng.randf_range(-0.12, 0.12)).normalized()
		b.tube(key, PackedVector3Array([foot, foot + lean * rng.randf_range(0.18, max_length)]),
				PackedFloat32Array([radius * rng.randf_range(0.28, 0.42), 0.0]), 4, PackedFloat32Array([0.7, 1.0]), false, false)
