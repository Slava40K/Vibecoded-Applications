class_name SoldierGrenadier
extends RefCounted
## Handgranaten eines Soldaten: Vorrat, Entscheidung zum Wurf und Wurfablauf.
##
## Einzelverantwortung (SRP) neben [SoldierCombat]: Der Soldat wirft von
## selbst, wenn ein Gegner in Wurfweite ist, dessen Position der Trupp
## ungefähr kennt (gerade gesehen oder kürzlich verloren, [SquadKnowledge]).
## Regeln:
## - Jeder Soldat trägt [constant START_COUNT] Granate, je nach Trupptyp mehr
##   ([member SquadType.grenades_per_soldier], z. B. Sturmtrupp 3).
## - Nicht näher als [method min_throw_distance] (eigene Splitter) und nicht,
##   wenn ein Kamerad nahe am Ziel ist.
## - Die Flugbahn muss frei sein (kein Dach, keine Wand, kein Baum im Weg).
## - Pro Trupp höchstens ein Wurf je [constant Squad.GRENADE_INTERVAL]
##   Sekunden ([method Squad.claim_grenade_throw]), damit nicht alle zehn
##   Granaten auf einmal fliegen.
## - Bevorzugt wird die Stelle mit den meisten bekannten Gegnern.
## Getroffen wird ungefähr: Die Streuung wächst mit der Entfernung, mit der
## Niederhaltung und bei verlorenem Kontakt.
##
## Rauchgranaten ([member SquadType.smoke_per_soldier]) haben einen eigenen
## Vorrat und fliegen nur auf Befehl ([method order_throw] mit [code]smoke[/code]).
##
## Vertrag mit "Graphics-Modelling" (optional): [code]SoldierModel.play_throw(target, smoke)[/code],
## [code]get_hand_position()[/code], Konstante [code]THROW_RELEASE[/code].

## Granaten je Soldat zu Beginn.
const START_COUNT: int = 1
## Abstand der Wurfentscheidungen in Sekunden.
const DECISION_INTERVAL: float = 1.0
## Dauer des ganzen Wurfs (Ausholen bis wieder schussbereit) in Sekunden.
const THROW_DURATION: float = 1.0
## Zeitpunkt des Loslassens, falls das Modell keinen eigenen angibt (s).
const DEFAULT_RELEASE: float = 0.55
## Abwurfwinkel über der Waagerechten in Grad.
const THROW_ANGLE_DEG: float = 40.0
## Sicherheitsabstand über den Todesradius hinaus (eigene Splitter, m).
const SELF_SAFETY_MARGIN: float = 5.0
## Kein Wurf, wenn ein Kamerad näher als Todesradius plus dies am Ziel ist (m).
const FRIENDLY_MARGIN: float = 2.0
## Gegner in diesem Umkreis (m) um eine Zielstelle zählen zusammen.
const CLUSTER_RADIUS: float = 4.0
## Größter Höhenunterschied zum Ziel (m).
const MAX_HEIGHT_DIFFERENCE: float = 4.0
## Grundstreuung, Streuung je Meter, Zuschläge für Niederhaltung und verlorenen Kontakt (m).
const SCATTER_BASE: float = 1.0
const SCATTER_PER_METER: float = 0.06
const SCATTER_SUPPRESSED: float = 2.0
const SCATTER_LOST_CONTACT: float = 2.0
## Befohlener Wurf: so weit (m) bleibt der Soldat beim Heranlaufen innerhalb
## der Wurfweite, damit er sicher ankommt.
const ORDER_APPROACH_MARGIN: float = 2.0
## Befohlener Wurf: so viel (m) darf das Ziel nach dem Heranlaufen noch
## außerhalb der Wurfweite liegen (Weg versperrt: sonst entfällt der Befehl).
const ORDER_RANGE_TOLERANCE: float = 1.5
## Höchstzahl geprüfter Zielstellen je Entscheidung.
const MAX_CANDIDATES: int = 3
## Abschnitte bei der Prüfung der Flugbahn.
const ARC_SEGMENTS: int = 10
## Hindernisse so nah am Ziel (m) zählen nicht (die Granate soll ja dort
## landen; bei einem Ziel im Graben streift sie sonst die Brustwehr).
const ARC_TARGET_TOLERANCE: float = 2.5

## Wurf begonnen ([param target] = Zielpunkt).
signal throw_started(target: Vector3)

