class_name ReinforcementManager
extends Node
## Verstärkungssystem: der Punktestand jeder Seite, Anfordern von Trupps und
## Panzern und ihr Eintreffen an den Verstärkungspunkten der Partei.
##
## Regeln (Spielwerte, nach eigenem Ermessen, siehe Exporte):
## - Es gibt nur diesen einen Punktestand; Siegpunkte gibt es nicht mehr
##   (Entscheidung des Nutzers, 22.12.2026). Den Ertrag je Sekunde berechnet
##   die [member income_rule] (Entwurfsmuster [b]Strategy[/b], Vorgabe
##   [LeadBrakeIncomeRule]): 0,5 Punkte Grundertrag, damit eine Seite ohne
##   Flagge nicht endgültig festsitzt, dazu 1 Punkt je gehaltener Flagge,
##   gebremst bei großem Vorsprung. Höchstens [member max_points] Punkte.
## - Feste Besatzungen ([method Squad.is_garrison], z. B. am Feldquartier)
##   zählen nicht zur Höchstzahl der Trupps.
## - Ein Trupp kostet die Punkte seines Typs ([member SquadType.cost]) und
##   trifft nach [member delivery_time] Sekunden am nächsten
##   Verstärkungspunkt ein (abwechselnd; stehen dort noch Soldaten, weiter hinten).
## - Je Partei höchstens [member max_squads] Trupps zugleich (lebende und
##   angeforderte), damit die Schlacht übersichtlich und flüssig bleibt.
## - Panzer (21.12.2026): Jede Partei fordert die Panzer ihres Katalogs an
##   ([TankTypes], deutsch Panzer III und IV, sowjetisch T-34). Sie kosten
##   [member TankType.cost], treffen nach [member tank_delivery_time]
##   Sekunden am Verstärkungspunkt ein und zählen nicht zu den Trupps, sondern
##   zur eigenen Höchstzahl [member max_tanks]. Panzer des Spielers steuert der
##   [TankController], Panzer der KI der [EnemyCommander].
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
## Ein angeforderter Panzer ist eingetroffen.
signal tank_arrived(tank: Tank)

## Gründe, aus denen eine Anforderung nicht möglich ist.
const OK: StringName = &""
const NOT_ENOUGH_POINTS: StringName = &"points"
const SQUAD_LIMIT: StringName = &"limit"
const NO_SPAWN: StringName = &"spawn"
## Höchstzahl der Panzer erreicht.
const TANK_LIMIT: StringName = &"tank_limit"
## Den Typ gibt es nicht oder nicht für diese Partei (z. B. T-34 für die Deutschen).
const UNKNOWN_TYPE: StringName = &"unknown"

## Punkte zu Beginn der Runde.
@export var start_points: float = 0.0
## Höchststand der Punkte.
@export var max_points: float = 1000.0
## Sekunden von der Anforderung bis zum Eintreffen.
@export var delivery_time: float = 15.0
## Höchstzahl gleichzeitiger Trupps je Partei (lebende und angeforderte).
@export var max_squads: int = 6
## Sekunden von der Anforderung eines Panzers bis zum Eintreffen.
@export var tank_delivery_time: float = 25.0
## Höchstzahl gleichzeitiger Panzer je Partei (fahrbereite und angeforderte).
@export var max_tanks: int = 3

## Versatz (m) nach hinten, wenn am Verstärkungspunkt noch Soldaten stehen.
const CROWD_OFFSET: float = 14.0
## Höchstzahl der Reihen nach hinten.
const MAX_CROWD_ROWS: int = 5
## So nah (m) darf beim Eintreffen kein Soldat am Aufstellungsort stehen.
const CLEAR_DISTANCE: float = 9.0
## So nah (m) darf beim Eintreffen kein Panzer oder Wrack am Aufstellungsort
## stehen (halbe Länge eines Panzers plus Abstand).
const TANK_CLEAR_DISTANCE: float = 12.0

## Regel für den Ertrag je Sekunde (austauschbar, z. B. [FlagIncomeRule] mit
## 0 und 0 für "kein Ertrag" auf der Testmap).
var income_rule: ScoreIncomeRule = LeadBrakeIncomeRule.new()

