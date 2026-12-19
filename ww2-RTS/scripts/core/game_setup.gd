class_name GameSetup
extends Node
## Stellt die Trupps für die Testkarte auf: Spieler hockend im Süden, Gegner
## auf ihren Grabenplätzen, dazu den Nebel des Krieges.
##
## Entwurfsmuster: [b]Director[/b] im Muster [b]Builder[/b]. GameSetup legt
## nur fest, [i]was[/i] gebaut wird (Namen, Parteien, Positionen); [i]wie[/i]
## Trupps und Soldaten entstehen, regeln [SquadBuilder] und [FactionFactory].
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

## Richtung Norden (zum Gegner aus Spielersicht).
const NORTH: Vector3 = Vector3(0, 0, -1)
## Richtung Süden (zum Spieler aus Gegnersicht).
const SOUTH: Vector3 = Vector3(0, 0, 1)
## Startaufstellung der Spieler-Trupps: Name -> Mittelpunkt.
## Abstand zum Feindgraben ca. 255 m (Sichtweiten siehe [VisionConfig]).
const PLAYER_SQUADS: Dictionary = { "1. Trupp": Vector3(-12, 0, 175), "2. Trupp": Vector3(12, 0, 175) }
## Startaufstellung der Gegner-Trupps: Name -> [Mittelpunkt, Grabenziel].
## Die gegnerische Grabenlinie liegt bei z = -80. Die Gegner beginnen direkt
## auf ihren Grabenplätzen: Würden sie erst hineinlaufen, entdeckten sich beide
## Seiten schon beim Start (Sichtweite auf Stehende 400 m, in Deckung 240 m,
## siehe [VisionConfig]).
const ENEMY_SQUADS: Dictionary = {
	"Feind 1": [Vector3(-10, 0, -80), Vector3(-10, 0, -80)],
	"Feind 2": [Vector3(10, 0, -80), Vector3(10, 0, -80)],
}
## Anfangshaltung der Spieler-Trupps: hockend, damit sie auf offenem Feld
## nicht sofort aus dem Feindgraben entdeckt werden.
const PLAYER_START_STANCE: Stance.Id = Stance.Id.CROUCH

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
	_place_enemies_in_trench(_build_enemy_squads())
	await _wait_for_navigation()


## Baut die Spieler-Trupps.
func _build_player_squads() -> void:
	for squad_name: String in PLAYER_SQUADS:
		var squad := _new_builder(squad_name, player_faction, true, NORTH).at(PLAYER_SQUADS[squad_name]).build(_units_root)
		squad.execute_stance(PLAYER_START_STANCE)  # Anfangszustand, kein Befehl (keine Meldung)


## Baut die Gegner-Trupps und liefert sie (Trupp -> Grabenziel).
func _build_enemy_squads() -> Dictionary:
	var result: Dictionary = {}
	var enemy_faction := Faction.opponent_of(player_faction)
	for squad_name: String in ENEMY_SQUADS:
		var spec: Array = ENEMY_SQUADS[squad_name]
		var squad := _new_builder(squad_name, enemy_faction, false, SOUTH).at(spec[0]).build(_units_root)
		result[squad] = spec[1]
	return result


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


## Stellt jeden Gegner-Trupp direkt auf seine Grabenplätze: Deckungssuche wie
## bei einem Marschbefehl, dann wird jeder Soldat sofort an sein Ziel gesetzt
## (Anfangsaufstellung, kein Befehl, daher ohne [CommandInvoker] und ohne Meldung).
func _place_enemies_in_trench(enemies: Dictionary) -> void:
	for squad: Squad in enemies:
		squad.execute_move(enemies[squad], SOUTH, true)
		for soldier in squad.alive_soldiers():
			soldier.settle_at_destination()
