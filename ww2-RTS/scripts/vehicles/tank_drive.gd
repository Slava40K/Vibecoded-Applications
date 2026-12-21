class_name TankDrive
extends RefCounted
## Fahrwerk eines Panzers: fährt einen geplanten Weg ab.
##
## Ablauf je Schritt ([method update]): zum nächsten Wegpunkt wenden (bei
## großem Fehlwinkel auf der Stelle), beschleunigen oder bremsen, vorrücken,
## die Wanne auf das Gelände setzen ([TankGroundProbe]) und die Ketten des
## Modells mitlaufen lassen. Den Weg liefert der [TankRoutePlanner].
##
## Hindernisse: Bäume und Zäune vor dem Bug walzt der Panzer nieder
## ([method Destructible.knock_down]). Vor festen Hindernissen (Gebäude,
## Sandsäcke, andere Panzer, Wracks) hält er an und versucht, seitlich
## auszuweichen. Gelingt das nicht, gibt er die Fahrt auf ([signal blocked]).
##
## Soldaten hält der Körper des Panzers auf Abstand; überfahren werden sie nicht.

## Der Panzer hat das Ziel der Fahrt erreicht.
signal arrived
## Der Panzer hat die Fahrt aufgegeben, weil der Weg versperrt ist.
signal blocked

## Ein Zwischenpunkt gilt ab diesem Abstand (m) als erreicht, das Ziel ab jenem.
const WAYPOINT_RADIUS: float = 2.5
const ARRIVAL_RADIUS: float = 0.8
## Ab diesem Fehlwinkel (Grad) wendet der Panzer auf der Stelle.
const PIVOT_ANGLE: float = 50.0
## Bei diesem Fehlwinkel (Grad) fährt er noch mit vollem Tempo.
const FULL_SPEED_ANGLE: float = 8.0
## Am Ziel gilt die befohlene Blickrichtung ab diesem Fehlwinkel (Grad) als erreicht.
const FACING_TOLERANCE: float = 2.0
## Abstand der Hindernisprüfung in Sekunden.
const PROBE_INTERVAL: float = 0.1
## Die Hindernisprüfung reicht mindestens so weit (m) vor den Bug und
## zusätzlich um den Bremsweg; so viel Abstand (m) bleibt nach dem Anhalten.
const PROBE_LENGTH: float = 2.0
const PROBE_MARGIN: float = 1.2
## Höhe des Prüfraums und sein Abstand über dem Boden (m).
const PROBE_HEIGHT: float = 1.0
const PROBE_LIFT: float = 0.7
## Ausweichen: Winkel (Grad) zur Fahrtrichtung, die nacheinander versucht
## werden, und Strecke (m) des seitlichen Umwegs.
const DETOUR_ANGLES: Array[float] = [40.0, 65.0, 90.0, 115.0]
const DETOUR_LENGTH: float = 9.0
## Höchstzahl der Ausweichversuche je Fahrt.
const MAX_DETOURS: int = 5
## So lange (s) wartet der Panzer vor einem Hindernis ohne Ausweg, bevor er aufgibt.
const BLOCKED_PATIENCE: float = 2.0
## Unter diesem Tempo (m/s) gilt der Panzer als stehend.
const STANDING_SPEED: float = 0.4
## So schnell gleicht die Wanne Höhe und Neigung an das Gelände an (1/s).
const POSE_SMOOTHING: float = 8.0

