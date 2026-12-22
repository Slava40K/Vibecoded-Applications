class_name MeshKit
extends RefCounted
## Baukasten für prozedurale Low-Poly-Modelle (Graphics-Modelling): Röhren mit
## veränderlichem Querschnitt, Drehkörper, Ellipsoide, abgerundete Kästen und
## Röhren entlang eines Pfads. Mehrere Teile mit derselben Farbe landen in
## einer Fläche des ArrayMesh, damit wenige Draw-Calls entstehen.
##
## Die Vertex-Farbe (Rot-Kanal) trägt einen Helligkeitswert 0..1 für Falten,
## Nähte und Ritzen; der Shader grime.gdshader liest ihn über "vertex_tone".
##
## Detailstufen (seit 21.12.2026): [member quality] skaliert die Zahl der Segmente
## und Ringe, [member fine] schaltet kleine Einzelheiten (Finger, Nieten, Knöpfe) an
## oder ab. [method build_lod_mesh] baut denselben Bauplan in mehreren Stufen und
## legt sie als LODs in ein einziges Mesh; Godot wählt die Stufe dann selbst nach
## der Bildschirmgröße.
##
## Vertex-Farbmodus ([member vertex_albedo]): Alle Teile landen unabhängig von der
## Farbe in einer einzigen Fläche. Die Farbe steht dann in RGB der Vertex-Farbe,
## der Helligkeitswert im Alpha-Kanal (grime.gdshader mit vertex_albedo = true).
## Ein Soldatenteil braucht so nur einen Draw-Call statt einem je Farbe.

## Schlüssel der einzigen Fläche im Vertex-Farbmodus.
const _SINGLE := "single"

## Faktor für Segment- und Ringzahlen (1 = Bauplan wie geschrieben).
var quality: float = 1.0
## Kleine Einzelheiten bauen (Finger, Nieten, Knöpfe, Nähte). Baupläne fragen das ab.
var fine: bool = true
## Alle Farben in eine Fläche, Farbe in der Vertex-Farbe (siehe Klassenbeschreibung).
var vertex_albedo: bool = false

## Muster je Farbe (seit 22.12.2026, z. B. Tarnmuster): Farbe (html) -> Callable(Vector3) -> Color.
## Jeder Vertex, der mit dieser Farbe gebaut wird, bekommt stattdessen die Farbe, die der
## Callable für seine Position (im Raum des Teils) liefert. Nur im Vertex-Farbmodus.
var paint: Dictionary = {}

var _tools: Dictionary = {}   # Farbe (html) -> SurfaceTool
var _colors: Dictionary = {}  # Farbe (html) -> Color
var _counts: Dictionary = {}  # Farbe (html) -> Zahl der Vertices


## Segmentzahl n, skaliert mit [member quality]. Gröbere Stufen gehen nie unter
## [param minimum] (und nie über n); bei quality 1 bleibt n unverändert.
func seg(n: int, minimum := 4) -> int:
	var m := roundi(float(n) * quality)
	if quality < 1.0:
		m = maxi(m, mini(minimum, n))
	return m


func _key(c: Color) -> String:
	return _SINGLE if vertex_albedo else c.to_html()


func _st(c: Color) -> SurfaceTool:
	var key := _key(c)
	if not _tools.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[key] = st
		_colors[key] = c
	return _tools[key]


## Vertex-Farbe für Farbe c mit Helligkeit t.
func _vc(c: Color, t: float) -> Color:
	t = clampf(t, 0.0, 1.0)
	if vertex_albedo:
		return Color(clampf(c.r, 0.0, 1.0), clampf(c.g, 0.0, 1.0), clampf(c.b, 0.0, 1.0), t)
	return Color(t, t, t)


## Vertex-Farbe für Farbe c mit Helligkeit t an der Stelle pos (beachtet [member paint]).
func _vc_at(c: Color, t: float, pos: Vector3) -> Color:
	if vertex_albedo and not paint.is_empty():
		var fn: Variant = paint.get(c.to_html())
		if fn != null:
			return _vc((fn as Callable).call(pos), t)
	return _vc(c, t)


