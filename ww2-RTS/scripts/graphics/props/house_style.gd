class_name HouseStyle
extends RefCounted
## Bauweise eines Hauses: welche Materialien Wand, Giebel, Dach und Holzteile
## bekommen (Graphics-Modelling).
##
## Entwurfsmuster: [b]Flyweight[/b]. Die Bauweisen werden einmal angelegt
## ([method all]) und von allen Häusern geteilt. [method choose] wählt für eine
## Position immer dieselbe Bauweise. Neue Bauweise: in [method all] eintragen;
## die Materialschlüssel stehen in [PropMaterials].

## Name der Bauweise (für Tests und Fehlersuche).
var name: StringName = &""
## Material der Außenwand.
var wall: StringName = &"wall_plaster_white"
## Material der Außenwand, wenn das Haus ausgebrannt ist.
var wall_burnt: StringName = &"wall_plaster_soot"
## Material des Giebeldreiecks über der Traufe (leer = wie die Wand).
var gable: StringName = &""
## Material der Dachhaut.
var roof: StringName = &"roof_tile_red"
## Dicke der Dachhaut in Metern (Ziegel dünn, Stroh dick).
var roof_thickness: float = 0.08
## Material für Fensterrahmen, Traufbretter und Türrahmen.
var trim: StringName = &"wood_beam"
## Material der Fensterläden (leer = keine Läden).
var shutter: StringName = &""
## Material der Türflügel.
var door: StringName = &"wood_door"
## Ob das Haus einen gemauerten Schornstein hat.
var has_chimney: bool = true

## Alle Bauweisen (einmal angelegt).
static var _all: Array[HouseStyle] = []


## Liefert alle Bauweisen in fester Reihenfolge.
static func all() -> Array[HouseStyle]:
	if _all.is_empty():
		_all = [
			_make(&"putz_weiss", &"wall_plaster_white", &"wall_plaster_soot", &"", &"roof_tile_red", 0.08, &"shutter_green", true),
			_make(&"putz_ocker", &"wall_plaster_ochre", &"wall_plaster_soot", &"wall_planks", &"roof_tile_dark", 0.08, &"shutter_brown", true),
			_make(&"backstein", &"wall_brick", &"wall_brick_soot", &"", &"roof_tile_red", 0.08, &"", true),
			_make(&"blockhaus", &"wall_logs", &"wall_charred", &"wall_planks", &"roof_thatch", 0.24, &"shutter_brown", true),
			_make(&"scheune", &"wall_planks", &"wall_charred", &"", &"roof_planks", 0.06, &"", false),
			_make(&"putz_grau", &"wall_plaster_grey", &"wall_plaster_soot", &"", &"roof_tile_dark", 0.08, &"shutter_green", true),
			_make(&"backstein_stroh", &"wall_brick", &"wall_brick_soot", &"wall_planks", &"roof_thatch", 0.24, &"shutter_brown", true),
		]
	return _all


## Wählt die Bauweise für ein Haus an [param position] (immer dieselbe).
static func choose(position: Vector3) -> HouseStyle:
	var styles := all()
	return styles[PropRandom.generator_at(position, 43).randi_range(0, styles.size() - 1)]


## Legt eine Bauweise an.
static func _make(style_name: StringName, wall_key: StringName, burnt_key: StringName, gable_key: StringName,
		roof_key: StringName, thickness: float, shutter_key: StringName, chimney: bool) -> HouseStyle:
	var style := HouseStyle.new()
	style.name = style_name
	style.wall = wall_key
	style.wall_burnt = burnt_key
	style.gable = gable_key
	style.roof = roof_key
	style.roof_thickness = thickness
	style.shutter = shutter_key
	style.has_chimney = chimney
	return style
