extends "res://tests/framework/test_case.gd"
## Grafik-Überarbeitung in der Szene: Die Bausteine (Baum, Zaun, Sandsäcke,
## Haus) behalten Kollision, Gruppen und Deckungspunkte und bekommen ihr
## sichtbares Modell über den Knoten „Visual"; das Gelände streut Bewuchs;
## Einschläge erzeugen Teilchen und räumen sich auf. Spezifikation:
## GRAFIK_UPDATE.md und HANDOFF.md (Verträge „Zerstörbares", „Deckung").

const TREE: PackedScene = preload("res://scenes/environment/tree.tscn")
const FENCE: PackedScene = preload("res://scenes/environment/fence.tscn")
const SANDBAGS: PackedScene = preload("res://scenes/environment/sandbags.tscn")
const HOUSE: PackedScene = preload("res://scenes/environment/house.tscn")
const SMOKE: PackedScene = preload("res://scenes/environment/smoke_column.tscn")

var _nodes: Array[Node] = []


func after_each() -> void:
	for node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()
	await get_tree().physics_frame


## Hängt [param node] an der Stelle [param at] in die Testszene.
func _add(node: Node, at: Vector3 = Vector3.ZERO) -> Node:
	if node is Node3D:
		(node as Node3D).position = at
	add_child(node)
	_nodes.append(node)
	return node


## Flaches Gelände 64 × 64 m: Weg im Westen (x < −20), Feld im Osten (x > 20),
## Krater mit 4 m Radius in der Mitte.
func _terrain() -> Terrain:
	var data := TerrainData.new()
	data.size = 64.0
	data.resolution = 65
	var heights := PackedFloat32Array()
	heights.resize(65 * 65)
	data.heights = heights
	var masks := PackedByteArray()
	for j in 65:
		for i in 65:
			var x := float(i) - 32.0
			var z := float(j) - 32.0
			masks.append(255 if x < -20.0 else 0)
			masks.append(255 if x > 20.0 else 0)
			masks.append(255 if Vector2(x, z).length() < 4.0 else 0)
	data.masks = masks
	var terrain := Terrain.new()
	terrain.data = data
	return _add(terrain) as Terrain


# --- Bausteine -------------------------------------------------------------------

func test_tree_prefab_keeps_its_contract_and_gets_a_model() -> void:
	var tree := _add(TREE.instantiate(), Vector3(100, 0, 50)) as Node3D
	assert_true(tree is Destructible, "Wurzel bleibt ein Destructible")
	assert_true(tree.is_in_group(&"trees"), "Gruppe trees bleibt")
	var collision := tree.get_node_or_null(^"Collision") as CollisionShape3D
	assert_not_null(collision, "CollisionShape3D ist direktes Kind der Wurzel")
	assert_true(collision.shape is CylinderShape3D, "Zylinder wie bisher")
	assert_almost((collision.shape as CylinderShape3D).height, 4.0, 0.001, "Kollision bleibt 4 m hoch")
	var visual := tree.get_node_or_null(^"Visual") as TreeVisual
	assert_not_null(visual, "Knoten Visual mit TreeVisual")
	assert_not_null(visual.mesh, "das Modell ist gebaut")
	assert_true(visual.mesh.get_surface_count() >= 1, "mit mindestens einem Material")
	assert_has(TreeMeshLibrary.Species.values(), visual.species, "gültige Baumart")
	var twin := _add(TREE.instantiate(), Vector3(100, 0, 50)) as Node3D
	var twin_visual := twin.get_node(^"Visual") as TreeVisual
	assert_eq(twin_visual.species, visual.species, "gleiche Stelle, gleiche Baumart")
	assert_eq(twin_visual.mesh, visual.mesh, "und dasselbe geteilte Mesh")


