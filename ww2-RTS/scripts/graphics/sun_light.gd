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
## Kamerasteuerung noch die Spiellogik.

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

## Gelände der Karte für die Bodenhöhe unter der Kamera, falls vorhanden.
var _terrain: Terrain


## Stellt die Schattenweite auf den Startblick ein.
func _ready() -> void:
	_follow_camera()


## Führt die Schattenweite dem Blick der Kamera nach.
func _process(_delta: float) -> void:
	_follow_camera()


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
