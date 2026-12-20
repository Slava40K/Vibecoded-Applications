class_name MeshKit
extends RefCounted
## Baukasten für prozedurale Low-Poly-Modelle (Graphics-Modelling): Röhren mit
## veränderlichem Querschnitt, Drehkörper, Ellipsoide, abgerundete Kästen und
## Röhren entlang eines Pfads. Mehrere Teile mit derselben Farbe landen in
## einer Fläche des ArrayMesh, damit wenige Draw-Calls entstehen.
##
## Die Vertex-Farbe (Rot-Kanal) trägt einen Helligkeitswert 0..1 für Falten,
## Nähte und Ritzen; der Shader grime.gdshader liest ihn über "vertex_tone".

var _tools: Dictionary = {}   # Farbe (html) -> SurfaceTool
var _colors: Dictionary = {}  # Farbe (html) -> Color


func _st(c: Color) -> SurfaceTool:
	var key := c.to_html()
	if not _tools.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[key] = st
		_colors[key] = c
	return _tools[key]


## Fertiges Mesh: eine Fläche je Farbe. Liefert außerdem die Farben in der Reihenfolge der Flächen.
func commit(material_for: Callable) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for key: String in _tools:
		var st: SurfaceTool = _tools[key]
		st.generate_normals()
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material_for.call(_colors[key]))
	return mesh


func is_empty() -> bool:
	return _tools.is_empty()


# ---------------------------------------------------------------- Grundform: Gitter aus Ringen

## Baut eine Fläche aus Ringen (jeder Ring gleich viele Punkte). tones: Helligkeit je Ring.
## closed: Ring ist geschlossen. cap0/cap1: ersten/letzten Ring mit einer Fläche schließen.
func grid(c: Color, rings: Array[PackedVector3Array], tones: PackedFloat32Array, xf: Transform3D,
		closed := true, cap0 := false, cap1 := false, flip := false) -> void:
	var st := _st(c)
	var n := rings[0].size()
	var base := _vertex_count(c)
	for r in rings.size():
		var t := tones[r] if r < tones.size() else 1.0
		for p in rings[r]:
			st.set_color(Color(t, t, t))
			st.add_vertex(xf * p)
	var seg := n if closed else n - 1
	for r in rings.size() - 1:
		for i in seg:
			var a := base + r * n + i
			var b := base + r * n + (i + 1) % n
			var c2 := a + n
			var d := b + n
			_tri(st, a, c2, b, flip)
			_tri(st, b, c2, d, flip)
	_add_count(c, rings.size() * n)
	if cap0:
		_cap(c, rings[0], tones[0] if tones.size() > 0 else 1.0, xf, not flip)
	if cap1:
		_cap(c, rings[rings.size() - 1], tones[tones.size() - 1] if tones.size() > 0 else 1.0, xf, flip)


func _cap(c: Color, ring: PackedVector3Array, tone: float, xf: Transform3D, flip: bool) -> void:
	var st := _st(c)
	var base := _vertex_count(c)
	var center := Vector3.ZERO
	for p in ring:
		center += p
	center /= float(ring.size())
	st.set_color(Color(tone, tone, tone))
	st.add_vertex(xf * center)
	for p in ring:
		st.add_vertex(xf * p)
	var n := ring.size()
	for i in n:
		_tri(st, base, base + 1 + i, base + 1 + (i + 1) % n, flip)
	_add_count(c, n + 1)


func _tri(st: SurfaceTool, a: int, b: int, c: int, flip: bool) -> void:
	# Godot: Vorderseite im Uhrzeigersinn
	if flip:
		st.add_index(a)
		st.add_index(b)
		st.add_index(c)
	else:
		st.add_index(a)
		st.add_index(c)
		st.add_index(b)


var _counts: Dictionary = {}

func _vertex_count(c: Color) -> int:
	return _counts.get(c.to_html(), 0)


func _add_count(c: Color, n: int) -> void:
	_counts[c.to_html()] = _vertex_count(c) + n


# ---------------------------------------------------------------- Formen

## Punkt auf einer Superellipse (e = 2: Ellipse, größer: eckiger).
static func superellipse(rx: float, rz: float, angle: float, e: float) -> Vector2:
	var c := cos(angle)
	var s := sin(angle)
	var k := 2.0 / e
	return Vector2(rx * signf(c) * pow(absf(c), k), rz * signf(s) * pow(absf(s), k))


## Röhre entlang +Y. Jeder Ring: [y, rx, rz, Versatz z, Ton] (Versatz und Ton optional).
func tube(c: Color, rings: Array, xf := Transform3D.IDENTITY, segs := 14, e := 2.0,
		cap0 := true, cap1 := true) -> void:
	var pts: Array[PackedVector3Array] = []
	var tones := PackedFloat32Array()
	for r: Array in rings:
		var ring := PackedVector3Array()
		var oz: float = r[3] if r.size() > 3 else 0.0
		for i in segs:
			var q := superellipse(r[1], r[2], TAU * float(i) / float(segs), e)
			ring.append(Vector3(q.x, r[0], q.y + oz))
		pts.append(ring)
		tones.append(r[4] if r.size() > 4 else 1.0)
	grid(c, pts, tones, xf, true, cap0, cap1)


