class_name AtGunBlueprint
extends RefCounted
## Bauplan einer Panzerabwehrkanone (Graphics-Modelling): Maße, Drehpunkte und
## Richtbereich, wie sie Modell, Tests und Spiellogik brauchen.
##
## Entwurfsmuster: [b]Factory Method[/b] ([method for_kind]) und
## [b]Flyweight[/b]: je Typ gibt es genau einen Bauplan, alle Geschütze dieses
## Typs teilen ihn sich (wie [TankBlueprint] bei den Panzern). Die Werte sind
## unveränderlich gedacht.
##
## Koordinaten wie überall im Projekt: 1 Einheit = 1 m, das Geschütz schaut
## nach −Z, der Ursprung liegt am Boden unter der Achsmitte. Die Holme zeigen
## nach hinten (+Z).

## Geschütztypen. Die Reihenfolge ist Teil der Schnittstelle (Szenen speichern die Zahl).
enum Kind {
	PAK40,  ## deutsche 7,5-cm-Pak 40
	ZIS3,   ## sowjetische 76-mm-Divisionskanone ZiS-3
}

## Parteien wie in [code]Faction.Id[/code] der Spiellogik (0 deutsch, 1 sowjetisch).
const FACTION_GERMAN: int = 0
const FACTION_SOVIET: int = 1

## Geschütztyp dieses Bauplans.
var kind: Kind = Kind.PAK40
## Kurzer Name ohne Leerzeichen (für Knoten- und Dateinamen).
var id: StringName = &"pak40"
## Anzeigename.
var display_name: String = "7,5-cm-Pak 40"
## Partei (0 deutsch, 1 sowjetisch).
var faction: int = FACTION_GERMAN
## Lack der Räder und Sporne (mit Schlamm) und von Lafette, Holmen, Schild und Rohr (ohne).
var paint_low: StringName = &"tank_grey_hull"
var paint_top: StringName = &"tank_grey_top"
## Kennung der Kanone in [TankGuns] (Kampfwerte und Klang).
var gun_id: StringName = &"kwk40"
## Drehpunkt der Oberlafette über der Achse: Um diese Hochachse schwenkt das
## Geschütz zur Seite.
var traverse_pivot: Vector3 = Vector3(0.0, 0.62, 0.0)
## Schildzapfen (in der Oberlafette): Um diese Querachse hebt und senkt sich das Rohr.
var trunnion: Vector3 = Vector3(0.0, 0.3, 0.1)
## Abstand der Mündung vom Schildzapfen entlang des Rohrs (Meter).
var muzzle_distance: float = 3.0
## Länge des Rohrs hinter dem Schildzapfen bis zum Bodenstück (Meter).
var breech_distance: float = 0.75
## Kaliber in Metern (Innendurchmesser des Rohrs).
var caliber: float = 0.075
## Außenradius des Rohrs am Bodenstück und an der Mündung (Meter).
var barrel_radius_breech: float = 0.085
var barrel_radius_muzzle: float = 0.055
## Mündungsbremse am Rohr: Das Mündungsfeuer schlägt auch zur Seite.
var muzzle_brake: bool = true
## Größter Seitenrichtwinkel nach links und rechts in Grad.
var traverse_limit: float = 32.5
## Tiefste und höchste Rohrstellung in Grad (negativ = nach unten).
var elevation_min: float = -5.0
var elevation_max: float = 22.0
## Rücklauf des Rohrs beim Schuss in Metern.
var recoil: float = 0.55
## Räder: Abstand der Radmitte von der Längsachse, Radius und Breite (Meter).
var wheel_track: float = 0.86
var wheel_radius: float = 0.45
var wheel_width: float = 0.17
## Schild: halbe Breite der Mittelplatte, Breite der Seitenflügel, Höhe der
## Unter- und Oberkante über dem Boden (Meter) und Neigung nach hinten (Grad).
var shield_half_width: float = 0.58
var shield_wing_width: float = 0.5
var shield_bottom: float = 0.36
var shield_top: float = 1.22
var shield_rake: float = 22.0
## Abwinkelung der Seitenflügel nach hinten (Grad).
var shield_wing_sweep: float = 30.0
## Zweiter, hinterer Schild mit Abstand (Pak 40: Schottpanzerung).
var shield_double: bool = true
## Gewellte Oberkante des Schilds (ZiS-3).
var shield_wavy_top: bool = false
## Holme: Länge ab der Achse und Spreizwinkel je Seite in Grad.
var trail_length: float = 3.3
var trail_spread: float = 20.0
## Runde Rohrholme (ZiS-3) statt Kastenholmen (Pak 40).
var trail_tubular: bool = false
## Plätze der Bedienung hinter dem Schild (am Boden, im Geschütz):
## Richtschütze links, Ladeschütze rechts.
var crew_posts: PackedVector3Array = PackedVector3Array([Vector3(-0.62, 0.0, 1.05), Vector3(0.68, 0.0, 1.35)])
## Größte Höhe des Geschützes in Ruhestellung (Meter), für Kollision und Tests.
var height: float = 1.25
## Gesamtbreite über die Räder (Meter).
var width: float = 2.0

