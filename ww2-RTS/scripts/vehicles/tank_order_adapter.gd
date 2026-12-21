class_name TankOrderAdapter
extends OrderReceiver
## Verbindet einen [Tank] mit der Befehlsschnittstelle [OrderReceiver].
##
## Entwurfsmuster: [b]Adapter[/b] (Objektadapter) und Blatt im Muster
## [b]Composite[/b], wie [SquadOrderAdapter] für Trupps. Dadurch gelten die
## vorhandenen Befehle ([MoveCommand], [AttackCommand], [StopCommand],
## [FireModeCommand]) unverändert auch für Panzer. Befehle ohne Bedeutung für
## Panzer (Haltung, Eingliedern, Deckung, Rennen) werden ignoriert.

## Der angepasste Panzer, schwach gehalten.
var _tank_ref: WeakRef


## Erzeugt den Adapter für [param tank].
func _init(tank: Tank) -> void:
	_tank_ref = weakref(tank)


## Liefert den angepassten Panzer oder [code]null[/code], wenn er nicht mehr existiert.
func get_tank() -> Tank:
	var tank: Tank = _tank_ref.get_ref()
	return tank


## Fährt nach [param target] und dreht sich dort nach [param facing].
## [param _use_cover] und [param _run] haben für Panzer keine Bedeutung.
func receive_move(target: Vector3, facing: Vector3, _use_cover: bool, _run: bool) -> void:
	var tank := get_tank()
	if tank:
		tank.order_move(target, facing)


## Halt.
func receive_stop() -> void:
	var tank := get_tank()
	if tank:
		tank.order_stop()


## Ohne Bedeutung für Panzer.
func receive_rejoin() -> void:
	pass


## Ohne Bedeutung für Panzer.
func receive_stance(_stance: int) -> void:
	pass


## Greift den Trupp [param target] an ([code]null[/code] = freie Zielwahl).
func receive_attack(target: Squad) -> void:
	var tank := get_tank()
	if tank == null:
		return
	if target:
		tank.order_attack(target)
	else:
		tank.order_stop()


## Greift den Panzer [param target] an (siehe [AttackTankCommand]).
func receive_attack_tank(target: Tank) -> void:
	var tank := get_tank()
	if tank and target:
		tank.order_attack(target)


## Schaltet das Feuerverbot.
func receive_fire_mode(hold: bool) -> void:
	var tank := get_tank()
	if tank:
		tank.set_hold_fire(hold)


## Liefert [code]true[/code], wenn der Panzer Feuerverbot hat.
func is_holding_fire() -> bool:
	var tank := get_tank()
	return tank != null and tank.is_holding_fire()


## Liefert die Partei des Panzers.
func get_faction() -> Faction.Id:
	var tank := get_tank()
	return tank.get_faction() if tank else Faction.Id.GERMAN


## Liefert den Standort des Panzers.
func get_center() -> Vector3:
	var tank := get_tank()
	return tank.global_position if tank else Vector3.ZERO


## Liefert die Richtung, in die die Wanne zeigt.
func get_default_facing() -> Vector3:
	var tank := get_tank()
	if tank == null:
		return Vector3.FORWARD
	var forward := -tank.global_basis.z
	forward.y = 0.0
	return forward.normalized() if forward.length_squared() > 0.0001 else Vector3.FORWARD


## Leer, wenn der Panzer nicht mehr existiert oder zerstört ist.
func is_empty() -> bool:
	var tank := get_tank()
	return tank == null or not tank.is_alive()
