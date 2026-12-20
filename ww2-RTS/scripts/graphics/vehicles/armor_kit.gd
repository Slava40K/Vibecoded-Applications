class_name ArmorKit
extends RefCounted
## Formen für Panzerplatten auf dem [PropMeshBuilder] (Graphics-Modelling).
##
## Der Baukasten der Umgebung kennt Dreieck, Viereck, Kasten, Schlauch und
## Klumpen. Panzer bestehen aus schrägen, ebenen Platten; dafür kommen hier
## Vieleck ([method plate]), Körper zwischen Querschnitten ([method loft]) und
## dünne Bleche ([method slab]) dazu, außerdem Abzeichen (Stern, Balkenkreuz).
##
## Alle Formen richten ihre Vorderseite selbst aus: Der Aufrufer nennt einen
## Punkt im Inneren des Bauteils, die Fläche zeigt von ihm weg. So kann keine
## Platte versehentlich von innen sichtbar und von außen unsichtbar sein.
## Die Flächen sind eben schattiert (kantige Low-Poly-Optik).

## Abstand eines Abzeichens von der Platte in Metern (gegen Flimmern).
const DECAL_LIFT: float = 0.006


## Ebenes, konvexes Vieleck; die Vorderseite zeigt von [param inside] weg.
static func plate(b: PropMeshBuilder, key: StringName, points: PackedVector3Array, inside: Vector3,
		tone: float = 1.0) -> void:
	var n := points.size()
	if n < 3:
		return
	var normal := Vector3.ZERO
	var center := Vector3.ZERO
	for i in n:
		center += points[i]
		if i > 0 and i < n - 1:
			normal += (points[i] - points[0]).cross(points[i + 1] - points[0])
	center /= float(n)
	var ordered := points
	if normal.dot(center - inside) < 0.0:
		ordered = points.duplicate()
		ordered.reverse()
	if n == 4:
		b.quad(key, ordered[0], ordered[1], ordered[2], ordered[3], tone)
		return
	for i in range(1, n - 1):
		b.tri(key, ordered[0], ordered[i], ordered[i + 1], tone)


## Wie [method plate], zusätzlich gespiegelt an der Längsachse (x → −x).
static func plate_pair(b: PropMeshBuilder, key: StringName, points: PackedVector3Array, inside: Vector3,
		tone: float = 1.0) -> void:
	plate(b, key, points, inside, tone)
	plate(b, key, mirrored(points), Vector3(-inside.x, inside.y, inside.z), tone)


## Liefert die an der Längsachse gespiegelten Punkte (x → −x).
static func mirrored(points: PackedVector3Array) -> PackedVector3Array:
	var result := PackedVector3Array()
	for p in points:
		result.append(Vector3(-p.x, p.y, p.z))
	return result


## Körper zwischen aufeinanderfolgenden Querschnitten mit gleich vielen
## Punkten (Wanne, Turm, Blende). [param cap_first] und [param cap_last]
## schließen die Enden. [param tones] optional je Querschnitt.
static func loft(b: PropMeshBuilder, key: StringName, rings: Array[PackedVector3Array], cap_first: bool = true,
		cap_last: bool = true, tones: PackedFloat32Array = PackedFloat32Array()) -> void:
	if rings.size() < 2:
		return
	var centers := PackedVector3Array()
	for ring in rings:
		centers.append(centroid(ring))
	for k in rings.size() - 1:
		var lower := rings[k]
		var upper := rings[k + 1]
		var inside := (centers[k] + centers[k + 1]) * 0.5
		var tone := (_tone(tones, k) + _tone(tones, k + 1)) * 0.5
		var n := mini(lower.size(), upper.size())
		for i in n:
			var j := (i + 1) % n
			plate(b, key, PackedVector3Array([lower[i], lower[j], upper[j], upper[i]]), inside, tone)
	if cap_first:
		plate(b, key, rings[0], centers[1], _tone(tones, 0))
	if cap_last:
		var last := rings.size() - 1
		plate(b, key, rings[last], centers[last - 1], _tone(tones, last))


## Dünnes Blech: das Viereck a, b, c, d bekommt die Dicke [param thickness]
## nach hinten (von [param inside] aus gesehen nach innen). Beide Seiten sind sichtbar.
static func slab(b: PropMeshBuilder, key: StringName, points: PackedVector3Array, thickness: float,
		tone: float = 1.0, tone_back: float = 0.6) -> void:
	if points.size() < 3:
		return
	var normal := (points[1] - points[0]).cross(points[2] - points[0]).normalized()
	var back := PackedVector3Array()
	for p in points:
		back.append(p - normal * thickness)
	loft(b, key, [back, points], true, true, PackedFloat32Array([tone_back, tone]))


