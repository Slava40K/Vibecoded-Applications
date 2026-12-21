class_name TankPreview
extends Node3D
## Vorschauszene für die Panzermodelle (Graphics-Modelling): stellt T-34,
## Panzer III und Panzer IV samt zwei Wracks in ein kleines Stück Gelände mit
## Schlammweg, Kratern, Bäumen, Zaun, Sandsäcken und einer Hausruine.
##
## Die Panzer schauen nach Süden (+Z) zur Kamera, damit die Sonne der Karte
## ihre Front beleuchtet; so sieht der Spieler im Spiel die Gegner.
##
## Start: Szene [code]scenes/vehicles/tank_preview.tscn[/code] öffnen und F6.
## Die Kamera kreist von selbst; die Türme schwenken, die Rohre heben und
## senken sich, der T-34 fährt langsam vor und zurück (laufende Ketten), und
## alle paar Sekunden feuert ein Panzer (Rohrrücklauf und Mündungsfeuer im
## Pixel-Look). Das Wrack des Panzer IV brennt von Anfang an.
##
## Tasten: 1/2/3 = Panzer aus der Nähe, 4 = Übersicht, 5 = brennendes Wrack,
## Leertaste = alle feuern, M = alle MGs feuern, B = Wracks anzünden oder
## löschen, Pfeiltasten = Kamera drehen und zoomen, P = Bewegung anhalten.
##
## Die Szene gehört nicht zum Spiel und wird von keiner Karte benutzt.

## Kantenlänge des Vorschaugeländes in Metern (ein Rasterpunkt je Meter).
const GROUND_SIZE: int = 96
## Halbe Breite des Schlammwegs, auf dem die Panzer stehen (Meter).
const ROAD_HALF_WIDTH: float = 5.5
## Krater als [code]Vector3(x, z, Radius)[/code].
const CRATERS: Array[Vector3] = [Vector3(-15.0, 10.0, 4.5), Vector3(16.0, -11.0, 5.0), Vector3(6.0, 14.0, 3.0)]
## Material und Bausteine der Umgebung.
const TERRAIN_MATERIAL: Material = preload("res://assets/materials/terrain.tres")
const TREE: PackedScene = preload("res://scenes/environment/tree.tscn")
const FENCE: PackedScene = preload("res://scenes/environment/fence.tscn")
const SANDBAGS: PackedScene = preload("res://scenes/environment/sandbags.tscn")
const HOUSE: PackedScene = preload("res://scenes/environment/house.tscn")
## Strecke, die der T-34 vor und zurück fährt (Meter), und sein Tempo (m/s).
const DRIVE_DISTANCE: float = 5.0
const DRIVE_SPEED: float = 1.2
## Abstand zwischen zwei Schüssen in Sekunden.
const FIRE_INTERVAL: float = 3.5

## Drehgeschwindigkeit der kreisenden Kamera in Grad je Sekunde.
@export var orbit_speed: float = 6.0
## Türme, Rohre und Ketten von selbst bewegen.
@export var animate: bool = true

## Die fahrbereiten Panzer der Szene, von links nach rechts.
var _tanks: Array[TankVisual] = []
## Die Wracks der Szene.
var _wrecks: Array[TankVisual] = []
## Kamera der Szene.
var _camera: Camera3D
## Winkel, Abstand und Höhe der Kamera um [member _focus].
var _orbit_angle: float = deg_to_rad(15.0)
var _orbit_distance: float = 24.0
var _orbit_height: float = 8.0
## Punkt, um den die Kamera kreist.
var _focus: Vector3 = Vector3(0.0, 1.2, 0.0)
## Laufzeit der Vorschau und Zeit seit dem letzten Schuss.
var _time: float = 0.0
var _since_fire: float = 0.0
## Nächster Panzer, der feuert.
var _next_shooter: int = 0
## Ausgangslage des fahrenden Panzers.
var _drive_origin: Vector3 = Vector3.ZERO


## Baut das Gelände und sammelt Panzer und Kamera der Szene ein.
func _ready() -> void:
	_build_ground()
	_place_props()
	for child in get_children():
		var tank := child as TankVisual
		if tank and tank.wrecked:
			_wrecks.append(tank)
		elif tank:
			_tanks.append(tank)
	if not _tanks.is_empty():
		_drive_origin = _tanks[0].position
	_camera = get_node_or_null(^"Camera") as Camera3D
	_update_camera()


## Bewegt Kamera, Türme, Rohre und Ketten.
func _process(delta: float) -> void:
	var turn := Input.get_axis(&"ui_left", &"ui_right")
	var zoom := Input.get_axis(&"ui_up", &"ui_down")
	_orbit_angle += deg_to_rad(orbit_speed if animate else 0.0) * delta + turn * delta * 1.2
	_orbit_distance = clampf(_orbit_distance + zoom * delta * 12.0, 6.0, 60.0)
	_update_camera()
	if not animate:
		return
	_time += delta
	_since_fire += delta
	for i in _tanks.size():
		var tank := _tanks[i]
		tank.set_turret_yaw(deg_to_rad(55.0) * sin(_time * 0.35 + float(i) * 1.9))
		tank.set_gun_elevation(deg_to_rad(6.0 + 9.0 * sin(_time * 0.5 + float(i))))
	if not _tanks.is_empty():
		# Der erste Panzer pendelt vor und zurück; der Weg treibt die Ketten an.
		var offset := sin(_time * DRIVE_SPEED / DRIVE_DISTANCE) * DRIVE_DISTANCE
		var driver := _tanks[0]
		driver.position = _drive_origin + driver.basis * Vector3(0.0, 0.0, -offset)
		driver.set_track_travel(offset, offset)
	if _since_fire >= FIRE_INTERVAL and not _tanks.is_empty():
		_since_fire = 0.0
		_tanks[_next_shooter % _tanks.size()].play_fire()
		_next_shooter += 1


