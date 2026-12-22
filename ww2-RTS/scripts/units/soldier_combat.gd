class_name SoldierCombat
extends RefCounted
## Kampfverhalten eines Soldaten: Ziel suchen, zielen, feuern, nachladen,
## Niederhaltung verarbeiten.
##
## Läuft parallel zum Verhaltenszustand: Ob gekämpft werden darf, sagt der
## Zustand ([method SoldierState.can_engage]); ob der Trupp Feuer hält und
## welchen Zieltrupp er bevorzugt, sagt der [Squad].
##
## Panzerabwehrschützen ([member WeaponData.is_anti_tank]: Panzerfaust,
## Panzerbüchse) nehmen bevorzugt feindliche Panzer ins Ziel, zuerst den
## befohlenen Zielpanzer ([method Soldier.get_focus_tank]); ohne Panzer in
## Reichweite kämpfen sie wie alle anderen gegen Soldaten. Alle anderen
## Waffen schießen nie auf Panzer.
##
## Zusammenarbeit: [TargetSelector] (Strategy) wählt Ziele, [WeaponHandler]
## verwaltet die Waffe, [ShotResolver] führt Schüsse aus, [Suppression]
## hält den Soldaten nieder.

## Das Ziel hat gewechselt: ein [Soldier], ein [Tank] oder
## [code]null[/code] (kein Ziel).
signal target_changed(target: Node3D)
## Ein Schuss wurde abgegeben (für Animation).
signal fired

## Abstand der Zielsuche in Sekunden.
const SCAN_INTERVAL: float = 0.5
## Grundzeit zum Anvisieren eines neuen Ziels (s).
const AIM_TIME_BASE: float = 0.7
## Zufälliger Zuschlag zur Zielzeit (s).
const AIM_TIME_RANDOM: float = 0.6
## Zusätzlicher Sicherheitsabstand (m) über den Splitterradius eines
## Sprenggeschosses hinaus, den eigene Soldaten zum Ziel haben müssen.
const EXPLOSIVE_SAFETY_MARGIN: float = 2.0

## Der Soldat, der kämpft.
var _soldier: Soldier
## Waffenzustand (extrinsischer Flyweight-Zustand).
var _weapon: WeaponHandler
## Niederhaltung.
var _suppression: Suppression = Suppression.new()
## Zielwahl-Strategie.
var _selector: TargetSelector
## Schussausführung.
var _resolver: ShotResolver
## Zufallsgenerator.
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Aktuelles Ziel oder [code]null[/code]. Untypisiert, weil das Ziel
## jederzeit gelöscht werden kann (siehe [method _is_valid_target]).
var _target: Variant = null
## Restzeit bis zur nächsten Zielsuche (s).
var _scan_left: float
## Restzeit des Anvisierens (s).
var _aim_left: float = 0.0
## Zeit seit dem letzten eigenen Schuss (s).
var _since_fired: float = INF


## Erzeugt das Kampfverhalten für [param soldier] mit den Diensten
## [param selector] und [param resolver].
func _init(soldier: Soldier, selector: TargetSelector, resolver: ShotResolver) -> void:
	_soldier = soldier
	_selector = selector
	_resolver = resolver
	_rng.randomize()
	_weapon = WeaponHandler.new(soldier.get_weapon(), _rng)
	_scan_left = _rng.randf_range(0.0, SCAN_INTERVAL)  # Suchen über die Soldaten verteilen


## Ein Schritt der Kampflogik. [param may_engage] = Zustand und Trupp erlauben Feuer.
func update(delta: float, may_engage: bool) -> void:
	_since_fired += delta
	_suppression.update(delta)
	_weapon.update(delta)
	if not may_engage:
		_set_target(null)
		return
	_scan_left -= delta
	if _scan_left <= 0.0 or not _is_valid_target(_target):
		_scan_left = SCAN_INTERVAL
		_set_target(_select_target())
	if _target == null or _suppression.is_pinned():
		return
	_aim_left -= delta
	if _aim_left <= 0.0 and _weapon.can_fire() and _explosive_is_safe(_target as Node3D):
		var shot_index := _weapon.consume_round()
		_since_fired = 0.0
		if _target is Tank:
			_resolver.fire_at_tank(_soldier, _target as Tank, shot_index)
		else:
			_resolver.fire(_soldier, _target as Soldier, shot_index)
		fired.emit()


## Erhöht die Niederhaltung um [param amount].
func add_suppression(amount: float) -> void:
	_suppression.add(amount)


