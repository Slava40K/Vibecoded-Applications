class_name TankFiringRange
extends Node3D
## Schießstand zum Ausprobieren der Panzerwaffen (Gameplay-Logic).
##
## Zwei deutsche Panzer (Panzer IV, Panzer III) stehen am Westende einer
## Schussbahn, zwei T-34 am Ostende. In der Mitte liegen zwei deutsche und
## zwei sowjetische Trupps, die sich gegenseitig sehen und ihre Kontakte an
## die eigenen Panzer melden. Panzer III und ein T-34 stehen sich auf 290 m
## gegenüber (Panzergranaten); Panzer IV und der zweite T-34 haben keinen
## Panzer in Reichweite und bekämpfen die Infanterie mit Sprenggranaten,
## achsparallelem MG und Bug-MG. Nach [member open_fire_delay] Sekunden geben
## alle Panzer das Feuer frei.
##
## Start: Szene [code]scenes/vehicles/tank_firing_range.tscn[/code] öffnen und F6.
##
## Tasten: 1 bis 4 = Blick auf einen Panzer (Panzer IV, Panzer III, T-34,
## T-34), 5 = Infanterie in der Mitte, 6 = Übersicht, Pfeiltasten = Kamera
## drehen und zoomen, F = Feuer frei oder Feuer halten, R = neu starten.
##
## Die Szene gehört nicht zum Spiel und wird von keiner Karte benutzt.

## Kantenlänge des Geländes in Metern und Abstand der Rasterpunkte.
const GROUND_SIZE: float = 520.0
const GROUND_STEP: float = 2.0
## Halbe Breite der ebenen Schussbahn (Meter); dahinter steigt das Gelände an.
const LANE_HALF_WIDTH: float = 60.0
## Halbe Länge des Wegenetzes der Trupps entlang der Schussbahn (Meter).
const NAV_HALF_LENGTH: float = 200.0
## Halbe Breite des Fahrwegs in der Mitte der Schussbahn (Meter).
const ROAD_HALF_WIDTH: float = 4.0
## Material und Bausteine der Umgebung.
const TERRAIN_MATERIAL: Material = preload("res://assets/materials/terrain.tres")
const TREE: PackedScene = preload("res://scenes/environment/tree.tscn")
const HOUSE: PackedScene = preload("res://scenes/environment/house.tscn")
## Panzer der Szene: Typ, Ort und Blickrichtung (Grad, 0 = nach −Z). Nur
## Panzer III und der erste T-34 stehen sich innerhalb der Reichweite
## gegenüber; die beiden anderen haben nur Infanterie vor sich.
const TANKS: Array[Dictionary] = [
	{"kind": TankBlueprint.Kind.PANZER_4, "at": Vector3(-186.0, 0.0, -30.0), "yaw": -90.0},
	{"kind": TankBlueprint.Kind.PANZER_3, "at": Vector3(-140.0, 0.0, 16.0), "yaw": -90.0},
	{"kind": TankBlueprint.Kind.T34, "at": Vector3(150.0, 0.0, 20.0), "yaw": 90.0},
	{"kind": TankBlueprint.Kind.T34, "at": Vector3(186.0, 0.0, -34.0), "yaw": 90.0},
]
## Trupps der Szene: Name, Seite und Ort.
const SQUADS: Array[Dictionary] = [
	{"name": "Gruppe 1", "faction": Faction.Id.GERMAN, "at": Vector3(-38.0, 0.0, -36.0)},
	{"name": "Gruppe 2", "faction": Faction.Id.GERMAN, "at": Vector3(-40.0, 0.0, -12.0)},
	{"name": "Schützen 1", "faction": Faction.Id.SOVIET, "at": Vector3(30.0, 0.0, -30.0)},
	{"name": "Schützen 2", "faction": Faction.Id.SOVIET, "at": Vector3(34.0, 0.0, -6.0)},
]
## Blick auf einen Panzer (Tasten 1 bis 4): Kamerawinkel zur Fahrtrichtung
## (Grad), Abstand und Höhe.
const TANK_VIEW_ANGLE: float = 25.0
const TANK_VIEW_DISTANCE: float = 22.0
const TANK_VIEW_HEIGHT: float = 7.0
## Blick auf die Infanterie in der Mitte (Taste 5) und Übersicht (Taste 6):
## Mittelpunkt, Kamerawinkel (Grad), Abstand, Höhe.
const WIDE_VIEWS: Array[Dictionary] = [
	{"focus": Vector3(-4.0, 1.0, -20.0), "angle": 0.0, "distance": 75.0, "height": 30.0},
	{"focus": Vector3(0.0, 0.0, -6.0), "angle": 0.0, "distance": 210.0, "height": 120.0},
]
## Abstand zwischen zwei Aktualisierungen der Anzeige in Sekunden.
const HUD_INTERVAL: float = 0.2
## Höchstzahl der Meldungen im Ereignisprotokoll der Anzeige.
const LOG_LINES: int = 6