## Der werfende Soldat.
var _soldier: Soldier
## Granatentyp der Partei.
var _data: GrenadeData
## Verbleibende Granaten.
var _count: int = START_COUNT
## Rauchgranatentyp der Partei.
var _smoke_data: GrenadeData
## Verbleibende Rauchgranaten.
var _smoke_count: int = 0
## Ist der laufende Wurf eine Rauchgranate?
var _throwing_smoke: bool = false
## Zufallsgenerator.
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Restzeit bis zur nächsten Entscheidung (s).
var _decide_left: float
## Restzeit bis zum Loslassen (s); negativ = schon losgelassen oder kein Wurf.
var _release_left: float = -1.0
## Restzeit des Wurfs (s); 0 = kein Wurf.
var _throw_left: float = 0.0
## Zielpunkt des laufenden Wurfs (schon gestreut).
var _target: Vector3 = Vector3.ZERO
## Liegt ein befohlener Wurf an ([method order_throw])?
var _ordered: bool = false
## Zielpunkt des befohlenen Wurfs (noch ungestreut).
var _ordered_target: Vector3 = Vector3.ZERO
## Gilt der befohlene Wurf einer Rauchgranate?
var _ordered_smoke: bool = false


## Erzeugt die Granatenverwaltung für [param soldier].
func _init(soldier: Soldier) -> void:
	_soldier = soldier
	_data = Grenades.for_faction(soldier.get_faction())
	_count = soldier.get_starting_grenades()
	_smoke_data = Grenades.smoke_for_faction(soldier.get_faction())
	_smoke_count = soldier.get_starting_smoke()
	_rng.randomize()
	_decide_left = _rng.randf_range(0.0, DECISION_INTERVAL)


## Ein Schritt. [param may_throw] = der Soldat darf gerade von selbst kämpfen
## (Zustand, Feuerbefehl, nicht unterwegs, nicht festgenagelt).
## [param may_obey] = er kann einen befohlenen Wurf ausführen (wie
## [param may_throw], aber auch bei "Feuer halten").
func update(delta: float, may_throw: bool, may_obey: bool = false) -> void:
	if _throw_left > 0.0:
		_update_throw(delta)
		return
	if _ordered:
		if may_obey:
			_try_ordered_throw()
		return
	if _count <= 0 or not may_throw:
		return
	_decide_left -= delta
	if _decide_left > 0.0:
		return
	_decide_left = DECISION_INTERVAL
	_try_start_throw()


## Liefert [code]true[/code], solange ein Wurf läuft.
func is_throwing() -> bool:
	return _throw_left > 0.0


## Liefert den Zielpunkt des laufenden Wurfs.
func get_throw_target() -> Vector3:
	return _target


## Liefert die Zahl der verbleibenden Granaten.
func get_count() -> int:
	return _count


## Liefert die Zahl der verbleibenden Rauchgranaten.
func get_smoke_count() -> int:
	return _smoke_count


## Liefert den Granatentyp, mit [param smoke] den der Rauchgranate.
func get_data(smoke: bool = false) -> GrenadeData:
	return _smoke_data if smoke else _data


## Befiehlt einen Wurf auf [param point] (Einzelbefehl des Spielers). Er
## geht vor die eigene Wurfentscheidung, braucht keinen bekannten Gegner und
## wartet nicht auf den Wurftakt des Trupps. Ausgeführt wird er, sobald der
## Soldat steht und nicht festgenagelt ist; liegt [param point] dann außer
## Wurfweite, entfällt er. Vorher [method can_throw_at] prüfen.
## [param smoke] = Rauchgranate.
func order_throw(point: Vector3, smoke: bool = false) -> void:
	_ordered = true
	_ordered_smoke = smoke
	_ordered_target = point


## Verwirft einen noch nicht begonnenen befohlenen Wurf (z. B. neuer Marschbefehl).
func cancel_order() -> void:
	_ordered = false


## Liefert [code]true[/code], solange ein befohlener Wurf ansteht.
func has_order() -> bool:
	return _ordered


## Liefert den Zielpunkt des befohlenen Wurfs.
func get_ordered_target() -> Vector3:
	return _ordered_target


## Liefert [code]true[/code], wenn ein Wurf auf [param point] grundsätzlich
## möglich ist: noch eine Granate und nicht näher als [method min_throw_distance].
## Die Wurfweite zählt nicht (der Soldat kann heranlaufen).
## [param smoke] = Rauchgranate.
func can_throw_at(point: Vector3, smoke: bool = false) -> bool:
	return _stock(smoke) > 0 and _flat_distance(point) >= min_throw_distance(smoke)


## Bricht einen laufenden Wurf ab (Tod vor dem Loslassen: die Granate bleibt unbenutzt).
func cancel() -> void:
	_throw_left = 0.0
	_release_left = -1.0
	_ordered = false


