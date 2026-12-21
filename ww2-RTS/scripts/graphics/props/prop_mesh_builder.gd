class_name PropMeshBuilder
extends RefCounted
## Baukasten für prozedurale Umgebungsmodelle (Graphics-Modelling).
##
## Entwurfsmuster: [b]Builder[/b]. Die Aufrufer (Baum-, Haus-, Zaun- und
## Streugut-Baumeister) reihen Grundformen aneinander; [method commit] liefert
## daraus ein [ArrayMesh] mit einer Fläche je Materialschlüssel, damit wenige
## Draw-Calls entstehen. Die Materialien selbst kennt der Baukasten nicht: sie
## kommen beim Abschluss über eine Funktion (meist [method PropMaterials.get_material]).
##
## Jeder Punkt trägt Normale, UV in Metern (für die Muster in
## pixel_surface.gdshaderinc) und eine Farbe mit vier Bedeutungen:
## r = Helligkeit (1 hell, 0 dunkel: Ritzen, Unterseiten, Innenräume),
## g = Zufallston des Bauteils (0,5 = neutral), b = Windgewicht (0 fest,
## 1 schwingt voll), a = Ausfransen des Rands bei Laub (0 geschlossen, 1 löchrig).
##
## Vorderseiten: Punkte gegen den Uhrzeigersinn angeben, von außen gesehen.

## Flächen eines Kastens für [method box] (Bitmaske zum Weglassen).
const FACE_TOP: int = 1
const FACE_BOTTOM: int = 2
const FACE_SIDES: int = 4

## Geometrie eines Materialschlüssels.
class Batch:
	extends RefCounted
	## Punkte.
	var vertices := PackedVector3Array()
	## Normalen je Punkt.
	var normals := PackedVector3Array()
	## Musterkoordinaten je Punkt (Meter).
	var uvs := PackedVector2Array()
	## Farbe je Punkt (Bedeutung der Kanäle siehe Klassenbeschreibung).
	var colors := PackedColorArray()
	## Dreiecke (je drei Punktnummern, im Uhrzeigersinn).
	var indices := PackedInt32Array()

## Flächen in der Reihenfolge ihres ersten Auftretens: Schlüssel -> [Batch].
var _surfaces: Dictionary = {}
## Aktuelles Windgewicht für alle folgenden Punkte (0 = fest).
var _sway: float = 0.0
## Aktuelles Ausfransen für alle folgenden Punkte (0 = geschlossen).
var _fray: float = 0.0
## Aktueller Zufallston für alle folgenden Punkte (0,5 = neutral).
var _variation: float = 0.5
## Lage aller folgenden Formen (dreht und verschiebt, z. B. für eine liegende Krone).
var _xf: Transform3D = Transform3D.IDENTITY
## Drehung von [member _xf] ohne Skalierung (für Normalen).
var _xf_rotation: Basis = Basis.IDENTITY


## Setzt die Lage aller folgenden Formen ([constant Transform3D.IDENTITY] = zurücksetzen).
func set_transform(xf: Transform3D) -> PropMeshBuilder:
	_xf = xf
	_xf_rotation = xf.basis.orthonormalized()
	return self


## Setzt Windgewicht und Ausfransen der folgenden Formen (für Laub und Halme).
func set_sway(sway: float, fray: float = 0.0) -> PropMeshBuilder:
	_sway = sway
	_fray = fray
	return self


## Setzt den Zufallston der folgenden Formen (0 dunkler … 1 heller, 0,5 neutral).
func set_variation(value: float) -> PropMeshBuilder:
	_variation = value
	return self


## Liefert [code]true[/code], solange noch keine Geometrie angelegt wurde.
func is_empty() -> bool:
	return _surfaces.is_empty()


## Liefert die Zahl aller bisher angelegten Dreiecke.
func triangle_count() -> int:
	var count := 0
	for key: StringName in _surfaces:
		count += (_surfaces[key] as Batch).indices.size() / 3
	return count


## Liefert die Materialschlüssel in der Reihenfolge der Flächen.
func material_keys() -> Array[StringName]:
	var keys: Array[StringName] = []
	for key: StringName in _surfaces:
		keys.append(key)
	return keys


