class_name TankTrainingGround
extends Node3D
## Übungsplatz zum Ausprobieren der Panzersteuerung (Gameplay-Logic).
##
## Der Spieler führt einen Panzer IV, einen Panzer III und einen Trupp am
## Westrand. In der Mitte liegt ein Gehöft mit Zäunen, Bäumen und zwei
## sowjetischen Trupps, im Osten stehen zwei T-34 außerhalb der Reichweite
## (über 300 m). Wer sie bekämpfen will, muss heranfahren oder den Angriff
## befehlen.
##
## Start: Szene [code]scenes/vehicles/tank_training_ground.tscn[/code] öffnen und F6.
##
## Steuerung der Panzer (siehe [TankController]): Linksklick oder Rahmen =
## auswählen, Rechtsklick auf den Boden = fahren, rechte Maustaste ziehen =
## Blickrichtung am Ziel, Rechtsklick auf einen Gegner = angreifen, H = Feuer
## halten. Kamera und Trupps wie auf der Testkarte.
##
## Die Szene baut Gelände und Umgebung im Skript unter dem Knoten
## [code]Navigation[/code] auf, damit [NavRegion] daraus das Wegenetz rechnet.
## Sie gehört nicht zum Spiel und wird von keiner Karte benutzt.

## Die Trupps stehen (das Wegenetz ist fertig).
signal ground_ready

## Kantenlänge des Geländes in Metern und Abstand der Rasterpunkte.
const GROUND_SIZE: float = 520.0
const GROUND_STEP: float = 2.0
## Halbe Breite des Übungsfelds (Meter); dahinter steigt das Gelände an.
const FIELD_HALF_WIDTH: float = 100.0
## Halbe Länge des Übungsfelds (Meter).
const FIELD_HALF_LENGTH: float = 230.0
## Höhe der sanften Bodenwellen im Feld (Meter, Spitze zu Tal).
const SWELL_HEIGHT: float = 2.4
## Halbe Breite des Fahrwegs in der Mitte des Felds (Meter).
const ROAD_HALF_WIDTH: float = 4.0
## Material und Bausteine der Umgebung.
const TERRAIN_MATERIAL: Material = preload("res://assets/materials/terrain.tres")
const TREE: PackedScene = preload("res://scenes/environment/tree.tscn")
const HOUSE: PackedScene = preload("res://scenes/environment/house.tscn")
const FENCE: PackedScene = preload("res://scenes/environment/fence.tscn")
const SANDBAGS: PackedScene = preload("res://scenes/environment/sandbags.tscn")
## Länge eines Zaunfelds in Metern.
const FENCE_LENGTH: float = 3.0
## Partei des Spielers.
const PLAYER_FACTION: Faction.Id = Faction.Id.GERMAN
## Panzer der Szene: Typ, Ort, Blickrichtung (Grad, 0 = nach −Z) und ob der
## Spieler ihn führt.
const TANKS: Array[Dictionary] = [
	{"kind": TankBlueprint.Kind.PANZER_4, "at": Vector3(-200.0, 0.0, -12.0), "yaw": -90.0, "player": true},
	{"kind": TankBlueprint.Kind.PANZER_3, "at": Vector3(-200.0, 0.0, 14.0), "yaw": -90.0, "player": true},
	{"kind": TankBlueprint.Kind.T34, "at": Vector3(190.0, 0.0, -22.0), "yaw": 90.0, "player": false},
	{"kind": TankBlueprint.Kind.T34, "at": Vector3(214.0, 0.0, 34.0), "yaw": 90.0, "player": false},
]
## Trupps der Szene: Name, Seite und Ort.
const SQUADS: Array[Dictionary] = [
	{"name": "1. Trupp", "faction": Faction.Id.GERMAN, "at": Vector3(-186.0, 0.0, 40.0)},
	{"name": "Schützen 1", "faction": Faction.Id.SOVIET, "at": Vector3(-6.0, 0.0, -34.0)},
	{"name": "Schützen 2", "faction": Faction.Id.SOVIET, "at": Vector3(46.0, 0.0, 30.0)},
]
## Häuser des Gehöfts: Ort und Drehung (Grad).
const HOUSES: Array[Dictionary] = [
	{"at": Vector3(-30.0, 0.0, -46.0), "yaw": 10.0},
	{"at": Vector3(8.0, 0.0, 44.0), "yaw": 95.0},
	{"at": Vector3(60.0, 0.0, -40.0), "yaw": -20.0},
]
## Zaunreihen: Anfang, Richtung (Grad, 0 = entlang +X) und Zahl der Felder.
const FENCE_ROWS: Array[Dictionary] = [
	{"from": Vector3(-120.0, 0.0, 30.0), "yaw": 90.0, "count": 20},
	{"from": Vector3(-52.0, 0.0, -24.0), "yaw": 0.0, "count": 12},
	{"from": Vector3(-14.0, 0.0, 26.0), "yaw": 0.0, "count": 10},
]
## Sandsackstellungen der Gegner: Ort und Drehung (Grad).
const SANDBAG_SPOTS: Array[Dictionary] = [
	{"at": Vector3(-12.0, 0.0, -30.0), "yaw": 90.0},
	{"at": Vector3(-12.0, 0.0, -38.0), "yaw": 90.0},
	{"at": Vector3(40.0, 0.0, 26.0), "yaw": 90.0},
	{"at": Vector3(40.0, 0.0, 34.0), "yaw": 90.0},
]
## Abstand zwischen zwei Aktualisierungen der Anzeige in Sekunden.
const HUD_INTERVAL: float = 0.2
## Anzeigetexte der Befehle des [TankCommander].
const ORDER_NAMES: Dictionary = {&"idle": "wartet", &"move": "fährt", &"attack": "greift an"}
## Bedienhinweise der Anzeige.
const HELP_TEXT: String = "Übungsplatz Panzer\n" \
	+ "Linksklick oder Rahmen: Panzer auswählen (Shift = dazu)\n" \
	+ "Rechtsklick auf den Boden: dorthin fahren\n" \
	+ "Rechte Maustaste ziehen: Blickrichtung am Ziel festlegen\n" \
	+ "Rechtsklick auf Gegner (Panzer oder entdeckter Trupp): angreifen\n" \
	+ "H: Feuer halten ein/aus    F8: Nebel des Krieges (Debug)\n" \
	+ "Kamera: WASD, Q/E, Mausrad"