## Sekunden bis zur Feuerfreigabe nach dem Start.
@export var open_fire_delay: float = 2.5

## Alle Panzer der Szene in der Reihenfolge von [constant TANKS].
var _tanks: Array[Tank] = []
## Alle Trupps der Szene in der Reihenfolge von [constant SQUADS].
var _squads: Array[Squad] = []
## Feuer halten (bis zur Freigabe und nach Taste F).
var _hold_fire: bool = true
## Laufzeit seit dem Start und Zeit seit der letzten Anzeige.
var _time: float = 0.0
var _since_hud: float = 0.0
## Kamera der Szene und ihre Kreisbahn um [member _focus].
var _camera: Camera3D
var _focus: Vector3 = Vector3.ZERO
var _orbit_angle: float = 0.0
var _orbit_distance: float = 30.0
var _orbit_height: float = 10.0
## Anzeige und die letzten Meldungen.
var _hud: Label
var _log: PackedStringArray = PackedStringArray()


## Baut Gelände, Wegenetz, Panzer und Anzeige; die Trupps folgen, sobald das
## Wegenetz bereit ist.
func _ready() -> void:
	_build_ground()
	_build_navigation()
	_place_props()
	_spawn_tanks()
	_build_hud()
	_camera = get_node_or_null(^"Camera") as Camera3D
	_show_view(0)
	_spawn_squads()


## Gibt nach der Wartezeit das Feuer frei, bewegt die Kamera und schreibt die Anzeige.
func _process(delta: float) -> void:
	_time += delta
	if _hold_fire and open_fire_delay >= 0.0 and _time >= open_fire_delay:
		open_fire_delay = -1.0
		set_hold_fire(false)
	var turn := Input.get_axis(&"ui_left", &"ui_right")
	var zoom := Input.get_axis(&"ui_up", &"ui_down")
	_orbit_angle += turn * delta * 1.2
	_orbit_distance = clampf(_orbit_distance * (1.0 + zoom * delta * 1.2), 8.0, 320.0)
	_update_camera()
	_since_hud += delta
	if _since_hud >= HUD_INTERVAL:
		_since_hud = 0.0
		_update_hud()


## Tasten des Schießstands (siehe Klassenbeschreibung).
func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6:
			_show_view(key.keycode - KEY_1)
		KEY_F:
			open_fire_delay = -1.0
			set_hold_fire(not _hold_fire)
		KEY_R:
			get_tree().reload_current_scene()


## Lässt alle Panzer das Feuer halten ([param hold] wahr) oder gibt es frei.
func set_hold_fire(hold: bool) -> void:
	_hold_fire = hold
	for tank in _tanks:
		tank.set_hold_fire(hold)
	_report("Feuer halten" if hold else "Feuer frei")


## Liefert, ob die Panzer gerade das Feuer halten.
func is_holding_fire() -> bool:
	return _hold_fire


## Liefert die Panzer der Szene in der Reihenfolge von [constant TANKS].
func get_tanks() -> Array[Tank]:
	return _tanks


## Liefert die Trupps der Szene (leer, bis das Wegenetz bereit ist).
func get_squads() -> Array[Squad]:
	return _squads


## Legt das Gelände an: ebene Schussbahn mit Fahrweg, an den Längsseiten sanft
## ansteigende Hänge. Der Bodenbewuchs der Grafik kommt von selbst dazu.
func _build_ground() -> void:
	var data := TerrainData.new()
	var points := int(GROUND_SIZE / GROUND_STEP) + 1
	var half := GROUND_SIZE * 0.5
	data.size = GROUND_SIZE
	data.resolution = points
	var heights := PackedFloat32Array()
	var masks := PackedByteArray()
	for j in points:
		for i in points:
			var x := float(i) * GROUND_STEP - half
			var z := float(j) * GROUND_STEP - half
			var slope := clampf((absf(z) - LANE_HALF_WIDTH) / 60.0, 0.0, 1.0)
			heights.append(slope * slope * (5.0 + (PropRandom.noise(x, z, 40.0, 11) - 0.5) * 6.0))
			var road := clampf((ROAD_HALF_WIDTH - absf(z + sin(x * 0.04) * 1.5)) / 1.5, 0.0, 1.0)
			masks.append(int(road * 255.0))
			masks.append(255 if z > 30.0 and z < 56.0 and absf(x) < 90.0 else 0)
			masks.append(0)
	data.heights = heights
	data.masks = masks
	var terrain := Terrain.new()
	terrain.name = "Ground"
	terrain.data = data
	terrain.material = TERRAIN_MATERIAL
	add_child(terrain)
	move_child(terrain, 0)