## Kleinste Wurfweite: Todesradius plus Sicherheitsabstand. [param smoke] = Rauchgranate.
func min_throw_distance(smoke: bool = false) -> float:
	return get_data(smoke).kill_radius + SELF_SAFETY_MARGIN


## Liefert den Vorrat an Handgranaten, mit [param smoke] den an Rauchgranaten.
func _stock(smoke: bool) -> int:
	return _smoke_count if smoke else _count


## Liefert die Abwurfgeschwindigkeit, mit der ein Körper von [param from]
## unter [param angle_deg] Grad bei Schwerkraft [param gravity] nach [param to]
## fliegt (Wurfparabel ohne Luftwiderstand). Liegt das Ziel zu hoch für den
## Winkel, wird er steiler gewählt.
static func launch_velocity(from: Vector3, to: Vector3, angle_deg: float, gravity: float) -> Vector3:
	var flat := Vector3(to.x - from.x, 0.0, to.z - from.z)
	var distance := maxf(flat.length(), 0.1)
	var height := to.y - from.y
	var theta := deg_to_rad(angle_deg)
	theta = maxf(theta, atan2(height, distance) + deg_to_rad(15.0))
	var denominator := 2.0 * pow(cos(theta), 2.0) * (distance * tan(theta) - height)
	var speed := sqrt(gravity * distance * distance / maxf(denominator, 0.01))
	return flat.normalized() * speed * cos(theta) + Vector3.UP * speed * sin(theta)


# ================================================================ Entscheidung

## Sucht eine Zielstelle und beginnt den Wurf, wenn eine passt.
func _try_start_throw() -> void:
	var squad := _soldier.get_squad()
	if squad == null:
		return
	var now := VisionService.now()
	var candidates := _candidate_positions(squad.get_knowledge(), now)
	if candidates.is_empty():
		return
	for candidate: Dictionary in _ranked(candidates).slice(0, MAX_CANDIDATES):
		var point: Vector3 = candidate["position"]
		if _friend_near(point) or not _arc_is_clear(_hand_position(), point):
			continue
		if not squad.claim_grenade_throw(now):
			return
		_start_throw(_scattered(point, candidate["lost"]))
		return


## Führt den befohlenen Wurf aus, wenn das Ziel in Wurfweite liegt; sonst
## (oder ohne Granate) entfällt der Befehl. Die Flugbahn wird nicht geprüft:
## Der Spieler entscheidet, wohin geworfen wird.
func _try_ordered_throw() -> void:
	_ordered = false
	if _stock(_ordered_smoke) <= 0:
		return
	var distance := _flat_distance(_ordered_target)
	if distance < min_throw_distance(_ordered_smoke) \
			or distance > get_data(_ordered_smoke).max_throw_range + ORDER_RANGE_TOLERANCE:
		return
	_start_throw(_scattered(_ordered_target, false), _ordered_smoke)


## Liefert den waagerechten Abstand des Soldaten zu [param point].
func _flat_distance(point: Vector3) -> float:
	var origin := _soldier.global_position
	return Vector2(point.x - origin.x, point.z - origin.z).length()


## Liefert die bekannten Gegnerstellen in Wurfweite: [code]{position, lost}[/code].
func _candidate_positions(knowledge: SquadKnowledge, now: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var points: Array[Dictionary] = []
	for enemy: Soldier in knowledge.current_contacts(now):
		points.append({"position": enemy.global_position, "lost": false})
	for point: Vector3 in knowledge.last_known_positions(now):
		points.append({"position": point, "lost": true})
	var origin := _soldier.global_position
	for entry: Dictionary in points:
		var point: Vector3 = entry["position"]
		var distance := Vector2(point.x - origin.x, point.z - origin.z).length()
		if distance < min_throw_distance() or distance > _data.max_throw_range:
			continue
		if absf(point.y - origin.y) > MAX_HEIGHT_DIFFERENCE:
			continue
		result.append(entry)
	return result


## Ordnet die Stellen: zuerst die mit den meisten Gegnern im Umkreis, dann die nächste.
func _ranked(candidates: Array[Dictionary]) -> Array[Dictionary]:
	var origin := _soldier.global_position
	for entry: Dictionary in candidates:
		var point: Vector3 = entry["position"]
		var cluster := 0
		for other: Dictionary in candidates:
			if point.distance_to(other["position"]) <= CLUSTER_RADIUS:
				cluster += 1
		entry["score"] = cluster * 100.0 - origin.distance_to(point)
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["score"] > b["score"])
	return candidates


