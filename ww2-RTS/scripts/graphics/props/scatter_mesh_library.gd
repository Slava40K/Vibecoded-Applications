class_name ScatterMeshLibrary
extends RefCounted
## Modelle für das Streugut des Geländes (Graphics-Modelling): Grasbüschel,
## hohes dürres Gras, Stoppeln, Farn, Büsche, Steine, Baumstümpfe, liegende
## Stämme und Trümmer an Kratern.
##
## Entwurfsmuster: [b]Flyweight[/b] und [b]Factory Method[/b] wie bei
## [TreeMeshLibrary]: jede Form wird einmal gebaut und von tausenden
## Exemplaren ([MultiMesh] in [GroundScatter]) geteilt.
##
## Alle Modelle liegen mit dem Fuß im Ursprung und reichen ein Stück in den
## Boden, damit sie an Hängen nicht schweben.

## Arten von Streugut. Die Reihenfolge ist Teil der Schnittstelle (siehe Tests).
enum Kind { GRASS, TALL_GRASS, STUBBLE, FERN, BUSH, ROCK, STUMP, LOG, DEBRIS }

## Formen je Art.
const VARIANTS: int = 3

## Fertige Meshes: Schlüssel "Art_Form" -> [ArrayMesh].
static var _cache: Dictionary = {}


## Liefert das gemeinsame Mesh für [param kind] in der Form [param variant].
static func get_mesh(kind: Kind, variant: int) -> ArrayMesh:
	var form := posmod(variant, VARIANTS)
	var key := "%d_%d" % [kind, form]
	if not _cache.has(key):
		_cache[key] = build(kind, form).commit(PropMaterials.get_material)
	return _cache[key]


## Baut die Geometrie einer Art (ohne Zwischenspeicher; für Tests und Werkzeuge).
static func build(kind: Kind, variant: int) -> PropMeshBuilder:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(kind, variant)) + 4711
	var b := PropMeshBuilder.new()
	match kind:
		Kind.GRASS:
			_grass_patch(b, rng)
		Kind.TALL_GRASS:
			_tall_grass(b, rng)
		Kind.STUBBLE:
			_stubble(b, rng)
		Kind.FERN:
			_fern(b, rng)
		Kind.BUSH:
			_bush(b, rng, variant)
		Kind.ROCK:
			_rocks(b, rng)
		Kind.STUMP:
			_stump(b, rng)
		Kind.LOG:
			_log(b, rng, variant)
		Kind.DEBRIS:
			_debris(b, rng)
	return b


# ---------------------------------------------------------------- Arten

## Ein Fleck Wiese von gut einem Meter: mehrere Büschel breiter Halme.
static func _grass_patch(b: PropMeshBuilder, rng: RandomNumberGenerator) -> void:
	var tufts := rng.randi_range(5, 7)
	for t in tufts:
		var angle := rng.randf() * TAU
		var foot := Vector3(cos(angle), 0.0, sin(angle)) * sqrt(rng.randf()) * 0.6
		_tuft(b, rng, foot, rng.randi_range(4, 6), rng.randf_range(0.22, 0.5), rng.randf_range(0.055, 0.085), 0.12)


## Hohes, dürres Gras in einem dichten Horst.
static func _tall_grass(b: PropMeshBuilder, rng: RandomNumberGenerator) -> void:
	for t in 3:
		var foot := Vector3(rng.randf_range(-0.25, 0.25), 0.0, rng.randf_range(-0.25, 0.25))
		_tuft(b, rng, foot, rng.randi_range(6, 8), rng.randf_range(0.6, 1.05), rng.randf_range(0.05, 0.075), 0.85)