## Legt ein rechteckiges Wegenetz über die ebene Schussbahn, damit die Trupps
## ihre Plätze einnehmen können.
func _build_navigation() -> void:
	var mesh := NavigationMesh.new()
	var x := NAV_HALF_LENGTH
	var z := LANE_HALF_WIDTH - 2.0
	mesh.vertices = PackedVector3Array([Vector3(-x, 0, -z), Vector3(x, 0, -z), Vector3(x, 0, z), Vector3(-x, 0, z)])
	mesh.add_polygon(PackedInt32Array([3, 2, 1, 0]))
	var region := NavigationRegion3D.new()
	region.name = "Navigation"
	region.navigation_mesh = mesh
	add_child(region)


## Stellt Wald auf die Hänge und zwei Häuser neben die Schussbahn.
func _place_props() -> void:
	var terrain := get_node(^"Ground") as Terrain
	var rng := RandomNumberGenerator.new()
	rng.seed = 1943
	for i in 70:
		var side := 1.0 if i % 2 == 0 else -1.0
		var at := Vector3(rng.randf_range(-250.0, 250.0), 0.0, side * rng.randf_range(LANE_HALF_WIDTH + 6.0, 150.0))
		_place(TREE, at, rng.randf_range(0.0, TAU), terrain)
	for i in 36:
		# Waldrand hinter den Panzern an beiden Enden der Schussbahn
		var end := 1.0 if i % 2 == 0 else -1.0
		var at := Vector3(end * rng.randf_range(204.0, 250.0), 0.0, rng.randf_range(-LANE_HALF_WIDTH, LANE_HALF_WIDTH))
		_place(TREE, at, rng.randf_range(0.0, TAU), terrain)
	_place(HOUSE, Vector3(-60.0, 0.0, -72.0), deg_to_rad(15.0), terrain)
	_place(HOUSE, Vector3(85.0, 0.0, 74.0), deg_to_rad(190.0), terrain)


## Instanziiert [param scene] an der Stelle [param at] auf Geländehöhe.
func _place(scene: PackedScene, at: Vector3, yaw: float, terrain: Terrain) -> void:
	var node := scene.instantiate() as Node3D
	node.position = Vector3(at.x, terrain.height_at(at.x, at.z), at.z)
	node.rotation.y = yaw
	add_child(node)


## Stellt die Panzer aus [constant TANKS] auf; sie halten bis zur Freigabe das Feuer.
func _spawn_tanks() -> void:
	for entry in TANKS:
		var tank := Tank.create(entry["kind"])
		tank.name = "Tank%d" % _tanks.size()
		tank.hold_fire = true
		# Ort vor dem Einhängen setzen, damit der Körper nie am Ursprung steht.
		tank.position = entry["at"]
		tank.rotation.y = deg_to_rad(entry["yaw"])
		add_child(tank)
		tank.destroyed.connect(_on_tank_destroyed)
		tank.damaged.connect(_on_tank_damaged)
		tank.shell_bounced.connect(_on_shell_bounced)
		_tanks.append(tank)


## Stellt die Trupps aus [constant SQUADS] auf, sobald der NavigationServer das
## Wegenetz übernommen hat (höchstens rund zwei Sekunden Wartezeit).
func _spawn_squads() -> void:
	var map := get_world_3d().navigation_map
	for i in 120:
		await get_tree().physics_frame
		if not is_inside_tree():
			return
		if NavigationServer3D.map_get_iteration_id(map) != 0:
			break
	for entry in SQUADS:
		var at: Vector3 = entry["at"]
		var toward_enemy := Vector3.RIGHT if entry["faction"] == Faction.Id.GERMAN else Vector3.LEFT
		var squad := SquadBuilder.new().named(entry["name"]).of_faction(entry["faction"]) \
			.player_controlled(false).facing(toward_enemy).at(at).build(self)
		squad.execute_fire_mode(false)
		_squads.append(squad)