## Partei des Spielers (deren Trupps steuert der Spieler).
var _player_faction: Faction.Id = Faction.Id.GERMAN
## Knoten, unter dem die Trupps angelegt werden.
var _units_root: Node3D
## Punkte je Partei.
var _points: Dictionary = {}
## Seit Rundenbeginn verdiente Punkte je Partei (ohne Abzug der Ausgaben).
var _earned: Dictionary = {}
## Angeforderte Trupps und Panzer: je Eintrag {faction, type, time_left};
## type ist ein [SquadType] oder ein [TankType].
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
		_earned[faction] = 0.0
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


## Liefert den aktuellen Ertrag von [param faction] in Punkten je Sekunde
## (nach der [member income_rule]; ohne Regel 0).
func get_income(faction: Faction.Id) -> float:
	if income_rule == null:
		return 0.0
	return income_rule.income_per_second(_flags_held(faction), get_lead(faction))


## Liefert die Punkte, die [param faction] seit Rundenbeginn verdient hat
## (der Ertrag über die ganze Runde, nicht der Kontostand, der durch
## Anforderungen sinkt).
func get_earned(faction: Faction.Id) -> float:
	return _earned.get(faction, 0.0)


## Liefert den Vorsprung von [param faction] an verdienten Punkten vor der
## Gegenseite (negativ = Rückstand).
func get_lead(faction: Faction.Id) -> float:
	return get_earned(faction) - get_earned(Faction.opponent_of(faction))


## Liefert die Zahl der Trupps von [param faction]: lebende und angeforderte
## (ohne feste Besatzungen).
func squad_count(faction: Faction.Id) -> int:
	var count := 0
	for squad in SquadRegistry.get_squads_of(faction):
		if squad.get_alive_strength() > 0 and not squad.is_garrison():
			count += 1
	return count + pending_count(faction)


## Liefert die Zahl der angeforderten, noch nicht eingetroffenen Trupps
## (ohne Panzer).
func pending_count(faction: Faction.Id) -> int:
	return _pending_of(faction, false)


## Liefert die Zahl der angeforderten, noch nicht eingetroffenen Panzer.
func pending_tank_count(faction: Faction.Id) -> int:
	return _pending_of(faction, true)


## Liefert die Zahl der Panzer von [param faction]: fahrbereite und angeforderte.
func tank_count(faction: Faction.Id) -> int:
	return alive_tanks(faction).size() + pending_tank_count(faction)


## Liefert die fahrbereiten (nicht zerstörten) Panzer von [param faction].
func alive_tanks(faction: Faction.Id) -> Array[Tank]:
	var result: Array[Tank] = []
	if not is_inside_tree():
		return result
	for node in get_tree().get_nodes_in_group(Tank.GROUP):
		var tank := node as Tank
		if tank and tank.is_alive() and tank.get_faction() == faction:
			result.append(tank)
	return result


## Liefert die Warteschlange von [param faction]: je Eintrag
## {type: SquadType oder TankType, is_tank: bool, time_left: float}, zuerst
## eintreffend zuerst.
func get_queue(faction: Faction.Id) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in _queue:
		if entry["faction"] == faction:
			result.append({"type": entry["type"], "is_tank": entry["type"] is TankType, "time_left": entry["time_left"]})
	return result


## Liefert die Kosten von [param type_id] (Trupp- oder Panzertyp) oder −1,
## wenn es den Typ nicht gibt.
static func cost_of(type_id: StringName) -> int:
	if TankTypes.has_type(type_id):
		return TankTypes.get_type(type_id).cost
	if SquadTypes.has_type(type_id):
		return SquadTypes.get_type(type_id).cost
	return -1