## Fertiges Mesh: eine Fläche je Farbe. Liefert außerdem die Farben in der Reihenfolge der Flächen.
func commit(material_for: Callable) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for key: String in _tools:
		var st: SurfaceTool = _tools[key]
		st.generate_normals()
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material_for.call(_colors[key]))
	return mesh


## Nur im Vertex-Farbmodus: die eine Fläche als Arrays (mit Normalen), leer ohne Geometrie.
func commit_single_arrays() -> Array:
	if not _tools.has(_SINGLE):
		return []
	var st: SurfaceTool = _tools[_SINGLE]
	st.generate_normals()
	return st.commit_to_arrays()


func is_empty() -> bool:
	return _tools.is_empty()


## Baut [param builder] (Callable(MeshKit)) einmal je Detailstufe und legt alle Stufen in
## eine Fläche mit LODs. levels: [[quality, fine, Fehler in m], ...], die erste Stufe ist die
## feinste (ihr Fehler wird nicht benutzt), danach mit wachsendem Fehler. Der Fehler sagt
## Godot, ab welcher Entfernung die Stufe reicht (Abweichung kleiner als ein Bildschirmpixel,
## Projekteinstellung rendering/mesh_lod/lod_change/threshold_pixels).
static func build_lod_mesh(builder: Callable, levels: Array, material: Material) -> ArrayMesh:
	var merged: Array = []
	var lods := {}
	for level: Array in levels:
		var k := MeshKit.new()
		k.vertex_albedo = true
		k.quality = level[0]
		k.fine = level[1]
		builder.call(k)
		var arrays := k.commit_single_arrays()
		if arrays.is_empty():
			continue
		if merged.is_empty():
			merged = arrays
			continue
		var offset := (merged[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in indices.size():
			indices[i] += offset
		lods[float(level[2])] = indices
		for slot: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR]:
			var target: Variant = merged[slot]
			target.append_array(arrays[slot])
			merged[slot] = target
	var mesh := ArrayMesh.new()
	if merged.is_empty():
		return mesh
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, merged, [], lods)
	mesh.surface_set_material(0, material)
	return mesh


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
			var v := xf * p
			st.set_color(_vc_at(c, t, v))
			st.add_vertex(v)
	_add_count(c, rings.size() * n)
	_grid_indices(st, base, rings.size(), n, closed, flip)
	if cap0:
		_cap(c, rings[0], tones[0] if tones.size() > 0 else 1.0, xf, not flip)
	if cap1:
		_cap(c, rings[rings.size() - 1], tones[tones.size() - 1] if tones.size() > 0 else 1.0, xf, flip)


## Wie [method grid], aber mit einer Helligkeit je Punkt (tones[Ring][Punkt]): für Gesichter,
## bei denen Augenhöhlen, Nasenflügel und Kinnschatten innerhalb eines Rings dunkler werden.
func grid_toned(c: Color, rings: Array[PackedVector3Array], tones: Array[PackedFloat32Array],
		xf: Transform3D, closed := true, flip := false) -> void:
	var st := _st(c)
	var n := rings[0].size()
	var base := _vertex_count(c)
	for r in rings.size():
		for i in n:
			var v := xf * rings[r][i]
			st.set_color(_vc_at(c, tones[r][i], v))
			st.add_vertex(v)
	_add_count(c, rings.size() * n)
	_grid_indices(st, base, rings.size(), n, closed, flip)


func _grid_indices(st: SurfaceTool, base: int, ring_count: int, n: int, closed: bool, flip: bool) -> void:
	var segs := n if closed else n - 1
	for r in ring_count - 1:
		for i in segs:
			var a := base + r * n + i
			var b := base + r * n + (i + 1) % n
			var c2 := a + n
			var d := b + n
			_tri(st, a, c2, b, flip)
			_tri(st, b, c2, d, flip)


