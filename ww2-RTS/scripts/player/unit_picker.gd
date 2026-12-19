class_name UnitPicker
extends RefCounted
## Findet Spieler-Trupps und -Soldaten unter dem Mauszeiger oder innerhalb
## eines Auswahlrahmens sowie entdeckte Gegner-Trupps unter dem Mauszeiger.
##
## Einzelverantwortung (SRP): reine Abfrage von Bildschirm zu Spielwelt,
## ohne die Auswahl selbst zu verändern.

## Höchster Bildschirmabstand in Pixeln, in dem ein Klick einen Soldaten trifft.
const PICK_RADIUS_PX: float = 22.0
## Punkt am Soldaten, der auf den Bildschirm projiziert wird (Brusthöhe).
const AIM_OFFSET: Vector3 = Vector3.UP

## Viewport, dessen Kamera verwendet wird.
var _viewport: Viewport


## Erzeugt den Picker für [param viewport].
func _init(viewport: Viewport) -> void:
	_viewport = viewport


## Liefert den Spieler-Trupp, dessen Soldat [param screen_pos] am nächsten
## ist (innerhalb von [constant PICK_RADIUS_PX]), oder [code]null[/code].
func squad_at(screen_pos: Vector2) -> Squad:
	return _nearest_squad(screen_pos, SquadRegistry.get_player_squads())


## Liefert den Spieler-Soldaten, der [param screen_pos] am nächsten ist
## (innerhalb von [constant PICK_RADIUS_PX]), oder [code]null[/code].
func soldier_at(screen_pos: Vector2) -> Soldier:
	var camera := _viewport.get_camera_3d()
	if camera == null:
		return null
	var best: Soldier = null
	var best_distance := PICK_RADIUS_PX
	for squad in SquadRegistry.get_player_squads():
		for soldier in squad.alive_soldiers():
			var point := soldier.global_position + AIM_OFFSET
			if camera.is_position_behind(point):
				continue
			var distance := camera.unproject_position(point).distance_to(screen_pos)
			if distance < best_distance:
				best_distance = distance
				best = soldier
	return best


## Liefert den Trupp der gegnerischen Partei (aus Sicht der Spieler-Trupps)
## unter [param screen_pos] oder [code]null[/code].
func enemy_squad_at(screen_pos: Vector2) -> Squad:
	var player_squads := SquadRegistry.get_player_squads()
	if player_squads.is_empty():
		return null
	var player_faction := player_squads[0].get_faction()
	return _nearest_squad(screen_pos, SquadRegistry.get_squads_of(Faction.opponent_of(player_faction)), player_faction)


## Liefert aus [param squads] den Trupp, dessen lebender Soldat
## [param screen_pos] am nächsten ist, oder [code]null[/code].
## Mit [param seen_by] zählen nur Soldaten, die diese Partei gerade sieht
## (Nebel des Krieges: unentdeckte Gegner lassen sich nicht anklicken).
func _nearest_squad(screen_pos: Vector2, squads: Array[Squad], seen_by: int = -1) -> Squad:
	var camera := _viewport.get_camera_3d()
	if camera == null:
		return null
	var best: Squad = null
	var best_distance := PICK_RADIUS_PX
	for squad in squads:
		for soldier in squad.alive_soldiers():
			if seen_by >= 0 and not VisionService.is_known_to_faction(soldier, seen_by as Faction.Id):
				continue
			var point := soldier.global_position + AIM_OFFSET
			if camera.is_position_behind(point):
				continue
			var distance := camera.unproject_position(point).distance_to(screen_pos)
			if distance < best_distance:
				best_distance = distance
				best = squad
	return best


## Liefert alle Spieler-Trupps, von denen mindestens ein Soldat, der
## Truppbefehlen folgt, im Bildschirmrechteck [param rect] liegt.
func squads_in_rect(rect: Rect2) -> Array[Squad]:
	var result: Array[Squad] = []
	for squad in SquadRegistry.get_player_squads():
		for soldier in squad.attached_soldiers():
			if _is_in_rect(soldier, rect):
				result.append(squad)
				break
	return result


## Liefert die Soldaten aus [param candidates], die im Bildschirmrechteck
## [param rect] liegen.
func soldiers_in_rect(candidates: Array[Soldier], rect: Rect2) -> Array[Soldier]:
	var result: Array[Soldier] = []
	for soldier in candidates:
		if _is_in_rect(soldier, rect):
			result.append(soldier)
	return result


## Liefert [code]true[/code], wenn [param soldier] auf dem Bildschirm in [param rect] liegt.
func _is_in_rect(soldier: Soldier, rect: Rect2) -> bool:
	var camera := _viewport.get_camera_3d()
	if camera == null:
		return false
	var point := soldier.global_position + AIM_OFFSET
	return not camera.is_position_behind(point) and rect.has_point(camera.unproject_position(point))
