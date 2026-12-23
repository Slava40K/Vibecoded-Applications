class_name SunLight
extends DirectionalLight3D
## Sonne der Karte (Graphics-Modelling). Koppelt die Reichweite der
## Sonnenschatten an den Blick der Kamera.
##
## Mit fester großer Reichweite verteilt Godot die Schattenkarte auf viel
## Fläche. Nah herangezoomt sind die Pixel der Schattenkarte dann größer als
## ein Soldat, und kleine Dinge (Soldaten, Zäune, Sandsäcke) werfen keinen
## sichtbaren Schatten. Deshalb reicht der Schatten hier nur so weit, wie der
## Blick der Kamera es braucht: nah herangezoomt kurz und scharf, weit
## herausgezoomt lang. Das spart außerdem Zeichenaufrufe, weil weniger Dinge
## in die Schattenkarte gezeichnet werden.
##
## Die Szene [code]res://scenes/environment/sun.tscn[/code] trägt Richtung,
## Farbe und Stärke des Lichts; alle Karten und Vorschauszenen instanzieren
## sie. Die Klasse liest nur die aktive Kamera des Bilds und kennt weder die
## Kamerasteuerung noch die Spiellogik.[br][br]
## Die Tageszeit einer Karte ([DaytimeDirector]) stellt die Sonne über
## [method set_sky_position] an eine andere Stelle des Himmels. Ohne Tageszeit
## bleibt der Stand aus der Szene (später Nachmittag).

## Gruppe, in der sich die Sonne anmeldet (siehe [method find_for]).
const GROUP: StringName = &"sun_light"

## Meter Schattenweite je Meter Abstand zwischen Kamera und Blickpunkt.
@export var reach_per_distance: float = 2.2
## Meter Schattenweite, die immer dazukommen (Rand um den Blickpunkt).
@export var reach_base: float = 25.0
## Kleinste Schattenweite in Metern (ganz herangezoomt).
@export var min_reach: float = 60.0
## Größte Schattenweite in Metern (ganz herausgezoomt oder Blick zum Horizont).
@export var max_reach: float = 300.0
## Die Schattenweite ändert sich erst, wenn der neue Wert um diesen Anteil vom
## gesetzten abweicht. So springen die Schattenkanten beim Zoomen nicht in
## jedem Bild.
@export_range(0.0, 0.5) var reach_tolerance: float = 0.08

## Kleinster Anteil der Blickrichtung nach unten, mit dem gerechnet wird.
## Darunter (Blick fast waagrecht) gilt die größte Schattenweite.
const MIN_DOWNWARD: float = 0.05
## Größte Höhe der Sonne in Grad, die [method set_sky_position] annimmt. Genau
## im Zenit hätte das Licht keine Himmelsrichtung mehr.
const MAX_ELEVATION: float = 89.0

## Gelände der Karte für die Bodenhöhe unter der Kamera, falls vorhanden.
var _terrain: Terrain


## Liefert die Sonne der Szene, in der [param node] steckt (oder
## [code]null[/code]).
static func find_for(node: Node) -> SunLight:
	if node == null or not node.is_inside_tree():
		return null
	return node.get_tree().get_first_node_in_group(GROUP) as SunLight


## Liefert die Richtung vom Boden zur Sonne (Länge 1) für einen Sonnenstand.
## [param elevation_degrees] ist die Höhe über dem Horizont,
## [param azimuth_degrees] die Himmelsrichtung, in der die Sonne steht, wie auf
## dem Kompass: 0 = Norden (−Z), 90 = Osten (+X), 180 = Süden (+Z),
## 270 = Westen (−X).
static func direction_to_sun(elevation_degrees: float, azimuth_degrees: float) -> Vector3:
	var elevation := deg_to_rad(elevation_degrees)
	var azimuth := deg_to_rad(azimuth_degrees)
	return Vector3(sin(azimuth) * cos(elevation), sin(elevation), -cos(azimuth) * cos(elevation))


## Meldet sich an und stellt die Schattenweite auf den Startblick ein.
func _ready() -> void:
	add_to_group(GROUP)
	_follow_camera()


## Führt die Schattenweite dem Blick der Kamera nach.
func _process(_delta: float) -> void:
	_follow_camera()


## Stellt die Sonne an den Himmel: [param elevation_degrees] über dem Horizont,
## in der Himmelsrichtung [param azimuth_degrees] (siehe
## [method direction_to_sun]). Der Ort des Knotens bleibt, nur die Richtung
## des Lichts ändert sich; der Himmel-Shader liest sie von selbst.
func set_sky_position(elevation_degrees: float, azimuth_degrees: float) -> void:
	var to_sun := direction_to_sun(clampf(elevation_degrees, -MAX_ELEVATION, MAX_ELEVATION), azimuth_degrees)
	basis = Basis.looking_at(-to_sun, Vector3.UP)


## Liefert die Höhe der Sonne über dem Horizont in Grad.
func get_elevation_degrees() -> float:
	return rad_to_deg(asin(clampf(basis.z.normalized().y, -1.0, 1.0)))


## Liefert die Himmelsrichtung, in der die Sonne steht, in Grad von 0 bis 360
## (siehe [method direction_to_sun]).
func get_azimuth_degrees() -> float:
	var to_sun := basis.z
	return fposmod(rad_to_deg(atan2(to_sun.x, -to_sun.z)), 360.0)


## Liefert die Schattenweite in Metern für einen Abstand [param view_distance]
## zwischen Kamera und Blickpunkt am Boden.
func reach_for(view_distance: float) -> float:
	return clampf(view_distance * reach_per_distance + reach_base, min_reach, max_reach)


## Liefert den Abstand in Metern von [param camera] bis zu dem Punkt, an dem
## ihre Blickachse den Boden auf der Höhe [param ground_height] trifft. Schaut
## die Kamera waagrecht oder nach oben, ist das Ergebnis unendlich.
static func view_distance_of(camera: Camera3D, ground_height: float) -> float:
	var downward := camera.global_basis.z.y
	var height := camera.global_position.y - ground_height
	if downward < MIN_DOWNWARD or height <= 0.0:
		return INF
	return height / downward


## Setzt die Schattenweite passend zur aktiven Kamera, wenn sie sich deutlich
## genug geändert hat. Ohne Kamera (Tests ohne Fenster) bleibt sie, wie sie ist.
func _follow_camera() -> void:
	if not is_inside_tree():
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var wanted := reach_for(view_distance_of(camera, _ground_height_below(camera)))
	var current := directional_shadow_max_distance
	if absf(wanted - current) > current * reach_tolerance:
		directional_shadow_max_distance = wanted


## Liefert die Bodenhöhe unter [param camera] aus dem Gelände der Karte oder 0,
## wenn es keines gibt (Vorschauszenen).
func _ground_height_below(camera: Camera3D) -> float:
	if not is_instance_valid(_terrain):
		_terrain = Terrain.find_for(self)
		if _terrain == null:
			return 0.0
	var eye := camera.global_position
	return _terrain.height_at(eye.x, eye.z)