## Der bewegte Panzer.
var _tank: Tank
## Fahrwerte des Typs.
var _mobility: TankMobility
## Wegplanung und Bodentaster.
var _planner: TankRoutePlanner
var _ground: TankGroundProbe
## Restliche Wegpunkte der Fahrt; der letzte ist das Ziel.
var _route: PackedVector3Array = PackedVector3Array()
## Befohlene Blickrichtung am Ziel ([constant Vector3.ZERO] = Fahrtrichtung behalten).
var _final_facing: Vector3 = Vector3.ZERO
## Läuft gerade eine Fahrt (auch das letzte Wenden am Ziel)?
var _active: bool = false
## Fahrtrichtung (Bogenmaß, 0 = nach −Z) und Tempo (m/s).
var _yaw: float = 0.0
var _speed: float = 0.0
## Zurückgelegter Weg beider Ketten (m) für das Modell.
var _track_left: float = 0.0
var _track_right: float = 0.0
## Restzeit bis zur nächsten Hindernisprüfung (s).
var _probe_left: float = 0.0
## Steht gerade ein festes Hindernis vor dem Bug, und wie lange schon (s)?
var _obstructed: bool = false
var _blocked_time: float = 0.0
## Zahl der Ausweichversuche dieser Fahrt.
var _detours: int = 0
## Vor dem Anfahren erst auf der Stelle zum nächsten Wegpunkt drehen (nach
## dem Ausweichen, damit der Panzer nicht in das Hindernis einlenkt).
var _pivot_first: bool = false
## Form der Hindernisprüfung (die Länge wird je Prüfung gesetzt).
var _probe_shape: BoxShape3D = BoxShape3D.new()


## Erzeugt das Fahrwerk von [param tank].
func _init(tank: Tank) -> void:
	_tank = tank
	_mobility = TankMobility.for_kind(tank.kind)
	_planner = TankRoutePlanner.new(tank.get_blueprint().hull_width, [tank.get_body().get_rid()])
	_ground = TankGroundProbe.new(tank.get_blueprint(), tank.get_body())
	_probe_shape.size = Vector3(tank.get_blueprint().hull_width + 0.3, PROBE_HEIGHT, PROBE_LENGTH)


## Fährt nach [param target]. Mit [param final_facing] dreht sich die Wanne am
## Ziel in diese Richtung, sonst behält sie die Fahrtrichtung.
func drive_to(target: Vector3, final_facing: Vector3 = Vector3.ZERO) -> void:
	_yaw = _yaw_of(-_tank.global_basis.z)
	_route = _planner.plan(_tank, _tank.global_position, target)
	_final_facing = Vector3(final_facing.x, 0.0, final_facing.z)
	_active = true
	_detours = 0
	_blocked_time = 0.0
	_obstructed = false
	_pivot_first = false
	_probe_left = 0.0


## Bricht die Fahrt ab; der Panzer bremst und bleibt stehen.
func stop() -> void:
	_route = PackedVector3Array()
	_final_facing = Vector3.ZERO
	_active = false


## Liefert [code]true[/code], solange eine Fahrt läuft.
func is_driving() -> bool:
	return _active


## Liefert [code]true[/code], solange sich der Panzer merklich bewegt.
func is_moving() -> bool:
	return absf(_speed) > STANDING_SPEED


## Liefert das Tempo in m/s.
func get_speed() -> float:
	return _speed


## Liefert die Fahrwerte des Panzers.
func get_mobility() -> TankMobility:
	return _mobility


## Liefert das Ziel der laufenden Fahrt oder den Standort, wenn keine läuft.
func get_destination() -> Vector3:
	return _route[_route.size() - 1] if not _route.is_empty() else _tank.global_position


## Liefert die restlichen Wegpunkte der Fahrt (für Tests und Anzeigen).
func get_route() -> PackedVector3Array:
	return _route.duplicate()


## Ein Fahrschritt von [param delta] Sekunden.
func update(delta: float) -> void:
	if not _active and absf(_speed) < 0.001:
		return
	var turned := 0.0
	var target_speed := 0.0
	if _active:
		if _route.is_empty():
			turned = _turn_towards(_final_facing, delta)
			if _final_facing == Vector3.ZERO or absf(_angle_to(_final_facing)) <= deg_to_rad(FACING_TOLERANCE):
				_finish(arrived)
		else:
			var to_point := _flat(_route[0] - _tank.global_position)
			turned = _turn_towards(to_point, delta)
			target_speed = _speed_for(to_point, delta)
	_speed = move_toward(_speed, target_speed, (_mobility.acceleration if target_speed > _speed else _mobility.braking) * delta)
	var step := _speed * delta
	_apply_pose(_tank.global_position + Basis(Vector3.UP, _yaw) * Vector3.FORWARD * step, delta)
	_track_left += step - turned * _mobility.track_center
	_track_right += step + turned * _mobility.track_center
	_tank.get_visual().set_track_travel(_track_left, _track_right)
	if _active and not _route.is_empty():
		_advance_route()


