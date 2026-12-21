class_name TankGunData
extends RefCounted
## Unveränderliche Kenndaten einer Panzerkanone.
##
## Entwurfsmuster: [b]Flyweight[/b] wie [WeaponData]. Jede Kanone existiert
## genau einmal (verwaltet von [TankGuns]); alle Panzer desselben Typs teilen
## sich dieses Objekt. Was je Panzer verschieden ist (geladen oder nicht),
## hält der [WeaponHandler] seiner [TankMainGun].
##
## Die Kanone ist bewusst wie die Handwaffen aufgebaut: Reichweite,
## Grundgenauigkeit und Ladezeit stehen in einem gewöhnlichen [WeaponData]
## ([member weapon]) mit einem Schuss im "Magazin". Dazu kommen die Werte, die
## nur ein Geschütz hat: Sprengwirkung, Durchschlag, Fluggeschwindigkeit und
## Streuung der Granate. Die Bedeutung der Werte ist in [TankGuns] beschrieben.

## Kennung, z. B. [code]&"kwk40"[/code]. Unter ihr melden die Ereignisse
## [signal GameEvents.shot_fired] und [signal GameEvents.bullet_path] den Schuss.
var id: StringName:
	get:
		return _weapon.id

## Anzeigename, z. B. "7,5-cm-KwK 40 L/43".
var display_name: String:
	get:
		return _weapon.display_name

## Reichweite, Grundgenauigkeit und Ladezeit im Format der Handwaffen.
var weapon: WeaponData:
	get:
		return _weapon

## Kaliber in Millimetern.
var caliber_mm: float:
	get:
		return _caliber_mm

## Wirkung der Sprenggranate (Todes- und Splitterradius, Stärke des Effekts).
var blast: GrenadeData:
	get:
		return _blast

## Durchschlag der Panzergranate in Millimetern Panzerstahl.
var penetration: float:
	get:
		return _penetration

## Fluggeschwindigkeit der Granate in Metern je Sekunde.
var shell_speed: float:
	get:
		return _shell_speed

## Unter dieser Entfernung (m) wird keine Sprenggranate verschossen.
var min_blast_range: float:
	get:
		return _min_blast_range

var _weapon: WeaponData
var _caliber_mm: float
var _blast: GrenadeData
var _penetration: float
var _shell_speed: float
var _spread_base: float
var _spread_per_meter: float
var _min_blast_range: float


## Erzeugt die Kanone [param gun_id] aus dem Datensatz [param data]
## (Schlüssel siehe [TankGuns]).
func _init(gun_id: StringName, data: Dictionary) -> void:
	_weapon = WeaponData.new(gun_id, {
		"name": data["name"], "kind": &"cannon", "length": data["length"],
		"effective_range": data["range"], "max_range": data["range"],
		"fire_interval": 0.0, "magazine": 1, "reload_time": data["reload_time"],
		"accuracy": data["accuracy"], "burst_min": 1, "burst_max": 1, "burst_pause": 0.0,
		"suppression": 1.0, "tracer_every": 1,
		"walk_fire": 0.0, "run_fire": 0.0, "moving_reach": 0.0,
	})
	_caliber_mm = data["caliber"]
	_blast = GrenadeData.new(StringName("%s_he" % gun_id), {
		"name": "Sprenggranate %s" % data["name"], "visual": "",
		"fuse_time": 0.0, "max_throw_range": 0.0,
		"kill_radius": data["kill_radius"], "wound_radius": data["wound_radius"], "power": data["power"],
	})
	_penetration = data["penetration"]
	_shell_speed = data["shell_speed"]
	_spread_base = data["spread_base"]
	_spread_per_meter = data["spread_per_meter"]
	_min_blast_range = data["min_blast_range"]


## Liefert die Streuung der Sprenggranate in Metern auf [param distance] Meter:
## Um so viel kann der Einschlag vom Zielpunkt abweichen.
func spread_at(distance: float) -> float:
	return _spread_base + _spread_per_meter * maxf(distance, 0.0)


## Liefert die Flugzeit der Granate über [param distance] Meter in Sekunden.
func flight_time(distance: float) -> float:
	return maxf(distance, 0.0) / maxf(_shell_speed, 1.0)


## Liefert die Chance (0–1), mit der Panzergranate ein Fahrzeug in
## [param distance] Metern zu treffen: Grundgenauigkeit mal Entfernungsfaktor
## der Handwaffen ([method RealisticHitChance.distance_factor]).
func vehicle_hit_chance(distance: float) -> float:
	return clampf(_weapon.accuracy * RealisticHitChance.distance_factor(distance, _weapon), 0.0, RealisticHitChance.MAX_CHANCE)
