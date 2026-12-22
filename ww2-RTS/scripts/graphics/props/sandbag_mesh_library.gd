class_name SandbagMeshLibrary
extends RefCounted
## Sandsack-Modelle für [code]sandbags.tscn[/code] (Graphics-Modelling).
##
## Entwurfsmuster: [b]Flyweight[/b] und [b]Factory Method[/b], wie bei
## [TreeMeshLibrary]. Eine Stellung ist 3 m breit, 0,9 m hoch und 0,6 m tief
## (wie die Kollision des Bausteins) und besteht aus 14 gestapelten Säcken in
## drei Lagen. Statt Quadern sind die Säcke jetzt prall gefüllte, leicht
## durchhängende Körper mit zugebundenen Enden. Es gibt [constant VARIANTS]
## Formen, darunter eine mit heruntergefallenem Sack.

## Formen der Stellung.
const VARIANTS: int = 3
## Säcke je Lage, von unten nach oben.
const ROWS: Array[int] = [5, 5, 4]
## Abstand der Säcke in einer Lage (Meter).
const SPACING: float = 0.6
## Höhe einer Lage (Meter).
const ROW_HEIGHT: float = 0.3

## Fertige Meshes: Form -> [ArrayMesh].
static var _cache: Dictionary = {}


## Liefert das gemeinsame Mesh der Form [param variant].
static func get_mesh(variant: int) -> ArrayMesh:
	var form := posmod(variant, VARIANTS)
	if not _cache.has(form):
		_cache[form] = build(form).commit(PropMaterials.get_material)
	return _cache[form]


## Wählt die Form für eine Stellung an [param position].
static func choose(position: Vector3) -> int:
	return PropRandom.generator_at(position, 31).randi_range(0, VARIANTS - 1)


## Zahl der Säcke einer Stellung (jede Form gleich viele).
static func bag_count() -> int:
	var total := 0
	for count in ROWS:
		total += count
	return total


## Baut die Geometrie einer Stellung (ohne Zwischenspeicher; für Tests und Werkzeuge).
## [param max_bags] ≥ 0 baut nur die ersten Säcke, Lage für Lage von unten
## (Baufortschritt der Pioniere); sie liegen genau wie in der fertigen Stellung.
static func build(variant: int, max_bags: int = -1) -> PropMeshBuilder:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(variant) + 1941
	var b := PropMeshBuilder.new()
	var placed := 0
	for row in ROWS.size():
		var count := ROWS[row]
		var start := -float(count - 1) * SPACING * 0.5
		for k in count:
			if variant == 2 and row == 2 and k == count - 1:
				continue   # dieser Sack ist heruntergefallen (siehe unten)
			if max_bags >= 0 and placed >= max_bags:
				return b
			placed += 1
			var x := start + float(k) * SPACING + (0.15 if row == 1 else 0.0)
			var yaw := deg_to_rad(rng.randf_range(-6.0, 6.0))
			var roll := deg_to_rad(rng.randf_range(-3.0, 3.0))
			var xf := Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, roll),
					Vector3(x, 0.15 + float(row) * ROW_HEIGHT - float(row) * 0.012, rng.randf_range(-0.03, 0.03)))
			_bag(b, rng, xf)
	if variant == 2 and (max_bags < 0 or placed < max_bags):
		# Heruntergefallener Sack liegt schräg vor der Stellung
		_bag(b, rng, Transform3D(Basis(Vector3.UP, 0.9) * Basis(Vector3.RIGHT, 0.25), Vector3(1.05, 0.14, 0.5)))
	return b


## Ein Sack: flachgedrückter Klumpen mit zwei zugebundenen Zipfeln.
static func _bag(b: PropMeshBuilder, rng: RandomNumberGenerator, xf: Transform3D) -> void:
	var key: StringName = &"burlap_dark" if rng.randf() < 0.3 else &"burlap"
	b.set_variation(rng.randf())
	b.blob(key, Vector3.ZERO, Vector3(0.31, 0.165, 0.28), rng, 0.07, 10, 6, rng.randf_range(0.92, 1.08), 0.55, false, xf)
	# Zipfel an beiden Enden
	for side: float in [-1.0, 1.0]:
		var root := Vector3(side * 0.27, 0.02, 0.0)
		var tip := root + Vector3(side * rng.randf_range(0.06, 0.1), rng.randf_range(-0.02, 0.05), rng.randf_range(-0.04, 0.04))
		b.tri(key, xf * (root + Vector3(0.0, 0.05, 0.05)), xf * tip, xf * (root + Vector3(0.0, -0.04, -0.05)), 0.8)
		b.tri(key, xf * (root + Vector3(0.0, -0.04, -0.05)), xf * tip, xf * (root + Vector3(0.0, 0.05, 0.05)), 0.7)