func _cap(c: Color, ring: PackedVector3Array, tone: float, xf: Transform3D, flip: bool) -> void:
	var st := _st(c)
	var base := _vertex_count(c)
	var center := Vector3.ZERO
	for p in ring:
		center += p
	center /= float(ring.size())
	st.set_color(_vc_at(c, tone, xf * center))
	st.add_vertex(xf * center)
	for p in ring:
		st.set_color(_vc_at(c, tone, xf * p))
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


func _vertex_count(c: Color) -> int:
	return _counts.get(_key(c), 0)


func _add_count(c: Color, n: int) -> void:
	_counts[_key(c)] = _vertex_count(c) + n


# ---------------------------------------------------------------- Formen

## Punkt auf einer Superellipse (e = 2: Ellipse, größer: eckiger).
static func superellipse(rx: float, rz: float, angle: float, e: float) -> Vector2:
	var c := cos(angle)
	var s := sin(angle)
	var k := 2.0 / e
	return Vector2(rx * signf(c) * pow(absf(c), k), rz * signf(s) * pow(absf(s), k))


## Röhre entlang +Y. Jeder Ring: [y, rx, rz, Versatz z, Ton] (Versatz und Ton optional).
## segs wird mit [member quality] skaliert (eckige Querschnitte behalten mindestens 8).
func tube(c: Color, rings: Array, xf := Transform3D.IDENTITY, segs := 14, e := 2.0,
		cap0 := true, cap1 := true) -> void:
	var n := seg(segs, 8 if e > 2.5 else 5)
	var pts: Array[PackedVector3Array] = []
	var tones := PackedFloat32Array()
	for r: Array in rings:
		var ring := PackedVector3Array()
		var oz: float = r[3] if r.size() > 3 else 0.0
		for i in n:
			var q := superellipse(r[1], r[2], TAU * float(i) / float(n), e)
			ring.append(Vector3(q.x, r[0], q.y + oz))
		pts.append(ring)
		tones.append(r[4] if r.size() > 4 else 1.0)
	# Die Wicklung zeigt nach außen, wenn die Ringe nach +Y laufen. Röhren, die nach unten
	# gebaut werden (Arme, Beine), müssen gespiegelt werden, sonst zeigen sie nach innen.
	var downward: bool = rings.size() > 1 and float(rings[-1][0]) < float(rings[0][0])
	grid(c, pts, tones, xf, true, cap0, cap1, downward)


## Ellipsoid um center mit Radien r. segs und ring_count werden mit [member quality] skaliert.
func ellipsoid(c: Color, center: Vector3, r: Vector3, xf := Transform3D.IDENTITY, segs := 12,
		ring_count := 8, tone := 1.0, bottom_tone := -1.0) -> void:
	var rc := seg(ring_count, 3)
	var rings := []
	for i in rc + 1:
		var a := PI * float(i) / float(rc)
		var t := tone if bottom_tone < 0.0 else lerpf(bottom_tone, tone, float(i) / float(rc))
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
	if quality < 0.5:
		# Grobe Stufe: Fase ohne Zwischenringe
		rings = [rings[0], rings[2], rings[3], rings[5]]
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


## Röhre entlang eines Pfads (Riemen, Rollen, Griffe, Finger). Querschnitt rx (seitlich) × ry
## (nach up). scales (optional): Faktor auf den Querschnitt je Pfadpunkt, z. B. für spitz
## zulaufende Finger. segs wird mit [member quality] skaliert.
func sweep(c: Color, path: PackedVector3Array, rx: float, ry: float, up := Vector3.UP,
		xf := Transform3D.IDENTITY, segs := 8, e := 2.0, closed_path := false, tone := 1.0,
		scales := PackedFloat32Array()) -> void:
	var ns := seg(segs, 8 if e > 2.5 else 4)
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
		var s := scales[k] if k < scales.size() else 1.0
		var ring := PackedVector3Array()
		for i in ns:
			var q := superellipse(rx * s, ry * s, TAU * float(i) / float(ns), e)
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
