class_name TankMeshLibrary
extends RefCounted
## Panzermodelle für [TankVisual] (Graphics-Modelling).
##
## Entwurfsmuster: [b]Flyweight[/b] und [b]Factory Method[/b], wie bei
## [TreeMeshLibrary]. Die Bauteile eines Panzers ([TankParts]) werden je Typ,
## Ausführung und Zustand einmal gebaut und von allen Panzern geteilt.
## [method create_builder] wählt den passenden Baumeister für den Typ.

## Fertige Bauteile: Schlüssel "Typ_Ausführung_Zustand" -> [TankParts].
static var _cache: Dictionary = {}


## Liefert die gemeinsamen Bauteile für [param kind] in der Ausführung
## [param variant] (läuft im Kreis), fahrbereit oder als ausgebranntes Wrack.
static func get_parts(kind: TankBlueprint.Kind, variant: int = 0, wrecked: bool = false) -> TankParts:
	var form := posmod(variant, TankMeshBuilder.VARIANTS)
	var key := "%d_%d_%d" % [kind, form, 1 if wrecked else 0]
	if not _cache.has(key):
		_cache[key] = create_builder(kind, form, wrecked).build()
	return _cache[key]


## Liefert einen neuen Baumeister für [param kind] (ohne Zwischenspeicher; für
## Tests und Werkzeuge).
static func create_builder(kind: TankBlueprint.Kind, variant: int = 0, wrecked: bool = false) -> TankMeshBuilder:
	var blueprint := TankBlueprint.for_kind(kind)
	if kind == TankBlueprint.Kind.T34:
		return T34MeshBuilder.new(blueprint, variant, wrecked)
	return PanzerMeshBuilder.new(blueprint, variant, wrecked)


## Wählt die Ausführung für einen Panzer an [param position]: gleiche Stelle,
## gleiche Ausführung, auf jedem Rechner.
static func choose_variant(position: Vector3) -> int:
	return PropRandom.generator_at(position, 61).randi_range(0, TankMeshBuilder.VARIANTS - 1)
