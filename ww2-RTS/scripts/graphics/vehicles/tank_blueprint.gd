class_name TankBlueprint
extends RefCounted
## Bauplan eines Panzertyps (Graphics-Modelling): Maße, Drehpunkte und
## Laufwerk, wie sie Modell, Vorschau, Tests und später die Spiellogik brauchen.
##
## Entwurfsmuster: [b]Factory Method[/b] ([method for_kind]) und
## [b]Flyweight[/b]: je Typ gibt es genau einen Bauplan, alle Panzer dieses Typs
## teilen ihn sich. Die Werte sind unveränderlich gedacht.
##
## Koordinaten wie überall im Projekt: 1 Einheit = 1 m, der Panzer schaut nach
## −Z, der Ursprung liegt am Boden unter der Wannenmitte. „Links" ist vom
## Fahrer aus gesehen, also −X.

## Panzertypen. Die Reihenfolge ist Teil der Schnittstelle (Szenen speichern die Zahl).
enum Kind {
	T34,       ## sowjetischer T-34/76 Modell 1943 (Sechskant-Turm, Kanone F-34)
	PANZER_3,  ## deutscher Panzer III Ausf. L (5 cm KwK 39 L/60)
	PANZER_4,  ## deutscher Panzer IV Ausf. G (7,5 cm KwK 40 L/43)
}

## Parteien wie in [code]Faction.Id[/code] der Spiellogik (0 deutsch, 1 sowjetisch).
const FACTION_GERMAN: int = 0
const FACTION_SOVIET: int = 1

## Panzertyp dieses Bauplans.
var kind: Kind = Kind.T34
## Kurzer Name ohne Leerzeichen (für Knoten- und Dateinamen).
var id: StringName = &"t34"
## Anzeigename.
var display_name: String = "T-34/76"
## Partei (0 deutsch, 1 sowjetisch).
var faction: int = FACTION_SOVIET
## Lack von Wanne und Laufwerk (mit Schlamm) und von Turm und Rohr (ohne).
var paint_hull: StringName = &"tank_4bo_hull"
var paint_top: StringName = &"tank_4bo_top"

## Länge der Wanne ohne Rohr, Breite über die Ketten und Höhe bis zum Turmdach (Meter).
var hull_length: float = 5.9
var hull_width: float = 3.0
var height: float = 2.45
## Bodenfreiheit unter der Wanne (Meter).
var ground_clearance: float = 0.4

## Mitte des Turmdrehkranzes auf dem Wannendach (im Panzer).
var turret_pivot: Vector3 = Vector3(0.0, 1.6, -0.85)
## Schildzapfen der Kanone (im Turm): um diese Querachse hebt und senkt sich das Rohr.
var gun_pivot: Vector3 = Vector3(0.0, 0.36, -0.62)
## Abstand der Mündung vom Schildzapfen entlang des Rohrs (Meter).
var muzzle_distance: float = 2.25
## Kaliber in Metern (Innendurchmesser des Rohrs).
var caliber: float = 0.0762
## Tiefste und höchste Rohrstellung in Grad (negativ = nach unten).
var elevation_min: float = -5.0
var elevation_max: float = 29.0
## Rücklauf des Rohrs beim Schuss in Metern.
var recoil: float = 0.32
## Mündungsbremse am Rohr: Das Mündungsfeuer schlägt auch zur Seite.
var muzzle_brake: bool = false
## Mitte der Motorabdeckung (im Panzer): Dort sitzt bei einem brennenden
## Wrack der Hauptbrand.
var engine_deck: Vector3 = Vector3(0.0, 1.6, 1.1)
## Turmluke (im Turm): Dort schlägt bei einem brennenden Wrack eine Flamme heraus.
var turret_hatch: Vector3 = Vector3(0.0, 0.7, 0.1)

## Abstand der Kettenmitte von der Längsachse, Breite, Dicke und Gliedlänge der Kette (Meter).
var track_center: float = 1.225
var track_width: float = 0.5
var track_thickness: float = 0.06
var track_pitch: float = 0.172
## Durchhang des oberen Trums zwischen zwei Auflagern (Meter).
var track_sag: float = 0.02

