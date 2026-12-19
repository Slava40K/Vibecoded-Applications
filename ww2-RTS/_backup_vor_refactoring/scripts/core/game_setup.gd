extends Node
## Stellt die Trupps für die Testkarte auf.
## Spieler im Süden, Gegner im Norden. Die Gegner beziehen zu Beginn ihren Graben.

@export var player_faction: Soldier.Faction = Soldier.Faction.GERMAN
@export_range(8, 12) var squad_size: int = 10
@export var units_root_path: NodePath = ^"../Units"
@export var nav_region_path: NodePath = ^"../Navigation"
@export var status_label_path: NodePath = ^"../HUD/Status"

@onready var units_root: Node3D = get_node(units_root_path)
@onready var nav_region: NavRegion = get_node(nav_region_path)
@onready var status_label: Label = get_node(status_label_path)

var _enemy_squads: Array[Squad] = []


func _ready() -> void:
	# Einen Frame warten, bis die ganze Szene fertig aufgebaut ist.
	await get_tree().process_frame
	var enemy_faction := Soldier.Faction.SOVIET if player_faction == Soldier.Faction.GERMAN else Soldier.Faction.GERMAN
	var north := Vector3(0, 0, -1)
	var south := Vector3(0, 0, 1)

	_spawn("1. Trupp", player_faction, true, north, Vector3(-12, 0, 115))
	_spawn("2. Trupp", player_faction, true, north, Vector3(12, 0, 115))
	_enemy_squads.append(_spawn("Feind 1", enemy_faction, false, south, Vector3(-10, 0, -96)))
	_enemy_squads.append(_spawn("Feind 2", enemy_faction, false, south, Vector3(10, 0, -96)))

	if not nav_region.is_nav_ready:
		status_label.text = "Wegfindung wird berechnet …"
		status_label.visible = true
		await nav_region.nav_ready
	status_label.visible = false

	# Gegner besetzen ihren Graben (Grabenlinie bei z = -80).
	_enemy_squads[0].order_move(Vector3(-10, 0, -80), south, true)
	_enemy_squads[1].order_move(Vector3(10, 0, -80), south, true)


func _spawn(squad_name: String, faction: Soldier.Faction, is_player: bool, enemy_dir: Vector3, pos: Vector3) -> Squad:
	var sq := Squad.new()
	sq.setup(squad_name, faction, is_player, enemy_dir)
	units_root.add_child(sq)
	sq.spawn_soldiers(squad_size, pos, enemy_dir)
	return sq