## Dreht die Wanne höchstens einen Schritt weit in Richtung [param direction].
## Liefert den gedrehten Winkel (Bogenmaß, links positiv).
func _turn_towards(direction: Vector3, delta: float) -> float:
	if direction.length_squared() < 0.0001:
		return 0.0
	var error := _angle_to(direction)
	var turn := signf(error) * minf(absf(error), deg_to_rad(_mobility.turn_rate) * delta)
	_yaw = wrapf(_yaw + turn, -PI, PI)
	return turn


## Liefert das Wunschtempo auf dem Weg zum nächsten Wegpunkt in Richtung
## [param to_point]: langsam bei großem Fehlwinkel, null vor einem
## Hindernis, rechtzeitig bremsen vor dem Ziel.
func _speed_for(to_point: Vector3, delta: float) -> float:
	var error := absf(rad_to_deg(_angle_to(to_point)))
	if _pivot_first and error <= FULL_SPEED_ANGLE:
		_pivot_first = false
	if error >= PIVOT_ANGLE or _pivot_first:
		return 0.0
	_probe_left -= delta
	if _probe_left <= 0.0:
		_probe_left = PROBE_INTERVAL
		_obstructed = _clear_or_detect_obstacle()
	if _obstructed:
		_blocked_time += delta
		if absf(_speed) < STANDING_SPEED:
			_avoid_or_give_up()
		return 0.0
	_blocked_time = 0.0
	var speed := _mobility.max_speed * clampf(remap(error, FULL_SPEED_ANGLE, PIVOT_ANGLE, 1.0, 0.25), 0.25, 1.0)
	if _route.size() == 1:
		# Bremsweg: v² = 2 · a · s
		speed = minf(speed, sqrt(2.0 * _mobility.braking * maxf(to_point.length() - ARRIVAL_RADIUS * 0.5, 0.0)) + 0.3)
	return speed


## Hakt erreichte Wegpunkte ab und beendet die Fahrt am Ziel.
func _advance_route() -> void:
	var distance := _flat(_route[0] - _tank.global_position).length()
	if _route.size() > 1:
		if distance <= WAYPOINT_RADIUS:
			_route.remove_at(0)
	elif distance <= ARRIVAL_RADIUS:
		_route.remove_at(0)
		if _final_facing == Vector3.ZERO:
			_finish(arrived)


## Setzt den Panzer an den Ort [param position] (waagerecht) auf das Gelände
## und gleicht Höhe und Neigung weich an.
func _apply_pose(position: Vector3, delta: float) -> void:
	var pose := _ground.pose_at(_tank.get_world_3d().direct_space_state, position, _yaw)
	var weight := 1.0 - exp(-POSE_SMOOTHING * delta)
	var current := _tank.global_transform
	var basis := Basis(current.basis.get_rotation_quaternion().slerp(pose.basis.get_rotation_quaternion(), weight))
	# Die Fahrtrichtung gilt sofort, nur Nicken und Rollen werden geglättet.
	var tilt := Basis(Vector3.UP, _yaw).inverse() * basis
	var euler := tilt.get_euler()
	basis = Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, euler.x) * Basis(Vector3.BACK, euler.z)
	_tank.global_transform = Transform3D(basis, Vector3(pose.origin.x, lerpf(current.origin.y, pose.origin.y, weight), pose.origin.z))


