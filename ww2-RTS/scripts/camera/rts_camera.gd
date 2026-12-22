class_name RTSCamera
extends Node3D
## RTS-Kamera: Der Knoten selbst steht auf dem Boden (Blickpunkt),
## "Pivot" kippt die Kamera nach unten, "Camera3D" sitzt im Abstand
## [member _distance] dahinter.
##
## Einzelverantwortung (SRP): Die Kamera kümmert sich nur um Verschieben,
## Drehen und Zoomen. Das Verschieben am Bildschirmrand ist in
## [EdgeScroller] ausgelagert.
##
## Steuerung:
##   WASD / Pfeiltasten  verschieben    Shift      schneller
##   Q / E               drehen         Mausrad    zoomen
##   Mittlere Maustaste gedrückt + Maus bewegen: drehen und neigen
##   Maus an den Bildschirmrand: verschieben

@export_group("Bewegung")
## Verschiebegeschwindigkeit in m/s bei mittlerem Zoom.
@export var pan_speed: float = 35.0
## Faktor für schnelles Verschieben (Shift).
@export var fast_multiplier: float = 2.5
## Verschieben, wenn die Maus den Bildschirmrand berührt.
@export var edge_scroll_enabled: bool = true
## Breite des Randbereichs in Pixeln.
@export var edge_margin_px: int = 6
## Halbe Kartengröße in Metern; die Kamera bleibt innerhalb dieses Bereichs.
@export var map_half_extent: Vector2 = Vector2(500.0, 500.0)

@export_group("Drehung")
## Drehgeschwindigkeit mit Q/E in Grad pro Sekunde.
@export var rotate_speed_deg: float = 90.0
## Grad Drehung pro Pixel Mausbewegung (mittlere Maustaste).
@export var mouse_sensitivity: float = 0.3
## Flachster Neigungswinkel in Grad (0 = parallel zum Boden).
@export var min_pitch_deg: float = 0.0
## Steilster Neigungswinkel in Grad.
@export var max_pitch_deg: float = 80.0

@export_group("Zoom")
## Kleinster Kameraabstand in Metern.
@export var min_distance: float = 8.0
## Größter Kameraabstand in Metern.
@export var max_distance: float = 220.0
## Anteil, um den ein Mausrad-Schritt den Abstand ändert.
@export var zoom_step: float = 0.12
## Glättung des Zooms (größer = schneller).
@export var zoom_smoothing: float = 10.0

## Abstand in Metern, bei dem [member pan_speed] genau gilt.
const REFERENCE_DISTANCE: float = 60.0
## Mindestabstand der Kamera über dem Gelände in Metern. Flach geneigt (bis
## [member min_pitch_deg] = 0) oder nah am Hang wird sie so weit angehoben,
## dass sie nie im Boden steckt.
const MIN_GROUND_CLEARANCE: float = 1.5
## So weit vor der Linse (m, waagerecht) wird das Gelände mitgeprüft, damit
## am Hang nicht der Boden direkt vor der Kamera das Bild füllt.
const GROUND_LOOKAHEAD: float = 2.0

## Kippgelenk der Kamera.
@onready var _pivot: Node3D = $Pivot
## Die eigentliche Kamera.
@onready var _camera: Camera3D = $Pivot/Camera3D

## Drehung um die Hochachse in Grad.
var _yaw_deg: float = 0.0
## Neigung in Grad.
var _pitch_deg: float = 55.0
## Aktueller (geglätteter) Kameraabstand.
var _distance: float = 60.0
## Angestrebter Kameraabstand.
var _target_distance: float = 60.0
## [code]true[/code], solange mit der mittleren Maustaste gedreht wird.
var _mouse_rotating: bool = false
## Verschieben am Bildschirmrand.
var _edge_scroller: EdgeScroller
## Gelände der Karte (für die Bodenfreiheit) oder [code]null[/code].
var _terrain: Terrain


## Übernimmt die Anfangsdrehung aus der Szene und richtet die Kamera aus.
func _ready() -> void:
	_edge_scroller = EdgeScroller.new(get_viewport(), edge_margin_px)
	_yaw_deg = rotation_degrees.y
	_apply_transform()


## Mausrad zoomt, mittlere Maustaste dreht und neigt.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					_target_distance = clampf(_target_distance * (1.0 - zoom_step), min_distance, max_distance)
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					_target_distance = clampf(_target_distance * (1.0 + zoom_step), min_distance, max_distance)
			MOUSE_BUTTON_MIDDLE:
				_mouse_rotating = mb.pressed
	elif event is InputEventMouseMotion and _mouse_rotating:
		var mm := event as InputEventMouseMotion
		_yaw_deg -= mm.relative.x * mouse_sensitivity
		_pitch_deg = clampf(_pitch_deg + mm.relative.y * mouse_sensitivity, min_pitch_deg, max_pitch_deg)


## Verschiebt, dreht und zoomt in jedem Bild.
func _process(delta: float) -> void:
	# Verschieben (Tastatur + Bildschirmrand)
	var input := Input.get_vector("cam_left", "cam_right", "cam_forward", "cam_back")
	if edge_scroll_enabled and not _mouse_rotating:
		input = (input + _edge_scroller.get_input()).limit_length(1.0)

	var speed := pan_speed * clampf(_distance / REFERENCE_DISTANCE, 0.3, 3.0)
	if Input.is_action_pressed("cam_fast"):
		speed *= fast_multiplier
	var move := Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, deg_to_rad(_yaw_deg))
	position += move * speed * delta
	position.x = clampf(position.x, -map_half_extent.x, map_half_extent.x)
	position.z = clampf(position.z, -map_half_extent.y, map_half_extent.y)

	# Drehen mit Q/E
	_yaw_deg -= Input.get_axis("cam_rotate_left", "cam_rotate_right") * rotate_speed_deg * delta

	# Weiches Zoomen
	_distance = lerpf(_distance, _target_distance, 1.0 - exp(-zoom_smoothing * delta))

	_apply_transform()


## Setzt Drehung, Neigung und Abstand auf die Knoten.
func _apply_transform() -> void:
	rotation_degrees = Vector3(0.0, _yaw_deg, 0.0)
	_pivot.rotation_degrees = Vector3(-_pitch_deg, 0.0, 0.0)
	_camera.position = Vector3(0.0, 0.0, _distance)
	_keep_above_ground()


## Hebt die Kamera an, wenn sie (flach geneigt oder am Hang) weniger als
## [constant MIN_GROUND_CLEARANCE] über dem Gelände unter oder kurz vor ihr
## stünde. Die Blickrichtung bleibt gleich.
func _keep_above_ground() -> void:
	if not is_inside_tree():
		return
	if not is_instance_valid(_terrain):
		_terrain = Terrain.find_for(self)
		if _terrain == null:
			return
	var eye := _camera.global_position
	var ahead := -_camera.global_basis.z
	ahead.y = 0.0
	var ground := _terrain.height_at(eye.x, eye.z)
	if ahead.length_squared() > 0.0001:
		var front := eye + ahead.normalized() * GROUND_LOOKAHEAD
		ground = maxf(ground, _terrain.height_at(front.x, front.z))
	var lift := ground + MIN_GROUND_CLEARANCE - eye.y
	if lift > 0.0:
		_camera.global_position = eye + Vector3.UP * lift
