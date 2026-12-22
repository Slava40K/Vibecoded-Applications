class_name GameSetup
extends Node
## Stellt die Testkarte auf: je Seite einen Schützentrupp, die Flaggen, die
## Feldquartiere mit ihrer Besatzung, die Spielregeln, das Verstärkungssystem,
## die Anzeigen und die Gegner-KI, dazu den Nebel des Krieges.
##
## Entwurfsmuster: [b]Director[/b] im Muster [b]Builder[/b]. GameSetup legt
## nur fest, [i]was[/i] gebaut wird (Typen, Parteien, Positionen); [i]wie[/i]
## Trupps und Soldaten entstehen, regeln [ReinforcementManager],
## [SquadBuilder] und [FactionFactory].
##
## Positionen kommen aus den Markern der Karte unter [member spawn_points_path]
## (vom "Terrain-Builder" gesetzt, lokale −Z zeigt zum Feind):
## - PlayerSquad1 / EnemySquad1: Starttrupp des Spielers bzw. der KI
## - EnemyPosition1: Grabenplatz der KI (Sammelpunkt beim Rückzug)
## - Flag1, Flag2, Flag3 … (Flaggen A, B, C …; ohne sie die alte "Flag")
## - PlayerReinforcement1/2 …, EnemyReinforcement1/2 …: Verstärkungspunkte
## - PlayerHQ / EnemyHQ: Feldquartier des Spielers bzw. der KI (optional)
## Fehlen sie, gelten die Konstanten unten; ohne HQ-Marker baut GameSetup
## kein Feldquartier (alte Karten bleiben spielbar, die Runde endet dort nur
## durch Vernichtung).
##
## Spielmodus "Feldquartier": Wer das Feldquartier ([FieldHQ]) des Gegners
## einnimmt, gewinnt ([ConquestRules]). Jede gehaltene Flagge bringt Punkte
## ([ReinforcementManager]), mit denen
## Trupps und Panzer angefordert werden ([ReinforcementPanel], die KI kauft
## selbst). Siegpunkte gibt es nicht mehr. Panzer des Spielers steuert der [TankController], der mit dem
## ersten eigenen Panzer von selbst entsteht. Der Nebel des Krieges
## ([TankFogOfWar]) zeigt auch, was die eigenen Panzer sehen.
## Die KI startet erst, wenn die Wegfindung fertig ist.
##
## Konvention: Spieler im Süden (+Z), Gegner im Norden (-Z).
##
## Testmap (Sandbox, [member sandbox_mode]): dieselbe Karte ohne Starttrupps,
## Feldquartiere, Spielregeln und Nachschub; deutsche und sowjetische Einheiten setzt man über
## das [SandboxPanel] per Klick ab ([SandboxSpawner]). Die Szene
## [constant SANDBOX_MAP] erbt die Hauptkarte und schaltet nur diesen Schalter
## ein, Änderungen an der Karte gelten also für beide. F7 wechselt zwischen
## Hauptkarte und Testmap.