func test_trees_differ_across_the_map() -> void:
	var species: Dictionary = {}
	var meshes: Dictionary = {}
	for i in 40:
		var tree := _add(TREE.instantiate(), Vector3(float(i) * 37.0 - 600.0, 0, float(i % 7) * 53.0)) as Node3D
		var visual := tree.get_node(^"Visual") as TreeVisual
		species[visual.species] = true
		meshes[visual.mesh] = true
	assert_true(species.size() >= 3, "mindestens drei Baumarten unter 40 Bäumen (%d)" % species.size())
	assert_true(meshes.size() >= 6, "mindestens sechs verschiedene Modelle (%d)" % meshes.size())


func test_fence_and_sandbag_prefabs_keep_their_contract() -> void:
	var fence := _add(FENCE.instantiate(), Vector3(20, 0, 5)) as Node3D
	assert_true(fence is Destructible and fence.is_in_group(&"fences"), "Zaun bleibt Destructible in der Gruppe fences")
	var fence_shape := (fence.get_node(^"Collision") as CollisionShape3D).shape as BoxShape3D
	assert_eq(fence_shape.size, Vector3(3, 1.2, 0.15), "Kollision des Zauns unverändert")
	var fence_visual := fence.get_node_or_null(^"Visual") as FenceVisual
	assert_not_null(fence_visual, "Zaun hat ein Visual")
	assert_not_null(fence_visual.mesh, "mit Modell")
	var bags := _add(SANDBAGS.instantiate(), Vector3(30, 0, 5)) as Node3D
	assert_true(bags is StaticBody3D and bags.is_in_group(&"sandbags"), "Sandsäcke bleiben StaticBody3D in der Gruppe sandbags")
	var bag_shape := (bags.get_node(^"Collision") as CollisionShape3D).shape as BoxShape3D
	assert_eq(bag_shape.size, Vector3(3, 0.9, 0.6), "Kollision der Sandsäcke unverändert")
	assert_eq(bags.get_node(^"CoverPoints").get_child_count(), 3, "drei Deckungspunkte wie bisher")
	var bag_visual := bags.get_node_or_null(^"Visual") as SandbagVisual
	assert_not_null(bag_visual, "Sandsäcke haben ein Visual")
	assert_not_null(bag_visual.mesh, "mit Modell")


func test_house_prefab_keeps_collision_and_cover_points() -> void:
	var house := _add(HOUSE.instantiate(), Vector3(200, 0, 200)) as Node3D
	assert_true(house.is_in_group(&"buildings"), "Gruppe buildings bleibt")
	var walls := house.get_node_or_null(^"Walls") as StaticBody3D
	assert_not_null(walls, "Walls bleibt ein StaticBody3D")
	var shapes := 0
	for child in walls.get_children():
		assert_true(child is CollisionShape3D, "unter Walls liegt nur noch Kollision: %s" % child.name)
		shapes += 1
	assert_eq(shapes, 31, "alle 31 Kollisionsquader sind noch da")
	assert_eq(house.get_node(^"CoverPoints").get_child_count(), 8, "acht Deckungspunkte an den Fenstern")
	var visual := house.get_node_or_null(^"Visual") as HouseVisual
	assert_not_null(visual, "Haus hat ein Visual")
	assert_not_null(visual.mesh, "mit Modell")
	assert_not_null(visual.style, "und einer Bauweise")
	assert_has(HouseMeshBuilder.Damage.values(), visual.damage, "gültige Schadensstufe")


## Die gezeichneten Fenster müssen dort sitzen, wo die Soldaten Deckung nehmen.
func test_house_windows_sit_at_the_cover_points() -> void:
	var house := _add(HOUSE.instantiate(), Vector3.ZERO) as Node3D
	var windows: Array[Vector3] = []
	for wall in HouseMeshBuilder.walls():
		for opening in wall.openings:
			if not opening.is_door:
				windows.append(wall.frame() * Vector3(opening.center, 0.0, 0.0))
	for point: Node3D in house.get_node(^"CoverPoints").get_children():
		var nearest := INF
		for window in windows:
			nearest = minf(nearest, Vector2(window.x - point.position.x, window.z - point.position.z).length())
		assert_true(nearest < 0.75, "%s: nächstes Fenster %.2f m entfernt" % [point.name, nearest])
	for window in windows:
		var nearest := INF
		for point: Node3D in house.get_node(^"CoverPoints").get_children():
			nearest = minf(nearest, Vector2(window.x - point.position.x, window.z - point.position.z).length())
		assert_true(nearest < 0.75, "Fenster bei %s hat einen Deckungspunkt" % window)


