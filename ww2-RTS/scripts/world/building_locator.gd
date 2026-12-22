class_name BuildingLocator
extends RefCounted
## Ermittelt, in welchem Haus (Gruppe [code]buildings[/code]) ein Soldat
## steckt, und gibt Häusern Namen für die Oberfläche, z. B. „Haus Nord bei B“.
##
## Ein Soldat gilt als im Haus, wenn sein bezogener Deckungsplatz zu dem Haus
## gehört oder wenn er innerhalb der Mauern steht (Grundriss aus den
## Kollisionsformen des Hauses). Häuser bewegen sich nicht, deshalb werden
## Grundrisse und Namen einmal berechnet und zwischengespeichert.
##
## Namen: Himmelsrichtung vom nächsten Flaggenpunkt aus (Norden = -Z), oder
## „Haus an Flagge B“, wenn das Haus im Eroberungskreis steht. Tragen zwei
## Häuser denselben Namen, werden sie von West nach Ost durchnummeriert. Ohne
## Flaggen gilt die Richtung von der Kartenmitte aus.

## Gruppe, in der alle Häuser stehen (Vertrag mit "Graphics-Modelling").
const GROUP: StringName = &"buildings"
## Gruppe der Flaggenpunkte ([CapturePoint]).
const FLAG_GROUP: StringName = &"capture_points"
## Wie weit (m) ein Soldat unter dem Hausboden stehen darf und noch als
## drinnen gilt (Gelände ist nicht ganz eben).
const HEIGHT_TOLERANCE: float = 1.5
## Himmelsrichtungen im Uhrzeigersinn, beginnend mit Norden.
const DIRECTIONS: PackedStringArray = ["Nord", "Nordost", "Ost", "Südost", "Süd", "Südwest", "West", "Nordwest"]

## Haus-Instanz-ID -> Grundriss im lokalen Raum des Hauses (AABB).
static var _footprints: Dictionary = {}
## Haus-Instanz-ID -> Name; gilt für die Szene [member _named_scene].
static var _names: Dictionary = {}
## Instanz-ID der Szene, für die [member _names] berechnet wurde.
static var _named_scene: int = 0


## Liefert das Haus, in dem [param soldier] steckt, oder [code]null[/code].
static func building_of(soldier: Soldier) -> Node3D:
	if not is_instance_valid(soldier) or not soldier.is_inside_tree():
		return null
	var cover := soldier.get_current_cover()
	if cover:
		var owner := building_owning(cover)
		if owner:
			return owner
	return building_at(soldier.global_position, soldier.get_tree())


## Liefert das Haus, zu dem [param node] gehört (er selbst oder ein
## Elternknoten in der Gruppe [constant GROUP]), sonst [code]null[/code].
static func building_owning(node: Node) -> Node3D:
	var current := node
	while current:
		if current is Node3D and current.is_in_group(GROUP):
			return current
		current = current.get_parent()
	return null


## Liefert das Haus, dessen Grundriss den Weltpunkt [param point] enthält,
## oder [code]null[/code].
static func building_at(point: Vector3, tree: SceneTree) -> Node3D:
	if tree == null:
		return null
	for node in tree.get_nodes_in_group(GROUP):
		var building := node as Node3D
		if building and contains(building, point):
			return building
	return null


## Liefert [code]true[/code], wenn der Weltpunkt [param point] innerhalb der
## Mauern von [param building] liegt.
static func contains(building: Node3D, point: Vector3) -> bool:
	var box := footprint(building)
	if box.size == Vector3.ZERO:
		return false
	var local := building.global_transform.affine_inverse() * point
	return local.x >= box.position.x and local.x <= box.end.x \
		and local.z >= box.position.z and local.z <= box.end.z \
		and local.y >= box.position.y - HEIGHT_TOLERANCE and local.y <= box.end.y


## Liefert den Grundriss von [param building] im lokalen Raum des Hauses:
## die Hülle aller Kollisionsformen, ersatzweise die der Meshes. Leer, wenn
## das Haus keine hat.
static func footprint(building: Node3D) -> AABB:
	var key := building.get_instance_id()
	if _footprints.has(key):
		return _footprints[key]
	var to_local := building.global_transform.affine_inverse()
	var box := AABB()
	var found := false
	for node in building.find_children("*", "CollisionShape3D", true, false):
		var shape := node as CollisionShape3D
		if shape.shape == null or shape.disabled:
			continue
		var part: AABB = (to_local * shape.global_transform) * shape.shape.get_debug_mesh().get_aabb()
		box = part if not found else box.merge(part)
		found = true
	if not found:
		for node in building.find_children("*", "MeshInstance3D", true, false):
			var mesh := node as MeshInstance3D
			if mesh.mesh == null:
				continue
			var part: AABB = (to_local * mesh.global_transform) * mesh.get_aabb()
			box = part if not found else box.merge(part)
			found = true
	if found:
		_footprints[key] = box
	return box