## Partei des Spielers; die andere Partei wird zum Gegner.
@export var player_faction: Faction.Id = Faction.Id.GERMAN
## Trupptyp, mit dem beide Seiten beginnen.
@export var start_squad_type: StringName = &"rifle"
## Knoten, unter dem alle Trupps angelegt werden.
@export var units_root_path: NodePath = ^"../Units"
## Wegfindung der Karte.
@export var nav_region_path: NodePath = ^"../Navigation"
## Statuszeile im HUD (z. B. "Wegfindung wird berechnet …").
@export var status_label_path: NodePath = ^"../HUD/Status"
## Knoten mit den Startmarkern der Karte (optional).
@export var spawn_points_path: NodePath = ^"../SpawnPoints"
## Knoten, unter den die Anzeigen kommen.
@export var hud_path: NodePath = ^"../HUD"
## Trupptyp der festen Besatzung an jedem Feldquartier (Kennung aus
## [SquadTypes]; leer = keine Besatzung).
@export var hq_garrison_type: StringName = &"mg"
## Feldquartiere befestigen: langes Haus, Sandsackwälle, MG-Nester und eine
## Panzerabwehrkanone ([HQFortification]). Aus = nur das Modell und die Besatzung.
@export var hq_fortified: bool = true
## Gegner von der KI steuern lassen (aus = Gegner bleiben im Graben).
@export var enemy_ai_enabled: bool = true
## Gegner beginnen im Graben statt am eigenen Startpunkt (EnemySquad1).
## Mit KI ist der Startpunkt fairer: Beide Seiten haben gleich weit zur Mitte.
@export var enemy_start_in_trench: bool = false
## Testmap: keine Starttrupps, keine Feldquartiere, kein Nachschub, Nebel aus;
## Einheiten beider Seiten werden über das [SandboxPanel] gesetzt, die
## Gegner-KI lässt sich dort zuschalten.
@export var sandbox_mode: bool = false

## Szene der Hauptkarte und der Testmap (F7 wechselt).
const MAIN_MAP: String = "res://scenes/maps/test_map.tscn"
const SANDBOX_MAP: String = "res://scenes/maps/sandbox_map.tscn"

## Richtung Norden (zum Gegner aus Spielersicht).
const NORTH: Vector3 = Vector3(0, 0, -1)
## Richtung Süden (zum Spieler aus Gegnersicht).
const SOUTH: Vector3 = Vector3(0, 0, 1)
## Starttrupp des Spielers: Name -> [Marker, Rückfall-Mittelpunkt]. Seit den
## Trupptypen nur noch einer (Schützentrupp, [member start_squad_type]).
const PLAYER_SQUADS: Dictionary = {
	"1. Schützentrupp": ["PlayerSquad1", Vector3(-12, 0, 175)],
}
## Starttrupp der KI: Name -> [Marker Grabenplatz, Marker Startpunkt,
## Rückfall-Grabenziel]. Ohne KI (oder mit [member enemy_start_in_trench])
## beginnt er im Graben.
const ENEMY_SQUADS: Dictionary = {
	"1. Schützentrupp": ["EnemyPosition1", "EnemySquad1", Vector3(-10, 0, -80)],
}
## Namensanfang der Verstärkungspunkte je Seite (dahinter 1, 2, …).
const PLAYER_REINFORCEMENT: String = "PlayerReinforcement"
const ENEMY_REINFORCEMENT: String = "EnemyReinforcement"
## Anfangshaltung der Spieler-Trupps: hockend, damit sie auf offenem Feld
## nicht sofort entdeckt werden.
const PLAYER_START_STANCE: Stance.Id = Stance.Id.CROUCH
## Namensanfang der Flaggenmarker (Flag1, Flag2, …), alter Einzelmarker und
## Rückfallort (Dorfkreuzung).
const FLAG_MARKER_PREFIX: String = "Flag"
const FLAG_MARKER: String = "Flag"
const FLAG_FALLBACK: Vector3 = Vector3(0, 0, 0)
## Höchstzahl der Flaggenmarker, nach denen gesucht wird.
const MAX_FLAGS: int = 9
## Marker der Feldquartiere: des Spielers und der KI (Blickrichtung = lokale
## −Z, zeigt zum Feind).
const PLAYER_HQ_MARKER: String = "PlayerHQ"
const ENEMY_HQ_MARKER: String = "EnemyHQ"

@onready var _units_root: Node3D = get_node(units_root_path)
@onready var _nav_region: NavRegion = get_node(nav_region_path)
@onready var _status_label: Label = get_node(status_label_path)


