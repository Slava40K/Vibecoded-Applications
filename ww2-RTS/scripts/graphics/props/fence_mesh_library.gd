class_name FenceMeshLibrary
extends RefCounted
## Zaun-Modelle für [code]fence.tscn[/code] (Graphics-Modelling).
##
## Entwurfsmuster: [b]Flyweight[/b] und [b]Factory Method[/b], wie bei
## [TreeMeshLibrary]. Ein Zaunstück ist 3 m lang (x von −1,5 bis 1,5), 1,2 m
## hoch und steht mit dem Fuß im Ursprung, genau wie die Kollision des
## Bausteins. Es gibt drei Bauarten in je [constant VARIANTS] Formen:
## Koppelzaun aus Brettern, Lattenzaun und ein beschädigtes Stück.
## Welche Bauart wo steht, entscheidet [method choose] aus der Position:
## benachbarte Stücke einer Zaunreihe bekommen dieselbe Bauart.

## Bauarten. Die Reihenfolge ist Teil der Schnittstelle (siehe Tests).
enum Kind { PADDOCK, PICKET, BROKEN }

## Formen je Bauart.
const VARIANTS: int = 3
## Länge eines Zaunstücks in Metern.
const LENGTH: float = 3.0
## Höhe der Pfosten in Metern (Kollision: 1,2 m).
const HEIGHT: float = 1.2
## Kantenlänge der Flecken (Meter), in denen alle Zäune dieselbe Bauart haben.
const STYLE_CELL: float = 60.0
## Anteil beschädigter Zaunstücke.
const BROKEN_SHARE: float = 0.14

## Fertige Meshes: Schlüssel "Bauart_Form" -> [ArrayMesh].
static var _cache: Dictionary = {}


## Liefert das gemeinsame Mesh für [param kind] in der Form [param variant].
static func get_mesh(kind: Kind, variant: int) -> ArrayMesh:
	var form := posmod(variant, VARIANTS)
	var key := "%d_%d" % [kind, form]
	if not _cache.has(key):
		_cache[key] = build(kind, form).commit(PropMaterials.get_material)
	return _cache[key]


## Wählt Bauart (x) und Form (y) für ein Zaunstück an [param position].
static func choose(position: Vector3) -> Vector2i:
	var rng := PropRandom.generator_at(position, 23)
	var variant := rng.randi_range(0, VARIANTS - 1)
	if rng.randf() < BROKEN_SHARE:
		return Vector2i(Kind.BROKEN, variant)
	var cell := PropRandom.cell_value(floori(position.x / STYLE_CELL), floori(position.z / STYLE_CELL), 29)
	return Vector2i(Kind.PICKET if cell < 0.4 else Kind.PADDOCK, variant)


## Baut die Geometrie eines Zaunstücks (ohne Zwischenspeicher; für Tests und Werkzeuge).
static func build(kind: Kind, variant: int) -> PropMeshBuilder:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(kind, variant)) + 1939
	var b := PropMeshBuilder.new()
	match kind:
		Kind.PADDOCK:
			_paddock(b, rng, false)
		Kind.PICKET:
			_picket(b, rng)
		Kind.BROKEN:
			_paddock(b, rng, true)
	return b


# ---------------------------------------------------------------- Bauarten

## Koppelzaun: drei Pfosten, drei Bretter. [param broken]: ein Pfosten schief,
## Bretter gebrochen oder herabhängend.
static func _paddock(b: PropMeshBuilder, rng: RandomNumberGenerator, broken: bool) -> void:
	var posts: Array[float] = [-1.45, 0.0, 1.45]
	var leaning := rng.randi_range(0, 2) if broken else -1
	for i in posts.size():
		var lean := Vector3(rng.randf_range(-0.03, 0.03), 0.0, rng.randf_range(-0.04, 0.04))
		if i == leaning:
			lean = Vector3(rng.randf_range(-0.1, 0.1), 0.0, rng.randf_range(0.25, 0.4) * (1.0 if rng.randf() < 0.5 else -1.0))
		_post(b, rng, posts[i], HEIGHT + rng.randf_range(-0.04, 0.08), lean)
	var heights: Array[float] = [0.3, 0.64, 0.98]
	for i in heights.size():
		var y := heights[i] + rng.randf_range(-0.02, 0.02)
		var side := 0.075 if i % 2 == 0 else -0.075
		if broken and rng.randf() < 0.6:
			# Gebrochen: ein Stumpf am Pfosten, der Rest hängt herab oder liegt am Boden
			var cut := rng.randf_range(-0.6, 0.6)
			_board(b, Vector3(-1.5, y, side), Vector3(cut, y + rng.randf_range(-0.05, 0.02), side), 0.11, 0.028, rng)
			if rng.randf() < 0.7:
				_board(b, Vector3(cut + 0.12, rng.randf_range(0.03, 0.2), side + rng.randf_range(-0.2, 0.2)),
						Vector3(1.5, y, side), 0.11, 0.028, rng)
			_splinter_end(b, Vector3(cut, y, side), rng)
		else:
			var sag := rng.randf_range(-0.03, 0.01)
			_board(b, Vector3(-1.5, y + rng.randf_range(-0.015, 0.015), side), Vector3(0.0, y + sag, side), 0.11, 0.028, rng)
			_board(b, Vector3(0.0, y + sag, side), Vector3(1.5, y + rng.randf_range(-0.015, 0.015), side), 0.11, 0.028, rng)


