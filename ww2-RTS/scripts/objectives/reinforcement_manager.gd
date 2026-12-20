class_name ReinforcementManager
extends Node
## Verstärkungssystem: Nachschubpunkte aus gehaltenen Flaggen, Anfordern von
## Trupps und ihr Eintreffen an den Verstärkungspunkten der Partei.
##
## Regeln (Spielwerte, nach eigenem Ermessen, siehe Exporte):
## - Jede Partei erhält je gehaltener Flagge [member points_per_flag]
##   Punkte pro Sekunde, dazu einen kleinen Grundnachschub
##   [member base_points_per_second], damit eine Seite ohne Flagge nicht
##   endgültig festsitzt. Höchstens [member max_points] Punkte.
## - Ein Trupp kostet die Punkte seines Typs ([member SquadType.cost]) und
##   trifft nach [member delivery_time] Sekunden am nächsten
##   Verstärkungspunkt ein (abwechselnd; stehen dort noch Soldaten, weiter hinten).
## - Je Partei höchstens [member max_squads] Trupps zugleich (lebende und
##   angeforderte), damit die Schlacht übersichtlich und flüssig bleibt.
## - Neue Trupps kommen mit vollem Granatenvorrat (Truppbeschreibung:
##   "Wiederauffüllung über neue Anforderung").
##
## Entwurfsmuster: [b]Observer[/b]. Oberfläche ([ReinforcementPanel]) und
## Gegner-KI ([EnemyCommander]) hören auf [signal points_changed],
## [signal queue_changed] und [signal squad_arrived]; Audio hört auf
## [signal GameEvents.reinforcement_requested], [signal GameEvents.reinforcement_arrived]
## und [signal GameEvents.reinforcement_denied]. Trupps baut der
## [SquadBuilder] (Builder) mit dem [SquadType] (Flyweight).

## Der Punktestand einer Partei hat sich geändert.
signal points_changed(faction: Faction.Id, points: float)
## Die Warteschlange einer Partei hat sich geändert.
signal queue_changed(faction: Faction.Id)
## Ein Trupp ist eingetroffen (auch die Starttrupps).
signal squad_arrived(squad: Squad)

## Gründe, aus denen eine Anforderung nicht möglich ist.
const OK: StringName = &""
const NOT_ENOUGH_POINTS: StringName = &"points"
const SQUAD_LIMIT: StringName = &"limit"
const NO_SPAWN: StringName = &"spawn"

## Punkte je Sekunde und gehaltener Flagge.
@export var points_per_flag: float = 1.25
## Grundnachschub je Sekunde, auch ohne Flagge.
@export var base_points_per_second: float = 0.5
## Punkte zu Beginn der Runde.
@export var start_points: float = 0.0
## Höchststand der Punkte.
@export var max_points: float = 1000.0
## Sekunden von der Anforderung bis zum Eintreffen.
@export var delivery_time: float = 15.0
## Höchstzahl gleichzeitiger Trupps je Partei (lebende und angeforderte).
@export var max_squads: int = 6

## Versatz (m) nach hinten, wenn am Verstärkungspunkt noch Soldaten stehen.
const CROWD_OFFSET: float = 14.0
## Höchstzahl der Reihen nach hinten.
const MAX_CROWD_ROWS: int = 5
## So nah (m) darf beim Eintreffen kein Soldat am Aufstellungsort stehen.
const CLEAR_DISTANCE: float = 9.0

## Partei des Spielers (deren Trupps steuert der Spieler).
var _player_faction: Faction.Id = Faction.Id.GERMAN
## Knoten, unter dem die Trupps angelegt werden.
var _units_root: Node3D
## Punkte je Partei.
var _points: Dictionary = {}
## Angeforderte Trupps: je Eintrag {faction, type, time_left}.
var _queue: Array[Dictionary] = []
## Verstärkungspunkte je Partei: Array aus [Position, Blickrichtung].
var _spawns: Dictionary = {}
## Laufende Nummer des nächsten Verstärkungspunkts je Partei.
var _spawn_turn: Dictionary = {}
## Laufende Truppnummern je Partei und Typ (für die Namen).
var _numbers: Dictionary = {}



## Legt Partei des Spielers und Knoten für die Trupps fest (vor dem Einfügen).
func setup(units_root: Node3D, player_faction: Faction.Id) -> void:
	_units_root = units_root
	_player_faction = player_faction
	for faction: Faction.Id in [Faction.Id.GERMAN, Faction.Id.SOVIET]:
		_points[faction] = start_points
		_spawn_turn[faction] = 0


## Setzt die Verstärkungspunkte von [param faction]: je Punkt
## [code][Position, Blickrichtung zum Feind][/code].
func set_spawn_points(faction: Faction.Id, points: Array) -> void:
	_spawns[faction] = points


## Liefert die Punkte von [param faction].
func get_points(faction: Faction.Id) -> float:
	return _points.get(faction, 0.0)


## Schreibt [param faction] [param amount] Punkte gut (z. B. für Tests).
func add_points(faction: Faction.Id, amount: float) -> void:
	_points[faction] = clampf(get_points(faction) + amount, 0.0, max_points)
	points_changed.emit(faction, _points[faction])


## Liefert den aktuellen Nachschub von [param faction] in Punkten je Sekunde.
func get_income(faction: Faction.Id) -> float:
	return base_points_per_second + points_per_flag * _flags_held(faction)


## Liefert die Zahl der Trupps von [param faction]: lebende und angeforderte.
func squad_count(faction: Faction.Id) -> int:
	var count := 0
	for squad in SquadRegistry.get_squads_of(faction):
		if squad.get_alive_strength() > 0:
			count += 1
	return count + pending_count(faction)


