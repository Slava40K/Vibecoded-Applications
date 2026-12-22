class_name AtGunMeshLibrary
extends RefCounted
## Zwischenspeicher der Bauteile aller Panzerabwehrkanonen (Graphics-Modelling).
##
## Entwurfsmuster: [b]Flyweight-Fabrik[/b] wie [TankMeshLibrary]. Jeder Typ
## wird beim ersten Zugriff einmal gebaut ([AtGunMeshBuilder]); danach teilen
## sich alle Geschütze dieses Typs dieselben Meshes.

## Bereits gebaute Bauteile: Typ -> [AtGunParts].
static var _cache: Dictionary = {}


## Liefert die gemeinsamen Bauteile des Typs [param kind].
static func get_parts(kind: AtGunBlueprint.Kind) -> AtGunParts:
	if not _cache.has(kind):
		_cache[kind] = AtGunMeshBuilder.new(AtGunBlueprint.for_kind(kind)).build()
	return _cache[kind]
