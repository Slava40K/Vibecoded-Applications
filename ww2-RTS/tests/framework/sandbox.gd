extends Node3D
## Kleine Testwelt für Integrationstests: ebener Boden (400 × 400 m), ein einfaches
## Navigationsnetz als Rechteck (kennt keine Hindernisse!) und Fabrikmethoden für
## Trupps, Soldaten, Wände, Bäume, Zäune und Deckungspunkte.
##
## Benutzung in einer Suite:[br]
## [code]sandbox = Sandbox.new(); add_child(sandbox); await sandbox.ready_for_tests()[/code][br]
## und in [code]after_each[/code] [code]sandbox.free()[/code] (meldet die Trupps ab).

const HALF_SIZE: float = 200.0

var _nav_region: NavigationRegion3D


func _ready() -> void:
	name = "Sandbox"
	_build_ground()
	_build_navigation()


## Wartet, bis das Navigationsnetz beim NavigationServer angekommen ist.
func ready_for_tests() -> void:
	var map := get_world_3d().navigation_map
	var probe := Vector3(17, 0, -23)
	# Der NavigationServer gleicht das Netz nebenläufig ab. Mit --fixed-fps laufen
	# Physikschritte ungebremst; 60 Schritte können deshalb zu wenig Echtzeit sein
	# (sporadisch „nicht bereit" im Gesamtlauf, Runde 4). Ab dem 60. Schritt wird
	# deshalb zusätzlich in Echtzeit gewartet (höchstens rund 2 s).
	for i in 600:
		await get_tree().physics_frame
		if NavigationServer3D.map_get_iteration_id(map) != 0 and NavigationServer3D.map_get_closest_point(map, probe).distance_to(probe) < 0.1:
			return
		if i >= 60:
			OS.delay_msec(4)
	push_error("Sandbox: Navigationsnetz nicht bereit")


func _build_ground() -> void:
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	ground.collision_layer = PhysicsLayers.WORLD
	ground.add_to_group(&"ground")
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(HALF_SIZE * 2.0, 1.0, HALF_SIZE * 2.0)
	shape.shape = box
	shape.position.y = -0.5
	ground.add_child(shape)
	add_child(ground)


func _build_navigation() -> void:
	var mesh := NavigationMesh.new()
	var h := HALF_SIZE - 1.0
	mesh.vertices = PackedVector3Array([Vector3(-h, 0, -h), Vector3(h, 0, -h), Vector3(h, 0, h), Vector3(-h, 0, h)])
	mesh.add_polygon(PackedInt32Array([3, 2, 1, 0]))
	_nav_region = NavigationRegion3D.new()
	_nav_region.name = "Navigation"
	_nav_region.navigation_mesh = mesh
	add_child(_nav_region)


## Baut einen Trupp über den echten SquadBuilder.
func spawn_squad(display_name: String, faction: Faction.Id, position: Vector3, enemy_direction: Vector3,
		size: int = 8, player: bool = false, hold_fire: bool = true) -> Squad:
	var squad := SquadBuilder.new().named(display_name).of_faction(faction).player_controlled(player) \
		.facing(enemy_direction).with_size(size).at(position).build(self)
	squad.execute_fire_mode(hold_fire)
	return squad


## Stellt einen Soldaten genau an eine Stelle (und hält ihn dort still).
func place(soldier: Soldier, position: Vector3) -> void:
	soldier.global_position = position
	soldier.velocity = Vector3.ZERO


## Massive Wand (Ebene Welt, Gruppe buildings) mit Mittelpunkt am Boden.
func add_wall(center: Vector3, size: Vector3, group: StringName = &"buildings") -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = PhysicsLayers.WORLD
	body.add_to_group(group)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position.y = size.y / 2.0
	body.add_child(shape)
	add_child(body)
	body.global_position = center
	return body


## Baum (Gruppe trees) oder Zaun (Gruppe fences) als echtes Destructible.
func add_destructible(group: StringName, position: Vector3, size: Vector3 = Vector3(0.5, 6.0, 0.5)) -> Destructible:
	var d := Destructible.new()
	d.add_to_group(group)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position.y = size.y / 2.0
	d.add_child(shape)
	add_child(d)
	d.global_position = position
	return d


## Deckungspunkt, dessen Schutzseite in [param facing] zeigt.
func add_cover(position: Vector3, facing: Vector3, protection: float = 0.6,
		type: CoverPoint.CoverType = CoverPoint.CoverType.LOW) -> CoverPoint:
	var c := CoverPoint.new()
	c.cover_type = type
	c.protection = protection
	add_child(c)
	c.global_position = position
	c.look_at(position + Vector3(facing.x, 0, facing.z), Vector3.UP)
	return c


## Alle Soldaten aller Trupps der Testwelt.
func all_soldiers() -> Array[Soldier]:
	var result: Array[Soldier] = []
	for child in get_children():
		if child is Squad:
			for s in (child as Squad)._soldiers:
				result.append(s)
	return result