## Tasten der Vorschau (siehe Klassenbeschreibung).
func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_1, KEY_2, KEY_3:
			var index := key.keycode - KEY_1
			if index < _tanks.size():
				_focus = _tanks[index].position + Vector3(0.0, 1.2, 0.0)
				_orbit_distance = 11.0
				_orbit_height = 3.5
		KEY_4:
			_focus = Vector3(0.0, 1.2, 0.0)
			_orbit_distance = 24.0
			_orbit_height = 8.0
		KEY_5:
			for wreck in _wrecks:
				if wreck.burning:
					_focus = wreck.position + Vector3(0.0, 2.0, 0.0)
					_orbit_distance = 14.0
					_orbit_height = 5.0
					break
		KEY_SPACE:
			for tank in _tanks:
				tank.play_fire()
		KEY_M:
			for tank in _tanks:
				tank.play_mg_fire(true)
				tank.play_mg_fire(false)
		KEY_B:
			for wreck in _wrecks:
				wreck.burning = not wreck.burning
		KEY_P:
			animate = not animate


## Stellt die Kamera auf ihre Kreisbahn um [member _focus].
func _update_camera() -> void:
	if _camera == null:
		return
	var eye := _focus + Vector3(sin(_orbit_angle) * _orbit_distance, _orbit_height, cos(_orbit_angle) * _orbit_distance)
	_camera.look_at_from_position(eye, _focus)


## Legt ein welliges Gelände mit Schlammweg entlang der x-Achse, einem Acker
## und Kratern an. Der Bodenbewuchs der Grafik-Überarbeitung kommt von selbst dazu.
func _build_ground() -> void:
	var data := TerrainData.new()
	var points := GROUND_SIZE + 1
	var half := float(GROUND_SIZE) * 0.5
	data.size = float(GROUND_SIZE)
	data.resolution = points
	var heights := PackedFloat32Array()
	var masks := PackedByteArray()
	for j in points:
		for i in points:
			var x := float(i) - half
			var z := float(j) - half
			var away := clampf((absf(z) - ROAD_HALF_WIDTH - 2.0) / 14.0, 0.0, 1.0)
			var height := (PropRandom.noise(x, z, 17.0, 5) - 0.5) * 2.4 * away
			var crater := 0.0
			for c in CRATERS:
				var d := Vector2(x - c.x, z - c.y).length() / c.z
				if d < 1.3:
					height -= c.z * 0.28 * clampf(1.0 - d * d, -0.25, 1.0)
					crater = maxf(crater, clampf(1.25 - d, 0.0, 1.0))
			heights.append(height)
			var road := clampf((ROAD_HALF_WIDTH - absf(z + sin(x * 0.11) * 1.2)) / 1.5, 0.0, 1.0)
			masks.append(int(road * 255.0))
			masks.append(255 if z < -22.0 and x < 10.0 else 0)
			masks.append(int(crater * 255.0))
	data.heights = heights
	data.masks = masks
	var terrain := Terrain.new()
	terrain.name = "Ground"
	terrain.data = data
	terrain.material = TERRAIN_MATERIAL
	add_child(terrain)
	move_child(terrain, 0)


## Stellt Bäume, Zaun, Sandsäcke und zwei Häuser neben den Weg, jeweils auf die
## Höhe des Geländes.
func _place_props() -> void:
	var terrain := get_node(^"Ground") as Terrain
	var rng := RandomNumberGenerator.new()
	rng.seed = 1943
	for i in 30:
		# Wald hinter den Panzern (Norden), vorn bleibt der Blick frei bis auf die Ränder
		var at := Vector3(rng.randf_range(-44.0, 44.0), 0.0, -rng.randf_range(11.0, 44.0))
		if i % 5 == 0:
			at = Vector3(rng.randf_range(30.0, 44.0) * (1.0 if i % 2 == 0 else -1.0), 0.0, rng.randf_range(12.0, 40.0))
		if at.z < -20.0 and at.x < 12.0:
			continue   # Acker
		_place(TREE, at, rng.randf_range(0.0, TAU), terrain)
	for i in 7:
		_place(FENCE, Vector3(-30.0 + float(i) * 3.0, 0.0, -21.0), 0.0, terrain)
	_place(SANDBAGS, Vector3(-4.0, 0.0, 8.5), deg_to_rad(188.0), terrain)
	_place(SANDBAGS, Vector3(4.5, 0.0, 9.0), deg_to_rad(168.0), terrain)
	_place(HOUSE, Vector3(24.0, 0.0, -20.0), deg_to_rad(20.0), terrain)
	_place(HOUSE, Vector3(-27.0, 0.0, 18.0), deg_to_rad(145.0), terrain)
	for child in get_children():
		var tank := child as TankVisual
		if tank:
			tank.position.y = terrain.height_at(tank.position.x, tank.position.z)


## Instanziiert [param scene] an der Stelle [param at] auf Geländehöhe.
func _place(scene: PackedScene, at: Vector3, yaw: float, terrain: Terrain) -> void:
	var node := scene.instantiate() as Node3D
	node.position = Vector3(at.x, terrain.height_at(at.x, at.z), at.z)
	node.rotation.y = yaw
	add_child(node)
