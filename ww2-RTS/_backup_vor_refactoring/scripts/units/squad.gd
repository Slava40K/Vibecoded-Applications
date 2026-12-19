class_name Squad
extends Node3D
## Ein Trupp aus 8 bis 12 Soldaten. Nimmt Befehle entgegen und verteilt sie
## auf die Soldaten: Formation im offenen Gelände oder automatisch die besten
## freien Deckungspunkte in der Nähe des Zielpunkts.

## Radius um den Zielpunkt, in dem nach Deckung gesucht wird (Meter).
const COVER_SEARCH_RADIUS: float = 14.0
const FORMATION_SPACING: float = 2.5
const FORMATION_MAX_COLUMNS: int = 6

var squad_name: String = ""
var faction: Soldier.Faction = Soldier.Faction.GERMAN
var is_player: bool = false
## Grobe Richtung, in der der Feind steht. Später durch echte Feindkenntnis ersetzt.
var enemy_direction: Vector3 = Vector3.FORWARD
var soldiers: Array[Soldier] = []


func setup(p_name: String, p_faction: Soldier.Faction, p_is_player: bool, p_enemy_direction: Vector3) -> void:
	squad_name = p_name
	faction = p_faction
	is_player = p_is_player
	enemy_direction = p_enemy_direction.normalized()
	name = p_name.replace(" ", "_").replace(".", "")
	add_to_group(&"squads")


## Erzeugt die Soldaten in Formation um center. Rolle: 1. Truppführer, 2. MG-Schütze, Rest Schützen.
func spawn_soldiers(count: int, center: Vector3, facing: Vector3) -> void:
	var slots := _formation_slots(center, facing, count, false)
	for i in count:
		var s := Soldier.new()
		s.faction = faction
		s.squad = self
		s.role = Soldier.Role.LEADER if i == 0 else (Soldier.Role.MACHINE_GUNNER if i == 1 else Soldier.Role.RIFLEMAN)
		s.name = "Soldat%d" % (i + 1)
		s.position = slots[i]
		s.rotation.y = atan2(-facing.x, -facing.z)
		add_child(s)
		soldiers.append(s)


func alive_soldiers() -> Array[Soldier]:
	var result: Array[Soldier] = []
	for s in soldiers:
		if is_instance_valid(s) and s.is_alive():
			result.append(s)
	return result


func get_center() -> Vector3:
	var members := alive_soldiers()
	if members.is_empty():
		return global_position
	var sum := Vector3.ZERO
	for s in members:
		sum += s.global_position
	return sum / members.size()


func set_selected(value: bool) -> void:
	for s in alive_soldiers():
		s.set_selected(value)


func order_stance(value: int) -> void:
	for s in alive_soldiers():
		s.set_stance_override(value)


## Bewegungsbefehl. use_cover = true: freie Deckungspunkte nahe target werden
## automatisch besetzt, übrige Soldaten gehen in Formation.
func order_move(target: Vector3, facing: Vector3, use_cover: bool = true) -> void:
	var members := alive_soldiers()
	if members.is_empty():
		return
	facing.y = 0.0
	facing = facing.normalized() if facing.length_squared() > 0.001 else enemy_direction

	for s in members:
		s.release_cover()

	var remaining: Array[Soldier] = members.duplicate()
	if use_cover:
		var covers := _find_cover_points(target, facing, members.size())
		if not covers.is_empty():
			# Deckungsbefehl: automatische Haltung
			for s in members:
				s.set_stance_override(-1)
		for cp in covers:
			var s := _take_nearest(remaining, cp.global_position)
			s.move_to(cp.global_position, cp.get_facing(), cp)

	if remaining.is_empty():
		return
	var slots := _formation_slots(target, facing, remaining.size(), true)
	for slot in slots:
		var s := _take_nearest(remaining, slot)
		s.move_to(slot, facing)


# ---------------------------------------------------------------- Deckung

## Sucht die besten freien Deckungspunkte: hoher Schutz, Blickrichtung zum Feind, nah am Ziel.
func _find_cover_points(target: Vector3, threat_dir: Vector3, max_count: int) -> Array[CoverPoint]:
	var scored: Array = []
	for node in get_tree().get_nodes_in_group(&"cover_points"):
		var cp := node as CoverPoint
		if cp == null or not cp.is_free():
			continue
		var offset := cp.global_position - target
		offset.y = 0.0
		var dist := offset.length()
		if dist > COVER_SEARCH_RADIUS:
			continue
		var alignment := cp.get_facing().dot(threat_dir)  # 1 = schaut genau zum Feind
		if alignment < -0.3:
			continue  # Deckung auf der falschen Seite
		var score := cp.protection + 0.8 * alignment - 0.04 * dist
		scored.append([score, cp])
	scored.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])

	var result: Array[CoverPoint] = []
	for entry in scored:
		if result.size() >= max_count:
			break
		result.append(entry[1])
	return result


# ---------------------------------------------------------------- Formation

## Reihen quer zur Blickrichtung, die erste Reihe am Zielpunkt, weitere dahinter.
func _formation_slots(center: Vector3, facing: Vector3, count: int, snap_to_nav: bool) -> Array[Vector3]:
	var forward := Vector3(facing.x, 0.0, facing.z).normalized()
	var right := Vector3(-forward.z, 0.0, forward.x)
	var columns := mini(count, FORMATION_MAX_COLUMNS)
	if count > FORMATION_MAX_COLUMNS:
		columns = ceili(count / 2.0)
	var nav_map := get_world_3d().navigation_map
	var nav_ok := snap_to_nav and NavigationServer3D.map_get_iteration_id(nav_map) > 0

	var slots: Array[Vector3] = []
	for i in count:
		var row := i / columns
		var col := i % columns
		var in_row := mini(columns, count - row * columns)
		var lateral := (col - (in_row - 1) / 2.0) * FORMATION_SPACING
		var p := center + right * lateral - forward * row * FORMATION_SPACING
		if nav_ok:
			p = NavigationServer3D.map_get_closest_point(nav_map, p)
		slots.append(p)
	return slots


func _take_nearest(pool: Array[Soldier], pos: Vector3) -> Soldier:
	var best_index := 0
	var best_dist := INF
	for i in pool.size():
		var d := pool[i].global_position.distance_squared_to(pos)
		if d < best_dist:
			best_dist = d
			best_index = i
	var s := pool[best_index]
	pool.remove_at(best_index)
	return s
