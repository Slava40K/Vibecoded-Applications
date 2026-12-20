class_name GameSetup
extends Node
## Stellt die Trupps für die Testkarte auf: Spieler hockend im Süden, Gegner
## im Norden (mit KI an ihrem Startpunkt, sonst auf ihren Grabenplätzen),
## dazu den Nebel des Krieges.
##
## Entwurfsmuster: [b]Director[/b] im Muster [b]Builder[/b]. GameSetup legt
## nur fest, [i]was[/i] gebaut wird (Namen, Parteien, Positionen); [i]wie[/i]
## Trupps und Soldaten entstehen, regeln [SquadBuilder] und [FactionFactory].
##
## Positionen kommen aus den Markern der Karte unter [member spawn_points_path]
## (von "Graphics-Modelling" gesetzt, lokale −Z zeigt zum Feind):
## PlayerSquad1/2 (Spieler-Trupps), EnemySquad1/2 (Startpunkte der Gegner),
## EnemyPosition1/2 (Grabenplätze der Gegner, Sammelpunkt beim Rückzug),
## Flag (Flagge). Fehlen sie, gelten die Konstanten unten.
##
## Spielmodus "Flagge halten": GameSetup stellt die [CapturePoint]-Flagge auf,
## legt die [ConquestRules] (Punkte bis zum Sieg) und die [ObjectiveHud] an
## und übergibt die Gegner-Trupps einem [EnemyCommander] (Gegner-KI). Die KI
## startet erst, wenn die Wegfindung fertig ist.
##
## Konvention: Spieler im Süden (+Z), Gegner im Norden (-Z).

## Partei des Spielers; die andere Partei wird zum Gegner.
@export var player_faction: Faction.Id = Faction.Id.GERMAN
## Soldaten je Trupp.
@export_range(8, 12) var squad_size: int = 10
## Knoten, unter dem alle Trupps angelegt werden.
@export var units_root_path: NodePath = ^"../Units"
## Wegfindung der Karte.
@export var nav_region_path: NodePath = ^"../Navigation"
## Statuszeile im HUD (z. B. "Wegfindung wird berechnet …").
@export var status_label_path: NodePath = ^"../HUD/Status"
## Knoten mit den Startmarkern der Karte (optional).
@export var spawn_points_path: NodePath = ^"../SpawnPoints"
## Knoten, unter den die Flaggen-Anzeige kommt.
@export var hud_path: NodePath = ^"../HUD"
## Punkte zum Sieg (1 Punkt je Sekunde Halten).
@export var score_to_win: float = 300.0
## Gegner von der KI steuern lassen (aus = Gegner bleiben im Graben).
@export var enemy_ai_enabled: bool = true
## Gegner beginnen im Graben statt am eigenen Startpunkt (EnemySquad1/2).
## Mit KI ist der Startpunkt fairer: Beide Seiten haben gleich weit zur Flagge.
@export var enemy_start_in_trench: bool = false

## Richtung Norden (zum Gegner aus Spielersicht).
const NORTH: Vector3 = Vector3(0, 0, -1)
## Richtung Süden (zum Spieler aus Gegnersicht).
const SOUTH: Vector3 = Vector3(0, 0, 1)
## Spieler-Trupps: Name -> [Marker, Rückfall-Mittelpunkt].
const PLAYER_SQUADS: Dictionary = {
	"1. Trupp": ["PlayerSquad1", Vector3(-12, 0, 175)],
	"2. Trupp": ["PlayerSquad2", Vector3(12, 0, 175)],
}
## Gegner-Trupps: Name -> [Marker Grabenplatz, Marker Rückfall, Rückfall-Grabenziel].
## Ohne KI (oder mit [member enemy_start_in_trench]) beginnen die Gegner
## direkt auf ihren Grabenplätzen.
const ENEMY_SQUADS: Dictionary = {
	"Feind 1": ["EnemyPosition1", "EnemySquad1", Vector3(-10, 0, -80)],
	"Feind 2": ["EnemyPosition2", "EnemySquad2", Vector3(10, 0, -80)],
}
## Anfangshaltung der Spieler-Trupps: hockend, damit sie auf offenem Feld
## nicht sofort aus dem Feindgraben entdeckt werden.
const PLAYER_START_STANCE: Stance.Id = Stance.Id.CROUCH
## Marker der Flagge und Rückfallort (Dorfkreuzung).
const FLAG_MARKER: String = "Flag"
const FLAG_FALLBACK: Vector3 = Vector3(0, 0, 0)

@onready var _units_root: Node3D = get_node(units_root_path)
@onready var _nav_region: NavRegion = get_node(nav_region_path)
@onready var _status_label: Label = get_node(status_label_path)


## Ablauf: einen Frame warten, Nebel des Krieges anlegen, Trupps bauen und
## aufstellen, Hinweis zeigen, bis die Wegfindung berechnet ist.
func _ready() -> void:
	# Einen Frame warten, bis die ganze Szene fertig aufgebaut ist.
	await get_tree().process_frame
	add_child(FogOfWar.new(player_faction))
	_build_player_squads()
	var enemies := _build_enemy_squads()
	_place_enemies_in_trench(enemies)
	var flag := _build_flag()
	var rules := _build_rules()
	var commander := _build_commander(enemies, flag)
	await _wait_for_navigation()
	get_node(hud_path).add_child(ObjectiveHud.new(flag, rules, player_faction))
	if commander:
		commander.start()


