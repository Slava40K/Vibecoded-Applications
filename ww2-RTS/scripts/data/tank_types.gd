class_name TankTypes
extends Object
## Katalog der Panzer, die als Verstärkung angefordert werden können, als
## geteilte [TankType]-Objekte.
##
## Entwurfsmuster: [b]Flyweight-Fabrik[/b] wie [SquadTypes]. Anders als bei
## den Trupps hängt der Panzer an der Partei: Die deutsche Seite fordert
## Panzer III und Panzer IV an, die sowjetische den T-34.
##
## Bedeutung der Werte:
## - kind: Typ in [enum TankBlueprint.Kind] (Modell und Kampfwerte)
## - short: Kurzname für Knöpfe
## - cost: Kosten in Nachschubpunkten. Erste Schätzung für das Balancing:
##   ein Panzer kostet etwa so viel wie zwei bis drei Trupps (Konzept
##   Strategiekarte: "Panzer (später) 400"). Der Panzer IV ist mit der
##   stärksten Kanone am teuersten, der T-34 liegt dazwischen.
## - description: Rolle in einem Satz

## Reihenfolge für Menüs (billig zu teuer).
const ORDER: Array[StringName] = [&"panzer3", &"t34", &"panzer4"]

## Rohdaten je Panzertyp.
const _DATA: Dictionary = {
	&"panzer3": {"kind": TankBlueprint.Kind.PANZER_3, "short": "Panzer III", "cost": 320,
		"description": "Schneller mittlerer Panzer mit 5-cm-Kanone; lädt rasch nach, gut gegen Infanterie, vorn ordentlich gepanzert."},
	&"panzer4": {"kind": TankBlueprint.Kind.PANZER_4, "short": "Panzer IV", "cost": 400,
		"description": "Kampfpanzer mit langer 7,5-cm-Kanone; schlägt jeden Gegner auf große Entfernung, aber dünn gepanzert."},
	&"t34": {"kind": TankBlueprint.Kind.T34, "short": "T-34", "cost": 360,
		"description": "Schneller, stark geschrägter Panzer mit 76-mm-Kanone; robust von vorn, Turm dreht schnell."},
}

## Bereits erzeugte Typen (Flyweight-Pool).
static var _pool: Dictionary = {}


## Liefert [code]true[/code], wenn es den Panzertyp [param id] gibt.
static func has_type(id: StringName) -> bool:
	return _DATA.has(id)


## Liefert den Panzertyp [param id] (immer dasselbe Objekt).
static func get_type(id: StringName) -> TankType:
	assert(has_type(id), "Unbekannter Panzertyp: %s" % id)
	if not _pool.has(id):
		_pool[id] = TankType.new(id, _DATA[id])
	return _pool[id]


## Liefert alle Panzertypen in der Menü-Reihenfolge [constant ORDER].
static func all() -> Array[TankType]:
	var result: Array[TankType] = []
	for id in ORDER:
		result.append(get_type(id))
	return result


## Liefert die Panzertypen, die [param faction] anfordern kann.
static func all_for(faction: Faction.Id) -> Array[TankType]:
	var result: Array[TankType] = []
	for type in all():
		if type.faction == faction:
			result.append(type)
	return result