## Gemeinsame Baupläne: Typ -> [AtGunBlueprint].
static var _cache: Dictionary = {}


## Liefert den gemeinsamen Bauplan des Typs [param gun_kind].
static func for_kind(gun_kind: Kind) -> AtGunBlueprint:
	if not _cache.has(gun_kind):
		_cache[gun_kind] = _zis3() if gun_kind == Kind.ZIS3 else _pak40()
	return _cache[gun_kind]


## Liefert den Typ, den die Partei [param faction_id] aufstellt
## (0 deutsch: Pak 40, 1 sowjetisch: ZiS-3).
static func kind_of_faction(faction_id: int) -> Kind:
	return Kind.ZIS3 if faction_id == FACTION_SOVIET else Kind.PAK40


## Liefert alle Geschütztypen.
static func kinds() -> Array[Kind]:
	return [Kind.PAK40, Kind.ZIS3]


## Liefert den Schildzapfen im Geschütz (Ruhestellung, ohne Seitenrichtung).
func trunnion_local() -> Vector3:
	return traverse_pivot + trunnion


## Liefert die Mündung im Geschütz bei Ruhestellung (Rohr waagerecht nach vorn).
func muzzle_local() -> Vector3:
	return trunnion_local() + Vector3(0.0, 0.0, -muzzle_distance)


## Liefert die Feuerhöhe: Höhe der Rohrachse über dem Boden (Meter).
func bore_height() -> float:
	return trunnion_local().y


## Liefert den Kasten um Lafette, Räder und Schild (ohne Rohr und Holme), im
## Geschütz. Er dient als Kollisionskörper.
func body_bounds() -> AABB:
	var half := wheel_track + wheel_width * 0.5
	return AABB(Vector3(-half, 0.0, -0.55), Vector3(half * 2.0, shield_top, 1.1))


## Bauplan der deutschen 7,5-cm-Pak 40: niedrig, doppelter abgewinkelter
## Schild, langes Rohr mit Mündungsbremse, Kastenholme, Panzergrau.
static func _pak40() -> AtGunBlueprint:
	return AtGunBlueprint.new()


## Bauplan der sowjetischen 76-mm-Kanone ZiS-3: höherer, einfacher Schild mit
## gewellter Oberkante, Rohrholme, Mündungsbremse, Grün 4BO.
static func _zis3() -> AtGunBlueprint:
	var bp := AtGunBlueprint.new()
	bp.kind = Kind.ZIS3
	bp.id = &"zis3"
	bp.display_name = "76-mm-Kanone ZiS-3"
	bp.faction = FACTION_SOVIET
	bp.paint_low = &"tank_4bo_hull"
	bp.paint_top = &"tank_4bo_top"
	bp.gun_id = &"f34"
	bp.traverse_pivot = Vector3(0.0, 0.66, 0.0)
	bp.trunnion = Vector3(0.0, 0.32, 0.08)
	bp.muzzle_distance = 2.75
	bp.breech_distance = 0.7
	bp.caliber = 0.0762
	bp.barrel_radius_breech = 0.09
	bp.barrel_radius_muzzle = 0.058
	bp.traverse_limit = 27.0
	bp.elevation_max = 37.0
	bp.recoil = 0.6
	bp.wheel_track = 0.8
	bp.wheel_radius = 0.46
	bp.wheel_width = 0.2
	bp.shield_half_width = 0.82
	bp.shield_wing_width = 0.0
	bp.shield_bottom = 0.34
	bp.shield_top = 1.37
	bp.shield_rake = 12.0
	bp.shield_wing_sweep = 0.0
	bp.shield_double = false
	bp.shield_wavy_top = true
	bp.trail_length = 3.1
	bp.trail_spread = 24.0
	bp.trail_tubular = true
	bp.crew_posts = PackedVector3Array([Vector3(-0.6, 0.0, 1.0), Vector3(0.66, 0.0, 1.3)])
	bp.height = 1.37
	bp.width = 1.8
	return bp
