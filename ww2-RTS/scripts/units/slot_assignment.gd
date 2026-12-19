class_name SlotAssignment
extends RefCounted
## Ordnet Soldaten Zielplätzen zu: Jeder Platz bekommt den nächstgelegenen
## noch freien Soldaten (gierige Zuordnung).
##
## Hält die noch nicht zugeordneten Soldaten als eigenen Zustand, damit
## mehrere Zuordnungsrunden (erst Deckung, dann Formation) nacheinander
## auf denselben Soldaten arbeiten können.

## Noch nicht zugeordnete Soldaten.
var _pool: Array[Soldier]


## Erzeugt die Zuordnung für die Soldaten [param soldiers] (die Liste wird kopiert).
func _init(soldiers: Array[Soldier]) -> void:
	_pool = soldiers.duplicate()


## Liefert [code]true[/code], wenn kein Soldat mehr frei ist.
func is_empty() -> bool:
	return _pool.is_empty()


## Liefert die Anzahl noch freier Soldaten.
func remaining() -> int:
	return _pool.size()


## Entnimmt den Soldaten, der [param position] am nächsten ist, und liefert ihn.
func take_nearest(position: Vector3) -> Soldier:
	assert(not _pool.is_empty(), "SlotAssignment: keine Soldaten mehr frei.")
	var best_index := 0
	var best_distance := INF
	for i in _pool.size():
		var distance := _pool[i].global_position.distance_squared_to(position)
		if distance < best_distance:
			best_distance = distance
			best_index = i
	var soldier := _pool[best_index]
	_pool.remove_at(best_index)
	return soldier
