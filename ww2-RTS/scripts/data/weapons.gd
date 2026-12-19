class_name Weapons
extends Object
## Waffenkatalog: verwaltet alle Waffentypen als geteilte [WeaponData]-Objekte.
##
## Entwurfsmuster: [b]Flyweight-Fabrik[/b]. [method get_weapon] erzeugt jedes
## [WeaponData] beim ersten Zugriff und liefert danach immer dasselbe Objekt.
##
## Welche Partei und Rolle welche Waffe trägt, steht nicht hier, sondern in
## den Fabriken der Parteien ([GermanFactory], [SovietFactory]).
##
## Vertrag mit "Graphics-Modelling": Die Kennungen (kar98k, mp40, mg34,
## mosin, ppsh41, dp28) und [method get_data] bleiben stabil.
##
## Bedeutung der Werte (alle Kampfwerte sind Spielwerte, nicht Messwerte):
## - length: Länge in Metern (historisch), für das Modell
## - effective_range: wirksame Reichweite in Metern. Bis hierhin fällt die
##   Trefferchance nur sanft auf die Hälfte der Grundgenauigkeit.
## - max_range: größte Reichweite in Metern. Zwischen wirksamer und größter
##   Reichweite fällt die Chance steil ab, an der Grenze bleiben 4 % der
##   Grundgenauigkeit. Darüber hinaus wird nicht geschossen.
##   (Kurve: [method RealisticHitChance.distance_factor])
## - fire_interval: Sekunden zwischen zwei Schüssen
## - magazine: Patronen je Magazin/Ladestreifen/Gurt
## - reload_time: Sekunden zum Nachladen
## - accuracy: Grundtrefferchance je Schuss auf kürzeste Distanz (0–1). Seit dem
##   Balancing vom 19.12.2026 ("insgesamt weniger tödlich") 60 % der früheren Werte.
## - burst_min/burst_max: Schüsse je Feuerstoß (1 = Einzelfeuer)
## - burst_pause: Sekunden Pause nach einem Feuerstoß
## - suppression: Niederhaltewirkung eines knappen Fehlschusses (0–1)
## - tracer_every: jede wievielte Kugel als Leuchtspur gezeigt wird
##
## Prinzip für alle Waffentypen: Die größte Reichweite ist der historische
## Visierbereich, die wirksame Reichweite die Entfernung, auf der ein Soldat
## im Gefecht noch gezielt trifft (Gewehr ca. 225 m, MP ca. 50 m, MG mit
## Zweibein ca. 300 m).

## Rohdaten je Waffe.
const _DATA: Dictionary = {
	&"kar98k": {"name": "Karabiner 98k", "kind": &"rifle", "length": 1.11,
		"effective_range": 225.0, "max_range": 500.0, "fire_interval": 1.6, "magazine": 5, "reload_time": 4.0,
		"accuracy": 0.18, "burst_min": 1, "burst_max": 1, "burst_pause": 0.0,
		"suppression": 0.1, "tracer_every": 1},
	&"mp40": {"name": "MP 40", "kind": &"smg", "length": 0.83,
		"effective_range": 50.0, "max_range": 120.0, "fire_interval": 0.12, "magazine": 32, "reload_time": 3.0,
		"accuracy": 0.17, "burst_min": 3, "burst_max": 6, "burst_pause": 0.6,
		"suppression": 0.05, "tracer_every": 3},
	&"mg34": {"name": "MG 34", "kind": &"mg", "length": 1.22,
		"effective_range": 300.0, "max_range": 800.0, "fire_interval": 0.067, "magazine": 50, "reload_time": 6.0,
		"accuracy": 0.06, "burst_min": 6, "burst_max": 12, "burst_pause": 0.9,
		"suppression": 0.06, "tracer_every": 3},
	&"mosin": {"name": "Mosin-Nagant M1891/30", "kind": &"rifle", "length": 1.23,
		"effective_range": 225.0, "max_range": 500.0, "fire_interval": 1.8, "magazine": 5, "reload_time": 4.5,
		"accuracy": 0.18, "burst_min": 1, "burst_max": 1, "burst_pause": 0.0,
		"suppression": 0.1, "tracer_every": 1},
	&"ppsh41": {"name": "PPSch-41", "kind": &"smg", "length": 0.84,
		"effective_range": 50.0, "max_range": 120.0, "fire_interval": 0.06, "magazine": 71, "reload_time": 3.5,
		"accuracy": 0.15, "burst_min": 4, "burst_max": 8, "burst_pause": 0.6,
		"suppression": 0.05, "tracer_every": 3},
	&"dp28": {"name": "DP-28", "kind": &"mg", "length": 1.27,
		"effective_range": 275.0, "max_range": 800.0, "fire_interval": 0.11, "magazine": 47, "reload_time": 5.0,
		"accuracy": 0.06, "burst_min": 5, "burst_max": 10, "burst_pause": 0.9,
		"suppression": 0.06, "tracer_every": 3},
}

## Zwischenspeicher der bereits erzeugten Flyweights (Kennung -> WeaponData).
static var _cache: Dictionary = {}


## Liefert [code]true[/code], wenn es eine Waffe mit der Kennung [param id] gibt.
static func has_weapon(id: StringName) -> bool:
	return _DATA.has(id)


## Liefert das geteilte [WeaponData] zur Kennung [param id].
static func get_weapon(id: StringName) -> WeaponData:
	assert(has_weapon(id), "Unbekannte Waffe: %s" % id)
	if not _cache.has(id):
		_cache[id] = WeaponData.new(id, _DATA[id])
	return _cache[id]


## Liefert die Rohdaten zur Kennung [param id] als [Dictionary].
## Bleibt für das Soldatenmodell erhalten (Vertrag); neuer Code nutzt [method get_weapon].
static func get_data(id: StringName) -> Dictionary:
	return (_DATA[id] as Dictionary).duplicate()
