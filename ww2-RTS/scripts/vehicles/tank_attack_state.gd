class_name TankAttackState
extends TankOrderState
## Befehl "Greife an": Der Panzer bevorzugt das befohlene Ziel ([Squad] oder
## [Tank]) und fährt so weit heran, bis die Kanone es bekämpfen kann.
##
## Ablauf: Alle [constant CHECK_INTERVAL] Sekunden prüft der Kommandant, ob die
## Kanone ein Einzelziel des Befohlenen bekämpfen kann (Reichweite, freie
## Schussbahn, aufgeklärt). Wenn ja, hält der Panzer an und feuert. Wenn nein,
## fährt er auf das Ziel zu, aber nie näher als [constant STAND_OFF] Meter.
## Ist das Ziel vernichtet, endet der Befehl.

## Abstand der Lageprüfung in Sekunden.
const CHECK_INTERVAL: float = 0.5
## Näher (m) fährt der Panzer an das Ziel nicht heran.
const STAND_OFF: float = 45.0
## Zuschlag (m) auf [constant STAND_OFF], ab dem nicht mehr nachgerückt wird.
const ARRIVAL_SLACK: float = 3.0
## Hat sich das Ziel um mehr als so viele Meter bewegt, wird der Weg neu geplant.
const REPLAN_DISTANCE: float = 15.0
## Höchstzahl teurer Prüfungen der Schussbahn je Lageprüfung.
const MAX_CHECKS: int = 6

## Restzeit bis zur nächsten Lageprüfung (s).
var _check_left: float = 0.0
## Ort des Ziels, zu dem die laufende Fahrt geplant wurde.
var _planned_for: Vector3 = Vector3.INF
## Die Fahrt zum Ziel wurde aufgegeben (Weg versperrt); nicht erneut versuchen,
## solange das Ziel dort bleibt.
var _gave_up: bool = false


## Erzeugt den Zustand: Angriff auf [param target] ([Squad] oder [Tank]).
func _init(commander: TankCommander, target: Node3D) -> void:
	super(commander)
	_commander.get_focus_selector().set_focus(target)


## Ein Angriffsbefehl hebt das Feuerverbot auf.
func enter() -> void:
	_commander.get_tank().set_hold_fire(false)


## Gibt die Zielwahl wieder frei und hält an.
func exit() -> void:
	_commander.get_focus_selector().set_focus(null)
	_commander.get_drive().stop()


## Prüft die Lage und fährt heran oder hält zum Feuern an.
func update(delta: float) -> void:
	_check_left -= delta
	if _check_left > 0.0:
		return
	_check_left = CHECK_INTERVAL
	var focus := _commander.get_focus_selector().get_focus()
	if focus == null:
		_commander.change_state(TankIdleState.new(_commander))
		return
	var drive := _commander.get_drive()
	if _can_engage_focus():
		drive.stop()
		_planned_for = Vector3.INF
		return
	var point := _position_of(focus)
	if _planned_for.distance_to(point) > REPLAN_DISTANCE:
		_gave_up = false
	if _gave_up or (drive.is_driving() and _planned_for.distance_to(point) <= REPLAN_DISTANCE):
		return
	var tank := _commander.get_tank()
	var offset := point - tank.global_position
	offset.y = 0.0
	if offset.length() <= STAND_OFF + ARRIVAL_SLACK:
		return  # schon nah genug: stehen bleiben und auf Sicht warten
	_planned_for = point
	drive.drive_to(point - offset.normalized() * STAND_OFF)


## Eine aufgegebene Fahrt wird nicht sofort wiederholt.
func on_drive_finished(reached: bool) -> void:
	_gave_up = not reached


## Liefert [code]&"attack"[/code].
func get_kind() -> StringName:
	return &"attack"


## Liefert [code]true[/code], wenn die Kanone ein Einzelziel des Befohlenen
## jetzt bekämpfen kann.
func _can_engage_focus() -> bool:
	var gun := _commander.get_tank().get_main_gun()
	var checks := 0
	for candidate in _commander.get_focus_selector().focus_candidates():
		if gun.can_engage(candidate):
			return true
		checks += 1
		if checks >= MAX_CHECKS:
			break
	return false


## Liefert den Ort von [param focus]: den Panzer bzw. die Mitte des Trupps.
static func _position_of(focus: Node3D) -> Vector3:
	return (focus as Squad).get_center() if focus is Squad else focus.global_position