## Ellipsoid um center mit Radien r.
func ellipsoid(c: Color, center: Vector3, r: Vector3, xf := Transform3D.IDENTITY, segs := 12,
		ring_count := 8, tone := 1.0, bottom_tone := -1.0) -> void:
	var rings := []
	for i in ring_count + 1:
		var a := PI * float(i) / float(ring_count)
		var t := tone if bottom_tone < 0.0 else lerpf(bottom_tone, tone, float(i) / float(ring_count))
		rings.append([-cos(a) * r.y, maxf(sin(a) * r.x, 0.0005), maxf(sin(a) * r.z, 0.0005), 0.0, t])
	tube(c, rings, xf * Transform3D(Basis.IDENTITY, center), segs, 2.0, false, false)


## Abgerundeter Kasten (Taschen, Hände, Beutel), Mitte in center.
func rbox(c: Color, center: Vector3, size: Vector3, xf := Transform3D.IDENTITY, bevel := 0.25,
		tone := 1.0, segs := 12) -> void:
	var h := size / 2.0
	var b := minf(minf(h.x, h.y), h.z) * bevel * 2.0
	var rings := [
		[-h.y, h.x - b, h.z - b, 0.0, tone * 0.8],
		[-h.y + b * 0.5, h.x - b * 0.3, h.z - b * 0.3, 0.0, tone * 0.9],
		[-h.y + b, h.x, h.z, 0.0, tone],
		[h.y - b, h.x, h.z, 0.0, tone],
		[h.y - b * 0.5, h.x - b * 0.3, h.z - b * 0.3, 0.0, tone],
		[h.y, h.x - b, h.z - b, 0.0, tone],
	]
	tube(c, rings, xf * Transform3D(Basis.IDENTITY, center), segs, 5.0)


## Zylinder (Drehkörper) entlang einer beliebigen Achse von a nach b.
func cylinder(c: Color, a: Vector3, b: Vector3, r: float, xf := Transform3D.IDENTITY, segs := 12,
		r_end := -1.0, tone := 1.0) -> void:
	var r2 := r if r_end < 0.0 else r_end
	var len := a.distance_to(b)
	tube(c, [[0.0, r, r, 0.0, tone], [len, r2, r2, 0.0, tone]], xf * _axis_xf(a, b), segs)


## Drehkörper aus einem Profil [[y, r, Ton], ...] entlang der Achse a -> b.
func lathe(c: Color, profile: Array, a: Vector3, b: Vector3, xf := Transform3D.IDENTITY, segs := 14,
		cap0 := true, cap1 := true) -> void:
	var rings := []
	for p: Array in profile:
		rings.append([p[0], p[1], p[1], 0.0, p[2] if p.size() > 2 else 1.0])
	var dir := (b - a)
	tube(c, rings, xf * _axis_xf(a, a + dir.normalized()), segs, 2.0, cap0, cap1)


## Röhre entlang eines Pfads (Riemen, Rollen, Griffe). Querschnitt rx (seitlich) × ry (nach up).
func sweep(c: Color, path: PackedVector3Array, rx: float, ry: float, up := Vector3.UP,
		xf := Transform3D.IDENTITY, segs := 8, e := 2.0, closed_path := false, tone := 1.0) -> void:
	var pts: Array[PackedVector3Array] = []
	var tones := PackedFloat32Array()
	var n := path.size()
	for k in n:
		var prev := path[(k - 1 + n) % n] if (closed_path or k > 0) else path[k]
		var next := path[(k + 1) % n] if (closed_path or k < n - 1) else path[k]
		var t := (next - prev).normalized()
		var side := t.cross(up)
		if side.length_squared() < 1e-6:
			side = t.cross(Vector3.FORWARD)
		side = side.normalized()
		var u := side.cross(t).normalized()
		var ring := PackedVector3Array()
		for i in segs:
			var q := superellipse(rx, ry, TAU * float(i) / float(segs), e)
			ring.append(path[k] + side * q.x + u * q.y)
		pts.append(ring)
		tones.append(tone)
	if closed_path:
		pts.append(pts[0])
		tones.append(tone)
	grid(c, pts, tones, xf, true, not closed_path, not closed_path)


## Transformation, deren +Y von a nach b zeigt (Ursprung in a).
static func _axis_xf(a: Vector3, b: Vector3) -> Transform3D:
	var y := (b - a).normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(y).normalized()
	return Transform3D(Basis(x, y, z), a)
