class_name TankGuns
extends Object
## Katalog der Panzerkanonen als geteilte [TankGunData]-Objekte.
##
## Entwurfsmuster: [b]Flyweight-Fabrik[/b] wie [Weapons]. [method get_gun]
## erzeugt jede Kanone beim ersten Zugriff und liefert danach immer dasselbe
## Objekt. Welcher Panzer welche Kanone trägt, steht in [TankSpec].
##
## Bedeutung der Werte (alle Kampfwerte sind Spielwerte, nicht Messwerte):
## - name: Anzeigename
## - caliber: Kaliber in Millimetern
## - length: Rohrlänge in Metern (historisch)
## - range: Reichweite in Metern. Weiter wird nicht geschossen. Vorgabe des
##   Nutzers vom 21.12.2026: rund 300 m ([constant RANGE]). Bis dorthin fällt
##   die Trefferchance sanft auf die Hälfte der Grundgenauigkeit.
## - reload_time: Sekunden, bis die nächste Granate geladen ist
## - accuracy: Grundtrefferchance der Panzergranate gegen ein Fahrzeug auf
##   kürzeste Entfernung (0–1)
## - kill_radius / wound_radius: Todes- und Splitterradius der Sprenggranate in
##   Metern. Die Wirkung rechnet [GrenadeBlast] wie bei Handgranaten
##   (Stielhandgranate 3 m / 9 m, F-1 4 m / 12 m).
## - power: Stärke von Effekt und Klang der Explosion (1.0 = Handgranate)
## - penetration: Durchschlag der Panzergranate in Millimetern (siehe [TankArmor])
## - shell_speed: Fluggeschwindigkeit in Metern je Sekunde
## - spread_base / spread_per_meter: Streuung der Sprenggranate am Ziel:
##   Grundwert in Metern plus Anteil der Entfernung
## - min_blast_range: darunter keine Sprenggranate (Splitter am eigenen Panzer
##   und bei der eigenen Infanterie)

## Reichweite aller Panzerkanonen in Metern (Vorgabe des Nutzers).
const RANGE: float = 300.0

## Rohdaten je Kanone.
const _DATA: Dictionary = {
	# 76,2-mm-Kanone F-34 des T-34/76
	&"f34": {"name": "76-mm-Kanone F-34", "caliber": 76.2, "length": 3.2,
		"range": RANGE, "reload_time": 6.5, "accuracy": 0.9,
		"kill_radius": 4.5, "wound_radius": 14.0, "power": 2.2,
		"penetration": 70.0, "shell_speed": 660.0,
		"spread_base": 0.6, "spread_per_meter": 0.011, "min_blast_range": 18.0},
	# 5-cm-KwK 39 L/60 des Panzer III Ausf. L
	&"kwk39": {"name": "5-cm-KwK 39 L/60", "caliber": 50.0, "length": 3.0,
		"range": RANGE, "reload_time": 4.5, "accuracy": 0.92,
		"kill_radius": 3.0, "wound_radius": 10.0, "power": 1.5,
		"penetration": 62.0, "shell_speed": 820.0,
		"spread_base": 0.5, "spread_per_meter": 0.009, "min_blast_range": 14.0},
	# 7,5-cm-KwK 40 L/43 des Panzer IV Ausf. G
	&"kwk40": {"name": "7,5-cm-KwK 40 L/43", "caliber": 75.0, "length": 3.2,
		"range": RANGE, "reload_time": 6.0, "accuracy": 0.92,
		"kill_radius": 4.5, "wound_radius": 14.0, "power": 2.2,
		"penetration": 95.0, "shell_speed": 740.0,
		"spread_base": 0.5, "spread_per_meter": 0.009, "min_blast_range": 18.0},
}

## Zwischenspeicher der bereits erzeugten Flyweights (Kennung -> TankGunData).
static var _cache: Dictionary = {}


## Liefert [code]true[/code], wenn es eine Kanone mit der Kennung [param id] gibt.
static func has_gun(id: StringName) -> bool:
	return _DATA.has(id)


## Liefert die Kennungen aller Kanonen.
static func get_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	ids.assign(_DATA.keys())
	return ids


## Liefert das geteilte [TankGunData] zur Kennung [param id].
static func get_gun(id: StringName) -> TankGunData:
	assert(has_gun(id), "Unbekannte Panzerkanone: %s" % id)
	if not _cache.has(id):
		_cache[id] = TankGunData.new(id, _DATA[id])
	return _cache[id]