func test_house_next_to_a_smoke_column_is_a_burnt_ruin() -> void:
	var smoke := SMOKE.instantiate()
	assert_true(smoke.is_in_group(&"smoke_columns"), "Rauchsäule meldet sich in der Gruppe smoke_columns")
	_add(smoke, Vector3(300, 0, 300))
	var burnt := _add(HOUSE.instantiate(), Vector3(303, 0, 300)) as Node3D
	assert_eq((burnt.get_node(^"Visual") as HouseVisual).damage, HouseMeshBuilder.Damage.BURNT, "Haus an der Rauchsäule ist ausgebrannt")
	var far := _add(HOUSE.instantiate(), Vector3(300, 0, 340)) as Node3D
	assert_true((far.get_node(^"Visual") as HouseVisual).damage < HouseMeshBuilder.Damage.BURNT, "ohne Rauch brennt kein Haus aus")


func test_houses_vary_with_their_position() -> void:
	var probe := HouseVisual.new()
	var styles: Dictionary = {}
	var damages: Dictionary = {}
	for i in 60:
		var p := Vector3(float(i) * 41.0 - 900.0, 0.0, float(i % 9) * 67.0 - 200.0)
		styles[HouseStyle.choose(p).name] = true
		var damage := probe.damage_at(p)
		damages[damage] = true
		assert_eq(probe.damage_at(p), damage, "gleiche Stelle, gleicher Schaden")
		assert_true(damage < HouseMeshBuilder.Damage.BURNT, "ohne Rauchsäule keine Brandruine")
	probe.free()
	assert_true(styles.size() >= 4, "mindestens vier Bauweisen unter 60 Häusern (%d)" % styles.size())
	assert_eq(damages.size(), 3, "heile, verwitterte und getroffene Häuser kommen alle vor")


# --- Gelände und Streuung --------------------------------------------------------

func test_terrain_answers_mask_questions() -> void:
	var terrain := _terrain()
	assert_eq(Terrain.find_for(terrain), terrain, "das Gelände findet sich über die Gruppe terrain")
	assert_almost(terrain.mask_at(-30.0, 0.0).r, 1.0, 0.001, "Weg im Westen")
	assert_almost(terrain.mask_at(30.0, 0.0).g, 1.0, 0.001, "Feld im Osten")
	assert_almost(terrain.mask_at(0.0, 0.0).b, 1.0, 0.001, "Krater in der Mitte")
	assert_almost(terrain.mask_at(10.0, 10.0).b, 0.0, 0.001, "daneben kein Krater")
	assert_true(terrain.crater_amount_near(7.0, 0.0, 5.0) > 0.5, "7 m vom Krater: im Umkreis von 5 m liegt Kraterfläche")
	assert_almost(terrain.crater_amount_near(15.0, 15.0, 5.0), 0.0, 0.001, "weit weg: keine")
	assert_false(terrain.has_fine_patch_at(0.0, 0.0), "ohne Grabenkacheln keine feine Kachel")


