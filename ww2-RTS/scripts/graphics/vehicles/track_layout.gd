class_name TrackLayout
extends RefCounted
## Verlauf einer Gleiskette in der Seitenansicht (Graphics-Modelling).
##
## Die Kette liegt straff um alle Räder eines Laufwerks (Treibrad, Leitrad,
## Laufrollen, Stützrollen): das ist die konvexe Hülle der Radkreise. Auf
## dieser Linie sitzen die Kettenglieder im gleichen Abstand; zwischen zwei
## Auflagern hängt das obere Trum leicht durch.
##
## Koordinaten: [code]Vector2(z, y)[/code] der Wanne, also x = Längsachse
## (vorn ist −z), y = Höhe über dem Boden. Die Glieder werden als einzelne
## Kästen gebaut ([method build_links]). Mit [param phase] lassen sie sich um
## Bruchteile eines Glieds verschieben: mehrere Phasen nacheinander gezeigt
## ergeben eine laufende Kette (siehe [TankVisual]).

## Punkte je Radkreis beim Bilden der Hülle.
const CIRCLE_STEPS: int = 24
## Anteil der Gliedlänge, den ein Glied ausfüllt (der Rest ist die Fuge).
const LINK_FILL: float = 0.84

## Mittellinie der straffen Kette, geschlossen, ohne doppelten Endpunkt.
var _loop: PackedVector2Array = PackedVector2Array()
## Bogenlänge bis zu jedem Punkt von [member _loop].
var _distances: PackedFloat32Array = PackedFloat32Array()
## Gesamtlänge der Kette in Metern.
var _length: float = 0.0
## Zahl der Glieder.
var _count: int = 0
## Mitte der Schleife (für die Außenrichtung).
var _center: Vector2 = Vector2.ZERO
## Auflager des oberen Trums (z-Werte, aufsteigend).
var _supports: PackedFloat32Array = PackedFloat32Array()
## Größter Durchhang zwischen zwei Auflagern in Metern.
var _sag: float = 0.0
## Dicke eines Glieds in Metern.
var _thickness: float = 0.05


## Legt die Kette um [param wheels] (je Rad [code]Vector3(z, y, Radius)[/code]).
## [param pitch] ist die gewünschte Gliedlänge; sie wird leicht angepasst,
## damit eine ganze Zahl Glieder auf die Kette passt. [param supports] nennt
## die z-Werte, auf denen das obere Trum aufliegt.
static func around(wheels: Array[Vector3], thickness: float, pitch: float,
		supports: PackedFloat32Array = PackedFloat32Array(), sag: float = 0.0) -> TrackLayout:
	var layout := TrackLayout.new()
	layout._thickness = thickness
	layout._sag = sag
	layout._supports = supports.duplicate()
	layout._supports.sort()
	var cloud := PackedVector2Array()
	for wheel in wheels:
		var reach := wheel.z + thickness * 0.5
		for i in CIRCLE_STEPS:
			var angle := TAU * float(i) / float(CIRCLE_STEPS)
			cloud.append(Vector2(wheel.x + cos(angle) * reach, wheel.y + sin(angle) * reach))
	var hull := Geometry2D.convex_hull(cloud)
	if hull.size() > 1 and hull[0].is_equal_approx(hull[hull.size() - 1]):
		hull.remove_at(hull.size() - 1)
	# Umlaufsinn festlegen: unten nach hinten (+z), oben nach vorn. So schiebt
	# eine wachsende Phase die Glieder wie bei Vorwärtsfahrt.
	var area := 0.0
	for i in hull.size():
		var next := hull[(i + 1) % hull.size()]
		area += hull[i].x * next.y - next.x * hull[i].y
	if area < 0.0:
		hull.reverse()
	layout._loop = hull
	for i in hull.size():
		layout._distances.append(layout._length)
		layout._length += hull[i].distance_to(hull[(i + 1) % hull.size()])
		layout._center += hull[i]
	layout._center /= maxf(float(hull.size()), 1.0)
	layout._count = maxi(int(round(layout._length / maxf(pitch, 0.01))), 3)
	return layout


## Liefert die Zahl der Kettenglieder.
func link_count() -> int:
	return _count


## Liefert die tatsächliche Gliedlänge in Metern.
func link_pitch() -> float:
	return _length / float(maxi(_count, 1))


## Liefert die Länge der ganzen Kette in Metern.
func length() -> float:
	return _length


## Liefert die Höhe der Oberkante des oberen Trums über dem Boden.
func top_height() -> float:
	var top := 0.0
	for p in _loop:
		top = maxf(top, p.y)
	return top + _thickness * 0.5


## Liefert die Mitten aller Glieder ([code]Vector2(z, y)[/code]). [param phase]
## verschiebt sie um diesen Bruchteil einer Gliedlänge entlang der Kette.
func link_centers(phase: float = 0.0) -> PackedVector2Array:
	var centers := PackedVector2Array()
	if _loop.size() < 3:
		return centers
	var pitch := link_pitch()
	var segment := 0
	for i in _count:
		var along := fposmod((float(i) + phase) * pitch, _length)
		if i == 0:
			segment = 0
		while segment < _loop.size() - 1 and _distances[segment + 1] <= along:
			segment += 1
		while segment > 0 and _distances[segment] > along:
			segment -= 1
		var from := _loop[segment]
		var to := _loop[(segment + 1) % _loop.size()]
		var span := from.distance_to(to)
		var point := from.lerp(to, (along - _distances[segment]) / maxf(span, 0.0001))
		if _outward((to - from).normalized(), point).y > 0.85:
			point.y -= _sag_at(point.x)
		centers.append(point)
	return centers


## Baut die Glieder als Kästen um x = 0 (der Knoten der Kette wird seitlich
## verschoben). Glieder, deren Mitte höher als [param max_height] liegt,
## fehlen: so entsteht die abgeworfene Kette eines Wracks.
func build_links(b: PropMeshBuilder, key: StringName, width: float, phase: float = 0.0,
		max_height: float = INF) -> void:
	var centers := link_centers(phase)
	var n := centers.size()
	var size := Vector3(width, _thickness, link_pitch() * LINK_FILL)
	for i in n:
		var here := centers[i]
		if here.y > max_height:
			continue
		var tangent := (centers[(i + 1) % n] - centers[(i - 1 + n) % n]).normalized()
		var out := _outward(tangent, here)
		var up := Vector3(0.0, out.y, out.x)
		var xf := Transform3D(Basis(Vector3.RIGHT, up, Vector3.RIGHT.cross(up)), Vector3(0.0, here.y, here.x))
		b.set_variation(0.5 + 0.35 * sin(float(i) * 12.9898))
		b.box(key, Vector3.ZERO, size, xf, 1.0 if i % 2 == 0 else 0.82, PropMeshBuilder.FACE_BOTTOM, 0.62)
	b.set_variation(0.5)


## Liefert die Richtung senkrecht zur Kette, die von der Schleife weg zeigt.
func _outward(tangent: Vector2, at: Vector2) -> Vector2:
	var normal := Vector2(-tangent.y, tangent.x)
	return normal if normal.dot(at - _center) >= 0.0 else -normal


## Liefert den Durchhang des oberen Trums an der Stelle [param z].
func _sag_at(z: float) -> float:
	for i in _supports.size() - 1:
		var from := _supports[i]
		var to := _supports[i + 1]
		if z >= from and z <= to:
			var span := to - from
			return _sag * sin(PI * (z - from) / maxf(span, 0.0001)) * clampf(span / 0.9, 0.0, 1.0)
	return 0.0
