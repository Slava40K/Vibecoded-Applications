class_name SandbagWallBuilder
extends RefCounted
## Schichtet Sandsackwälle beliebiger Länge und Höhe (Graphics-Modelling,
## Entwurfsmuster [b]Builder[/b]).
##
## Die Stellung [code]sandbags.tscn[/code] ist ein fester Baustein von 3 m
## ([SandbagMeshLibrary]). Für das befestigte Feldquartier braucht es lange
## Wälle, Bögen und Brüstungen: Diese Klasse legt die Säcke Lage für Lage
## entlang eines [FieldHQLayout.Wall], im Verband (jede zweite Lage um einen
## halben Sack versetzt) und mit leichter Unordnung. Untere Lagen können
## doppelt dick sein. Alle Wälle landen in einem [PropMeshBuilder], also in
## einem Mesh.
##
## Die Säcke sind einfacher als die des Bausteins (weniger Dreiecke), weil
## ein Feldquartier über tausend davon zeigt.

## Halbe Maße eines Sacks (Länge, Höhe, Tiefe) in Metern.
const BAG_RADII: Vector3 = Vector3(0.31, 0.165, 0.28)
## Auflösung eines Sacks (Segmente rundum, Ringe von unten nach oben).
const SEGMENTS: int = 8
const RINGS: int = 4
## Jede Lage sackt um so viel in die darunter (Meter).
const SETTLE: float = 0.012

## Geometrie-Sammler und Zufall (fester Startwert).
var _b: PropMeshBuilder
var _rng := RandomNumberGenerator.new()
## Zahl der bisher gelegten Säcke.
var _bags: int = 0


## Legt in den Sammler [param builder]; [param seed_value] bestimmt die
## Unordnung der Säcke.
func _init(builder: PropMeshBuilder, seed_value: int = 1942) -> void:
	_b = builder
	_rng.seed = seed_value


## Liefert die Zahl der bisher gelegten Säcke.
func bag_count() -> int:
	return _bags


## Schichtet den Wall [param wall] auf.
func add_wall(wall: FieldHQLayout.Wall) -> void:
	var length := wall.length()
	if length < 0.05 or wall.layers <= 0:
		return
	var along := wall.direction()
	var count := maxi(1, roundi(length / FieldHQLayout.BAG_SPACING))
	var step := length / float(count)
	for layer in wall.layers:
		var y := BAG_RADII.y - 0.015 + float(layer) * (FieldHQLayout.LAYER_HEIGHT - SETTLE)
		var shifted := layer % 2 == 1
		var rows := 2 if layer < wall.double_layers else 1
		for row in rows:
			var offset := wall.inward * FieldHQLayout.DOUBLE_OFFSET * float(row)
			var in_row := count + 1 if shifted else count
			for k in in_row:
				var t := (float(k) if shifted else float(k) + 0.5) * step
				_bag(wall.from + along * t + offset + Vector3.UP * y, along)


## Legt einen einzelnen Sack mit der Mitte [param center], längs zu
## [param along] (waagerecht, normiert).
func _bag(center: Vector3, along: Vector3) -> void:
	var basis := Basis(along, Vector3.UP, along.cross(Vector3.UP))
	basis = basis * Basis(Vector3.UP, deg_to_rad(_rng.randf_range(-7.0, 7.0))) * Basis(Vector3.BACK, deg_to_rad(_rng.randf_range(-3.0, 3.0)))
	var jitter := Vector3(_rng.randf_range(-0.03, 0.03), 0.0, _rng.randf_range(-0.03, 0.03))
	var key: StringName = &"burlap_dark" if _rng.randf() < 0.3 else &"burlap"
	_b.set_variation(_rng.randf())
	_b.blob(key, Vector3.ZERO, BAG_RADII, _rng, 0.07, SEGMENTS, RINGS, _rng.randf_range(0.9, 1.08), 0.55, false,
			Transform3D(basis, center + jitter))
	_bags += 1