## Ablauf: einen Frame warten, Nebel des Krieges anlegen, Flaggen,
## Feldquartiere, Verstärkung, Regeln und KI anlegen, Starttrupps und
## Besatzungen aufstellen, auf die Wegfindung warten, dann Anzeigen zeigen
## und die KI starten.
func _ready() -> void:
	# Einen Frame warten, bis die ganze Szene fertig aufgebaut ist.
	await get_tree().process_frame
	if sandbox_mode:
		_build_sandbox()
		return
	add_child(TankFogOfWar.new(player_faction))
	var flags := _build_flags()
	var headquarters := _build_headquarters()
	var reinforcements := _build_reinforcements()
	var rules := _build_rules(reinforcements, headquarters)
	var commander := _build_commander(flags, reinforcements, headquarters)
	_build_player_start(reinforcements)
	_build_enemy_start(reinforcements)
	_build_hq_defenses(headquarters)
	await _wait_for_navigation()
	var hud := get_node(hud_path)
	hud.add_child(ObjectiveHud.new(flags, rules, player_faction, headquarters))
	hud.add_child(ReinforcementPanel.new(reinforcements, player_faction))
	hud.add_child(ReinforcementNotice.new(player_faction))
	if not headquarters.is_empty():
		hud.add_child(HQNotice.new(player_faction))
	if commander:
		commander.start()


## F7: zwischen Hauptkarte und Testmap wechseln.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_sandbox"):
		get_viewport().set_input_as_handled()
		switch_map(get_tree(), not sandbox_mode)


## Lädt die Testmap ([param to_sandbox] wahr) oder die Hauptkarte.
static func switch_map(tree: SceneTree, to_sandbox: bool) -> void:
	tree.change_scene_to_file.call_deferred(SANDBOX_MAP if to_sandbox else MAIN_MAP)


## Testmap: Flaggen (Ziele der KI), Verstärkungssystem ohne Nachschub (nur
## zum sofortigen Absetzen), Gegner-KI (angehalten), Nebel aus; nach der
## Wegfindung kommen Spawner und Bedienleiste.
func _build_sandbox() -> void:
	var fog := TankFogOfWar.new(player_faction)
	fog.set_enabled(false)
	add_child(fog)
	var flags := _build_flags()
	var reinforcements := _build_reinforcements()
	# Kein Nachschub: Die KI soll keine eigenen Trupps kaufen.
	reinforcements.income_rule = FlagIncomeRule.new(0.0, 0.0)
	var commander := _build_commander(flags, reinforcements)
	if commander:
		commander.start_delay = 0.0
	await _wait_for_navigation()
	var spawner := SandboxSpawner.new(reinforcements, player_faction, commander, fog)
	add_child(spawner)
	get_node(hud_path).add_child(SandboxPanel.new(spawner))


## Stellt die Flaggen an den Markern Flag1, Flag2, … auf (Namen A, B, …).
## Gibt es keinen davon, eine einzelne Flagge am Marker "Flag", sonst an
## [constant FLAG_FALLBACK] auf dem Boden.
func _build_flags() -> Array[CapturePoint]:
	var spots: Array[Vector3] = []
	for i in range(1, MAX_FLAGS + 1):
		var marker := _marker("%s%d" % [FLAG_MARKER_PREFIX, i])
		if marker:
			spots.append(marker.global_position)
	if spots.is_empty():
		var single := _marker(FLAG_MARKER)
		spots.append(single.global_position if single else _on_ground(FLAG_FALLBACK))
	var flags: Array[CapturePoint] = []
	for i in spots.size():
		var flag := CapturePoint.new()
		var letter := String.chr(65 + i)  # A, B, C …
		flag.name = "Flag%s" % letter
		flag.display_name = "Flagge %s" % letter if spots.size() > 1 else "Flagge"
		_units_root.get_parent().add_child(flag)
		flag.global_position = spots[i]
		flags.append(flag)
	return flags