## Liefert, warum [param faction] [param type_id] (Trupp- oder Panzertyp)
## jetzt nicht anfordern kann, oder [constant OK].
func check_request(faction: Faction.Id, type_id: StringName) -> StringName:
	if TankTypes.has_type(type_id):
		return _check_tank_request(faction, TankTypes.get_type(type_id))
	if not SquadTypes.has_type(type_id):
		return UNKNOWN_TYPE
	if not _has_spawn(faction):
		return NO_SPAWN
	if squad_count(faction) >= max_squads:
		return SQUAD_LIMIT
	if get_points(faction) < SquadTypes.get_type(type_id).cost:
		return NOT_ENOUGH_POINTS
	return OK


## Fordert für [param faction] einen Trupp oder Panzer vom Typ [param type_id]
## an. Bei Erfolg werden die Punkte abgezogen und [code]true[/code] geliefert,
## sonst [signal GameEvents.reinforcement_denied] gemeldet.
func request(faction: Faction.Id, type_id: StringName) -> bool:
	if check_request(faction, type_id) != OK:
		GameEvents.reinforcement_denied.emit(type_id, faction)
		return false
	var is_tank := TankTypes.has_type(type_id)
	var type: RefCounted = TankTypes.get_type(type_id) if is_tank else SquadTypes.get_type(type_id)
	add_points(faction, -cost_of(type_id))
	_queue.append({"faction": faction, "type": type, "time_left": tank_delivery_time if is_tank else delivery_time})
	queue_changed.emit(faction)
	GameEvents.reinforcement_requested.emit(type_id, faction)
	return true


## Liefert [code]true[/code], wenn [param faction] ohne lebende Soldaten noch
## weiterkämpfen kann: Trupps oder Panzer sind unterwegs oder ein Trupp ist
## bezahlbar. (Fahrbereite Panzer zählt [ConquestRules] selbst.)
func can_recover(faction: Faction.Id) -> bool:
	return pending_count(faction) + pending_tank_count(faction) > 0 \
		or get_points(faction) >= SquadTypes.cheapest_cost()


## Stellt sofort einen Trupp vom Typ [param type_id] für [param faction] bei
## [param position] mit Blick [param facing] auf (Starttrupps) und liefert ihn.
func spawn_now(faction: Faction.Id, type_id: StringName, position: Vector3, facing: Vector3) -> Squad:
	var type := SquadTypes.get_type(type_id)
	var squad := SquadBuilder.new().named(_next_name(faction, type_id)).of_faction(faction) \
		.player_controlled(faction == _player_faction).facing(facing).of_type(type) \
		.at(position).build(_units_root)
	squad_arrived.emit(squad)
	return squad


## Stellt sofort einen Panzer vom Typ [param type_id] für [param faction] bei
## [param position] (auf den Boden gesetzt) mit Blick [param facing] auf und
## liefert ihn. Panzer des Spielers bekommen ihre Steuerung von selbst
## ([method TankController.ensure_for]).
func spawn_tank_now(faction: Faction.Id, type_id: StringName, position: Vector3, facing: Vector3) -> Tank:
	var type := TankTypes.get_type(type_id)
	assert(type.faction == faction, "%s gehört nicht zur Partei %d" % [type_id, faction])
	var tank := Tank.create(type.kind)
	tank.name = _next_tank_node_name(faction, type_id)
	tank.player_controlled = faction == _player_faction
	# Ort und Richtung vor dem Einhängen setzen, damit der Körper nie am
	# Ursprung steht (siehe PANZER_KAMPF.md).
	var forward := Vector3(facing.x, 0.0, facing.z)
	if forward.length_squared() < 0.001:
		forward = Vector3.FORWARD
	tank.basis = Basis.looking_at(forward.normalized(), Vector3.UP)
	tank.position = _on_ground(position)
	_units_root.add_child(tank)
	tank_arrived.emit(tank)
	return tank


## Zählt Punkte und lässt angeforderte Trupps eintreffen.
func _physics_process(delta: float) -> void:
	# Erst alle Erträge berechnen, dann gutschreiben: Der Vorsprung soll für
	# beide Seiten vom selben Stand ausgehen.
	var gains: Dictionary = {}
	for faction: Faction.Id in _points:
		gains[faction] = get_income(faction) * delta
	for faction: Faction.Id in _points:
		var before := floorf(get_points(faction))
		_earned[faction] = get_earned(faction) + float(gains[faction])
		_points[faction] = minf(get_points(faction) + float(gains[faction]), max_points)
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