## Senkrechter Körper aus einem Grundriss: Punkte (x, z) auf der Höhe
## [param y0], oben auf [param y1] um [param inset] zur Mitte eingezogen
## (schräge Wände) und um [param shift] verschoben.
static func tapered_prism(b: PropMeshBuilder, key: StringName, outline: PackedVector2Array, y0: float, y1: float,
		inset: Vector2 = Vector2.ONE, shift: Vector2 = Vector2.ZERO, cap_bottom: bool = false,
		tone_bottom: float = 0.85) -> void:
	var lower := PackedVector3Array()
	var upper := PackedVector3Array()
	for p in outline:
		lower.append(Vector3(p.x, y0, p.y))
		upper.append(Vector3(p.x * inset.x + shift.x, y1, p.y * inset.y + shift.y))
	loft(b, key, [lower, upper], cap_bottom, true, PackedFloat32Array([tone_bottom, 1.0]))


## Spiegelt einen halben Grundriss (Punkte mit x ≥ 0, von vorn nach hinten) zu
## einem geschlossenen Umriss.
static func symmetric_outline(half: PackedVector2Array) -> PackedVector2Array:
	var outline := half.duplicate()
	for i in range(half.size() - 1, -1, -1):
		if absf(half[i].x) > 0.0001:
			outline.append(Vector2(-half[i].x, half[i].y))
	return outline


## Griffstange: Rundstab von [param from] nach [param to], der um
## [param standoff] von der Platte absteht.
static func handrail(b: PropMeshBuilder, key: StringName, from: Vector3, to: Vector3, standoff: Vector3,
		radius: float = 0.016) -> void:
	b.tube(key, PackedVector3Array([from, from + standoff, to + standoff, to]),
			PackedFloat32Array([radius, radius, radius, radius]), 4, PackedFloat32Array([0.8, 1.0, 1.0, 0.8]), false, false)


## Fünfzackiger Stern auf einer Platte. [param out] zeigt von der Platte weg,
## [param up] zur oberen Zacke.
static func star(b: PropMeshBuilder, key: StringName, center: Vector3, out: Vector3, up: Vector3, radius: float) -> void:
	var normal := out.normalized()
	var top := (up - normal * up.dot(normal)).normalized()
	var side := top.cross(normal).normalized()
	var origin := center + normal * DECAL_LIFT
	var rim := PackedVector3Array()
	for i in 10:
		var angle := TAU * float(i) / 10.0
		var reach := radius if i % 2 == 0 else radius * 0.4
		rim.append(origin + (top * cos(angle) + side * sin(angle)) * reach)
	for i in 10:
		plate(b, key, PackedVector3Array([origin, rim[i], rim[(i + 1) % 10]]), center - normal)


## Balkenkreuz auf einer Platte: schwarzes Kreuz mit weißen Flanken.
## [param size] ist die Länge eines Balkens in Metern.
static func balkenkreuz(b: PropMeshBuilder, center: Vector3, out: Vector3, up: Vector3, size: float) -> void:
	var normal := out.normalized()
	var top := (up - normal * up.dot(normal)).normalized()
	var side := top.cross(normal).normalized()
	var half := size * 0.5
	var layers: Array = [[&"tank_mark_white", 0.19 * size, DECAL_LIFT], [&"tank_mark_black", 0.1 * size, DECAL_LIFT * 2.0]]
	for layer: Array in layers:
		var key: StringName = layer[0]
		var arm: float = layer[1]
		var origin := center + normal * float(layer[2])
		for axes: Array in [[side, top], [top, side]]:
			var along: Vector3 = axes[0]
			var across: Vector3 = axes[1]
			plate(b, key, PackedVector3Array([origin - along * half - across * arm, origin + along * half - across * arm,
					origin + along * half + across * arm, origin - along * half + across * arm]), center - normal)


## Liefert Mitte und Außenrichtung einer Platte: [code][center, out][/code].
## Für Abzeichen und Anbauteile, die auf einer schrägen Platte sitzen.
static func plate_frame(points: PackedVector3Array, inside: Vector3) -> Array[Vector3]:
	var center := centroid(points)
	var normal := (points[1] - points[0]).cross(points[2] - points[0]).normalized()
	if normal.dot(center - inside) < 0.0:
		normal = -normal
	return [center, normal]


## Liefert die Lage eines Anbauteils auf einer Platte: Ursprung [param origin],
## lokale y-Achse = [param out] (von der Platte weg), lokale z-Achse möglichst
## entlang [param along].
static func mount(origin: Vector3, out: Vector3, along: Vector3) -> Transform3D:
	var y := out.normalized()
	var z := (along - y * along.dot(y)).normalized()
	var x := y.cross(z).normalized()
	return Transform3D(Basis(x, y, z), origin)


## Liefert den Mittelpunkt einer Punktmenge.
static func centroid(points: PackedVector3Array) -> Vector3:
	var sum := Vector3.ZERO
	for p in points:
		sum += p
	return sum / maxf(float(points.size()), 1.0)


## Liefert die Helligkeit des Querschnitts [param index] (1, wenn nicht angegeben).
static func _tone(tones: PackedFloat32Array, index: int) -> float:
	return tones[index] if index < tones.size() else 1.0