## Baut das fertige Mesh: eine Fläche je Materialschlüssel.
## [param material_for] bekommt den Schlüssel ([StringName]) und liefert das [Material].
func commit(material_for: Callable) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for key: StringName in _surfaces:
		var surface: Batch = _surfaces[key]
		if surface.indices.is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = surface.vertices
		arrays[Mesh.ARRAY_NORMAL] = surface.normals
		arrays[Mesh.ARRAY_TEX_UV] = surface.uvs
		arrays[Mesh.ARRAY_COLOR] = surface.colors
		arrays[Mesh.ARRAY_INDEX] = surface.indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material_for.call(key))
	return mesh


# ---------------------------------------------------------------- Grundformen

## Dreieck a, b, c (gegen den Uhrzeigersinn von außen) mit ebener Normale.
func tri(key: StringName, a: Vector3, b: Vector3, c: Vector3, tone: float = 1.0) -> void:
	var normal := (b - a).cross(c - a)
	if normal.length_squared() < 1e-12:
		return
	normal = normal.normalized()
	var s := _surface(key)
	var base := s.vertices.size()
	var u_axis := (b - a).normalized()
	var v_axis := normal.cross(u_axis)
	for p: Vector3 in [a, b, c]:
		_push(s, p, normal, Vector2((p - a).dot(u_axis), (p - a).dot(v_axis)), tone)
	s.indices.append_array([base, base + 2, base + 1])


## Dreieck mit eigener Helligkeit und eigenem Gewicht je Ecke (x, y, z = a, b, c).
## Das Gewicht wird mit dem aktuellen Windgewicht und Ausfransen malgenommen:
## so bleibt ein Zweig am Stamm fest und geschlossen, während die Spitze
## schwingt und ausfranst.
func tri_weighted(key: StringName, a: Vector3, b: Vector3, c: Vector3, tones: Vector3, weights: Vector3) -> void:
	var normal := (b - a).cross(c - a)
	if normal.length_squared() < 1e-12:
		return
	normal = normal.normalized()
	var s := _surface(key)
	var base := s.vertices.size()
	var u_axis := (b - a).normalized()
	var v_axis := normal.cross(u_axis)
	var keep_sway := _sway
	var keep_fray := _fray
	var corners: Array[Vector3] = [a, b, c]
	for i in 3:
		_sway = keep_sway * weights[i]
		_fray = keep_fray * weights[i]
		_push(s, corners[i], normal, Vector2((corners[i] - a).dot(u_axis), (corners[i] - a).dot(v_axis)), tones[i])
	_sway = keep_sway
	_fray = keep_fray
	s.indices.append_array([base, base + 2, base + 1])


## Viereck a, b, c, d (gegen den Uhrzeigersinn von außen), ebene Normale.
## UV: u entlang a → b, v entlang a → d, in Metern ab [param uv_origin].
## [param tone_top] hellt die Kante d–c anders auf als a–b (−1 = wie [param tone]).
func quad(key: StringName, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tone: float = 1.0,
		uv_origin: Vector2 = Vector2.ZERO, tone_top: float = -1.0) -> void:
	var normal := (b - a).cross(d - a)
	if normal.length_squared() < 1e-12:
		normal = (c - b).cross(d - b)
		if normal.length_squared() < 1e-12:
			return
	normal = normal.normalized()
	var u_axis := (b - a).normalized()
	var v_axis := normal.cross(u_axis)
	var top := tone if tone_top < 0.0 else tone_top
	var s := _surface(key)
	var base := s.vertices.size()
	_push(s, a, normal, uv_origin, tone)
	_push(s, b, normal, uv_origin + Vector2((b - a).dot(u_axis), (b - a).dot(v_axis)), tone)
	_push(s, c, normal, uv_origin + Vector2((c - a).dot(u_axis), (c - a).dot(v_axis)), top)
	_push(s, d, normal, uv_origin + Vector2((d - a).dot(u_axis), (d - a).dot(v_axis)), top)
	s.indices.append_array([base, base + 2, base + 1, base, base + 3, base + 2])


