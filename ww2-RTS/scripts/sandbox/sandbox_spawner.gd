class_name SandboxSpawner
extends Node
## Testmap: setzt Trupps und Panzer beider Parteien per Klick auf die Karte ab.
##
## Ablauf: Das [SandboxPanel] "bewaffnet" den Spawner mit Partei und Typ
## ([method arm]); der nächste Linksklick in die Welt stellt die Einheit dort
## sofort auf (ohne Kosten, Höchstzahl und Lieferzeit). Shift + Klick behält
## die Wahl für weitere Einheiten, Rechtsklick oder Esc bricht ab.
##
## Dazu die Schalter der Testmap: Gegner-KI ([EnemyCommander] anhalten und
## fortsetzen), Nebel des Krieges und Neustart der Karte.
##
## Entwurfsmuster: [b]Facade[/b] vor [ReinforcementManager] (baut die
## Einheiten), [EnemyCommander] und [FogOfWar]; die Leiste kennt nur diese
## Klasse. Der Knoten muss im Baum hinter dem [PlayerController] liegen
## (z. B. als Kind von [GameSetup]), damit er Klicks vor ihm bekommt.

## Partei und Typ für den nächsten Klick haben sich geändert
## ([param type_id] leer = nichts gewählt).
signal armed_changed(faction: Faction.Id, type_id: StringName)
## Eine Einheit wurde abgesetzt ([Squad] oder [Tank]).
signal unit_spawned(unit: Node3D)

## Verstärkungssystem, das die Einheiten baut.
var _reinforcements: ReinforcementManager
## Partei des Spielers (deren Einheiten blicken nach Norden, die anderen nach Süden).
var _player_faction: Faction.Id
## Gegner-KI oder [code]null[/code].
var _commander: EnemyCommander
## Nebel des Krieges oder [code]null[/code].
var _fog: FogOfWar
## Strahltests von der Maus auf den Boden.
var _raycaster: ScreenRaycaster
## Gewählte Partei und Typ ([code]&""[/code] = nichts gewählt).
var _armed_faction: Faction.Id = Faction.Id.GERMAN
var _armed_type: StringName = &""


## Erzeugt den Spawner für [param reinforcements]. [param commander] und
## [param fog] dürfen [code]null[/code] sein.
func _init(reinforcements: ReinforcementManager, player_faction: Faction.Id, commander: EnemyCommander = null, fog: FogOfWar = null) -> void:
	_reinforcements = reinforcements
	_player_faction = player_faction
	_commander = commander
	_fog = fog
	name = "SandboxSpawner"


## Erzeugt den Strahldienst.
func _ready() -> void:
	_raycaster = ScreenRaycaster.new(get_viewport())


## Wählt [param type_id] (Trupp- oder Panzertyp) der Partei [param faction]
## für den nächsten Klick. Dieselbe Wahl noch einmal hebt sie auf.
func arm(faction: Faction.Id, type_id: StringName) -> void:
	if is_armed() and faction == _armed_faction and type_id == _armed_type:
		disarm()
		return
	assert(can_spawn(faction, type_id), "%s gibt es nicht für Partei %d" % [type_id, faction])
	_armed_faction = faction
	_armed_type = type_id
	armed_changed.emit(faction, type_id)


## Hebt die Wahl auf.
func disarm() -> void:
	if not is_armed():
		return
	_armed_type = &""
	armed_changed.emit(_armed_faction, _armed_type)


## Liefert [code]true[/code], wenn ein Typ für den nächsten Klick gewählt ist.
func is_armed() -> bool:
	return _armed_type != &""


## Liefert die gewählte Partei (nur sinnvoll, wenn [method is_armed]).
func get_armed_faction() -> Faction.Id:
	return _armed_faction


## Liefert den gewählten Typ ([code]&""[/code] = keiner).
func get_armed_type() -> StringName:
	return _armed_type


## Liefert [code]true[/code], wenn [param faction] [param type_id] absetzen
## kann: jeder Trupptyp, Panzer nur aus dem Katalog der Partei.
static func can_spawn(faction: Faction.Id, type_id: StringName) -> bool:
	if TankTypes.has_type(type_id):
		return TankTypes.get_type(type_id).faction == faction
	return SquadTypes.has_type(type_id)


## Stellt sofort eine Einheit [param type_id] für [param faction] bei
## [param position] auf und liefert sie ([Squad] oder [Tank]). Einheiten des
## Spielers blicken nach Norden, die anderen nach Süden.
func spawn(faction: Faction.Id, type_id: StringName, position: Vector3) -> Node3D:
	var facing := GameSetup.NORTH if faction == _player_faction else GameSetup.SOUTH
	var unit: Node3D
	if TankTypes.has_type(type_id):
		unit = _reinforcements.spawn_tank_now(faction, type_id, position, facing)
	else:
		unit = _reinforcements.spawn_now(faction, type_id, position, facing)
	unit_spawned.emit(unit)
	return unit


## Schaltet die Gegner-KI ein oder aus. Sie übernimmt alle nicht vom Spieler
## gesteuerten Einheiten, auch die schon abgesetzten.
func set_enemy_ai(enabled: bool) -> void:
	if _commander == null or enabled == is_enemy_ai_enabled():
		return
	if enabled:
		_commander.start()
	else:
		_commander.stop()


## Liefert [code]true[/code], wenn die Gegner-KI läuft.
func is_enemy_ai_enabled() -> bool:
	return _commander != null and _commander.is_running()


## Liefert [code]true[/code], wenn es eine Gegner-KI gibt.
func has_enemy_ai() -> bool:
	return _commander != null


## Schaltet den Nebel des Krieges ein oder aus.
func set_fog_enabled(enabled: bool) -> void:
	if _fog:
		_fog.set_enabled(enabled)


## Liefert [code]true[/code], wenn der Nebel des Krieges aktiv ist.
func is_fog_enabled() -> bool:
	return _fog != null and _fog.is_enabled()


## Lädt die Testmap neu (alle Einheiten weg).
func restart() -> void:
	get_tree().reload_current_scene.call_deferred()


## Linksklick setzt die gewählte Einheit ab (Shift: Wahl bleibt),
## Rechtsklick oder Esc hebt die Wahl auf.
func _unhandled_input(event: InputEvent) -> void:
	if not is_armed():
		return
	var button := event as InputEventMouseButton
	if button and button.pressed:
		if button.button_index == MOUSE_BUTTON_LEFT and not button.ctrl_pressed:
			_spawn_at_screen(button.position)
			if not button.shift_pressed:
				disarm()
			get_viewport().set_input_as_handled()
		elif button.button_index == MOUSE_BUTTON_RIGHT:
			disarm()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"cancel_order"):
		disarm()
		get_viewport().set_input_as_handled()


## Setzt die gewählte Einheit dort ab, wo [param screen_pos] den Boden trifft.
func _spawn_at_screen(screen_pos: Vector2) -> void:
	var hit := _raycaster.cast(screen_pos, PhysicsLayers.WORLD)
	if hit.is_hit:
		spawn(_armed_faction, _armed_type, hit.position)
