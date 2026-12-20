@tool
class_name HouseVisual
extends PropVisual
## Sichtbarer Teil von [code]house.tscn[/code]: baut das Haus mit dem
## [HouseMeshBuilder] in einer Bauweise ([HouseStyle]) und Schadensstufe, die
## allein von der Position abhängen.
##
## Wo eine Rauchsäule steht (Gruppe [code]smoke_columns[/code]), ist das Haus
## ausgebrannt; nahe an Granattrichtern hat es einen Treffer abbekommen. Die
## übrigen Häuser sind heil oder verwittert, einzelne beschädigt.
##
## Kollision ([code]Walls[/code]), Gruppe [code]buildings[/code] und die
## Deckungspunkte des Bausteins bleiben unverändert.

## Umkreis in Metern, in dem eine Rauchsäule das Haus zur Brandruine macht.
const SMOKE_REACH: float = 12.0
## Umkreis in Metern, in dem ein Krater das Haus beschädigt.
const CRATER_REACH: float = 9.0
## Kraterfläche im Umkreis, ab der das Haus als getroffen gilt (0..1).
const CRATER_THRESHOLD: float = 0.3
## Anteile ohne äußeren Anlass: heil, verwittert (Rest: Granattreffer).
const INTACT_SHARE: float = 0.45
const WORN_SHARE: float = 0.35

## Gewählte Bauweise; nur zum Auslesen.
var style: HouseStyle
## Gewählte Schadensstufe ([enum HouseMeshBuilder.Damage]); nur zum Auslesen.
var damage: int = HouseMeshBuilder.Damage.INTACT


## Baut das Haus für die Position.
func _choose_mesh(world_position: Vector3) -> Mesh:
	style = HouseStyle.choose(world_position)
	damage = damage_at(world_position)
	return HouseMeshBuilder.new(style, damage, PropRandom.seed_at(world_position, 47)).build_mesh()


## Liefert die Schadensstufe für ein Haus an [param world_position].
func damage_at(world_position: Vector3) -> int:
	if is_inside_tree():
		for node in get_tree().get_nodes_in_group(&"smoke_columns"):
			var smoke := node as Node3D
			if smoke and smoke.is_inside_tree() \
					and Vector2(smoke.global_position.x - world_position.x, smoke.global_position.z - world_position.z).length() < SMOKE_REACH:
				return HouseMeshBuilder.Damage.BURNT
		var terrain := Terrain.find_for(self)
		if terrain and terrain.crater_amount_near(world_position.x, world_position.z, CRATER_REACH) > CRATER_THRESHOLD:
			return HouseMeshBuilder.Damage.SHELLED
	var roll := PropRandom.generator_at(world_position, 53).randf()
	if roll < INTACT_SHARE:
		return HouseMeshBuilder.Damage.INTACT
	if roll < INTACT_SHARE + WORN_SHARE:
		return HouseMeshBuilder.Damage.WORN
	return HouseMeshBuilder.Damage.SHELLED