## Beidseitig sichtbares Viereck (für Laub und Halme mit pixel_foliage.gdshader):
## dieselbe Fläche, nur einmal angelegt, weil das Laub-Material beide Seiten zeichnet.
## Die Spitze (d–c) bekommt das aktuelle Windgewicht, der Fuß (a–b) [param sway_base].
func card(key: StringName, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tone: float = 1.0,
		tone_top: float = -1.0, sway_base: float = 0.0, fray_base: float = 0.0) -> void:
	var s := _surface(key)
	var first := s.vertices.size()
	quad(key, a, b, c, d, tone, Vector2.ZERO, tone_top)
	if s.vertices.size() == first:
		return
	for i in 2:
		var col := s.colors[first + i]
		col.b = sway_base
		col.a = fray_base
		s.colors[first + i] = col


## Kasten mit ebenen Flächen. [param xf] dreht und verschiebt ihn, [param skip]
## lässt Flächen weg ([constant FACE_TOP], [constant FACE_BOTTOM], [constant FACE_SIDES]).
## [param tone_bottom] dunkelt die Unterkante der Seiten ab (−1 = wie [param tone]).
func box(key: StringName, center: Vector3, size: Vector3, xf: Transform3D = Transform3D.IDENTITY,
		tone: float = 1.0, skip: int = 0, tone_bottom: float = -1.0) -> void:
	var h := size * 0.5
	var low := tone if tone_bottom < 0.0 else tone_bottom
	var corners: Array[Vector3] = []
	for sy: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			for sx: float in [-1.0, 1.0]:
				corners.append(xf * (center + Vector3(sx * h.x, sy * h.y, sz * h.z)))
	# Ecken: 0 (-x,-y,-z) 1 (+x,-y,-z) 2 (-x,-y,+z) 3 (+x,-y,+z), 4–7 dasselbe oben
	if skip & FACE_SIDES == 0:
		quad(key, corners[2], corners[3], corners[7], corners[6], low, Vector2.ZERO, tone)   # +z
		quad(key, corners[1], corners[0], corners[4], corners[5], low, Vector2.ZERO, tone)   # -z
		quad(key, corners[3], corners[1], corners[5], corners[7], low, Vector2.ZERO, tone)   # +x
		quad(key, corners[0], corners[2], corners[6], corners[4], low, Vector2.ZERO, tone)   # -x
	if skip & FACE_TOP == 0:
		quad(key, corners[6], corners[7], corners[5], corners[4], tone)
	if skip & FACE_BOTTOM == 0:
		quad(key, corners[0], corners[1], corners[3], corners[2], low * 0.8)


## Schlauch entlang eines Pfads mit rundem Querschnitt und weichen Normalen
## (Stämme, Äste, Pfosten, Balken). [param radii] gibt den Radius je Pfadpunkt
## an; Radius 0 am Ende ergibt eine Spitze. [param tones] optional je Pfadpunkt.
## [param sway_from], [param sway_to]: Windgewicht am Anfang und Ende.
func tube(key: StringName, path: PackedVector3Array, radii: PackedFloat32Array, segments: int = 8,
		tones: PackedFloat32Array = PackedFloat32Array(), cap_start: bool = false, cap_end: bool = true,
		sway_from: float = 0.0, sway_to: float = 0.0, squash: float = 1.0) -> void:
	var n := path.size()
	if n < 2 or radii.size() < n or segments < 3:
		return
	var s := _surface(key)
	var base := s.vertices.size()
	var keep_sway := _sway
	var frame_x := Vector3.ZERO
	var length := 0.0
	for k in n:
		var prev := path[maxi(k - 1, 0)]
		var next := path[mini(k + 1, n - 1)]
		var tangent := (next - prev).normalized()
		if k == 0 or frame_x == Vector3.ZERO:
			frame_x = tangent.cross(Vector3.FORWARD if absf(tangent.z) < 0.9 else Vector3.RIGHT).normalized()
		else:
			frame_x = (frame_x - tangent * frame_x.dot(tangent)).normalized()   # mitgeführter Rahmen, kein Verdrehen
		var frame_z := frame_x.cross(tangent).normalized()
		if k > 0:
			length += path[k].distance_to(path[k - 1])
		var tone := tones[k] if k < tones.size() else 1.0
		_sway = lerpf(sway_from, sway_to, float(k) / float(n - 1))
		var slope := 0.0
		if k < n - 1:
			slope = (radii[k] - radii[k + 1]) / maxf(path[k].distance_to(path[k + 1]), 0.001)
		for i in segments + 1:
			var angle := TAU * float(i) / float(segments)
			var radial := frame_x * cos(angle) + frame_z * sin(angle) * squash
			var normal := (radial + tangent * slope).normalized()
			_push(s, path[k] + radial * radii[k], normal, Vector2(angle * maxf(radii[k], radii[0] * 0.5), length), tone)
	_sway = keep_sway
	var ring := segments + 1
	for k in n - 1:
		for i in segments:
			var a := base + k * ring + i
			var b := a + 1
			var c := a + ring
			var d := c + 1
			s.indices.append_array([a, b, c, b, d, c])
	if cap_start and radii[0] > 0.0005:
		_cap(key, path[0], path[0] - path[1], frame_x_at(path, 0), radii[0], segments, tones[0] if tones.size() > 0 else 1.0)
	if cap_end and radii[n - 1] > 0.0005:
		_cap(key, path[n - 1], path[n - 1] - path[n - 2], frame_x_at(path, n - 1), radii[n - 1], segments,
				tones[n - 1] if tones.size() >= n else 1.0)


