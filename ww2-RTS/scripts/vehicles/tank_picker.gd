class_name TankPicker
extends RefCounted
## Findet Panzer und gegnerische Trupps unter dem Mauszeiger oder in einem
## Auswahlrahmen.
##
## Einzelverantwortung (SRP) wie beim [UnitPicker] der Trupps: reine Abfrage
## von Bildschirm zu Spielwelt, ohne die Auswahl zu verändern.

## Mindestabstand in Pixeln, in dem ein Klick einen Panzer trifft; größer,
## wenn der Panzer auf dem Bildschirm größer ist.
const MIN_PICK_RADIUS_PX: float = 26.0
## Höchster Bildschirmabstand in Pixeln, in dem ein Klick einen Soldaten trifft.
const SOLDIER_PICK_RADIUS_PX: float = 22.0

## Viewport, dessen Kamera verwendet wird.
var _viewport: Viewport


## Erzeugt den Picker für [param viewport].
func _init(viewport: Viewport) -> void:
	_viewport = viewport


## Liefert alle fahrbereiten Panzer des Spielers.
func player_tanks() -> Array[Tank]:
	var result: Array[Tank] = []
	for node in _viewport.get_tree().get_nodes_in_group(Tank.GROUP):
		var tank := node as Tank
		if tank and tank.is_alive() and tank.is_player_controlled():
			result.append(tank)
	return result


## Liefert alle fahrbereiten Panzer, die nicht zur Partei [param faction] gehören.
func enemy_tanks(faction: Faction.Id) -> Array[Tank]:
	var result: Array[Tank] = []
	for node in _viewport.get_tree().get_nodes_in_group(Tank.GROUP):
		var tank := node as Tank
		if tank and tank.is_alive() and tank.get_faction() != faction:
			result.append(tank)
	return result


## Liefert den Panzer des Spielers unter [param screen_pos] oder [code]null[/code].
func player_tank_at(screen_pos: Vector2) -> Tank:
	return _nearest(screen_pos, player_tanks())


## Liefert den gegnerischen Panzer (aus Sicht der Partei [param faction])
## unter [param screen_pos] oder [code]null[/code].
func enemy_tank_at(screen_pos: Vector2, faction: Faction.Id) -> Tank:
	return _nearest(screen_pos, enemy_tanks(faction))


## Liefert die Panzer des Spielers, deren Mitte im Bildschirmrechteck [param rect] liegt.
func player_tanks_in_rect(rect: Rect2) -> Array[Tank]:
	var result: Array[Tank] = []
	var camera := _viewport.get_camera_3d()
	if camera == null:
		return result
	for tank in player_tanks():
		var point := tank.get_aim_point()
		if not camera.is_position_behind(point) and rect.has_point(camera.unproject_position(point)):
			result.append(tank)
	return result


## Liefert den gegnerischen Trupp (aus Sicht der Partei [param faction]),
## dessen aufgeklärter Soldat [param screen_pos] am nächsten ist, oder
## [code]null[/code]. Aufgeklärt heißt: Ein Trupp oder ein Panzer der Partei
## sieht ihn gerade (Nebel des Krieges).
func enemy_squad_at(screen_pos: Vector2, faction: Faction.Id) -> Squad:
	var camera := _viewport.get_camera_3d()
	if camera == null:
		return null
	var best: Squad = null
	var best_distance := SOLDIER_PICK_RADIUS_PX
	for squad in SquadRegistry.get_squads_of(Faction.opponent_of(faction)):
		for soldier in squad.alive_soldiers():
			var point := LineOfSight.aim_point_of(soldier)
			if camera.is_position_behind(point):
				continue
			var distance := camera.unproject_position(point).distance_to(screen_pos)
			if distance < best_distance and _is_known(soldier, faction):
				best_distance = distance
				best = squad
	return best


## Liefert aus [param tanks] den Panzer, dessen Mitte [param screen_pos] am
## nächsten liegt (innerhalb seines Bildschirmradius), oder [code]null[/code].
func _nearest(screen_pos: Vector2, tanks: Array[Tank]) -> Tank:
	var camera := _viewport.get_camera_3d()
	if camera == null:
		return null
	var best: Tank = null
	var best_distance := INF
	for tank in tanks:
		var center := tank.get_aim_point()
		if camera.is_position_behind(center):
			continue
		var on_screen := camera.unproject_position(center)
		var edge := camera.unproject_position(center + camera.global_basis.x * tank.get_bounding_radius())
		var distance := on_screen.distance_to(screen_pos)
		if distance <= maxf(on_screen.distance_to(edge), MIN_PICK_RADIUS_PX) and distance < best_distance:
			best_distance = distance
			best = tank
	return best


## Liefert [code]true[/code], wenn die Partei [param faction] den Soldaten
## [param soldier] gerade sieht (ein Trupp oder ein eigener Panzer).
func _is_known(soldier: Soldier, faction: Faction.Id) -> bool:
	if VisionService.is_known_to_faction(soldier, faction):
		return true
	var now := VisionService.now()
	for node in _viewport.get_tree().get_nodes_in_group(Tank.GROUP):
		var tank := node as Tank
		if tank and tank.get_faction() == faction and tank.get_observer().get_knowledge().is_current(soldier, now):
			return true
	return false