## Liefert die Weltposition über dem Dach von [param building], an der ein
## Zeichen schweben kann ([param above] Meter über den Mauern).
static func marker_point(building: Node3D, above: float) -> Vector3:
	var box := footprint(building)
	var center := box.get_center()
	return building.global_transform * Vector3(center.x, box.end.y + above, center.z)


## Teilt [param soldiers] nach Häusern auf: Haus -> Array[Soldier]. Wer in
## keinem Haus steckt, fehlt im Ergebnis.
static func group_by_building(soldiers: Array[Soldier]) -> Dictionary:
	var groups: Dictionary = {}
	for soldier in soldiers:
		var building := building_of(soldier)
		if building == null:
			continue
		if not groups.has(building):
			groups[building] = [] as Array[Soldier]
		(groups[building] as Array[Soldier]).append(soldier)
	return groups


## Liefert für die Oberfläche eine Zeile je Haus, in dem Soldaten aus
## [param soldiers] stecken, z. B. „Haus Nord bei B: 3“ (meiste zuerst), und
## „Im Freien: 2“ für die übrigen. Leer, wenn niemand in einem Haus ist.
static func location_lines(soldiers: Array[Soldier]) -> PackedStringArray:
	var lines: PackedStringArray = []
	var groups := group_by_building(soldiers)
	if groups.is_empty():
		return lines
	var buildings: Array = groups.keys()
	buildings.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		var size_a: int = (groups[a] as Array).size()
		var size_b: int = (groups[b] as Array).size()
		return size_a > size_b if size_a != size_b else house_name(a) < house_name(b))
	var inside := 0
	for building: Node3D in buildings:
		var count: int = (groups[building] as Array).size()
		inside += count
		lines.append("%s: %d" % [house_name(building), count])
	if soldiers.size() > inside:
		lines.append("Im Freien: %d" % (soldiers.size() - inside))
	return lines


## Liefert den Namen von [param building] für die Oberfläche, z. B.
## „Haus Nord bei B“ oder „Haus an Flagge A“ (eindeutig auf der Karte).
static func house_name(building: Node3D) -> String:
	if not is_instance_valid(building) or not building.is_inside_tree():
		return "Haus"
	var tree := building.get_tree()
	var scene := tree.current_scene
	var scene_id := scene.get_instance_id() if scene else 0
	var key := building.get_instance_id()
	if scene_id != _named_scene or not _names.has(key):
		_name_all(tree)
		_named_scene = scene_id
	return _names.get(key, "Haus")


## Benennt alle Häuser in [param tree] und nummeriert gleiche Namen von West
## nach Ost durch.
static func _name_all(tree: SceneTree) -> void:
	_names.clear()
	var flags := tree.get_nodes_in_group(FLAG_GROUP)
	var by_name: Dictionary = {}
	for node in tree.get_nodes_in_group(GROUP):
		var building := node as Node3D
		if building == null:
			continue
		var base := _base_name(building, flags)
		if not by_name.has(base):
			by_name[base] = []
		(by_name[base] as Array).append(building)
	for base: String in by_name:
		var same: Array = by_name[base]
		if same.size() == 1:
			_names[(same[0] as Node3D).get_instance_id()] = base
			continue
		same.sort_custom(func(a: Node3D, b: Node3D) -> bool:
			var pa := a.global_position
			var pb := b.global_position
			return pa.x < pb.x if not is_equal_approx(pa.x, pb.x) else pa.z < pb.z)
		for i in same.size():
			_names[(same[i] as Node3D).get_instance_id()] = "%s %d" % [base, i + 1]


## Liefert den Namen ohne Nummer: Richtung vom nächsten Flaggenpunkt aus.
static func _base_name(building: Node3D, flags: Array[Node]) -> String:
	var position := building.global_position
	var nearest: Node3D = null
	var best := INF
	for node in flags:
		var flag := node as Node3D
		if flag == null:
			continue
		var distance := Vector2(flag.global_position.x - position.x, flag.global_position.z - position.z).length()
		if distance < best:
			best = distance
			nearest = flag
	if nearest == null:
		return "Haus " + direction_name(position - Vector3.ZERO)
	var flag_name := String(nearest.get(&"display_name")) if nearest.get(&"display_name") != null else "Flagge"
	var radius: float = nearest.get(&"radius") if nearest.get(&"radius") != null else 0.0
	if best <= radius:
		return "Haus an " + flag_name
	var letter := flag_name.trim_prefix("Flagge").strip_edges()
	var suffix := " bei " + letter if not letter.is_empty() else " bei der Flagge"
	return "Haus " + direction_name(position - nearest.global_position) + suffix


## Liefert die Himmelsrichtung von [param offset] (Norden = -Z, Osten = +X).
static func direction_name(offset: Vector3) -> String:
	var angle := atan2(offset.x, -offset.z)  # 0 = Nord, im Uhrzeigersinn
	var index := wrapi(roundi(angle / (TAU / 8.0)), 0, 8)
	return DIRECTIONS[index]
