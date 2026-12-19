class_name LineFormation
extends FormationStrategy
## Konkrete Strategie: Schützenlinie.
##
## Die Soldaten stehen in Reihen quer zur Blickrichtung; die erste Reihe
## liegt am Zielpunkt, weitere Reihen dahinter. Ab mehr als
## [member max_columns] Soldaten wird auf zwei gleich lange Reihen verteilt.

## Abstand zwischen zwei Soldaten in Metern.
var spacing: float = 2.5
## Höchstzahl Soldaten in einer Reihe.
var max_columns: int = 6


## Erzeugt die Strategie mit Abstand [param p_spacing] und höchstens
## [param p_max_columns] Soldaten je Reihe.
func _init(p_spacing: float = 2.5, p_max_columns: int = 6) -> void:
	spacing = p_spacing
	max_columns = p_max_columns


## Berechnet die Plätze der Schützenlinie (siehe [method FormationStrategy.compute_slots]).
func compute_slots(center: Vector3, facing: Vector3, count: int, navigation_map: RID) -> Array[Vector3]:
	var forward := Vector3(facing.x, 0.0, facing.z)
	forward = forward.normalized() if forward.length_squared() > 0.001 else Vector3.FORWARD
	var right := Vector3(-forward.z, 0.0, forward.x)
	var columns := _columns_for(count)

	var slots: Array[Vector3] = []
	for i in count:
		@warning_ignore("integer_division")
		var row := i / columns
		var column := i % columns
		var in_row := mini(columns, count - row * columns)
		var lateral := (column - (in_row - 1) / 2.0) * spacing
		var point := center + right * lateral - forward * row * spacing
		slots.append(FormationStrategy.snap_to_navigation(point, navigation_map))
	return slots


## Liefert die Anzahl Spalten für [param count] Soldaten.
func _columns_for(count: int) -> int:
	if count > max_columns:
		return ceili(count / 2.0)
	return maxi(1, count)