## Lattenzaun: zwei Riegel, darauf spitze Latten; einzelne fehlen oder stehen schief.
static func _picket(b: PropMeshBuilder, rng: RandomNumberGenerator) -> void:
	for x: float in [-1.45, 1.45]:
		_post(b, rng, x, 1.02 + rng.randf_range(-0.03, 0.05), Vector3(rng.randf_range(-0.02, 0.02), 0.0, rng.randf_range(-0.03, 0.03)))
	for y: float in [0.32, 0.86]:
		_board(b, Vector3(-1.5, y, -0.05), Vector3(1.5, y, -0.05), 0.07, 0.04, rng)
	var count := 19
	for i in count:
		if rng.randf() < 0.09:
			continue   # fehlende Latte
		var x := -1.42 + 2.84 * float(i) / float(count - 1)
		var height := HEIGHT + rng.randf_range(-0.1, 0.03)
		var tilt := rng.randf_range(-0.03, 0.03)
		if rng.randf() < 0.1:
			tilt = rng.randf_range(-0.22, 0.22)   # lose Latte
			height -= rng.randf_range(0.0, 0.2)
		_picket_slat(b, rng, x, height, tilt)


# ---------------------------------------------------------------- Teile

## Pfosten: leicht konischer, sechseckiger Stamm mit schräger Kappe.
static func _post(b: PropMeshBuilder, rng: RandomNumberGenerator, x: float, height: float, lean: Vector3) -> void:
	var radius := rng.randf_range(0.055, 0.07)
	var foot := Vector3(x, -0.12, 0.0)
	var top := Vector3(x, height, 0.0) + lean
	b.set_variation(rng.randf())
	b.tube(&"fence_post", PackedVector3Array([foot, foot.lerp(top, 0.5) + lean * 0.1, top, top + Vector3(0.0, 0.035, 0.0)]),
			PackedFloat32Array([radius * 1.12, radius, radius * 0.94, radius * 0.5]), 6,
			PackedFloat32Array([0.6, 0.85, 1.0, 1.1]))


## Brett von [param from] nach [param to], hochkant ([param tall] hoch, [param thick] dick).
static func _board(b: PropMeshBuilder, from: Vector3, to: Vector3, tall: float, thick: float,
		rng: RandomNumberGenerator) -> void:
	var along := to - from
	var length := along.length()
	if length < 0.05:
		return
	var x_axis := along / length
	var z_axis := x_axis.cross(Vector3.UP)
	if z_axis.length_squared() < 1e-6:
		z_axis = Vector3.BACK
	z_axis = z_axis.normalized()
	var y_axis := z_axis.cross(x_axis).normalized()
	# Leicht verdreht, wie verzogenes Holz
	var twist := Basis(x_axis, rng.randf_range(-0.07, 0.07))
	var xf := Transform3D(twist * Basis(x_axis, y_axis, z_axis), (from + to) * 0.5)
	b.set_variation(rng.randf())
	b.box(&"fence_wood", Vector3.ZERO, Vector3(length, tall, thick), xf, rng.randf_range(0.85, 1.05), 0, 0.75)


## Spitze Latte am Punkt x, senkrecht mit [param tilt] Neigung (Bogenmaß).
static func _picket_slat(b: PropMeshBuilder, rng: RandomNumberGenerator, x: float, height: float, tilt: float) -> void:
	var width := rng.randf_range(0.075, 0.095)
	var thick := 0.022
	var body := height - 0.07
	var xf := Transform3D(Basis(Vector3.BACK, tilt), Vector3(x, 0.02, 0.0))
	var tone := rng.randf_range(0.8, 1.08)
	b.set_variation(rng.randf())
	b.box(&"fence_post", Vector3(0.0, body * 0.5, 0.0), Vector3(width, body, thick), xf, tone,
			PropMeshBuilder.FACE_TOP | PropMeshBuilder.FACE_BOTTOM, 0.7)
	# Spitze: zwei Dreiecke vorn und hinten, zwei Schrägen
	var h := width * 0.5
	var t := thick * 0.5
	var l0 := xf * Vector3(-h, body, t)
	var r0 := xf * Vector3(h, body, t)
	var l1 := xf * Vector3(-h, body, -t)
	var r1 := xf * Vector3(h, body, -t)
	var p0 := xf * Vector3(0.0, height, t)
	var p1 := xf * Vector3(0.0, height, -t)
	b.tri(&"fence_post", l0, r0, p0, tone)
	b.tri(&"fence_post", r1, l1, p1, tone)
	b.quad(&"fence_post", r0, r1, p1, p0, tone)
	b.quad(&"fence_post", l1, l0, p0, p1, tone)


## Splitter an einer Bruchstelle.
static func _splinter_end(b: PropMeshBuilder, at: Vector3, rng: RandomNumberGenerator) -> void:
	for i in 3:
		var tip := at + Vector3(rng.randf_range(0.06, 0.16), rng.randf_range(-0.05, 0.05), rng.randf_range(-0.02, 0.02))
		var up := Vector3(0.0, rng.randf_range(0.012, 0.03), 0.0)
		var base := at + Vector3(0.0, rng.randf_range(-0.04, 0.04), 0.0)
		b.tri(&"wood_split", base - up, tip, base + up, 1.1)
		b.tri(&"wood_split", base + up, tip, base - up, 0.9)
