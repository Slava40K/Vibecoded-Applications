class_name SoldierSeparation
extends RefCounted
## Hält Soldaten auseinander, ohne dass sie sich physisch stoßen.
##
## Soldaten kollidieren absichtlich nicht miteinander (siehe
## [constant PhysicsLayers.SOLDIER_COLLISION]): Körper, die sich gegenseitig
## schieben, verkeilen sich in Grabenrampen und Türen. Stattdessen weicht jeder
## Soldat Kameraden aus, die näher als [constant RADIUS] sind (Ausweichen wie
## beim Schwarmverhalten, "Separation").
##
## Regeln:
## - Läuft der Soldat und steht der andere, wird nur seitlich ausgewichen,
##   nie zurück: So bleibt niemand hinter einem stehenden Kameraden hängen
##   (etwa im Graben), sondern drückt sich an ihm vorbei.
## - Laufen beide, darf der Hintere auch abbremsen; so entsteht im Gänsemarsch
##   von selbst Abstand.
## - Wer steht, rückt nur bei echter Überlappung ([constant IDLE_RADIUS])
##   langsam zur Seite. Soldaten in Deckung und Gefallene bleiben, wo sie sind.
##
## Die Soldaten werden einmal je Physikbild gemeinsam in ein waagerechtes
## Raster einsortiert ([constant CELL_SIZE]); jeder Soldat prüft danach nur die
## neun Zellen um sich herum statt aller Soldaten der Karte.

## Abstand (m, waagerecht), ab dem Laufende ausweichen.
const RADIUS: float = 0.9
## Abstand (m), ab dem Stehende zur Seite rücken.
const IDLE_RADIUS: float = 0.6
## Größte Ausweichgeschwindigkeit beim Laufen (m/s).
const MAX_SPEED: float = 1.4
## Größte Ausweichgeschwindigkeit im Stehen (m/s).
const MAX_IDLE_SPEED: float = 0.6
## Soldaten mit mehr Höhenunterschied (m) stören sich nicht (Stockwerke, Grabenrand).
const MAX_HEIGHT_DIFFERENCE: float = 1.2

## Kantenlänge (m) einer Rasterzelle. Muss größer sein als [constant RADIUS]
## plus der Weg, den ein Soldat in einem Physikbild zurücklegt (rund 0,08 m
## beim Rennen): Das Raster entsteht am Anfang des Bilds, die Soldaten bewegen
## sich danach der Reihe nach. So liegt jeder Kamerad in Reichweite sicher in
## einer der neun Zellen um den Soldaten.
const CELL_SIZE: float = 1.0

## Leere Liste für Zellen ohne Soldaten (wird nie verändert).
const _NO_MEMBERS: Array = []

## Physikbild, für das [member _cells] gilt.
static var _frame: int = -1
## Alle lebenden Soldaten in diesem Physikbild nach Rasterzelle (x, z).
static var _cells: Dictionary[Vector2i, Array] = {}


## Liefert die Ausweichgeschwindigkeit (waagerecht) für [param soldier], der
## mit [param desired] laufen will (Null = steht).
static func push_for(soldier: Soldier, desired: Vector3) -> Vector3:
	if not soldier.is_alive() or soldier.get_current_cover() and desired.length_squared() < 0.01:
		return Vector3.ZERO
	_refresh(soldier)
	var moving := desired.length_squared() > 0.01
	var radius := RADIUS if moving else IDLE_RADIUS
	var here := soldier.global_position
	var forward := Vector3(desired.x, 0.0, desired.z).normalized() if moving else Vector3.ZERO
	var push := Vector3.ZERO
	var cell := _cell_of(here)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var members: Array = _cells.get(Vector2i(cell.x + dx, cell.y + dz), _NO_MEMBERS)
			for other: Soldier in members:
				if other == soldier or not is_instance_valid(other):
					continue
				var offset := here - other.global_position
				if absf(offset.y) > MAX_HEIGHT_DIFFERENCE:
					continue
				offset.y = 0.0
				var distance := offset.length()
				if distance >= radius:
					continue
				var away := offset / distance if distance > 0.001 else _tie_breaker(soldier, other)
				var part := away * (1.0 - distance / radius)
				if moving and not other.is_moving():
					var back := part.dot(forward)
					if back < 0.0:
						part -= forward * back  # nur seitlich an Stehenden vorbei
					if part.length_squared() < 0.0001:
						part = _side_of(forward, offset) * (1.0 - distance / radius)
				push += part
	if push == Vector3.ZERO:
		return push
	var limit := MAX_SPEED if moving else MAX_IDLE_SPEED
	return push.normalized() * minf(push.length() * limit * 2.0, limit)


## Sortiert alle lebenden Soldaten einmal je Physikbild in das Raster ein.
static func _refresh(soldier: Soldier) -> void:
	var frame := Engine.get_physics_frames()
	if frame == _frame:
		return
	_frame = frame
	_cells.clear()
	for node in soldier.get_tree().get_nodes_in_group(&"soldiers"):
		var other := node as Soldier
		if other and other.is_alive():
			var cell := _cell_of(other.global_position)
			var members: Array = _cells.get(cell, _NO_MEMBERS)
			if members.is_empty():
				_cells[cell] = [other]
			else:
				members.append(other)


## Liefert die Rasterzelle des Punkts [param point] (waagerecht).
static func _cell_of(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x / CELL_SIZE), floori(point.z / CELL_SIZE))


## Liefert eine feste Seite (links oder rechts von [param forward]), auf der
## an einem genau voraus stehenden Kameraden vorbeigegangen wird.
static func _side_of(forward: Vector3, offset: Vector3) -> Vector3:
	var side := forward.cross(Vector3.UP)
	return side if side.dot(offset) >= 0.0 else -side


## Liefert eine feste Richtung für zwei Soldaten am selben Punkt: aus der
## kleineren Instanz-ID berechnet, für den anderen Soldaten umgedreht. So
## schieben die beiden immer genau auseinander.
static func _tie_breaker(soldier: Soldier, other: Soldier) -> Vector3:
	var low := mini(soldier.get_instance_id(), other.get_instance_id())
	var angle := float(absi(low) % 628) / 100.0
	var direction := Vector3(cos(angle), 0.0, sin(angle))
	return direction if soldier.get_instance_id() == low else -direction