## Prüft den Raum vor dem Bug: walzt Bäume und Zäune nieder und liefert
## [code]true[/code], wenn ein festes Hindernis im Weg steht.
func _clear_or_detect_obstacle() -> bool:
	var solid := false
	# Vorausschauen: Bremsweg (v² / 2a) plus Abstand
	var reach := maxf(_speed * _speed / (2.0 * _mobility.braking) + PROBE_MARGIN, PROBE_LENGTH)
	for collider in _colliders_ahead(0.0, reach):
		if collider is Destructible:
			(collider as Destructible).knock_down(-_tank.global_basis.z)
		else:
			solid = true
	return solid


## Liefert die Hindernisse im Prüfraum, der [param reach] Meter vor den Bug
## reicht und um [param angle] (Bogenmaß, links positiv) gegen die
## Fahrtrichtung gedreht ist. Gelände und der eigene Körper zählen nicht.
func _colliders_ahead(angle: float, reach: float) -> Array[Node]:
	var bp := _tank.get_blueprint()
	var heading := Basis(Vector3.UP, _yaw + angle)
	_probe_shape.size.z = reach
	var center := _tank.global_position + Vector3.UP * (PROBE_LIFT + PROBE_HEIGHT * 0.5) \
			+ heading * Vector3.FORWARD * (bp.hull_length * 0.5 + reach * 0.5)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _probe_shape
	query.transform = Transform3D(heading, center)
	query.collision_mask = PhysicsLayers.WORLD | PhysicsLayers.DESTRUCTIBLE
	query.exclude = [_tank.get_body().get_rid()]
	var result: Array[Node] = []
	for hit in _tank.get_world_3d().direct_space_state.intersect_shape(query, 12):
		var collider := hit["collider"] as Node
		if collider and not TankGroundProbe.is_ground(collider) and not result.has(collider):
			result.append(collider)
	return result


## Weicht einem festen Hindernis seitlich aus oder gibt die Fahrt auf, wenn
## beide Seiten versperrt sind oder zu oft ausgewichen wurde.
func _avoid_or_give_up() -> void:
	if _detours < MAX_DETOURS:
		for degrees in DETOUR_ANGLES:
			for side: float in _detour_sides():
				var angle := deg_to_rad(degrees) * side
				if _solid_ahead(angle):
					continue
				_detours += 1
				var hull := _tank.get_blueprint().hull_length * 0.5
				_route.insert(0, _tank.global_position + Basis(Vector3.UP, _yaw + angle) * Vector3.FORWARD * (hull + DETOUR_LENGTH))
				_obstructed = false
				_blocked_time = 0.0
				_pivot_first = true
				return
	if _blocked_time >= BLOCKED_PATIENCE:
		_finish(blocked)


## Liefert die Seiten in der Reihenfolge, in der ausgewichen wird (+1 links,
## −1 rechts): zuerst die Seite, auf der der übernächste Wegpunkt liegt.
func _detour_sides() -> Array[float]:
	var ahead := _route[mini(1, _route.size() - 1)] - _tank.global_position
	var left := (Basis(Vector3.UP, _yaw) * Vector3.LEFT).dot(ahead) >= 0.0
	return [1.0, -1.0] if left else [-1.0, 1.0]


## Liefert [code]true[/code], wenn in der um [param angle] gedrehten Richtung
## auf der Länge des Umwegs ein festes Hindernis steht.
func _solid_ahead(angle: float) -> bool:
	for collider in _colliders_ahead(angle, DETOUR_LENGTH):
		if not collider is Destructible:
			return true
	return false


## Beendet die Fahrt und meldet [param outcome] ([signal arrived] oder [signal blocked]).
func _finish(outcome: Signal) -> void:
	stop()
	outcome.emit()


## Liefert den Winkel (Bogenmaß, links positiv) von der Fahrtrichtung zu
## [param direction].
func _angle_to(direction: Vector3) -> float:
	return wrapf(_yaw_of(direction) - _yaw, -PI, PI)


## Liefert den Kurs (Bogenmaß, 0 = nach −Z, links positiv) der Richtung [param direction].
static func _yaw_of(direction: Vector3) -> float:
	return atan2(-direction.x, -direction.z)


## Liefert [param v] ohne Höhenanteil.
static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