## Lässt einen Trupp oder Panzer am nächsten Verstärkungspunkt eintreffen.
func _deliver(faction: Faction.Id, type: RefCounted) -> void:
	var spawns: Array = _spawns[faction]
	var index: int = _spawn_turn[faction] % spawns.size()
	_spawn_turn[faction] += 1
	var position: Vector3 = spawns[index][0]
	var facing: Vector3 = spawns[index][1]
	if type is TankType:
		position = _free_spot(position, facing, TANK_CLEAR_DISTANCE)
		var tank := spawn_tank_now(faction, (type as TankType).id, position, facing)
		GameEvents.tank_reinforcement_arrived.emit(tank, tank.global_position)
		return
	position = _free_spot(position, facing, CLEAR_DISTANCE)
	var squad := spawn_now(faction, (type as SquadType).id, position, facing)
	GameEvents.reinforcement_arrived.emit(squad, position)


## Liefert den ersten Ort ab [param position] nach hinten (gegen
## [param facing], in Schritten von [constant CROWD_OFFSET]), an dem kein
## Soldat näher als [param clearance] und kein Panzer oder Wrack näher als
## [constant TANK_CLEAR_DISTANCE] steht.
func _free_spot(position: Vector3, facing: Vector3, clearance: float) -> Vector3:
	for row in MAX_CROWD_ROWS:
		var candidate := position - facing * CROWD_OFFSET * row
		if not _occupied(candidate, clearance):
			return candidate
	return position


## Liefert [code]true[/code], wenn ein lebender Soldat näher als
## [param clearance] oder ein Panzer (auch ein Wrack) näher als
## [constant TANK_CLEAR_DISTANCE] an [param point] steht.
func _occupied(point: Vector3, clearance: float) -> bool:
	for squad in SquadRegistry.get_all():
		for soldier in squad.alive_soldiers():
			if _flat_distance(soldier.global_position, point) < clearance:
				return true
	for group: StringName in [Tank.GROUP, Tank.WRECK_GROUP]:
		for node in get_tree().get_nodes_in_group(group):
			if node is Node3D and _flat_distance((node as Node3D).global_position, point) < TANK_CLEAR_DISTANCE:
				return true
	return false


## Waagerechter Abstand zweier Punkte.
static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Liefert, warum [param faction] den Panzer [param type] jetzt nicht
## anfordern kann, oder [constant OK].
func _check_tank_request(faction: Faction.Id, type: TankType) -> StringName:
	if type.faction != faction:
		return UNKNOWN_TYPE
	if not _has_spawn(faction):
		return NO_SPAWN
	if tank_count(faction) >= max_tanks:
		return TANK_LIMIT
	if get_points(faction) < type.cost:
		return NOT_ENOUGH_POINTS
	return OK


## Zählt die angeforderten Einträge von [param faction]: Panzer
## ([param tanks] wahr) oder Trupps.
func _pending_of(faction: Faction.Id, tanks: bool) -> int:
	var count := 0
	for entry in _queue:
		if entry["faction"] == faction and (entry["type"] is TankType) == tanks:
			count += 1
	return count


## Liefert [param point] auf den Boden gesetzt (Strahl von oben auf die Welt);
## ohne Treffer [param point] selbst.
func _on_ground(point: Vector3) -> Vector3:
	if not is_inside_tree():
		return point
	var space := get_viewport().find_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 30.0, point + Vector3.DOWN * 30.0, PhysicsLayers.WORLD)
	var hit := space.intersect_ray(query)
	return hit.position if hit else point


## Liefert einen eindeutigen Knotennamen für den nächsten Panzer, z. B.
## "Panzer4_2" (Punkte sind in Knotennamen nicht erlaubt).
func _next_tank_node_name(faction: Faction.Id, type_id: StringName) -> String:
	var key := "%d:tank:%s" % [faction, type_id]
	_numbers[key] = int(_numbers.get(key, 0)) + 1
	return "%s_%d" % [String(type_id).capitalize().replace(" ", ""), _numbers[key]]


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