## Liefert die Zahl der angeforderten, noch nicht eingetroffenen Trupps.
func pending_count(faction: Faction.Id) -> int:
	var count := 0
	for entry in _queue:
		if entry["faction"] == faction:
			count += 1
	return count


## Liefert die Warteschlange von [param faction]: je Eintrag
## {type: SquadType, time_left: float}, zuerst eintreffend zuerst.
func get_queue(faction: Faction.Id) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in _queue:
		if entry["faction"] == faction:
			result.append({"type": entry["type"], "time_left": entry["time_left"]})
	return result


## Liefert, warum [param faction] [param type_id] jetzt nicht anfordern kann,
## oder [constant OK].
func check_request(faction: Faction.Id, type_id: StringName) -> StringName:
	if not _has_spawn(faction):
		return NO_SPAWN
	if squad_count(faction) >= max_squads:
		return SQUAD_LIMIT
	if get_points(faction) < SquadTypes.get_type(type_id).cost:
		return NOT_ENOUGH_POINTS
	return OK


## Fordert für [param faction] einen Trupp vom Typ [param type_id] an. Bei
## Erfolg werden die Punkte abgezogen und [code]true[/code] geliefert, sonst
## [signal GameEvents.reinforcement_denied] gemeldet.
func request(faction: Faction.Id, type_id: StringName) -> bool:
	if check_request(faction, type_id) != OK:
		GameEvents.reinforcement_denied.emit(type_id, faction)
		return false
	var type := SquadTypes.get_type(type_id)
	add_points(faction, -type.cost)
	_queue.append({"faction": faction, "type": type, "time_left": delivery_time})
	queue_changed.emit(faction)
	GameEvents.reinforcement_requested.emit(type_id, faction)
	return true


## Liefert [code]true[/code], wenn [param faction] ohne lebende Soldaten noch
## weiterkämpfen kann: Trupps sind unterwegs oder ein Trupp ist bezahlbar.
func can_recover(faction: Faction.Id) -> bool:
	return pending_count(faction) > 0 or get_points(faction) >= SquadTypes.cheapest_cost()


## Stellt sofort einen Trupp vom Typ [param type_id] für [param faction] bei
## [param position] mit Blick [param facing] auf (Starttrupps) und liefert ihn.
func spawn_now(faction: Faction.Id, type_id: StringName, position: Vector3, facing: Vector3) -> Squad:
	var type := SquadTypes.get_type(type_id)
	var squad := SquadBuilder.new().named(_next_name(faction, type_id)).of_faction(faction) \
		.player_controlled(faction == _player_faction).facing(facing).of_type(type) \
		.at(position).build(_units_root)
	squad_arrived.emit(squad)
	return squad


## Zählt Punkte und lässt angeforderte Trupps eintreffen.
func _physics_process(delta: float) -> void:
	for faction: Faction.Id in _points:
		var before := floorf(get_points(faction))
		_points[faction] = minf(get_points(faction) + get_income(faction) * delta, max_points)
		if floorf(_points[faction]) != before:
			points_changed.emit(faction, _points[faction])
	var arrived: Array[Dictionary] = []
	for entry in _queue:
		entry["time_left"] = maxf(0.0, entry["time_left"] - delta)
		if entry["time_left"] <= 0.0:
			arrived.append(entry)
	for entry in arrived:
		_queue.erase(entry)
		_deliver(entry["faction"], entry["type"])
		queue_changed.emit(entry["faction"])


## Lässt einen Trupp am nächsten Verstärkungspunkt eintreffen.
func _deliver(faction: Faction.Id, type: SquadType) -> void:
	var spawns: Array = _spawns[faction]
	var index: int = _spawn_turn[faction] % spawns.size()
	_spawn_turn[faction] += 1
	var position: Vector3 = spawns[index][0]
	var facing: Vector3 = spawns[index][1]
	position = _free_spot(position, facing)
	var squad := spawn_now(faction, type.id, position, facing)
	GameEvents.reinforcement_arrived.emit(squad, position)


## Liefert den ersten Ort ab [param position] nach hinten (gegen
## [param facing], in Schritten von [constant CROWD_OFFSET]), an dem kein
## Soldat näher als [constant CLEAR_DISTANCE] steht.
func _free_spot(position: Vector3, facing: Vector3) -> Vector3:
	for row in MAX_CROWD_ROWS:
		var candidate := position - facing * CROWD_OFFSET * row
		if not _occupied(candidate):
			return candidate
	return position


## Liefert [code]true[/code], wenn ein lebender Soldat nahe [param point] steht.
func _occupied(point: Vector3) -> bool:
	for squad in SquadRegistry.get_all():
		for soldier in squad.alive_soldiers():
			if Vector2(soldier.global_position.x - point.x, soldier.global_position.z - point.z).length() < CLEAR_DISTANCE:
				return true
	return false


## Liefert [code]true[/code], wenn [param faction] Verstärkungspunkte hat.
func _has_spawn(faction: Faction.Id) -> bool:
	return _spawns.has(faction) and not (_spawns[faction] as Array).is_empty()


## Liefert den nächsten Truppnamen, z. B. "2. Sturmtrupp".
func _next_name(faction: Faction.Id, type_id: StringName) -> String:
	var key := "%d:%s" % [faction, type_id]
	_numbers[key] = int(_numbers.get(key, 0)) + 1
	return "%d. %s" % [_numbers[key], FactionFactory.for_faction(faction).squad_name_for(type_id)]


## Zählt die Flaggen, die [param faction] hält.
func _flags_held(faction: Faction.Id) -> int:
	var count := 0
	for node in get_tree().get_nodes_in_group(&"capture_points"):
		var point := node as CapturePoint
		if point and point.get_owner_faction() == faction:
			count += 1
	return count
