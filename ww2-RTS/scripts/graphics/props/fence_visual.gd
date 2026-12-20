@tool
class_name FenceVisual
extends PropVisual
## Sichtbarer Teil von [code]fence.tscn[/code]: wählt Bauart und Form des
## Zaunstücks aus der [FenceMeshLibrary] nach der Position.
##
## Kollision (Quader 3 × 1,2 × 0,15 m), Gruppe [code]fences[/code] und das
## Skript [Destructible] des Bausteins bleiben unverändert; fällt der Zaun,
## dreht sich dieser Knoten als Kind mit.

## Gewählte Bauart ([enum FenceMeshLibrary.Kind]); nur zum Auslesen.
var kind: int = FenceMeshLibrary.Kind.PADDOCK
## Gewählte Form (0 … [constant FenceMeshLibrary.VARIANTS] − 1); nur zum Auslesen.
var variant: int = 0


## Wählt Bauart und Form nach der Position.
func _choose_mesh(world_position: Vector3) -> Mesh:
	var choice := FenceMeshLibrary.choose(world_position)
	kind = choice.x
	variant = choice.y
	return FenceMeshLibrary.get_mesh(kind, variant)
