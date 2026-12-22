class_name GrenadeData
extends RefCounted
## Unveränderliche Kenndaten eines Handgranatentyps.
##
## Entwurfsmuster: [b]Flyweight[/b] wie [WeaponData]. Jeder Typ existiert
## genau einmal (verwaltet von [Grenades]); wie viele Granaten ein Soldat
## noch hat, hält sein [SoldierGrenadier].
##
## Die Bedeutung der Werte ist in [Grenades] beschrieben.

## Kennung, z. B. [code]&"m24"[/code].
var id: StringName:
	get:
		return _id

## Anzeigename, z. B. "Stielhandgranate 24".
var display_name: String:
	get:
		return _display_name

## Szene der Optik (von "Graphics-Modelling"), Ursprung im Schwerpunkt.
var visual_scene: String:
	get:
		return _visual_scene

## Brenndauer des Zünders ab dem Loslassen in Sekunden.
var fuse_time: float:
	get:
		return _fuse_time

## Größte Wurfweite in Metern.
var max_throw_range: float:
	get:
		return _max_throw_range

## Bis zu diesem Abstand (m) tötet die Explosion fast sicher.
var kill_radius: float:
	get:
		return _kill_radius

## Bis zu diesem Abstand (m) können Splitter verwunden oder töten.
var wound_radius: float:
	get:
		return _wound_radius

## Stärke für Effekte und Klang (1.0 = Handgranate).
var power: float:
	get:
		return _power

## Radius (m) der Rauchwolke bei voller Ausdehnung; 0 = keine Rauchgranate.
var smoke_radius: float:
	get:
		return _smoke_radius

## Lebensdauer (s) der Rauchwolke vom Zünden bis zum Verwehen.
var smoke_duration: float:
	get:
		return _smoke_duration

## [code]true[/code] bei Rauchgranaten: Statt einer Explosion entsteht eine [SmokeCloud].
var is_smoke: bool:
	get:
		return _smoke_radius > 0.0

var _id: StringName
var _display_name: String
var _visual_scene: String
var _fuse_time: float
var _max_throw_range: float
var _kill_radius: float
var _wound_radius: float
var _power: float
var _smoke_radius: float
var _smoke_duration: float


## Erzeugt den Typ [param grenade_id] aus den Rohdaten [param data].
func _init(grenade_id: StringName, data: Dictionary) -> void:
	_id = grenade_id
	_display_name = data["name"]
	_visual_scene = data["visual"]
	_fuse_time = data["fuse_time"]
	_max_throw_range = data["max_throw_range"]
	_kill_radius = data["kill_radius"]
	_wound_radius = data["wound_radius"]
	_power = data["power"]
	_smoke_radius = data.get("smoke_radius", 0.0)
	_smoke_duration = data.get("smoke_duration", 0.0)