## Wegenetz der Szene; unter ihm liegen Gelände und Umgebung.
@export var nav_region_path: NodePath = ^"Navigation"
## Knoten, unter dem Panzer und Trupps entstehen.
@export var units_root_path: NodePath = ^"Units"
## Anzeige der Hinweise und des Zustands der eigenen Panzer.
@export var status_label_path: NodePath = ^"HUD/Status"

## Alle Panzer der Szene in der Reihenfolge von [constant TANKS].
var _tanks: Array[Tank] = []
## Alle Trupps der Szene in der Reihenfolge von [constant SQUADS].
var _squads: Array[Squad] = []
## Gelände der Szene.
var _terrain: Terrain
## Zeit seit der letzten Anzeige.
var _since_hud: float = 0.0

@onready var _nav_region: NavRegion = get_node(nav_region_path)
@onready var _units_root: Node3D = get_node(units_root_path)
@onready var _status: Label = get_node(status_label_path)


## Baut Gelände, Umgebung und Panzer; die Trupps folgen, sobald das Wegenetz
## bereit ist.
func _ready() -> void:
	_build_ground()
	_place_props()
	_spawn_tanks()
	add_child(TankFogOfWar.new(PLAYER_FACTION))
	_update_hud()
	_spawn_squads_when_ready()


## Schreibt die Anzeige in festen Abständen neu.
func _process(delta: float) -> void:
	_since_hud += delta
	if _since_hud >= HUD_INTERVAL:
		_since_hud = 0.0
		_update_hud()


## Liefert die Panzer der Szene in der Reihenfolge von [constant TANKS].
func get_tanks() -> Array[Tank]:
	return _tanks


## Liefert die Panzer des Spielers.
func get_player_tanks() -> Array[Tank]:
	var result: Array[Tank] = []
	for tank in _tanks:
		if tank.is_player_controlled():
			result.append(tank)
	return result


## Liefert die Trupps der Szene (leer, bis das Wegenetz bereit ist).
func get_squads() -> Array[Squad]:
	return _squads


## Liefert die Geländehöhe an der Stelle ([param x], [param z]).
func height_at(x: float, z: float) -> float:
	return _terrain.height_at(x, z)


## Legt das Gelände an: ein Feld mit sanften Bodenwellen und einem Fahrweg, an
## den Längsseiten ansteigende Hänge. Der Bodenbewuchs der Grafik kommt von
## selbst dazu.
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
			var slope := clampf((absf(z) - FIELD_HALF_WIDTH) / 60.0, 0.0, 1.0)
			var swell := (PropRandom.noise(x, z, 70.0, 7) - 0.5) * SWELL_HEIGHT
			heights.append(swell + slope * slope * (6.0 + (PropRandom.noise(x, z, 40.0, 11) - 0.5) * 6.0))
			var road := clampf((ROAD_HALF_WIDTH - absf(z + sin(x * 0.03) * 3.0)) / 1.5, 0.0, 1.0)
			masks.append(int(road * 255.0))
			masks.append(255 if z > 50.0 and z < 90.0 and absf(x) < 110.0 else 0)
			masks.append(0)
	data.heights = heights
	data.masks = masks
	_terrain = Terrain.new()
	_terrain.name = "Ground"
	_terrain.data = data
	_terrain.material = TERRAIN_MATERIAL
	_nav_region.add_child(_terrain)