## Laufrollen je Seite: z-Werte der Achsen, von vorn nach hinten.
var road_wheels: PackedFloat32Array = PackedFloat32Array()
## Radius und Breite einer Laufrolle (Meter).
var road_wheel_radius: float = 0.415
var road_wheel_width: float = 0.36
## Stützrollen je Seite (z-Werte), ihr Radius und ihre Achshöhe. Leer = keine.
var return_rollers: PackedFloat32Array = PackedFloat32Array()
var return_roller_radius: float = 0.12
var return_roller_height: float = 0.95
## Treibrad: [code]Vector3(z, y, Radius)[/code].
var sprocket: Vector3 = Vector3(2.5, 0.68, 0.32)
## Leitrad: [code]Vector3(z, y, Radius)[/code].
var idler: Vector3 = Vector3(-2.5, 0.66, 0.25)

## Gemeinsame Baupläne: Typ -> [TankBlueprint].
static var _cache: Dictionary = {}


## Liefert den gemeinsamen Bauplan des Typs [param tank_kind].
static func for_kind(tank_kind: Kind) -> TankBlueprint:
	if not _cache.has(tank_kind):
		match tank_kind:
			Kind.PANZER_3:
				_cache[tank_kind] = _panzer_3()
			Kind.PANZER_4:
				_cache[tank_kind] = _panzer_4()
			_:
				_cache[tank_kind] = _t34()
	return _cache[tank_kind]


## Liefert die Baupläne aller Typen in der Reihenfolge von [enum Kind].
static func all() -> Array[TankBlueprint]:
	var result: Array[TankBlueprint] = []
	for tank_kind: Kind in Kind.values():
		result.append(for_kind(tank_kind))
	return result


## Liefert die Achshöhe der Laufrollen: Sie stehen auf dem unteren Trum.
func road_wheel_height() -> float:
	return road_wheel_radius + track_thickness


## Liefert alle Räder, um die die Kette läuft, je [code]Vector3(z, y, Radius)[/code].
func track_wheels() -> Array[Vector3]:
	var wheels: Array[Vector3] = [sprocket, idler]
	for z in road_wheels:
		wheels.append(Vector3(z, road_wheel_height(), road_wheel_radius))
	for z in return_rollers:
		wheels.append(Vector3(z, return_roller_height, return_roller_radius))
	return wheels


## Liefert die z-Werte, auf denen das obere Trum aufliegt: Stützrollen, sonst
## die Laufrollen selbst (T-34), dazu Treib- und Leitrad.
func track_supports() -> PackedFloat32Array:
	var supports := PackedFloat32Array([sprocket.x, idler.x])
	supports.append_array(return_rollers if not return_rollers.is_empty() else road_wheels)
	return supports


## Liefert den Verlauf der Kette dieses Typs.
func track_layout() -> TrackLayout:
	return TrackLayout.around(track_wheels(), track_thickness, track_pitch, track_supports(), track_sag)


## Liefert die Mündung im Koordinatensystem der Kanone (Ursprung am Schildzapfen).
func muzzle_local() -> Vector3:
	return Vector3(0.0, 0.0, -muzzle_distance)


## Liefert die Länge über alles mit Rohr nach vorn (Meter).
func length_with_gun() -> float:
	return hull_length * 0.5 + maxf(-(turret_pivot.z + gun_pivot.z - muzzle_distance), hull_length * 0.5)


## Liefert einen Kasten um die Wanne ohne Turm und Rohr (für eine spätere Kollision).
func hull_bounds() -> AABB:
	return AABB(Vector3(-hull_width * 0.5, 0.0, -hull_length * 0.5), Vector3(hull_width, turret_pivot.y, hull_length))


## Verteilt [param count] Laufrollen gleichmäßig von [param front] bis [param rear].
static func _spread(front: float, rear: float, count: int) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	for i in count:
		result.append(lerpf(front, rear, float(i) / float(maxi(count - 1, 1))))
	return result