## Stoppeln eines abgeernteten Felds: kurze, steife Halme in zwei Reihen.
static func _stubble(b: PropMeshBuilder, rng: RandomNumberGenerator) -> void:
	b.set_sway(0.25)
	for row: float in [-0.22, 0.22]:
		for i in 6:
			var foot := Vector3(row + rng.randf_range(-0.05, 0.05), -0.03, -0.75 + float(i) * 0.3 + rng.randf_range(-0.08, 0.08))
			var side := Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)).normalized()
			var lean := Vector3(rng.randf_range(-0.05, 0.05), 0.0, rng.randf_range(-0.05, 0.05))
			b.set_variation(rng.randf_range(0.3, 0.75))
			b.blade(&"grass_dry", foot, side, lean, 0.06, rng.randf_range(0.13, 0.24), 1, 0.5, 1.0)
	b.set_variation(0.5)
	b.set_sway(0.0)


## Farn: Wedel, die im Bogen nach außen fallen.
static func _fern(b: PropMeshBuilder, rng: RandomNumberGenerator) -> void:
	var fronds := rng.randi_range(6, 8)
	var start := rng.randf() * TAU
	b.set_sway(0.6, 1.0)
	for i in fronds:
		var angle := start + TAU * (float(i) + rng.randf_range(-0.3, 0.3)) / float(fronds)
		var out := Vector3(cos(angle), 0.0, sin(angle))
		var side := Vector3(-out.z, 0.0, out.x)
		var length := rng.randf_range(0.45, 0.8)
		b.set_variation(rng.randf_range(0.3, 0.7))
		b.blade(&"fern", Vector3(0.0, -0.04, 0.0) + out * 0.05, side, out * length, rng.randf_range(0.2, 0.3),
				rng.randf_range(0.28, 0.5), 3, 0.45, 1.0)
	b.set_variation(0.5)
	b.set_sway(0.0)


## Busch: Laubballen auf kurzen Trieben; Form 2 ist ein fast kahles Dornengestrüpp.
static func _bush(b: PropMeshBuilder, rng: RandomNumberGenerator, variant: int) -> void:
	var bramble := variant % VARIANTS == 2
	var leaves: StringName = &"leaves_bramble" if bramble else &"leaves_bush"
	var balls := rng.randi_range(3, 5)
	for i in balls:
		var angle := rng.randf() * TAU
		var reach := rng.randf_range(0.0, 0.55)
		var height := rng.randf_range(0.45, 1.05)
		var top := Vector3(cos(angle) * reach, height, sin(angle) * reach)
		b.tube(&"bark_spruce", PackedVector3Array([Vector3(top.x * 0.2, -0.05, top.z * 0.2), top * Vector3(0.7, 0.6, 0.7), top]),
				PackedFloat32Array([0.035, 0.025, 0.012]), 4, PackedFloat32Array([0.6, 0.8, 0.9]), false, false, 0.0, 0.4)
		b.set_sway(0.6, 1.0 if bramble else 0.75)
		b.set_variation(rng.randf_range(0.3, 0.7))
		var size := rng.randf_range(0.42, 0.72)
		b.blob(leaves, top, Vector3(size, size * rng.randf_range(0.6, 0.85), size), rng, 0.3, 7, 4, 1.0, 0.45)
		b.set_variation(0.5)
		b.set_sway(0.0)
	if bramble:
		# Kahle Ruten, die aus dem Gestrüpp ragen
		for i in 6:
			var angle := rng.randf() * TAU
			var tip := Vector3(cos(angle) * rng.randf_range(0.5, 1.0), rng.randf_range(0.7, 1.4), sin(angle) * rng.randf_range(0.5, 1.0))
			b.tube(&"bark_dead", PackedVector3Array([Vector3.ZERO, tip * Vector3(0.4, 0.7, 0.4), tip]),
					PackedFloat32Array([0.02, 0.014, 0.004]), 4, PackedFloat32Array([0.7, 0.9, 1.0]), false, false, 0.0, 0.7)


## Feldsteine: ein bis drei kantige Brocken, halb im Boden.
static func _rocks(b: PropMeshBuilder, rng: RandomNumberGenerator) -> void:
	var count := rng.randi_range(1, 3)
	for i in count:
		var size := rng.randf_range(0.16, 0.42) * (1.0 if i == 0 else 0.6)
		var spot := Vector3(rng.randf_range(-0.35, 0.35), size * 0.25, rng.randf_range(-0.35, 0.35)) * (0.0 if i == 0 else 1.0)
		spot.y = size * 0.22
		b.set_variation(rng.randf_range(0.3, 0.7))
		b.blob(&"rock", spot, Vector3(size * rng.randf_range(0.9, 1.5), size * rng.randf_range(0.55, 0.85), size), rng,
				0.22, 6, 4, 1.0, 0.55, true, Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3.ZERO))
	b.set_variation(0.5)


