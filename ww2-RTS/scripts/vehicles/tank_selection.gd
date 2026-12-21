class_name TankSelection
extends RefCounted
## Hält die ausgewählten Panzer des Spielers.
##
## Entwurfsmuster: [b]Observer[/b] ([signal changed]) wie das
## [SelectionModel] der Trupps. Über [method as_order_receiver] liefert die
## Auswahl eine [TankOrderGroup] (Muster [b]Composite[/b]), sodass ein Befehl
## alle ausgewählten Panzer auf einmal erreicht.

## Die Auswahl hat sich geändert.
signal changed

## Ausgewählte Panzer in Auswahlreihenfolge.
var _tanks: Array[Tank] = []


## Wählt nur [param tank] aus.
func select_only(tank: Tank) -> void:
	set_tanks([tank])


## Nimmt [param tank] in die Auswahl auf oder entfernt ihn daraus.
func toggle(tank: Tank) -> void:
	var tanks := get_tanks()
	if tanks.has(tank):
		tanks.erase(tank)
	else:
		tanks.append(tank)
	set_tanks(tanks)


## Hebt die Auswahl auf.
func clear() -> void:
	if not _tanks.is_empty():
		set_tanks([])


## Ersetzt die Auswahl durch [param tanks] (nur fahrbereite Panzer, jeden
## einmal). Markiert werden nur Panzer, deren Zugehörigkeit sich ändert.
func set_tanks(tanks: Array[Tank]) -> void:
	var next: Array[Tank] = []
	for tank in tanks:
		if is_instance_valid(tank) and tank.is_alive() and not next.has(tank):
			next.append(tank)
	for tank in _tanks:
		if is_instance_valid(tank) and not next.has(tank):
			tank.set_selected(false)
	for tank in next:
		if not _tanks.has(tank):
			tank.set_selected(true)
	_tanks = next
	changed.emit()


## Liefert die ausgewählten, noch fahrbereiten Panzer.
func get_tanks() -> Array[Tank]:
	var result: Array[Tank] = []
	for tank in _tanks:
		if is_instance_valid(tank) and tank.is_alive():
			result.append(tank)
	return result


## Liefert [code]true[/code], wenn [param tank] ausgewählt ist.
func has(tank: Tank) -> bool:
	return get_tanks().has(tank)


## Liefert [code]true[/code], wenn kein fahrbereiter Panzer ausgewählt ist.
func is_empty() -> bool:
	return get_tanks().is_empty()


## Liefert die Auswahl als ein Befehlsempfänger.
func as_order_receiver() -> TankOrderGroup:
	return TankOrderGroup.new(get_tanks())
