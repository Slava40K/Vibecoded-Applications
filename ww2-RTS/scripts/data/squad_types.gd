class_name SquadTypes
extends Object
## Katalog der Trupptypen als geteilte [SquadType]-Objekte.
##
## Entwurfsmuster: [b]Flyweight-Fabrik[/b] wie [Weapons]. Welche Waffen die
## Soldaten eines Typs tragen, steht nicht hier, sondern in den Fabriken der
## Parteien ([GermanFactory], [SovietFactory]); hier stehen nur die Werte,
## die für beide Parteien gleich sind.
##
## Grundlage ist die Truppbeschreibung des Nutzers (ww2_rts_infanterietrupps.md):
## Der Schützentrupp mit 10 Mann ist Referenz und größte Einheit, Spezialisten
## sind kleiner, aber in einem Bereich stärker.
##
## Vertrag mit Grafik und Audio: die Kennungen rifle, assault, mg, at,
## sniper, pioneer, elite, recon, medic bleiben stabil (Icons
## res://assets/ui/icons/squad_<id>_friendly.png bzw. _hostile.png).
##
## Bedeutung der Werte:
## - name / short: Anzeigename und Kurzname für Knöpfe
## - cost: Kosten in Nachschubpunkten (aus der Truppbeschreibung)
## - grenades: Handgranaten je Soldat (Schützen 1, Sturm 3 laut Beschreibung)
## - smoke: Rauchgranaten je Soldat (Sanitäter 2, sonst keine)
## - grenade_interval: kürzester Abstand (s) zwischen Würfen des Trupps
## - spotting: Faktor auf die eigene Entdeckungsreichweite
## - concealment: Faktor auf die Entfernung, auf die man selbst entdeckt wird
## - accuracy: Faktor auf die Trefferchance
## - suppression: Faktor auf erlittene Niederhaltung
## - can_build: Feldstellungen bauen, Hindernisse räumen

## Reihenfolge für Menüs (billig zu teuer, Elite zuletzt).
const ORDER: Array[StringName] = [&"rifle", &"medic", &"assault", &"recon", &"mg", &"sniper", &"pioneer", &"at", &"elite"]

## Rohdaten je Trupptyp.
const _DATA: Dictionary = {
	&"rifle": {"name": "Schützentrupp", "short": "Schützen", "cost": 100, "grenades": 1,
		"description": "Standardinfanterie, vielseitig und robust (größter Trupp)."},
	&"medic": {"name": "Sanitätstrupp", "short": "Sanitäter", "cost": 110, "grenades": 0, "smoke": 2,
		"description": "Drei Sanitäter versorgen schwer Verwundete im Umkreis von 40 m von selbst; Rauchgranaten (F) nehmen dem Gegner die Sicht. Im Feuerkampf schwach."},
	&"assault": {"name": "Sturmtrupp", "short": "Sturm", "cost": 120, "grenades": 3, "grenade_interval": 3.0,
		"description": "Nah- und Häuserkampf mit Maschinenpistolen und vielen Granaten, schwach auf offenem Gelände."},
	&"mg": {"name": "MG-Trupp", "short": "MG", "cost": 140, "grenades": 1,
		"description": "Feuerunterstützung und Niederhalten; das MG schießt nur in Stellung, verwundbar bei Überraschung."},
	&"at": {"name": "Panzerabwehrtrupp", "short": "Panzerabw.", "cost": 170, "grenades": 1,
		"description": "Bekämpft Fahrzeuge und Stellungen; gegen Infanterie nur bedingt wirksam."},
	&"sniper": {"name": "Scharfschützentrupp", "short": "Scharfsch.", "cost": 150, "grenades": 1,
		"spotting": 1.5, "concealment": 0.6, "accuracy": 1.1,
		"description": "Schütze mit Zielfernrohr und Beobachter; gut getarnt, sieht weit, sehr verwundbar."},
	&"pioneer": {"name": "Pioniertrupp", "short": "Pioniere", "cost": 160, "grenades": 2, "can_build": true,
		"description": "Baut Feldstellungen (B), hebt Schützengräben aus (J) und räumt Hindernisse (N); mehr Sprengmittel."},
	&"elite": {"name": "Eliteinfanterie", "short": "Elite", "cost": 220, "grenades": 2, "grenade_interval": 4.5,
		"accuracy": 1.2, "suppression": 0.7,
		"description": "Elite-Infanterie mit starker Bewaffnung; trifft besser und lässt sich schwerer niederhalten."},
	&"recon": {"name": "Aufklärungstrupp", "short": "Aufklärung", "cost": 130, "grenades": 1,
		"spotting": 1.6, "concealment": 0.75,
		"description": "Späher mit Fernglas: entdeckt Gegner auf größere Entfernung und bleibt selbst länger unentdeckt."},
}

## Bereits erzeugte Typen (Flyweight-Pool).
static var _pool: Dictionary = {}


## Liefert [code]true[/code], wenn es den Trupptyp [param id] gibt.
static func has_type(id: StringName) -> bool:
	return _DATA.has(id)


## Liefert den Trupptyp [param id] (immer dasselbe Objekt).
static func get_type(id: StringName) -> SquadType:
	assert(has_type(id), "Unbekannter Trupptyp: %s" % id)
	if not _pool.has(id):
		_pool[id] = SquadType.new(id, _DATA[id])
	return _pool[id]


## Liefert alle Trupptypen in der Menü-Reihenfolge [constant ORDER].
static func all() -> Array[SquadType]:
	var result: Array[SquadType] = []
	for id in ORDER:
		result.append(get_type(id))
	return result


## Liefert die Kosten des billigsten Trupptyps.
static func cheapest_cost() -> int:
	var result := 1 << 30
	for type in all():
		result = mini(result, type.cost)
	return result
