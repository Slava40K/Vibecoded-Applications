class_name AtGunMount
extends RefCounted
## Richtantrieb einer Panzerabwehkanone: schwenkt das Geschütz mit begrenzter
## Geschwindigkeit zur Seite und hebt oder senkt das Rohr.
##
## Die Stellung selbst hält das Modell ([AtGunVisual]); diese Klasse fährt sie
## an (wie [TankTurret] beim Panzer). Anders als ein Turm schwenkt das
## Geschütz nur im Seitenrichtbereich seines Bauplans
## ([member AtGunBlueprint.traverse_limit]); Ziele außerhalb kann es nicht
## bekämpfen.

## Richtgeschwindigkeit zur Seite und in der Höhe in Grad je Sekunde
## (Handräder).
const TRAVERSE_SPEED: float = 14.0
const ELEVATION_SPEED: float = 8.0
## Das Geschütz liegt auf dem Ziel, wenn beide Winkel höchstens so weit
## abweichen (Grad).
const ON_TARGET_TOLERANCE: float = 1.0

## Modell des Geschützes.
var _visual: AtGunVisual
## Dreht sich das ganze Geschütz (Drehbettung), sonst [code]null[/code].
var _turntable: Node3D
var _rest_yaw: float = 0.0


## Erzeugt den Richtantrieb für das Modell [param visual].
func _init(visual: AtGunVisual, turntable: Node3D = null) -> void:
	_visual = visual
	_turntable = turntable
	if turntable:
		_rest_yaw = turntable.rotation.y


## Richtet das Geschütz [param delta] Sekunden lang auf den Punkt
## [param point] (Weltkoordinaten). Liefert [code]true[/code], sobald das
## Rohr auf dem Punkt liegt.
func aim_towards(point: Vector3, delta: float) -> bool:
	_move_to(_visual.aim_angles_to(point), delta)
	return is_on(point)


## Fährt das Geschütz [param delta] Sekunden lang in die Ruhelage (nach vorn,
## Rohr waagerecht).
func return_to_rest(delta: float) -> void:
	_move_to(Vector2(wrapf(_rest_yaw - _turntable.rotation.y, -PI, PI) if _turntable else 0.0, 0.0), delta)


## Liefert [code]true[/code], wenn das Rohr bis auf [param tolerance] Grad auf
## den Punkt [param point] zeigt und der Punkt im Richtbereich liegt.
func is_on(point: Vector3, tolerance: float = ON_TARGET_TOLERANCE) -> bool:
	if not can_reach(point):
		return false
	var wanted := _visual.aim_angles_to(point)
	var limit := deg_to_rad(tolerance)
	return absf(_visual.get_traverse() - wanted.x) <= limit and absf(_visual.get_elevation() - wanted.y) <= limit


## Liefert [code]true[/code], wenn der Punkt [param point] im Seiten- und
## Höhenrichtbereich des Geschützes liegt.
func can_reach(point: Vector3) -> bool:
	if _turntable:
		var bp := _visual.get_blueprint()
		var elevation := rad_to_deg(_visual.aim_angles_to(point).y)
		return elevation >= bp.elevation_min and elevation <= bp.elevation_max
	return _visual.can_reach(point)


## Fährt die Winkel [param wanted] (x = Seite, y = Höhe, Bogenmaß) an.
func _move_to(wanted: Vector2, delta: float) -> void:
	if _turntable:
		_turntable.rotate_y(clampf(wanted.x, -deg_to_rad(TRAVERSE_SPEED) * delta, deg_to_rad(TRAVERSE_SPEED) * delta))
	else:
		_visual.set_traverse(move_toward(_visual.get_traverse(), wanted.x, deg_to_rad(TRAVERSE_SPEED) * delta))
	_visual.set_elevation(move_toward(_visual.get_elevation(), wanted.y, deg_to_rad(ELEVATION_SPEED) * delta))