## Liefert [code]true[/code], wenn ein lebender Kamerad nahe an [param point] ist.
func _friend_near(point: Vector3) -> bool:
	var danger := _data.kill_radius + FRIENDLY_MARGIN
	for node in _soldier.get_tree().get_nodes_in_group(&"soldiers"):
		var other := node as Soldier
		if other and other != _soldier and other.get_faction() == _soldier.get_faction() and other.is_alive():
			if Vector2(other.global_position.x - point.x, other.global_position.z - point.z).length() < danger:
				return true
	return false


## Prüft die Wurfparabel von [param from] nach [param to] auf Hindernisse.
func _arc_is_clear(from: Vector3, to: Vector3) -> bool:
	var velocity := launch_velocity(from, to, THROW_ANGLE_DEG, _gravity())
	var flat_speed := Vector2(velocity.x, velocity.z).length()
	var duration := Vector2(to.x - from.x, to.z - from.z).length() / maxf(flat_speed, 0.1)
	var space := _soldier.get_world_3d().direct_space_state
	var previous := from
	for i in range(1, ARC_SEGMENTS + 1):
		var t := duration * i / ARC_SEGMENTS
		var point := from + velocity * t + Vector3.DOWN * 0.5 * _gravity() * t * t
		if point.distance_to(to) > ARC_TARGET_TOLERANCE:
			var query := PhysicsRayQueryParameters3D.create(previous, point, LineOfSight.BLOCKING_MASK)
			if not space.intersect_ray(query).is_empty():
				return false
		previous = point
	return true


## Streut den Zielpunkt [param point] (siehe Klassenbeschreibung).
func _scattered(point: Vector3, lost: bool) -> Vector3:
	var distance := _soldier.global_position.distance_to(point)
	var radius := SCATTER_BASE + SCATTER_PER_METER * distance + SCATTER_SUPPRESSED * _soldier.get_suppression()
	if lost:
		radius += SCATTER_LOST_CONTACT
	var offset := Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * radius
	return point + Vector3(offset.x, 0.0, offset.y)


# ================================================================ Wurf

## Beginnt den Wurf auf [param target]. [param smoke] = Rauchgranate.
func _start_throw(target: Vector3, smoke: bool = false) -> void:
	_target = target
	_throwing_smoke = smoke
	_throw_left = THROW_DURATION
	_release_left = _release_time()
	_soldier.call_model(&"play_throw", [target, smoke])
	throw_started.emit(target)


## Zählt den Wurf herunter und lässt die Granate zur rechten Zeit los.
func _update_throw(delta: float) -> void:
	_throw_left -= delta
	if _release_left >= 0.0:
		_release_left -= delta
		if _release_left < 0.0:
			_release()
	if _throw_left <= 0.0:
		_throw_left = 0.0


## Lässt die Granate los: erzeugen, abwerfen, melden. Der Ruf „Handgranate!“
## ([signal GameEvents.grenade_thrown]) gilt nur Splittergranaten.
func _release() -> void:
	if not _soldier.is_alive() or _stock(_throwing_smoke) <= 0:
		return
	var world := _soldier.get_tree().current_scene
	if world == null:
		return
	if _throwing_smoke:
		_smoke_count -= 1
	else:
		_count -= 1
	var from := _hand_position()
	var grenade := Grenade.new()
	grenade.setup(get_data(_throwing_smoke), _soldier.get_faction())
	world.add_child(grenade)
	grenade.launch(from, launch_velocity(from, _target, THROW_ANGLE_DEG, _gravity()))
	if not _throwing_smoke:
		GameEvents.grenade_thrown.emit(_soldier, from, _target)


## Liefert die Wurfhand: vom Modell, sonst Schulterhöhe vor dem Körper.
func _hand_position() -> Vector3:
	var model := _soldier.get_model()
	if model and model.has_method(&"get_hand_position"):
		return model.call(&"get_hand_position")
	return _soldier.global_position + Vector3.UP * 1.6 - _soldier.global_basis.z * 0.3


## Liefert den Zeitpunkt des Loslassens: Konstante des Modells oder [constant DEFAULT_RELEASE].
func _release_time() -> float:
	var model := _soldier.get_model()
	if model and model.get_script():
		var constants: Dictionary = (model.get_script() as Script).get_script_constant_map()
		for key: Variant in constants:
			if str(key) == "THROW_RELEASE":
				return float(constants[key])
	return DEFAULT_RELEASE


## Liefert die Schwerkraft der Physik.
static func _gravity() -> float:
	return float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
