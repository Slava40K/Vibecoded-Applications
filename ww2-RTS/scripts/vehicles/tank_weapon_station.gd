@abstract
class_name TankWeaponStation
extends RefCounted
## Abstrakte Waffenstation eines Panzers: eine Waffe mit ihrem Schützen
## (Kanone, achsparalleles MG, Bug-MG).
##
## Entwurfsmuster: [b]Template Method[/b]. [method update] legt den Ablauf
## fest, derselbe wie beim Kampfverhalten der Soldaten ([SoldierCombat]): Ziel
## suchen, richten, anvisieren, feuern, nachladen. Die Unterklassen liefern die
## Schritte, die je Waffe verschieden sind: [method _choose_target],
## [method _lay_on], [method _fire_at], [method _covers], [method _may_fire_at],
## [method _stand_by] und [method get_muzzle_position].
##
## Den Zustand der Waffe (geladen, Feuerstoß, Nachladen) hält wie bei den
## Soldaten ein [WeaponHandler] über den geteilten Waffendaten ([WeaponData]).

## Das Ziel hat gewechselt ([code]null[/code] = kein Ziel).
signal target_changed(target: Node3D)
## Ein Schuss wurde abgegeben.
signal fired

## Abstand der Zielsuche in Sekunden (wie [constant SoldierCombat.SCAN_INTERVAL]).
const SCAN_INTERVAL: float = 0.5
## Grundzeit zum Anvisieren eines neuen Ziels und zufälliger Zuschlag (s),
## wie bei den Soldaten.
const AIM_TIME_BASE: float = 0.7
const AIM_TIME_RANDOM: float = 0.6

## Der Panzer, zu dem die Station gehört.
var _tank: Tank
## Geteilte Waffendaten (Flyweight).
var _weapon: WeaponData
## Zustand der Waffe (extrinsischer Flyweight-Zustand).
var _handler: WeaponHandler
## Zufallsgenerator der Station.
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Aktuelles Ziel oder [code]null[/code]. Untypisiert, weil das Ziel jederzeit
## gelöscht werden kann (siehe [method CombatTarget.is_alive]).
var _target: Variant = null
## Restzeit bis zur nächsten Zielsuche (s).
var _scan_left: float
## Restzeit des Anvisierens (s).
var _aim_left: float = 0.0
## Zeit seit dem letzten eigenen Schuss (s).
var _since_fired: float = INF


## Erzeugt die Station von [param tank] mit der Waffe [param weapon].
func _init(tank: Tank, weapon: WeaponData) -> void:
	_tank = tank
	_weapon = weapon
	_rng.randomize()
	_handler = WeaponHandler.new(weapon, _rng)
	_scan_left = _rng.randf_range(0.0, SCAN_INTERVAL)  # Suchen über die Stationen verteilen


## Ein Schritt der Station (Template Method). [param may_engage] = der Panzer
## darf feuern (fahrbereit, kein Feuerverbot).
func update(delta: float, may_engage: bool) -> void:
	_since_fired += delta
	_handler.update(delta)
	if not may_engage:
		_set_target(null)
		_stand_by(delta)
		return
	_scan_left -= delta
	var lost := _target != null and not CombatTarget.is_alive(_target)
	if _scan_left <= 0.0 or lost:
		_scan_left = SCAN_INTERVAL
		_set_target(_choose_target())
	if _target == null:
		_stand_by(delta)
		return
	var target := _target as Node3D
	var laid := _lay_on(target, delta)
	_aim_left -= delta
	if laid and _aim_left <= 0.0 and _handler.can_fire() and _may_fire_at(target):
		var shot_index := _handler.consume_round()
		_since_fired = 0.0
		_fire_at(target, shot_index)
		fired.emit()


## Liefert [code]true[/code], wenn die Station [param target] jetzt bekämpfen
## kann: lebender Gegner, in Reichweite, im Schwenkbereich, freie Schussbahn.
func can_engage(target: Node3D) -> bool:
	if not CombatTarget.is_alive(target) or CombatTarget.faction_of(target) == _tank.get_faction():
		return false  # nie auf die eigene Partei
	var aim := CombatTarget.aim_point_of(target)
	if get_muzzle_position().distance_to(aim) > get_reach() or not _covers(aim):
		return false
	return _tank.has_line_of_fire(_line_origin(), target)


## Liefert die größte Kampfentfernung der Station in Metern.
func get_reach() -> float:
	return _tank.get_spec().reach_of(_weapon)


## Liefert das aktuelle Ziel ([Soldier] oder [Tank]) oder [code]null[/code].
func get_target() -> Node3D:
	return _target as Node3D if CombatTarget.is_alive(_target) else null


## Liefert die Waffendaten der Station.
func get_weapon() -> WeaponData:
	return _weapon


## Liefert den Zustand der Waffe (geladen, Nachladen).
func get_weapon_handler() -> WeaponHandler:
	return _handler


## Liefert die Sekunden seit dem letzten Schuss der Station.
func get_seconds_since_fired() -> float:
	return _since_fired


## Liefert [code]true[/code], wenn die Waffe auch Panzern schaden kann.
func engages_vehicles() -> bool:
	return false


## Beendet den Kampf der Station (Feuerverbot, Panzer zerstört).
func stop() -> void:
	_set_target(null)


## Liefert die Mündung der Waffe in Weltkoordinaten.
@abstract func get_muzzle_position() -> Vector3

## Hook: wählt das Ziel der Station oder [code]null[/code].
@abstract func _choose_target() -> Node3D

## Hook: richtet die Waffe [param delta] Sekunden lang auf [param target].
## Liefert [code]true[/code], sobald sie auf dem Ziel liegt.
@abstract func _lay_on(target: Node3D, delta: float) -> bool

## Hook: gibt einen Schuss auf [param target] ab. [param shot_index] zählt
## die Schüsse der Waffe (für Leuchtspuren).
@abstract func _fire_at(target: Node3D, shot_index: int) -> void

## Hook: liefert [code]true[/code], wenn der Punkt [param aim] im
## Schwenkbereich der Waffe liegt.
@abstract func _covers(aim: Vector3) -> bool


## Hook: letzte Prüfung vor dem Schuss (z. B. eigene Soldaten im
## Splitterbereich). Die Waffe bleibt gerichtet, feuert aber nicht.
func _may_fire_at(_target: Node3D) -> bool:
	return true


## Hook: was die Station ohne Ziel tut (z. B. Turm in die Ruhelage drehen).
func _stand_by(_delta: float) -> void:
	pass


## Hook: von welchem Punkt aus die freie Schussbahn geprüft wird.
func _line_origin() -> Vector3:
	return get_muzzle_position()


## Setzt ein neues Ziel; bei einem Wechsel wird neu angevisiert.
func _set_target(target: Node3D) -> void:
	if CombatTarget.is_alive(_target) and target == _target:
		return
	if target == null and _target == null:
		return
	_target = target
	_handler.interrupt_burst()
	_aim_left = AIM_TIME_BASE + _rng.randf() * AIM_TIME_RANDOM
	target_changed.emit(target)