func test_terrain_spawns_the_ground_scatter() -> void:
	var terrain := _terrain()
	var scatter := terrain.get_node_or_null(^"GroundScatter") as GroundScatter
	assert_not_null(scatter, "das Gelände legt die Streuung selbst an")
	assert_eq(scatter.built_chunk_count(), 0, "ohne Kamera wird noch nichts gebaut")
	scatter.build_around(Vector3(0, 2, 0))
	assert_true(scatter.built_chunk_count() > 0, "um die Kamera entstehen Kacheln")
	assert_eq(scatter.pending_chunk_count(), 0, "build_around baut alles fertig")
	var count := scatter.instance_count()
	assert_true(count > 100, "es wächst etwas (%d Exemplare)" % count)
	for child in scatter.get_children():
		var multimesh := (child as MultiMeshInstance3D).multimesh
		assert_true(multimesh.use_colors and multimesh.use_custom_data,
				"Farbe und Zusatzdaten gemeinsam (der Compatibility-Renderer braucht beide)")
		break
	scatter.clear()
	assert_eq(scatter.built_chunk_count(), 0, "clear gibt alle Kacheln frei")
	scatter.build_around(Vector3(0, 2, 0))
	assert_eq(scatter.instance_count(), count, "gleiche Stelle, gleiche Streuung (reproduzierbar)")
	scatter.build_around(Vector3(5000, 2, 5000))
	assert_eq(scatter.built_chunk_count(), 0, "weit außerhalb der Karte bleibt nichts stehen")


func test_scatter_is_decoration_only() -> void:
	var terrain := _terrain()
	var scatter := terrain.get_node(^"GroundScatter") as GroundScatter
	scatter.build_around(Vector3(0, 2, 0))
	for child in scatter.find_children("*", "", true, false):
		assert_false(child is CollisionObject3D or child is CollisionShape3D, "Streugut hat keine Kollision: %s" % child.name)
		assert_false(child is NavigationObstacle3D, "und beeinflusst die Wegfindung nicht")


func test_scatter_reads_trees_and_buildings() -> void:
	var terrain := _terrain()
	var tree := Node3D.new()
	tree.add_to_group(&"trees")
	_add(tree, Vector3(-10, 0, 10))
	var house := Node3D.new()
	house.add_to_group(&"buildings")
	_add(house, Vector3(10, 0, 10))
	var scatter := terrain.get_node(^"GroundScatter") as GroundScatter
	scatter.setup(terrain)
	scatter.build_around(Vector3(0, 2, 0))
	assert_true(scatter.tree_density_at(-10.0, 10.0) > 0.0, "am Baum ist Wald")
	assert_almost(scatter.tree_density_at(25.0, -25.0), 0.0, 0.001, "weit weg nicht")
	assert_true(scatter._inside_building(10.0, 10.0), "die Hausmitte bleibt frei")
	assert_true(scatter._inside_building(12.5, 13.0), "die ganze Grundfläche bleibt frei")
	assert_false(scatter._inside_building(20.0, 20.0), "neben dem Haus wächst wieder etwas")


# --- Einschläge ------------------------------------------------------------------

func test_impact_spawns_particles_and_cleans_up() -> void:
	var world := _add(Node3D.new()) as Node3D
	var effects := ImpactEffects.new()
	var incoming := Vector3(0.0, -0.1, -1.0).normalized()
	var effect := effects.spawn(world, Vector3(3, 1, -4), Surface.STONE, incoming)
	assert_not_null(effect, "der Einschlag erscheint")
	assert_eq(effect.get_parent(), world, "als direktes Kind der Welt")
	assert_almost(effect.global_position, Vector3(3, 1, -4), 0.001, "am Ort des Treffers")
	var expected := ImpactProfile.for_surface(Surface.STONE).spray_direction(incoming)
	assert_almost(effect.global_basis.y.dot(expected), 1.0, 0.001, "Teilchen sprühen in die Richtung des Profils")
	var systems := 0
	for child in effect.get_children():
		var particles := child as GPUParticles3D
		assert_not_null(particles, "Schichten sind Partikelsysteme")
		assert_true(particles.emitting and particles.one_shot, "ein einmaliger Stoß, bereits gestartet")
		assert_true(particles.lifetime <= ImpactProfile.MAX_LIFETIME, "kurzlebig")
		systems += 1
	assert_true(systems >= 2, "fliegende Teilchen und Wolke")
	assert_eq(effects.active_count(), 1, "ein laufender Einschlag")
	assert_not_null(effects.spawn(world, Vector3.ZERO, &"unbekannt"), "unbekannte Oberfläche: Erdboden-Effekt")
	assert_null(effects.spawn(null, Vector3.ZERO, Surface.GROUND), "ohne Welt kein Effekt und kein Fehler")
	await wait_seconds(ImpactProfile.MAX_LIFETIME + 0.1)
	assert_eq(world.get_child_count(), 0, "alle Einschläge haben sich entfernt")
	assert_eq(effects.active_count(), 0, "keiner läuft mehr")
	effects.free_prototypes()


