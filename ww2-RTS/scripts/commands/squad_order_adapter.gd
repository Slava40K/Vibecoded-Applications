class_name SquadOrderAdapter
extends OrderReceiver
## Verbindet einen [Squad] mit der Befehlsschnittstelle [OrderReceiver].
##
## Entwurfsmuster: [b]Adapter[/b] (Objektadapter) und Blatt im Muster
## [b]Composite[/b]. Ein [Squad] ist ein [Node3D] und kann daher nicht
## zusätzlich von [OrderReceiver] erben; der Adapter übersetzt die
## Befehlsschnittstelle auf die Methoden des Trupps.

## Der angepasste Trupp. Schwach gehalten, damit der Adapter den Trupp
## nicht am Leben hält.
var _squad_ref: WeakRef


## Erzeugt den Adapter für [param squad].
func _init(squad: Squad) -> void:
	_squad_ref = weakref(squad)


## Liefert den angepassten Trupp oder [code]null[/code], wenn er nicht mehr existiert.
func get_squad() -> Squad:
	var squad: Squad = _squad_ref.get_ref()
	return squad


## Leitet an [method Squad.execute_move] weiter.
func receive_move(target: Vector3, facing: Vector3, use_cover: bool, run: bool) -> void:
	var squad := get_squad()
	if squad:
		squad.execute_move(target, facing, use_cover, run)


## Leitet an [method Squad.execute_rejoin] weiter.
func receive_rejoin() -> void:
	var squad := get_squad()
	if squad:
		squad.execute_rejoin()


## Leitet an [method Squad.execute_engineering] weiter (nur Pioniere).
func receive_engineering(task: StringName) -> void:
	var squad := get_squad()
	if squad and squad.can_engineer():
		squad.execute_engineering(task)


## Leitet an [method Squad.execute_face] weiter.
func receive_face(point: Vector3) -> void:
	var squad := get_squad()
	if squad:
		squad.execute_face(point)


## Leitet an [method Squad.execute_grenade] weiter.
func receive_grenade(point: Vector3) -> void:
	var squad := get_squad()
	if squad:
		squad.execute_grenade(point)


## Leitet als Rauchgranate an [method Squad.execute_grenade] weiter.
func receive_smoke(point: Vector3) -> void:
	var squad := get_squad()
	if squad:
		squad.execute_grenade(point, true)


## Leitet an [method Squad.execute_stop] weiter.
func receive_stop() -> void:
	var squad := get_squad()
	if squad:
		squad.execute_stop()


## Leitet an [method Squad.execute_stance] weiter.
func receive_stance(stance: int) -> void:
	var squad := get_squad()
	if squad:
		squad.execute_stance(stance)


## Leitet an [method Squad.execute_attack] weiter.
func receive_attack(target: Squad) -> void:
	var squad := get_squad()
	if squad:
		squad.execute_attack(target)


## Leitet an [method Squad.execute_attack_tank] weiter.
func receive_attack_tank(target: Tank) -> void:
	var squad := get_squad()
	if squad:
		squad.execute_attack_tank(target)


## Leitet an [method Squad.execute_fire_mode] weiter.
func receive_fire_mode(hold: bool) -> void:
	var squad := get_squad()
	if squad:
		squad.execute_fire_mode(hold)


## Liefert, ob der Trupp "Feuer halten" hat.
func is_holding_fire() -> bool:
	var squad := get_squad()
	return squad != null and squad.is_holding_fire()


## Liefert die Partei des Trupps.
func get_faction() -> Faction.Id:
	var squad := get_squad()
	return squad.get_faction() if squad else Faction.Id.GERMAN


## Liefert den Mittelpunkt des Trupps.
func get_center() -> Vector3:
	var squad := get_squad()
	return squad.get_center() if squad else Vector3.ZERO


## Liefert die Feindrichtung des Trupps.
func get_default_facing() -> Vector3:
	var squad := get_squad()
	return squad.get_enemy_direction() if squad else Vector3.FORWARD


## Leer, wenn der Trupp nicht mehr existiert oder niemand mehr lebt.
func is_empty() -> bool:
	var squad := get_squad()
	return squad == null or squad.get_alive_strength() == 0
