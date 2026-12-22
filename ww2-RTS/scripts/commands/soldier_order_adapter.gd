class_name SoldierOrderAdapter
extends OrderReceiver
## Verbindet einen einzelnen [Soldier] mit der Befehlsschnittstelle
## [OrderReceiver] (Einzelbefehle an ausgewählte Soldaten).
##
## Entwurfsmuster: [b]Adapter[/b] (Objektadapter) und Blatt im Muster
## [b]Composite[/b], wie [SquadOrderAdapter] für Trupps. Bewegungen laufen
## über den Trupp des Soldaten ([method Squad.execute_member_move]), weil
## nur der Trupp die Deckungssuche kennt.
##
## Jeder Einzelbefehl setzt den Soldaten eigenständig (abgesetzt): Danach
## lassen ihn Truppbefehle aus, bis er über [method receive_rejoin] wieder
## eingegliedert wird. So lassen sich z. B. ein MG-Schütze und der Rest des
## Trupps unabhängig voneinander führen.

## Der angepasste Soldat, schwach gehalten.
var _soldier_ref: WeakRef


## Erzeugt den Adapter für [param soldier].
func _init(soldier: Soldier) -> void:
	_soldier_ref = weakref(soldier)


## Liefert den Soldaten oder [code]null[/code], wenn er nicht mehr existiert.
func get_soldier() -> Soldier:
	var soldier: Soldier = _soldier_ref.get_ref()
	return soldier


## Bewegt den Soldaten (über seinen Trupp, mit Deckungssuche für einen Platz).
func receive_move(target: Vector3, facing: Vector3, use_cover: bool, run: bool) -> void:
	var soldier := _detached_soldier()
	if soldier:
		soldier.get_squad().execute_member_move(soldier, target, facing, use_cover, run)


## Lässt den Soldaten stehen bleiben.
func receive_stop() -> void:
	var soldier := _detached_soldier()
	if soldier:
		soldier.halt()


## Dreht den Soldaten auf der Stelle zum Punkt [param point].
func receive_face(point: Vector3) -> void:
	var soldier := _detached_soldier()
	if soldier:
		soldier.face_towards(point)


## Lässt den Soldaten eine Handgranate auf [param point] werfen (läuft
## dafür, wenn nötig, auf Wurfweite heran). Ohne Granate oder bei zu nahem
## Ziel bleibt der Soldat, wie er ist (auch im Trupp).
func receive_grenade(point: Vector3) -> void:
	_throw(point, false)


## Wie [method receive_grenade], aber mit einer Rauchgranate.
func receive_smoke(point: Vector3) -> void:
	_throw(point, true)


## Befiehlt den Wurf auf [param point], wenn der Soldat ihn ausführen kann.
## [param smoke] = Rauchgranate.
func _throw(point: Vector3, smoke: bool) -> void:
	var soldier := get_soldier()
	if soldier == null or not soldier.is_alive() or not soldier.get_grenadier().can_throw_at(point, smoke):
		return
	_detached_soldier().order_grenade(point, smoke)


## Gliedert den Soldaten wieder in seinen Trupp ein.
func receive_rejoin() -> void:
	var soldier := get_soldier()
	if soldier and soldier.get_squad():
		soldier.get_squad().set_member_detached(soldier, false)


## Gibt dem Soldaten die Haltung vor.
func receive_stance(stance: int) -> void:
	var soldier := _detached_soldier()
	if soldier:
		soldier.set_stance_override(stance)


## Konzentriert das Feuer dieses Soldaten auf [param target].
func receive_attack(target: Squad) -> void:
	var soldier := _detached_soldier()
	if soldier:
		soldier.set_focus_target(target)


## Dieser Soldat bekämpft den Panzer [param target] (wenn er eine
## Panzerabwehrwaffe trägt, siehe [method Soldier.set_focus_tank]).
func receive_attack_tank(target: Tank) -> void:
	var soldier := _detached_soldier()
	if soldier:
		soldier.set_focus_tank(target)


## Eigener Feuerbefehl für diesen Soldaten.
func receive_fire_mode(hold: bool) -> void:
	var soldier := _detached_soldier()
	if soldier:
		soldier.set_hold_fire(hold)


## Liefert, ob der Soldat "Feuer halten" hat.
func is_holding_fire() -> bool:
	var soldier := get_soldier()
	return soldier != null and soldier.is_holding_fire()


## Liefert die Partei des Soldaten.
func get_faction() -> Faction.Id:
	var soldier := get_soldier()
	return soldier.get_faction() if soldier else Faction.Id.GERMAN


## Liefert die Position des Soldaten.
func get_center() -> Vector3:
	var soldier := get_soldier()
	return soldier.global_position if soldier else Vector3.ZERO


## Liefert die Feindrichtung seines Trupps.
func get_default_facing() -> Vector3:
	var soldier := get_soldier()
	if soldier and soldier.get_squad():
		return soldier.get_squad().get_enemy_direction()
	return Vector3.FORWARD


## Leer, wenn der Soldat nicht mehr existiert oder gefallen ist.
func is_empty() -> bool:
	var soldier := get_soldier()
	return soldier == null or not soldier.is_alive()


## Liefert den lebenden Soldaten, nachdem er eigenständig gesetzt wurde
## (Einzelbefehl), oder [code]null[/code].
func _detached_soldier() -> Soldier:
	var soldier := get_soldier()
	if soldier == null or not soldier.is_alive() or soldier.get_squad() == null:
		return null
	soldier.get_squad().set_member_detached(soldier, true)
	return soldier
