class_name TankSpec
extends RefCounted
## Kampfwerte eines Panzertyps: Bewaffnung, Richtgeschwindigkeit und Panzerung.
##
## Entwurfsmuster: [b]Flyweight[/b] mit [b]Fabrikmethode[/b] [method for_kind].
## Die Maße des Modells (Drehpunkte, Richtbereich, Mündungen) stehen im
## [TankBlueprint] von "Graphics-Modelling"; hier steht, was die Spiellogik
## daraus macht. Alle Werte sind Spielwerte, nicht Messwerte.
##
## Die Maschinengewehre sind die Infanterie-MGs des Spiels aus [Weapons]: das
## MG 34 in den deutschen Panzern, das DP-28 für das sowjetische DT (dieselbe
## Waffe mit anderem Magazin). Sie haben damit dieselben Werte, Feuerstöße,
## Leuchtspuren und Klänge wie die MGs der Trupps; eine Änderung dort wirkt
## auch hier.

## Größte Kampfentfernung aller Waffen des Panzers in Metern (Vorgabe des
## Nutzers vom 21.12.2026: rund 300 m). Auch die MGs schießen nicht weiter.
const ENGAGEMENT_RANGE: float = TankGuns.RANGE

## Panzertyp dieser Werte.
var kind: TankBlueprint.Kind:
	get:
		return _kind

## Kanone im Turm.
var gun: TankGunData:
	get:
		return _gun

## Achsparalleles MG neben der Kanone (schwenkt mit Turm und Rohr).
var coax_weapon: WeaponData:
	get:
		return _coax_weapon

## Bug-MG in der Kugelblende der Wanne.
var bow_weapon: WeaponData:
	get:
		return _bow_weapon

## Drehgeschwindigkeit des Turms in Grad je Sekunde.
var turret_speed: float:
	get:
		return _turret_speed

## Richtgeschwindigkeit des Rohrs in der Höhe in Grad je Sekunde.
var elevation_speed: float:
	get:
		return _elevation_speed

## Halber Schwenkbereich des Bug-MGs zur Seite in Grad.
var bow_arc: float:
	get:
		return _bow_arc

## Tiefste und höchste Stellung des Bug-MGs in Grad.
var bow_elevation_min: float:
	get:
		return _bow_elevation_min
var bow_elevation_max: float:
	get:
		return _bow_elevation_max

var _kind: TankBlueprint.Kind
var _gun: TankGunData
var _coax_weapon: WeaponData
var _bow_weapon: WeaponData
var _turret_speed: float
var _elevation_speed: float
var _bow_arc: float
var _bow_elevation_min: float = -10.0
var _bow_elevation_max: float = 15.0
## Wirksame Panzerung in Millimetern je Seite ([enum TankArmor.Facing] -> Dicke).
var _armor: Dictionary = {}

## Gemeinsame Kampfwerte: Typ -> [TankSpec].
static var _cache: Dictionary = {}


## Liefert die gemeinsamen Kampfwerte des Typs [param tank_kind].
static func for_kind(tank_kind: TankBlueprint.Kind) -> TankSpec:
	if not _cache.has(tank_kind):
		match tank_kind:
			TankBlueprint.Kind.PANZER_3:
				# Turm von Hand gekurbelt, Bug mit Vorpanzer, dünne Flanken
				_cache[tank_kind] = TankSpec.new(tank_kind, &"kwk39", &"mg34", 14.0, 8.0, 15.0, 70.0, 30.0, 50.0)
			TankBlueprint.Kind.PANZER_4:
				# elektrischer Turmantrieb, senkrechte Platten
				_cache[tank_kind] = TankSpec.new(tank_kind, &"kwk40", &"mg34", 16.0, 8.0, 15.0, 50.0, 30.0, 20.0)
			_:
				# schneller Turm, stark geneigte Platten rundum
				_cache[tank_kind] = TankSpec.new(tank_kind, &"f34", &"dp28", 25.0, 10.0, 12.0, 90.0, 60.0, 50.0)
	return _cache[tank_kind]


## Legt die Kampfwerte an: Kanone [param gun_id], MG [param mg_id] (für beide
## Stationen), Turm- und Höhenrichtgeschwindigkeit in Grad je Sekunde, halber
## Schwenkbereich des Bug-MGs in Grad und die wirksame Panzerung von Bug,
## Flanke und Heck in Millimetern.
func _init(tank_kind: TankBlueprint.Kind, gun_id: StringName, mg_id: StringName, p_turret_speed: float,
		p_elevation_speed: float, p_bow_arc: float, armor_front: float, armor_side: float, armor_rear: float) -> void:
	_kind = tank_kind
	_gun = TankGuns.get_gun(gun_id)
	_coax_weapon = Weapons.get_weapon(mg_id)
	_bow_weapon = Weapons.get_weapon(mg_id)
	_turret_speed = p_turret_speed
	_elevation_speed = p_elevation_speed
	_bow_arc = p_bow_arc
	_armor = {
		TankArmor.Facing.FRONT: armor_front,
		TankArmor.Facing.SIDE: armor_side,
		TankArmor.Facing.REAR: armor_rear,
	}


## Liefert die wirksame Panzerung der Seite [param facing] in Millimetern.
func armor(facing: TankArmor.Facing) -> float:
	return _armor[facing]


## Liefert die größte Kampfentfernung von [param weapon] an diesem Panzer:
## die Reichweite der Waffe, höchstens [constant ENGAGEMENT_RANGE].
func reach_of(weapon: WeaponData) -> float:
	return minf(weapon.max_range, ENGAGEMENT_RANGE)