## Stellt die Feldquartiere an den Markern [constant PLAYER_HQ_MARKER] und
## [constant ENEMY_HQ_MARKER] auf (jeweils nur, wenn es den Marker gibt) und
## dreht sie in die Blickrichtung des Markers.
func _build_headquarters() -> Array[FieldHQ]:
	var result: Array[FieldHQ] = []
	var sides := [
		[PLAYER_HQ_MARKER, player_faction, NORTH],
		[ENEMY_HQ_MARKER, Faction.opponent_of(player_faction), SOUTH],
	]
	for side: Array in sides:
		var marker := _marker(side[0])
		if marker == null:
			continue
		var hq := FieldHQ.new()
		hq.name = "Field%s" % side[0]  # FieldPlayerHQ, FieldEnemyHQ
		hq.faction = side[1]
		_units_root.get_parent().add_child(hq)
		hq.global_position = marker.global_position
		hq.look_at(hq.global_position + _facing_of(marker, side[2]), Vector3.UP)
		result.append(hq)
	return result


## Stellt an jedem Feldquartier die feste Verteidigung auf
## ([HQDefenseBuilder]): mit [member hq_fortified] die Befestigung (Haus,
## Sandsackwälle, MG-Nester, Panzerabwehrkanone) unter der Wegfindung, dazu
## die Besatzung (Trupptyp [member hq_garrison_type]). Alles schaut in
## Blickrichtung des Feldquartiers.
func _build_hq_defenses(headquarters: Array[FieldHQ]) -> void:
	for hq in headquarters:
		var forward := -hq.global_basis.z
		HQDefenseBuilder.new().for_headquarters(hq).facing(forward) \
			.with_fortification(_nav_region if hq_fortified else null) \
			.with_garrison(hq_garrison_type).build(_units_root)


## Legt das Verstärkungssystem mit den Verstärkungspunkten beider Seiten an.
func _build_reinforcements() -> ReinforcementManager:
	var manager := ReinforcementManager.new()
	manager.name = "Reinforcements"
	manager.setup(_units_root, player_faction)
	var enemy_faction := Faction.opponent_of(player_faction)
	manager.set_spawn_points(player_faction, _spawn_points(PLAYER_REINFORCEMENT, _player_start()[0], _player_start()[1], NORTH))
	manager.set_spawn_points(enemy_faction, _spawn_points(ENEMY_REINFORCEMENT, _enemy_start()[1], _enemy_start()[2], SOUTH))
	add_child(manager)
	return manager


## Liefert die Verstärkungspunkte [param prefix]1, 2, … als
## [code][Position, Blickrichtung][/code]; ohne sie den Startpunkt
## [param start_marker] bzw. [param fallback].
func _spawn_points(prefix: String, start_marker: String, fallback: Vector3, facing: Vector3) -> Array:
	var result: Array = []
	for i in range(1, MAX_FLAGS + 1):
		var marker := _marker("%s%d" % [prefix, i])
		if marker:
			result.append([marker.global_position, _facing_of(marker, facing)])
	if result.is_empty():
		var start := _marker(start_marker)
		result.append([start.global_position if start else _on_ground(fallback), _facing_of(start, facing)])
	return result


## Legt die Spielregeln an: Sieg durch Einnahme eines der
## [param headquarters] oder durch Vernichtung.
func _build_rules(reinforcements: ReinforcementManager, headquarters: Array[FieldHQ]) -> ConquestRules:
	var rules := ConquestRules.new()
	rules.name = "ConquestRules"
	rules.reinforcements = reinforcements
	for hq in headquarters:
		rules.add_headquarters(hq)
	add_child(rules)
	return rules