func test_impacts_share_their_resources() -> void:
	var world := _add(Node3D.new()) as Node3D
	var effects := ImpactEffects.new()
	var a := effects.spawn(world, Vector3.ZERO, Surface.GROUND)
	var b := effects.spawn(world, Vector3(1, 0, 0), Surface.GROUND)
	for i in a.get_child_count():
		var first := a.get_child(i) as GPUParticles3D
		var second := b.get_child(i) as GPUParticles3D
		assert_eq(second.process_material, first.process_material, "Schicht %d: gemeinsames Partikelmaterial" % i)
		assert_eq(second.draw_pass_1, first.draw_pass_1, "Schicht %d: gemeinsames Mesh" % i)
	effects.free_prototypes()
	assert_not_null(effects.spawn(world, Vector3(2, 0, 0), Surface.GROUND), "nach free_prototypes entstehen die Vorlagen neu")
	effects.free_prototypes()


func test_impacts_are_capped() -> void:
	var world := _add(Node3D.new()) as Node3D
	var effects := ImpactEffects.new()
	for i in ImpactEffects.MAX_ACTIVE + 30:
		effects.spawn(world, Vector3(float(i) * 0.2, 0, 0), Surface.GROUND)
	await wait_frames(2)
	assert_true(world.get_child_count() <= ImpactEffects.MAX_ACTIVE, "höchstens MAX_ACTIVE Einschläge gleichzeitig (%d)" % world.get_child_count())
	assert_true(effects.active_count() <= ImpactEffects.MAX_ACTIVE, "die Zählung stimmt damit überein")
	effects.free_prototypes()


func test_far_impacts_show_only_the_cloud() -> void:
	var world := _add(Node3D.new()) as Node3D
	var camera := _add(Camera3D.new(), Vector3(0, 2, 0)) as Camera3D
	camera.make_current()
	var effects := ImpactEffects.new()
	var near := effects.spawn(world, Vector3(0, 0, -20), Surface.EARTH)
	var far := effects.spawn(world, Vector3(0, 0, -ImpactEffects.FAR_DISTANCE - 50.0), Surface.EARTH)
	await wait_frames(2)
	assert_true(near.get_child_count() >= 2, "nah: Teilchen und Wolke")
	assert_true(far.get_child_count() >= 1, "fern: die Wolke bleibt")
	assert_true(far.get_child_count() < near.get_child_count(), "fern: die fliegenden Teilchen entfallen")
	for child in far.get_children():
		assert_true(child.has_meta(&"cloud"), "fern bleibt nur die Wolke: %s" % child.name)
	effects.free_prototypes()


func test_combat_effects_derive_the_bullet_direction() -> void:
	GameEvents.shot_fired.emit(&"kar98k", Vector3(0, 1.4, 0), Vector3.FORWARD, Faction.Id.GERMAN)
	var direction: Vector3 = CombatEffects._incoming_direction(Vector3(0, 1.4, -50))
	assert_almost(direction, Vector3.FORWARD, 0.001, "Richtung von der Mündung zum Einschlag")
	assert_eq(CombatEffects._incoming_direction(Vector3(0, 1.4, -0.2)), Vector3.ZERO, "zu nah an der Mündung: unbekannt")
	await wait_frames(3)
	assert_eq(CombatEffects._incoming_direction(Vector3(0, 1.4, -50)), Vector3.ZERO, "später im Spiel gehört der Einschlag nicht mehr zu diesem Schuss")
	await wait_seconds(0.3)
