@tool
class_name SandbagVisual
extends PropVisual
## Sichtbarer Teil von [code]sandbags.tscn[/code]: wählt die Form der
## Sandsack-Stellung aus der [SandbagMeshLibrary] nach der Position.
##
## Kollision (Quader 3 × 0,9 × 0,6 m), Gruppe [code]sandbags[/code] und die
## Deckungspunkte des Bausteins bleiben unverändert.

## Gewählte Form (0 … [constant SandbagMeshLibrary.VARIANTS] − 1); nur zum Auslesen.
var variant: int = 0


## Wählt die Form nach der Position.
func _choose_mesh(world_position: Vector3) -> Mesh:
	variant = SandbagMeshLibrary.choose(world_position)
	return SandbagMeshLibrary.get_mesh(variant)