## Baumstumpf mit Wurzelanläufen; die Schnitt- oder Bruchfläche ist helles Holz.
static func _stump(b: PropMeshBuilder, rng: RandomNumberGenerator) -> void:
	var height := rng.randf_range(0.3, 0.75)
	var radius := rng.randf_range(0.18, 0.26)
	b.tube(&"bark_spruce", PackedVector3Array([Vector3(0, -0.1, 0), Vector3(0, 0.12, 0), Vector3(0, height, 0)]),
			PackedFloat32Array([radius * 1.55, radius * 1.1, radius]), 8, PackedFloat32Array([0.6, 0.85, 1.0]), false, false)
	b.cylinder(&"wood_split", Vector3(0, height - 0.01, 0), Vector3(0, height, 0), radius * 0.98, radius * 0.98, 8, 1.0, false, true)
	for i in rng.randi_range(3, 6):
		var angle := rng.randf() * TAU
		var foot := Vector3(cos(angle), 0.0, sin(angle)) * radius * rng.randf_range(0.3, 0.85) + Vector3.UP * (height - 0.05)
		b.tube(&"wood_split", PackedVector3Array([foot, foot + Vector3(rng.randf_range(-0.05, 0.05), rng.randf_range(0.12, 0.45), rng.randf_range(-0.05, 0.05))]),
				PackedFloat32Array([radius * 0.3, 0.0]), 4, PackedFloat32Array([0.7, 1.0]), false, false)
	# Wurzelanläufe
	for i in 4:
		var angle := TAU * float(i) / 4.0 + rng.randf_range(-0.4, 0.4)
		var out := Vector3(cos(angle), 0.0, sin(angle))
		b.tube(&"bark_spruce", PackedVector3Array([out * radius * 0.6 + Vector3.UP * 0.22, out * radius * 1.7 + Vector3.UP * 0.02, out * radius * 2.6 + Vector3.DOWN * 0.08]),
				PackedFloat32Array([radius * 0.42, radius * 0.3, radius * 0.1]), 5, PackedFloat32Array([0.8, 0.7, 0.55]), false, false)


## Liegender Stamm mit Aststummeln; Form 2 ist ein Haufen dürrer Äste.
static func _log(b: PropMeshBuilder, rng: RandomNumberGenerator, variant: int) -> void:
	if variant % VARIANTS == 2:
		for i in 7:
			var heading := rng.randf_range(-0.5, 0.5) + (PI if i % 2 == 0 else 0.0)
			var from := Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(0.02, 0.22), rng.randf_range(-0.4, 0.4))
			var dir := Vector3(cos(heading), rng.randf_range(-0.05, 0.12), sin(heading)).normalized()
			var length := rng.randf_range(1.0, 2.1)
			b.tube(&"bark_dead" if i % 3 == 0 else &"bark_spruce", PackedVector3Array([from, from + dir * length * 0.5 + Vector3.UP * 0.05, from + dir * length]),
					PackedFloat32Array([0.045, 0.035, 0.012]), 5, PackedFloat32Array([0.7, 0.9, 1.0]), true, false)
		return
	var length := rng.randf_range(3.0, 4.8)
	var radius := rng.randf_range(0.15, 0.21)
	var half := Vector3(length * 0.5, 0.0, 0.0)
	var lift := Vector3.UP * radius * 0.8
	b.tube(&"bark_spruce", PackedVector3Array([-half + lift, lift + Vector3(0, 0.02, rng.randf_range(-0.08, 0.08)), half + lift * 0.75]),
			PackedFloat32Array([radius, radius * 0.85, radius * 0.6]), 8, PackedFloat32Array([0.85, 1.0, 1.0]), false, false)
	b.cylinder(&"wood_split", -half + lift, -half + lift + Vector3.LEFT * 0.01, radius * 0.97, radius * 0.97, 8, 1.0, false, true)
	_splinter_fan(b, rng, half + lift * 0.75, Vector3.RIGHT, radius * 0.6)
	for i in rng.randi_range(3, 5):
		var at := lerpf(-length * 0.35, length * 0.45, rng.randf())
		var angle := rng.randf_range(0.2, PI - 0.2)
		var dir := Vector3(rng.randf_range(-0.3, 0.3), sin(angle), cos(angle)).normalized()
		var origin := Vector3(at, lift.y, 0.0)
		b.tube(&"bark_spruce", PackedVector3Array([origin, origin + dir * rng.randf_range(0.3, 0.9)]),
				PackedFloat32Array([0.04, 0.012]), 4, PackedFloat32Array([0.8, 1.0]), false, true)


