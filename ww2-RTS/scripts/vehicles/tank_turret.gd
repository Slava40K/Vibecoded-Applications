class_name TankTurret
extends RefCounted
## Richtantrieb eines Panzers: dreht den Turm und hebt das Rohr mit begrenzter
## Geschwindigkeit auf einen Punkt zu.
##
## Die Winkel selbst hält das Modell ([TankVisual]); diese Klasse fährt sie
## Schritt für Schritt an und sagt, wann die Kanone auf dem Ziel liegt. Der
## Höhenrichtbereich kommt aus dem [TankBlueprint], die Geschwindigkeiten aus
## dem [TankSpec].

## So genau (Grad) muss die Kanone auf dem Ziel liegen, bevor sie feuert.
const ON_TARGET_TOLERANCE: float = 0.6

## Modell, dessen Turm und Rohr bewegt werden.
var _visual: TankVisual
## Dreh- und Höhenrichtgeschwindigkeit im Bogenmaß je Sekunde.
var _yaw_speed: float
var _elevation_speed: float


## Erzeugt den Richtantrieb für das Modell [param visual] mit den
## Geschwindigkeiten aus [param spec].
func _init(visual: TankVisual, spec: TankSpec) -> void:
	_visual = visual
	_yaw_speed = deg_to_rad(spec.turret_speed)
	_elevation_speed = deg_to_rad(spec.elevation_speed)


## Dreht Turm und Rohr [param delta] Sekunden lang auf den Punkt
## [param point] (Weltkoordinaten) zu. Liefert [code]true[/code], sobald die
## Kanone auf dem Punkt liegt.
func aim_towards(point: Vector3, delta: float) -> bool:
	_move_to(_visual.aim_angles_to(point), delta)
	return is_on(point)


## Dreht Turm und Rohr [param delta] Sekunden lang in die Ruhelage (nach vorn,
## Rohr waagerecht).
func return_to_rest(delta: float) -> void:
	_move_to(Vector2.ZERO, delta)


## Liefert [code]true[/code], wenn die Kanone bis auf [param tolerance] Grad
## auf den Punkt [param point] zeigt und der Punkt im Höhenrichtbereich liegt.
func is_on(point: Vector3, tolerance: float = ON_TARGET_TOLERANCE) -> bool:
	if not can_reach(point):
		return false
	var wanted := _visual.aim_angles_to(point)
	var limit := deg_to_rad(tolerance)
	return absf(angle_difference(_visual.get_turret_yaw(), wanted.x)) <= limit \
			and absf(_visual.get_gun_elevation() - wanted.y) <= limit


## Liefert [code]true[/code], wenn das Rohr hoch oder tief genug kommt, um auf
## den Punkt [param point] zu zeigen (der Turm dreht rundum).
func can_reach(point: Vector3) -> bool:
	var bp := _visual.get_blueprint()
	var elevation := rad_to_deg(_visual.aim_angles_to(point).y)
	return elevation >= bp.elevation_min and elevation <= bp.elevation_max


## Liefert den Winkel in Grad, um den der Turm noch drehen muss, bis er zum
## Punkt [param point] zeigt.
func yaw_error_to(point: Vector3) -> float:
	return rad_to_deg(absf(angle_difference(_visual.get_turret_yaw(), _visual.aim_angles_to(point).x)))


## Fährt die Winkel [param wanted] (x = Turm, y = Rohr, Bogenmaß) an.
func _move_to(wanted: Vector2, delta: float) -> void:
	var bp := _visual.get_blueprint()
	_visual.set_turret_yaw(rotate_toward(_visual.get_turret_yaw(), wanted.x, _yaw_speed * delta))
	var elevation := clampf(wanted.y, deg_to_rad(bp.elevation_min), deg_to_rad(bp.elevation_max))
	_visual.set_gun_elevation(move_toward(_visual.get_gun_elevation(), elevation, _elevation_speed * delta))