## Liefert die Niederhaltung (0–1).
func get_suppression() -> float:
	return _suppression.get_value()


## Liefert [code]true[/code], wenn der Soldat niedergehalten ist.
func is_suppressed() -> bool:
	return _suppression.is_suppressed()


## Liefert [code]true[/code], wenn der Soldat festgenagelt ist.
func is_pinned() -> bool:
	return _suppression.is_pinned()


## Liefert das Niederhaltungs-Objekt (für Signale).
func get_suppression_state() -> Suppression:
	return _suppression


## Liefert den Soldaten, der gerade beschossen wird, oder [code]null[/code]
## (auch, wenn das Ziel ein Panzer ist, siehe [method get_aim_target]).
func get_target() -> Soldier:
	return _target as Soldier if _is_valid_target(_target) else null


## Liefert den Panzer, der gerade bekämpft wird, oder [code]null[/code].
func get_tank_target() -> Tank:
	return _target as Tank if _is_valid_target(_target) else null


## Liefert das aktuelle Ziel, Soldat oder Panzer, oder [code]null[/code]
## (für Blickrichtung und Anschlag).
func get_aim_target() -> Node3D:
	return _target as Node3D if _is_valid_target(_target) else null


## Liefert die Sekunden seit dem letzten eigenen Schuss.
func get_seconds_since_fired() -> float:
	return _since_fired


## Liefert den Waffenzustand.
func get_weapon_handler() -> WeaponHandler:
	return _weapon


## Beendet den Kampf endgültig (Tod).
func stop() -> void:
	_set_target(null)
	_suppression.reset()


## Wählt das nächste Ziel: Panzerabwehrschützen zuerst einen Panzer
## ([method TargetSelector.select_tank]), sonst und alle anderen einen Soldaten.
func _select_target() -> Node3D:
	if _soldier.get_weapon().is_anti_tank:
		var tank := _selector.select_tank(_soldier, _soldier.get_focus_tank())
		if tank:
			return tank
	return _selector.select(_soldier, _soldier.get_focus_target())


## Sprenggeschosse (Panzerfaust) nur, wenn weder der Schütze noch Kameraden
## im Splitterradius um das Ziel stehen; andere Waffen immer. Gegen einen
## Panzer zählt der Einschlagpunkt an der Wanne, und es genügt der
## Todesradius plus Sicherheitsabstand: Die Hohlladung geht in die Panzerung
## (siehe [method ShotResolver.fire_at_tank]), nur ein Fehlschuss streut.
func _explosive_is_safe(target: Node3D) -> bool:
	var weapon := _soldier.get_weapon()
	if not weapon.is_explosive:
		return true
	var data := Grenades.get_data(weapon.blast_id)
	var radius := data.wound_radius + EXPLOSIVE_SAFETY_MARGIN
	var spot := target.global_position
	if target is Tank:
		spot = _hull_spot(target as Tank)
		radius = data.kill_radius + EXPLOSIVE_SAFETY_MARGIN
	for squad in SquadRegistry.get_squads_of(_soldier.get_faction()):
		for friend in squad.alive_soldiers():
			if friend.global_position.distance_to(spot) < radius:
				return false
	return true


## Liefert ungefähr den Punkt, an dem ein Schuss auf [param tank] die Wanne
## trifft: die Seite, die zum Schützen zeigt.
func _hull_spot(tank: Tank) -> Vector3:
	var spot := tank.global_position
	var to_shooter := _soldier.global_position - spot
	to_shooter.y = 0.0
	if to_shooter.length_squared() < 0.0001:
		return spot
	var reach := minf(to_shooter.length(), tank.get_blueprint().hull_width * 0.5)
	return spot + to_shooter.normalized() * reach


## Liefert [code]true[/code], wenn [param target] (Soldat oder Panzer) noch
## beschossen werden kann. Absichtlich untypisiert: Ein bereits gelöschtes
## Objekt darf erst nach [method @GlobalScope.is_instance_valid] angesprochen werden.
func _is_valid_target(target: Variant) -> bool:
	return CombatTarget.is_alive(target)


## Setzt ein neues Ziel; bei einem Wechsel wird neu angevisiert.
func _set_target(target: Node3D) -> void:
	if _is_valid_target(_target) and target == _target:
		return
	if target == null and _target == null:
		return
	_target = target
	_weapon.interrupt_burst()
	var slowdown := 1.0 + _suppression.get_value()
	_aim_left = (AIM_TIME_BASE + _rng.randf() * AIM_TIME_RANDOM) * slowdown
	target_changed.emit(target)