## Stellt Gehöft, Zäune, Sandsäcke und Bäume auf.
func _place_props() -> void:
	for house in HOUSES:
		_place(HOUSE, house["at"], house["yaw"])
	for row in FENCE_ROWS:
		var along := Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(row["yaw"]))
		for i in int(row["count"]):
			var at: Vector3 = row["from"] + along * (FENCE_LENGTH * (float(i) + 0.5))
			_place(FENCE, at, row["yaw"])
	for spot in SANDBAG_SPOTS:
		_place(SANDBAGS, spot["at"], spot["yaw"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 1941
	for i in 26:
		# lockere Baumgruppen im Feld, aber nicht auf dem Fahrweg und nicht am Start
		var at := Vector3(rng.randf_range(-150.0, 120.0), 0.0, rng.randf_range(-90.0, 90.0))
		if absf(at.z) > 12.0 and _is_free(at):
			_place(TREE, at, rng.randf_range(0.0, 360.0))
	for i in 80:
		var side := 1.0 if i % 2 == 0 else -1.0
		var at := Vector3(rng.randf_range(-250.0, 250.0), 0.0, side * rng.randf_range(FIELD_HALF_WIDTH + 8.0, 200.0))
		_place(TREE, at, rng.randf_range(0.0, 360.0))


## Liefert [code]true[/code], wenn [param at] weit genug von Häusern,
## Stellungen und Trupps entfernt ist, um dort einen Baum zu pflanzen.
func _is_free(at: Vector3) -> bool:
	for group: Array[Dictionary] in [HOUSES, SANDBAG_SPOTS, SQUADS, TANKS]:
		for entry in group:
			if at.distance_to(entry["at"]) < 14.0:
				return false
	return true


## Instanziiert [param scene] an der Stelle [param at] auf Geländehöhe, um
## [param yaw_degrees] gedreht, unter dem Wegenetz.
func _place(scene: PackedScene, at: Vector3, yaw_degrees: float) -> void:
	var node := scene.instantiate() as Node3D
	node.position = Vector3(at.x, height_at(at.x, at.z), at.z)
	node.rotation.y = deg_to_rad(yaw_degrees)
	_nav_region.add_child(node)


## Stellt die Panzer aus [constant TANKS] auf.
func _spawn_tanks() -> void:
	for entry in TANKS:
		var tank := Tank.create(entry["kind"])
		tank.name = "Tank%d" % _tanks.size()
		tank.player_controlled = entry["player"]
		# Ort vor dem Einhängen setzen, damit der Körper nie am Ursprung steht.
		var at: Vector3 = entry["at"]
		tank.position = Vector3(at.x, height_at(at.x, at.z), at.z)
		tank.rotation.y = deg_to_rad(entry["yaw"])
		_units_root.add_child(tank)
		_tanks.append(tank)


## Stellt die Trupps aus [constant SQUADS] auf, sobald das Wegenetz steht.
func _spawn_squads_when_ready() -> void:
	if not _nav_region.is_nav_ready:
		await _nav_region.nav_ready
	if not is_inside_tree():
		return
	for entry in SQUADS:
		var faction: Faction.Id = entry["faction"]
		var toward_enemy := Vector3.RIGHT if faction == PLAYER_FACTION else Vector3.LEFT
		var at: Vector3 = entry["at"]
		var squad := SquadBuilder.new().named(entry["name"]).of_faction(faction) \
			.player_controlled(faction == PLAYER_FACTION).facing(toward_enemy) \
			.at(Vector3(at.x, height_at(at.x, at.z), at.z)).build(_units_root)
		_squads.append(squad)
	ground_ready.emit()


## Schreibt Bedienhinweise und den Zustand der eigenen Panzer.
func _update_hud() -> void:
	var lines := PackedStringArray([HELP_TEXT, ""])
	if not _nav_region.is_nav_ready:
		lines.append("Wegenetz wird berechnet …")
	for tank in get_player_tanks():
		lines.append(_describe_tank(tank))
	_status.text = "\n".join(lines)


## Eine Zeile über [param tank]: Auswahl, Befehl, Fahrt und Ziel der Kanone.
func _describe_tank(tank: Tank) -> String:
	var title := tank.get_blueprint().display_name
	if not tank.is_alive():
		return "   %s: zerstört" % title
	var order: String = ORDER_NAMES.get(tank.get_commander().get_order_kind(), "")
	var fire := ", Feuer halten" if tank.is_holding_fire() else ""
	return "%s %s: %s, %.0f km/h%s, Ziel %s" % [
		"▶" if tank.is_selected() else "  ", title, order,
		absf(tank.get_drive().get_speed()) * 3.6, fire, _describe_target(tank),
	]


## Benennt das Ziel der Kanone von [param tank] mit Entfernung.
func _describe_target(tank: Tank) -> String:
	var target := tank.get_main_gun().get_target()
	if target == null:
		return "keins"
	var label := (target as Tank).get_blueprint().display_name if target is Tank else "Infanterie"
	return "%s (%d m)" % [label, roundi(tank.global_position.distance_to(target.global_position))]
