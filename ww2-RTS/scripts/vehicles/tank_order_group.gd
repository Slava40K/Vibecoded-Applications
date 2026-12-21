class_name TankOrderGroup
extends OrderGroup
## Gruppe von Panzern als ein Befehlsempfänger.
##
## Entwurfsmuster: [b]Composite[/b] (Rolle "Composite"), abgeleitet von
## [OrderGroup]: Bewegungsbefehle fächert die Basisklasse quer zur
## Blickrichtung auf. Zusätzlich kennt die Gruppe den Angriff auf einen
## Panzer ([method receive_attack_tank]), den die allgemeine
## Befehlsschnittstelle nicht hat.

## Seitlicher Abstand zwischen den Panzern in Metern.
const TANK_SPACING: float = 12.0

## Die Panzer-Adapter der Gruppe (zusätzlich zur Mitgliederliste der Basisklasse).
var _tanks: Array[TankOrderAdapter] = []


## Erzeugt die Gruppe aus [param tanks].
func _init(tanks: Array[Tank] = []) -> void:
	super(TANK_SPACING)
	for tank in tanks:
		add_tank(tank)


## Fügt [param tank] hinzu.
func add_tank(tank: Tank) -> void:
	var adapter := tank.as_order_receiver()
	_tanks.append(adapter)
	add(adapter)


## Alle Panzer der Gruppe greifen den Panzer [param target] an.
func receive_attack_tank(target: Tank) -> void:
	for adapter in _tanks:
		adapter.receive_attack_tank(target)