## Gerader Zylinder oder Kegelstumpf von a nach b.
func cylinder(key: StringName, a: Vector3, b: Vector3, radius_a: float, radius_b: float = -1.0,
		segments: int = 8, tone: float = 1.0, cap_start: bool = false, cap_end: bool = true) -> void:
	var end_radius := radius_a if radius_b < 0.0 else radius_b
	tube(key, PackedVector3Array([a, b]), PackedFloat32Array([radius_a, end_radius]), segments,
			PackedFloat32Array([tone, tone]), cap_start, cap_end, _sway, _sway)


## Unregelmäßiger Klumpen (Ellipsoid mit verschobenen Punkten): Laubballen,
## Büsche, Steine, Erdbrocken, Sandsäcke. [param roughness] 0 = glatt, 0,4 = knorrig.
## [param flat] = ebene Facetten (Steine) statt weicher Normalen.
## [param tone_bottom]: Helligkeit an der Unterseite; nach oben wird auf [param tone] aufgehellt.
func blob(key: StringName, center: Vector3, radii: Vector3, rng: RandomNumberGenerator,
		roughness: float = 0.2, segments: int = 8, rings: int = 5, tone: float = 1.0,
		tone_bottom: float = 0.6, flat: bool = false, xf: Transform3D = Transform3D.IDENTITY) -> void:
	var points: Array[PackedVector3Array] = []
	var keep_sway := _sway
	for r in rings + 1:
		var lat := PI * float(r) / float(rings)
		var row := PackedVector3Array()
		for i in segments:
			var lon := TAU * float(i) / float(segments)
			var unit := Vector3(sin(lat) * cos(lon), -cos(lat), sin(lat) * sin(lon))
			var bump := 1.0
			if r > 0 and r < rings:
				bump += rng.randf_range(-roughness, roughness)
			row.append(xf * (center + Vector3(unit.x * radii.x, unit.y * radii.y, unit.z * radii.z) * bump))
		points.append(row)
	var middle := xf * center
	if flat:
		for r in rings:
			var t0 := lerpf(tone_bottom, tone, float(r) / float(rings))
			var t1 := lerpf(tone_bottom, tone, float(r + 1) / float(rings))
			for i in segments:
				var j := (i + 1) % segments
				if r > 0:
					tri(key, points[r][i], points[r + 1][j], points[r][j], (t0 + t1) * 0.5)
				if r < rings - 1:
					tri(key, points[r][i], points[r + 1][i], points[r + 1][j], (t0 + t1) * 0.5)
		_sway = keep_sway
		return
	var s := _surface(key)
	var base := s.vertices.size()
	for r in rings + 1:
		var height := float(r) / float(rings)
		var t := lerpf(tone_bottom, tone, height)
		_sway = keep_sway * lerpf(0.4, 1.0, height)
		for i in segments + 1:
			var p := points[r][i % segments]
			var normal := (p - middle)
			normal = Vector3(normal.x / maxf(radii.x, 0.01), normal.y / maxf(radii.y, 0.01), normal.z / maxf(radii.z, 0.01)).normalized()
			_push(s, p, xf.basis.orthonormalized() * normal if xf != Transform3D.IDENTITY else normal,
					Vector2(float(i) / float(segments) * TAU * radii.x, height * PI * radii.y), t)
	_sway = keep_sway
	var ring := segments + 1
	for r in rings:
		for i in segments:
			var a := base + r * ring + i
			var b := a + 1
			var c := a + ring
			var d := c + 1
			if r > 0:
				s.indices.append_array([a, b, c])
			if r < rings - 1:
				s.indices.append_array([b, d, c])