## Stellt die Flagge am Marker [constant FLAG_MARKER] auf (sonst an
## [constant FLAG_FALLBACK], auf den Boden gesetzt).
func _build_flag() -> CapturePoint:
	var flag := CapturePoint.new()
	flag.name = "Flag"
	var marker := _marker(FLAG_MARKER)
	var spot: Vector3 = marker.global_position if marker else _on_ground(FLAG_FALLBACK)
	_units_root.get_parent().add_child(flag)
	flag.global_position = spot
	return flag


## Legt die Spielregeln (Punkte bis zum Sieg) an.
func _build_rules() -> ConquestRules:
	var rules := ConquestRules.new()
	rules.name = "ConquestRules"
	rules.score_to_win = score_to_win
	add_child(rules)
	return rules


## Übergibt die Gegner-Trupps der KI; Sammelpunkt für den Rückzug ist ihr
## Grabenplatz.
func _build_commander(enemies: Dictionary, flag: CapturePoint) -> EnemyCommander:
	if not enemy_ai_enabled:
		return null
	var commander := EnemyCommander.new()
	commander.name = "EnemyCommander"
	commander.set_objective(flag)
	add_child(commander)
	for squad: Squad in enemies:
		commander.add_squad(squad, enemies[squad][2])
	return commander


## Liefert [param point] auf den Boden gesetzt (Strahl von oben auf die Welt).
func _on_ground(point: Vector3) -> Vector3:
	var space := _units_root.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 200.0, point + Vector3.DOWN * 200.0, PhysicsLayers.WORLD)
	var hit := space.intersect_ray(query)
	return hit.position if hit else point


## Baut die Spieler-Trupps.
func _build_player_squads() -> void:
	for squad_name: String in PLAYER_SQUADS:
		var spec: Array = PLAYER_SQUADS[squad_name]
		var marker := _marker(spec[0])
		var center: Vector3 = marker.global_position if marker else spec[1]
		var facing := _facing_of(marker, NORTH)
		var squad := _new_builder(squad_name, player_faction, true, facing).at(center).build(_units_root)
		squad.execute_stance(PLAYER_START_STANCE)  # Anfangszustand, kein Befehl (keine Meldung)


## Baut die Gegner-Trupps und liefert sie (Trupp -> [Ziel, Blickrichtung,
## Sammelpunkt]). Ziel ist der Grabenplatz oder, mit KI, der Startpunkt;
## Sammelpunkt für den Rückzug ist immer der Grabenplatz.
func _build_enemy_squads() -> Dictionary:
	var result: Dictionary = {}
	var enemy_faction := Faction.opponent_of(player_faction)
	var in_trench := enemy_start_in_trench or not enemy_ai_enabled
	for squad_name: String in ENEMY_SQUADS:
		var spec: Array = ENEMY_SQUADS[squad_name]
		var trench_marker := _marker(spec[0])
		var start_marker := _marker(spec[1])
		var trench_marker_or_start := trench_marker if trench_marker else start_marker
		var trench: Vector3 = trench_marker_or_start.global_position if trench_marker_or_start else spec[2]
		var marker := trench_marker_or_start if in_trench or start_marker == null else start_marker
		var target: Vector3 = marker.global_position if marker else spec[2]
		var facing := _facing_of(marker, SOUTH)
		var squad := _new_builder(squad_name, enemy_faction, false, facing).at(target).build(_units_root)
		result[squad] = [target, facing, trench]
	return result


## Liefert den Startmarker [param marker_name] oder [code]null[/code].
func _marker(marker_name: String) -> Node3D:
	var root := get_node_or_null(spawn_points_path)
	return root.get_node_or_null(marker_name) as Node3D if root else null


## Liefert die waagerechte Blickrichtung (lokale −Z) von [param marker] oder
## [param fallback], wenn es keinen Marker gibt.
func _facing_of(marker: Node3D, fallback: Vector3) -> Vector3:
	if marker == null:
		return fallback
	var forward := -marker.global_basis.z
	forward.y = 0.0
	return forward.normalized() if forward.length_squared() > 0.001 else fallback


## Liefert einen vorbereiteten [SquadBuilder] mit den gemeinsamen Angaben.
func _new_builder(squad_name: String, faction: Faction.Id, is_player: bool, enemy_direction: Vector3) -> SquadBuilder:
	return SquadBuilder.new().named(squad_name).of_faction(faction) \
		.player_controlled(is_player).facing(enemy_direction).with_size(squad_size)


## Zeigt einen Hinweis und wartet, bis die Wegfindung berechnet ist.
func _wait_for_navigation() -> void:
	if not _nav_region.is_nav_ready:
		_status_label.text = "Wegfindung wird berechnet …"
		_status_label.visible = true
		await _nav_region.nav_ready
	_status_label.visible = false


## Stellt jeden Gegner-Trupp direkt auf seine Startplätze: Deckungssuche wie
## bei einem Marschbefehl, dann wird jeder Soldat sofort an sein Ziel gesetzt
## (Anfangsaufstellung, kein Befehl, daher ohne [CommandInvoker] und ohne Meldung).
func _place_enemies_in_trench(enemies: Dictionary) -> void:
	for squad: Squad in enemies:
		var spec: Array = enemies[squad]
		squad.execute_move(spec[0], spec[1], true)
		for soldier in squad.alive_soldiers():
			soldier.settle_at_destination()
