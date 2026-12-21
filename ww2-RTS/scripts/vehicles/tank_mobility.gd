class_name TankMobility
extends RefCounted
## Fahrwerte eines Panzertyps: Tempo, Beschleunigung, Bremsen und Wenden.
##
## Entwurfsmuster: [b]Flyweight[/b] mit Fabrikmethode [method for_kind], wie
## [TankSpec] für die Kampfwerte. Die Werte gelten im Gelände (nicht auf der
## Straße) und sind erste Schätzungen für das Balancing.

## Höchstgeschwindigkeit im Gelände in m/s.
var max_speed: float:
	get:
		return _max_speed

## Beschleunigung in m/s².
var acceleration: float:
	get:
		return _acceleration

## Bremsverzögerung in m/s².
var braking: float:
	get:
		return _braking

## Drehgeschwindigkeit der Wanne in Grad je Sekunde.
var turn_rate: float:
	get:
		return _turn_rate

## Halber Abstand der Kettenmitten in Metern (für gegenläufige Ketten beim Wenden).
var track_center: float:
	get:
		return _track_center

var _max_speed: float
var _acceleration: float
var _braking: float
var _turn_rate: float
var _track_center: float

## Bereits erzeugte Fahrwerte je Typ.
static var _cache: Dictionary = {}


## Liefert die geteilten Fahrwerte des Typs [param tank_kind].
static func for_kind(tank_kind: TankBlueprint.Kind) -> TankMobility:
	if not _cache.has(tank_kind):
		var track := TankBlueprint.for_kind(tank_kind).track_center
		match tank_kind:
			TankBlueprint.Kind.PANZER_3:
				_cache[tank_kind] = TankMobility.new(5.5, 1.6, 4.0, 30.0, track)   # etwa 20 km/h
			TankBlueprint.Kind.PANZER_4:
				_cache[tank_kind] = TankMobility.new(5.0, 1.4, 4.0, 28.0, track)   # etwa 18 km/h
			_:
				_cache[tank_kind] = TankMobility.new(7.0, 1.8, 4.0, 32.0, track)   # T-34, etwa 25 km/h
	return _cache[tank_kind]


## Erzeugt die Fahrwerte (siehe die gleichnamigen Eigenschaften).
func _init(p_max_speed: float, p_acceleration: float, p_braking: float, p_turn_rate: float, p_track_center: float) -> void:
	_max_speed = p_max_speed
	_acceleration = p_acceleration
	_braking = p_braking
	_turn_rate = p_turn_rate
	_track_center = p_track_center