## Halm oder Blatt: schmaler, zur Spitze zulaufender Streifen, der sich in
## Richtung [param lean] biegt. Beidseitig sichtbar nur mit dem Laub-Material.
func blade(key: StringName, foot: Vector3, side: Vector3, lean: Vector3, width: float, height: float,
		steps: int = 2, tone_foot: float = 0.55, tone_tip: float = 1.0) -> void:
	var s := _surface(key)
	var base := s.vertices.size()
	var normal := side.cross(Vector3.UP).normalized()
	if normal == Vector3.ZERO:
		normal = Vector3.FORWARD
	for k in steps + 1:
		var f := float(k) / float(steps)
		var mid := foot + Vector3.UP * height * f + lean * f * f
		var half := side.normalized() * width * 0.5 * (1.0 - f * 0.85)
		var tone := lerpf(tone_foot, tone_tip, f)
		var weight := _sway * f * f
		for sign: float in [-1.0, 1.0]:
			s.vertices.append(_xf * (mid + half * sign))
			s.normals.append(_xf_rotation * (normal + Vector3.UP * 0.6).normalized())
			s.uvs.append(Vector2(sign * width * 0.5, height * f))
			s.colors.append(Color(tone, _variation, weight, _fray * f))
	for k in steps:
		var a := base + k * 2
		s.indices.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])


# ---------------------------------------------------------------- Intern

## Liefert die Fläche des Materialschlüssels und legt sie bei Bedarf an.
func _surface(key: StringName) -> Batch:
	if not _surfaces.has(key):
		_surfaces[key] = Batch.new()
	return _surfaces[key]


## Hängt einen Punkt mit den aktuellen Zusatzwerten an.
func _push(s: Batch, position: Vector3, normal: Vector3, uv: Vector2, tone: float) -> void:
	s.vertices.append(_xf * position)
	s.normals.append(_xf_rotation * normal)
	s.uvs.append(uv)
	s.colors.append(Color(clampf(tone, 0.0, 1.0), _variation, _sway, _fray))


## Deckel eines Schlauchs: Fächer um [param center], Normale [param outward].
func _cap(key: StringName, center: Vector3, outward: Vector3, frame_x: Vector3, radius: float,
		segments: int, tone: float) -> void:
	var normal := outward.normalized()
	var x := (frame_x - normal * frame_x.dot(normal)).normalized()
	var z := normal.cross(x).normalized()
	var s := _surface(key)
	var base := s.vertices.size()
	_push(s, center, normal, Vector2.ZERO, tone)
	for i in segments:
		var angle := TAU * float(i) / float(segments)
		var offset := (x * cos(angle) + z * sin(angle)) * radius
		_push(s, center + offset, normal, Vector2(cos(angle), sin(angle)) * radius, tone)
	for i in segments:
		s.indices.append_array([base, base + 1 + (i + 1) % segments, base + 1 + i])


## Liefert eine Querachse zum Pfad an der Stelle [param index] (für Deckel).
static func frame_x_at(path: PackedVector3Array, index: int) -> Vector3:
	var prev := path[maxi(index - 1, 0)]
	var next := path[mini(index + 1, path.size() - 1)]
	var tangent := (next - prev).normalized()
	return tangent.cross(Vector3.FORWARD if absf(tangent.z) < 0.9 else Vector3.RIGHT).normalized()
