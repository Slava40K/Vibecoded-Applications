class_name Grenades
extends Object
## Granatenkatalog: verwaltet die Handgranatentypen als geteilte
## [GrenadeData]-Objekte (Entwurfsmuster [b]Flyweight-Fabrik[/b] wie [Weapons]).
##
## Jede Partei hat einen Typ ([method for_faction]):
## - Wehrmacht: Stielhandgranate 24 (M24), vor allem Druckwirkung, langer Zünder.
## - Rote Armee: F-1, Splittergranate mit größerem Splitterradius.
##
## Dazu kommt je Partei eine Rauchgranate ([method smoke_for_faction]): Sie
## hat keine Splitterwirkung, sondern legt eine [SmokeCloud], die die Sicht sperrt.
##
## Bedeutung der Werte (Spielwerte, angelehnt an die historischen Angaben):
## - fuse_time: Sekunden vom Loslassen bis zur Explosion (M24 4,5 s, F-1 3,8 s)
## - max_throw_range: größte Wurfweite in Metern
## - kill_radius: bis hier tötet die Explosion fast sicher (ohne Deckung)
## - wound_radius: bis hier können Splitter treffen; die Trefferchance fällt
##   von kill_radius nach außen auf 0 ab
## - power: Stärke für Effekte und Klang (1.0 = Handgranate)
## - smoke_radius / smoke_duration: Größe (m) und Lebensdauer (s) der Rauchwolke
## - visual: Optik von "Graphics-Modelling" (fehlt sie, zeigt die Granate einen Platzhalter)

## Rohdaten je Granatentyp.
const _DATA: Dictionary = {
	&"m24": {"name": "Stielhandgranate 24", "visual": "res://scenes/effects/grenade_m24.tscn",
		"fuse_time": 4.5, "max_throw_range": 35.0, "kill_radius": 3.0, "wound_radius": 9.0, "power": 1.0},
	&"f1": {"name": "F-1", "visual": "res://scenes/effects/grenade_f1.tscn",
		"fuse_time": 3.8, "max_throw_range": 30.0, "kill_radius": 4.0, "wound_radius": 12.0, "power": 1.0},
	&"nebel39": {"name": "Nebelhandgranate 39", "visual": "res://scenes/effects/grenade_smoke.tscn",
		"fuse_time": 3.0, "max_throw_range": 35.0, "kill_radius": 0.0, "wound_radius": 0.0, "power": 0.0,
		"smoke_radius": 6.5, "smoke_duration": 40.0},
	&"rdg1": {"name": "RDG-1", "visual": "res://scenes/effects/grenade_smoke.tscn",
		"fuse_time": 3.0, "max_throw_range": 35.0, "kill_radius": 0.0, "wound_radius": 0.0, "power": 0.0,
		"smoke_radius": 6.5, "smoke_duration": 40.0},
	# Sprengkopf der Panzerfaust (wird nicht geworfen, siehe [ShotResolver]):
	# Hohlladung gegen Panzer, gegen Infanterie nur kleine Splitterwirkung.
	&"panzerfaust": {"name": "Panzerfaust-Sprengkopf", "visual": "",
		"fuse_time": 0.0, "max_throw_range": 0.0, "kill_radius": 1.5, "wound_radius": 5.0, "power": 1.5},
}

## Bereits erzeugte Typen (Flyweight-Pool).
static var _pool: Dictionary = {}


## Liefert den Granatentyp der Partei [param faction].
static func for_faction(faction: Faction.Id) -> GrenadeData:
	return get_data(&"m24" if faction == Faction.Id.GERMAN else &"f1")


## Liefert die Rauchgranate der Partei [param faction].
static func smoke_for_faction(faction: Faction.Id) -> GrenadeData:
	return get_data(&"nebel39" if faction == Faction.Id.GERMAN else &"rdg1")


## Liefert den Granatentyp [param grenade_id] (immer dasselbe Objekt).
static func get_data(grenade_id: StringName) -> GrenadeData:
	if not _pool.has(grenade_id):
		assert(_DATA.has(grenade_id), "Unbekannte Granate: %s" % grenade_id)
		_pool[grenade_id] = GrenadeData.new(grenade_id, _DATA[grenade_id])
	return _pool[grenade_id]