## Legt die Textanzeige oben links an.
func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Hud"
	_hud = Label.new()
	_hud.name = "Status"
	_hud.position = Vector2(16.0, 12.0)
	_hud.add_theme_font_size_override(&"font_size", 15)
	_hud.add_theme_color_override(&"font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	_hud.add_theme_constant_override(&"shadow_offset_x", 1)
	_hud.add_theme_constant_override(&"shadow_offset_y", 1)
	layer.add_child(_hud)
	add_child(layer)


## Schreibt Zustand, Ziele und Munition aller Panzer sowie die letzten Meldungen.
func _update_hud() -> void:
	var lines := PackedStringArray()
	lines.append("Schießstand: 1-4 Panzer, 5 Infanterie, 6 Übersicht, Pfeile Kamera, F Feuer frei/halten, R Neustart")
	lines.append("Feuer: %s" % ("halten" if _hold_fire else "frei"))
	for tank in _tanks:
		lines.append(_describe_tank(tank))
	for squad in _squads:
		if is_instance_valid(squad):
			lines.append("%s: %d von %d" % [squad.get_display_name(), squad.get_alive_strength(), squad.get_total_strength()])
	if not _log.is_empty():
		lines.append("")
		lines.append_array(_log)
	_hud.text = "\n".join(lines)


## Eine Zeile über [param tank]: Zustand, Ziel und Ladezustand der Kanone, Schüsse der MGs.
func _describe_tank(tank: Tank) -> String:
	var title := tank.get_blueprint().display_name
	if not tank.is_alive():
		return "%s: zerstört" % title
	var gun := tank.get_main_gun()
	var state := "lädt" if gun.get_weapon_handler().is_reloading() else "geladen"
	var condition := ", beschädigt" if tank.get_condition() == Tank.Condition.DAMAGED else ""
	return "%s%s: Kanone %s, Ziel %s | MG %d | Bug-MG %d" % [
		title, condition, state, _describe_target(tank, gun.get_target()),
		tank.get_coaxial_mg().get_weapon_handler().get_rounds(),
		tank.get_bow_mg().get_weapon_handler().get_rounds(),
	]


## Benennt das Ziel [param target] von [param tank] mit Entfernung.
func _describe_target(tank: Tank, target: Node3D) -> String:
	if not CombatTarget.is_alive(target):
		return "keins"
	var label := "Infanterie"
	if target is Tank:
		label = (target as Tank).get_blueprint().display_name
	return "%s (%d m)" % [label, roundi(tank.global_position.distance_to(target.global_position))]


## Hängt [param text] an das Ereignisprotokoll der Anzeige an.
func _report(text: String) -> void:
	_log.append("%5.1f s  %s" % [_time, text])
	while _log.size() > LOG_LINES:
		_log.remove_at(0)


## Meldet einen zerstörten Panzer.
func _on_tank_destroyed(tank: Tank) -> void:
	_report("%s zerstört" % tank.get_blueprint().display_name)


## Meldet einen durchschlagenen, aber nicht ausgeschalteten Panzer.
func _on_tank_damaged(tank: Tank) -> void:
	_report("%s durchschlagen und beschädigt" % tank.get_blueprint().display_name)


## Meldet einen Abpraller an der Seite [param facing] des Panzers.
func _on_shell_bounced(tank: Tank, facing: TankArmor.Facing) -> void:
	_report("%s: Abpraller (%s)" % [tank.get_blueprint().display_name, TankArmor.display_name(facing)])


## Stellt die Kamera auf den Blickpunkt [param index]: erst die Panzer in der
## Reihenfolge von [constant TANKS] (schräg von hinten), dann [constant WIDE_VIEWS].
func _show_view(index: int) -> void:
	if index < 0 or index >= _tanks.size() + WIDE_VIEWS.size():
		return
	if index < _tanks.size():
		var tank := _tanks[index]
		_focus = tank.global_position + Vector3(0.0, 1.6, 0.0)
		_orbit_angle = tank.rotation.y + deg_to_rad(TANK_VIEW_ANGLE)
		_orbit_distance = TANK_VIEW_DISTANCE
		_orbit_height = TANK_VIEW_HEIGHT
	else:
		var view := WIDE_VIEWS[index - _tanks.size()]
		_focus = view["focus"]
		_orbit_angle = deg_to_rad(view["angle"])
		_orbit_distance = view["distance"]
		_orbit_height = view["height"]
	_update_camera()


## Stellt die Kamera auf ihre Kreisbahn um [member _focus]; die Höhe wächst mit dem Abstand.
func _update_camera() -> void:
	if _camera == null:
		return
	var eye := _focus + Vector3(sin(_orbit_angle) * _orbit_distance, _orbit_height, cos(_orbit_angle) * _orbit_distance)
	_camera.look_at_from_position(eye, _focus)