## Bauplan des T-34/76 Modell 1943: Christie-Laufwerk mit fünf großen Rollen,
## Treibrad hinten, keine Stützrollen.
static func _t34() -> TankBlueprint:
	var bp := TankBlueprint.new()
	bp.road_wheels = _spread(-1.82, 1.82, 5)
	return bp


## Bauplan des Panzer III Ausf. L: sechs kleine Laufrollen, drei Stützrollen,
## Treibrad vorn.
static func _panzer_3() -> TankBlueprint:
	var bp := TankBlueprint.new()
	bp.kind = Kind.PANZER_3
	bp.id = &"panzer3"
	bp.display_name = "Panzer III Ausf. L"
	bp.faction = FACTION_GERMAN
	bp.paint_hull = &"tank_grey_hull"
	bp.paint_top = &"tank_grey_top"
	bp.hull_length = 5.52
	bp.hull_width = 2.95
	bp.height = 2.5
	bp.ground_clearance = 0.39
	bp.turret_pivot = Vector3(0.0, 1.62, -0.25)
	bp.gun_pivot = Vector3(0.0, 0.25, -0.66)
	bp.muzzle_distance = 2.7
	bp.caliber = 0.05
	bp.elevation_min = -10.0
	bp.elevation_max = 20.0
	bp.recoil = 0.28
	bp.engine_deck = Vector3(0.0, 1.45, 1.65)
	bp.turret_hatch = Vector3(0.0, 0.5, 0.3)
	bp.track_center = 1.245
	bp.track_width = 0.4
	bp.track_thickness = 0.045
	bp.track_pitch = 0.15
	bp.track_sag = 0.035
	bp.road_wheels = _spread(-1.52, 1.78, 6)
	bp.road_wheel_radius = 0.26
	bp.road_wheel_width = 0.3
	bp.return_rollers = PackedFloat32Array([-0.95, 0.2, 1.3])
	bp.return_roller_radius = 0.11
	bp.return_roller_height = 0.93
	bp.sprocket = Vector3(-2.36, 0.72, 0.34)
	bp.idler = Vector3(2.4, 0.66, 0.3)
	return bp


## Bauplan des Panzer IV Ausf. G: acht kleine Laufrollen in vier Paaren, vier
## Stützrollen, Treibrad vorn.
static func _panzer_4() -> TankBlueprint:
	var bp := TankBlueprint.new()
	bp.kind = Kind.PANZER_4
	bp.id = &"panzer4"
	bp.display_name = "Panzer IV Ausf. G"
	bp.faction = FACTION_GERMAN
	bp.paint_hull = &"tank_grey_hull"
	bp.paint_top = &"tank_grey_top"
	bp.hull_length = 5.9
	bp.hull_width = 2.88
	bp.height = 2.68
	bp.ground_clearance = 0.4
	bp.turret_pivot = Vector3(0.0, 1.72, -0.15)
	bp.gun_pivot = Vector3(0.0, 0.27, -0.8)
	bp.muzzle_distance = 2.72
	bp.caliber = 0.075
	bp.elevation_min = -8.0
	bp.elevation_max = 20.0
	bp.recoil = 0.35
	bp.muzzle_brake = true
	bp.engine_deck = Vector3(0.0, 1.66, 1.65)
	bp.turret_hatch = Vector3(0.0, 0.56, 0.35)
	bp.track_center = 1.235
	bp.track_width = 0.4
	bp.track_thickness = 0.045
	bp.track_pitch = 0.15
	bp.track_sag = 0.03
	bp.road_wheels = PackedFloat32Array([-1.86, -1.36, -0.78, -0.28, 0.3, 0.8, 1.38, 1.88])
	bp.road_wheel_radius = 0.235
	bp.road_wheel_width = 0.3
	bp.return_rollers = PackedFloat32Array([-1.3, -0.4, 0.5, 1.4])
	bp.return_roller_radius = 0.125
	bp.return_roller_height = 0.98
	bp.sprocket = Vector3(-2.55, 0.76, 0.36)
	bp.idler = Vector3(2.62, 0.7, 0.33)
	return bp
