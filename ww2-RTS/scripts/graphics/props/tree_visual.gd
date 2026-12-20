@tool
class_name TreeVisual
extends PropVisual
## Sichtbarer Teil von [code]tree.tscn[/code]: wählt Baumart und Wuchsform aus
## der [TreeMeshLibrary] nach der Position. In der Nähe von Kratern stehen
## zerschossene und verbrannte Bäume.
##
## Die Kollision des Bausteins (Zylinder bis 4 m Höhe) und das Skript
## [Destructible] bleiben unverändert; fällt der Baum, dreht sich dieser Knoten
## als Kind mit.

## Umkreis in Metern, in dem ein Krater einen Baum beschädigt.
const CRATER_REACH: float = 5.0
## Wie stark die Kraternähe die Wahrscheinlichkeit eines zerstörten Baums hebt.
const CRATER_DAMAGE: float = 0.85

## Gewählte Baumart ([enum TreeMeshLibrary.Species]); nur zum Auslesen.
var species: int = TreeMeshLibrary.Species.SPRUCE
## Gewählte Wuchsform (0 … [constant TreeMeshLibrary.VARIANTS] − 1); nur zum Auslesen.
var variant: int = 0


## Wählt Art und Form nach Position und Kraternähe.
func _choose_mesh(world_position: Vector3) -> Mesh:
	var damage := 0.0
	var terrain := Terrain.find_for(self)
	if terrain:
		damage = terrain.crater_amount_near(world_position.x, world_position.z, CRATER_REACH) * CRATER_DAMAGE
	var choice := TreeMeshLibrary.choose(world_position, damage)
	species = choice.x
	variant = choice.y
	return TreeMeshLibrary.get_mesh(species, variant)
