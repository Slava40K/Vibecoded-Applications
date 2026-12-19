class_name Surface
extends Object
## Ermittelt die Oberflächenart eines getroffenen Objekts (für Einschlagklänge
## und -effekte).
##
## Reihenfolge: 1. Soldat → [constant FLESH]. 2. Metadaten [code]"surface"[/code]
## am Objekt oder einem Elternknoten (so kann "Graphics-Modelling" z. B.
## Metall oder Wasser markieren, ohne Code zu ändern). 3. Szenengruppen der
## Bausteine. 4. Sonst [constant GROUND].

## Erdboden, Felder, Wiesen.
const GROUND: StringName = &"ground"
## Aufgeschüttete Erde (Gräben, Sandsäcke).
const EARTH: StringName = &"earth"
## Holz (Bäume, Zäune).
const WOOD: StringName = &"wood"
## Stein und Mauerwerk (Gebäude).
const STONE: StringName = &"stone"
## Metall (später Fahrzeuge).
const METAL: StringName = &"metal"
## Wasser.
const WATER: StringName = &"water"
## Körper eines Soldaten.
const FLESH: StringName = &"flesh"

## Szenengruppe -> Oberfläche.
const _GROUP_SURFACES: Dictionary = {
	&"trees": WOOD, &"fences": WOOD, &"buildings": STONE,
	&"trenches": EARTH, &"sandbags": EARTH, &"ground": GROUND,
}


## Liefert die Oberfläche von [param collider].
static func of(collider: Object) -> StringName:
	if collider is Soldier:
		return FLESH
	var node := collider as Node
	while node != null:
		if node.has_meta(&"surface"):
			return StringName(node.get_meta(&"surface"))
		for group: StringName in _GROUP_SURFACES:
			if node.is_in_group(group):
				return _GROUP_SURFACES[group]
		node = node.get_parent()
	return GROUND