## Auswurf am Kraterrand: Erdbrocken, kleine Steine und Holzsplitter.
static func _debris(b: PropMeshBuilder, rng: RandomNumberGenerator) -> void:
	for i in rng.randi_range(4, 6):
		var size := rng.randf_range(0.07, 0.2)
		var spot := Vector3(rng.randf_range(-0.6, 0.6), size * 0.3, rng.randf_range(-0.6, 0.6))
		b.set_variation(rng.randf_range(0.25, 0.75))
		b.blob(&"clod" if i % 3 != 0 else &"rock", spot, Vector3(size * rng.randf_range(0.9, 1.4), size * 0.7, size), rng,
				0.3, 5, 3, 1.0, 0.5, true)
	b.set_variation(0.5)
	for i in rng.randi_range(2, 4):
		var from := Vector3(rng.randf_range(-0.6, 0.6), 0.03, rng.randf_range(-0.6, 0.6))
		var heading := rng.randf() * TAU
		var dir := Vector3(cos(heading), rng.randf_range(0.0, 0.25), sin(heading)).normalized()
		b.tube(&"wood_split", PackedVector3Array([from, from + dir * rng.randf_range(0.25, 0.7)]),
				PackedFloat32Array([0.025, 0.004]), 4, PackedFloat32Array([0.8, 1.0]), true, false)


# ---------------------------------------------------------------- Bauteile

## Ein Büschel Halme um [param foot]; [param dry_share] = Anteil dürrer Halme.
static func _tuft(b: PropMeshBuilder, rng: RandomNumberGenerator, foot: Vector3, blades: int, height: float,
		width: float, dry_share: float) -> void:
	b.set_sway(1.0)
	for i in blades:
		var angle := rng.randf() * TAU
		var out := Vector3(cos(angle), 0.0, sin(angle))
		var side := Vector3(-out.z, 0.0, out.x)
		var blade_height := height * rng.randf_range(0.6, 1.1)
		var key: StringName = &"grass_dry" if rng.randf() < dry_share else &"grass"
		b.set_variation(rng.randf_range(0.25, 0.75))
		b.blade(key, foot + out * 0.03 + Vector3.DOWN * 0.06, side, out * blade_height * rng.randf_range(0.2, 0.6), width,
				blade_height, 2 if blade_height > 0.3 else 1, 0.4, 1.0)
	b.set_variation(0.5)
	b.set_sway(0.0)


## Splitter an einem Bruchende in Richtung [param dir].
static func _splinter_fan(b: PropMeshBuilder, rng: RandomNumberGenerator, center: Vector3, dir: Vector3, radius: float) -> void:
	for i in 5:
		var angle := TAU * float(i) / 5.0
		var foot := center + Vector3(0.0, cos(angle), sin(angle)) * radius * 0.6
		b.tube(&"wood_split", PackedVector3Array([foot - dir * 0.05, foot + dir * rng.randf_range(0.12, 0.4)]),
				PackedFloat32Array([radius * 0.4, 0.0]), 4, PackedFloat32Array([0.7, 1.0]), false, false)