## Legt die Gegner-KI an: Ziele sind die Flaggen und die
## [param headquarters] (eigenes verteidigen, feindliches angreifen), sie
## kauft Verstärkung und übernimmt alle Trupps ihrer Partei, die eintreffen
## (auch den Starttrupp). Sammelpunkt für den Rückzug ist der Grabenplatz.
func _build_commander(flags: Array[CapturePoint], reinforcements: ReinforcementManager,
		headquarters: Array[FieldHQ] = []) -> EnemyCommander:
	if not enemy_ai_enabled:
		return null
	var commander := EnemyCommander.new()
	commander.name = "EnemyCommander"
	commander.set_objectives(flags)
	var enemy_faction := Faction.opponent_of(player_faction)
	for hq in headquarters:
		if hq.faction == enemy_faction:
			commander.set_own_headquarters(hq)
		else:
			commander.set_enemy_headquarters(hq)
	commander.set_default_rally(_enemy_trench())
	add_child(commander)
	commander.set_reinforcements(reinforcements, Faction.opponent_of(player_faction))
	return commander


## Liefert [param point] auf den Boden gesetzt (Strahl von oben auf die Welt).
func _on_ground(point: Vector3) -> Vector3:
	var space := _units_root.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 200.0, point + Vector3.DOWN * 200.0, PhysicsLayers.WORLD)
	var hit := space.intersect_ray(query)
	return hit.position if hit else point


## Stellt den Starttrupp des Spielers auf (hockend).
func _build_player_start(reinforcements: ReinforcementManager) -> void:
	var marker := _marker(_player_start()[0])
	var center: Vector3 = marker.global_position if marker else _player_start()[1]
	var squad := reinforcements.spawn_now(player_faction, start_squad_type, center, _facing_of(marker, NORTH))
	squad.execute_stance(PLAYER_START_STANCE)  # Anfangszustand, kein Befehl (keine Meldung)


## Stellt den Starttrupp der KI auf: mit KI am Startpunkt, sonst (oder mit
## [member enemy_start_in_trench]) direkt auf den Grabenplätzen.
func _build_enemy_start(reinforcements: ReinforcementManager) -> void:
	var enemy_faction := Faction.opponent_of(player_faction)
	var in_trench := enemy_start_in_trench or not enemy_ai_enabled
	var start_marker := _marker(_enemy_start()[1])
	var trench_marker := _marker(_enemy_start()[0])
	var marker := start_marker if not in_trench and start_marker else trench_marker if trench_marker else start_marker
	var target: Vector3 = marker.global_position if marker else _enemy_start()[2]
	var facing := _facing_of(marker, SOUTH)
	var squad := reinforcements.spawn_now(enemy_faction, start_squad_type, target, facing)
	if in_trench:
		_place_in_cover(squad, target, facing)


## Liefert die Angaben des Starttrupps des Spielers (erster Eintrag von [constant PLAYER_SQUADS]).
func _player_start() -> Array:
	return PLAYER_SQUADS.values()[0]


## Liefert die Angaben des Starttrupps der KI (erster Eintrag von [constant ENEMY_SQUADS]).
func _enemy_start() -> Array:
	return ENEMY_SQUADS.values()[0]


## Liefert den Grabenplatz der KI (Sammelpunkt beim Rückzug).
func _enemy_trench() -> Vector3:
	var marker := _marker(_enemy_start()[0])
	if marker == null:
		marker = _marker(_enemy_start()[1])
	return marker.global_position if marker else _enemy_start()[2]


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


## Zeigt einen Hinweis und wartet, bis die Wegfindung berechnet ist.
func _wait_for_navigation() -> void:
	if not _nav_region.is_nav_ready:
		_status_label.text = "Wegfindung wird berechnet …"
		_status_label.visible = true
		await _nav_region.nav_ready
	_status_label.visible = false


## Stellt [param squad] direkt auf seine Plätze bei [param target]:
## Deckungssuche wie bei einem Marschbefehl, dann wird jeder Soldat sofort an
## sein Ziel gesetzt (Anfangsaufstellung, kein Befehl, daher ohne
## [CommandInvoker] und ohne Meldung).
func _place_in_cover(squad: Squad, target: Vector3, facing: Vector3) -> void:
	squad.execute_move(target, facing, true)
	for soldier in squad.alive_soldiers():
		soldier.settle_at_destination()
