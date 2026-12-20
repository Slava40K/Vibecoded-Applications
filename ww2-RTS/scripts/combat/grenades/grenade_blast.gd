class_name GrenadeBlast
extends RefCounted
## Wirkung einer Granatenexplosion auf Soldaten und zerstörbare Objekte.
##
## Regeln je Soldat (Abstand zur Körpermitte, Deckung über eine Sichtlinie
## vom Explosionspunkt zum Körper; Gelände, Gräben und Mauern schützen ganz,
## auch aus nächster Nähe, Bäume und Zäune zur Hälfte):
## - Näher als [constant DISMEMBER_DISTANCE] (waagerecht zu den Füßen): tot,
##   mit [constant DISMEMBER_CHANCE] reißt es Körperteile ab.
## - Bis zum Todesradius: tot mit [constant KILL_CHANCE], sonst verwundet.
## - Bis zum Splitterradius: Splittertreffer mit fallender Chance (höchstens
##   [constant FRAGMENT_CHANCE]); ein Treffer zählt wie ein Kugeltreffer.
##   Liegende ([constant PRONE_FACTOR]) und Hockende ([constant CROUCH_FACTOR])
##   bieten weniger Fläche.
## - Bis zum [constant SUPPRESSION_FACTOR]-fachen Splitterradius: Niederhaltung,
##   auch hinter Deckung.
## Bäume und Zäune im [constant DESTRUCTION_RADIUS] fallen um.
## Die Splitter treffen jede Partei (auch den Werfer und seine Kameraden).

## Unter diesem waagerechten Abstand (m) können Körperteile abreißen.
const DISMEMBER_DISTANCE: float = 1.0
## Chance auf abgerissene Körperteile unter [constant DISMEMBER_DISTANCE].
const DISMEMBER_CHANCE: float = 0.75
## Höchster Höhenunterschied (m) zwischen Explosion und Füßen für Abreißen.
const DISMEMBER_HEIGHT: float = 1.2
## Körperteile, die "Graphics-Modelling" abtrennen kann.
const BODY_PARTS: Array[StringName] = [&"arm_l", &"arm_r", &"leg_l", &"leg_r", &"head"]
## Gewichte der Körperteile beim Auswürfeln (Kopf seltener).
const PART_WEIGHTS: Array[float] = [1.0, 1.0, 1.2, 1.2, 0.5]
## Chance auf ein zweites und ein drittes Teil.
const SECOND_PART_CHANCE: float = 0.45
const THIRD_PART_CHANCE: float = 0.2
## Todeschance im Todesradius.
const KILL_CHANCE: float = 0.85
## Größte Chance auf einen Splittertreffer (am Todesradius).
const FRAGMENT_CHANCE: float = 0.7
## Faktoren für die Trefferfläche je Haltung.
const PRONE_FACTOR: float = 0.4
const CROUCH_FACTOR: float = 0.75
## Anteil, den Bäume und Zäune von der Wirkung durchlassen.
const FOLIAGE_PASS: float = 0.5
## Niederhaltung bis zum Vielfachen des Splitterradius.
const SUPPRESSION_FACTOR: float = 1.6
## Bäume und Zäune in diesem Radius (m) fallen um.
const DESTRUCTION_RADIUS: float = 3.0

## Physikraum für die Deckungsprüfung.
var _space: PhysicsDirectSpaceState3D
## Zufallsgenerator.
var _rng: RandomNumberGenerator


## Erzeugt die Wirkung für den Physikraum [param space].
func _init(space: PhysicsDirectSpaceState3D, rng: RandomNumberGenerator = null) -> void:
	_space = space
	_rng = rng if rng else RandomNumberGenerator.new()
	if rng == null:
		_rng.randomize()


## Wendet die Explosion bei [param point] vom Typ [param data] an.
func apply(point: Vector3, data: GrenadeData, tree: SceneTree) -> void:
	for node in tree.get_nodes_in_group(&"soldiers"):
		var soldier := node as Soldier
		if soldier and soldier.is_alive():
			_affect(soldier, point, data)
	_fell_objects(point, tree)


## Wirkung auf einen Soldaten.
func _affect(soldier: Soldier, point: Vector3, data: GrenadeData) -> void:
	var body := LineOfSight.aim_point_of(soldier)
	var distance := point.distance_to(body)
	if distance > data.wound_radius * SUPPRESSION_FACTOR:
		return
	soldier.add_suppression(clampf(1.3 * (1.0 - distance / (data.wound_radius * SUPPRESSION_FACTOR)) + 0.3, 0.0, 1.0))
	if distance > data.wound_radius:
		return
	var exposure := _exposure(point, body)
	if exposure <= 0.0:
		return  # feste Deckung schützt auch aus nächster Nähe (z. B. Mauer dazwischen)
	var direction := (soldier.global_position - point).normalized() + Vector3.UP * 0.3
	var feet := soldier.global_position
	var flat := Vector2(feet.x - point.x, feet.z - point.z).length()
	if flat < DISMEMBER_DISTANCE and absf(feet.y - point.y) < DISMEMBER_HEIGHT:
		var parts := _roll_parts(flat) if _rng.randf() < DISMEMBER_CHANCE else ([] as Array[StringName])
		soldier.receive_blast(direction, true, parts)
		return
	if distance <= data.kill_radius:
		soldier.receive_blast(direction, _rng.randf() < KILL_CHANCE * exposure)
		return
	var chance := FRAGMENT_CHANCE * (1.0 - (distance - data.kill_radius) / (data.wound_radius - data.kill_radius))
	chance *= exposure * _stance_factor(soldier)
	if _rng.randf() < chance:
		soldier.receive_hit(direction)


## Liefert, wie viel der Wirkung den Körper bei [param body] erreicht (0–1).
func _exposure(point: Vector3, body: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.15, body, LineOfSight.BLOCKING_MASK)
	var hit := _space.intersect_ray(query)
	if hit.is_empty():
		return 1.0
	return FOLIAGE_PASS if hit.collider is Destructible else 0.0


## Liefert den Faktor der Trefferfläche für die Haltung von [param soldier].
static func _stance_factor(soldier: Soldier) -> float:
	match soldier.get_stance():
		Stance.Id.PRONE:
			return PRONE_FACTOR
		Stance.Id.CROUCH:
			return CROUCH_FACTOR
	return 1.0


## Würfelt die abgerissenen Körperteile aus; je näher, desto mehr.
func _roll_parts(flat_distance: float) -> Array[StringName]:
	var parts: Array[StringName] = [_roll_part([])]
	if _rng.randf() < SECOND_PART_CHANCE:
		parts.append(_roll_part(parts))
	if flat_distance < DISMEMBER_DISTANCE * 0.5 and _rng.randf() < THIRD_PART_CHANCE:
		parts.append(_roll_part(parts))
	return parts


## Würfelt ein Körperteil aus, das nicht in [param taken] ist.
func _roll_part(taken: Array[StringName]) -> StringName:
	var total := 0.0
	for i in BODY_PARTS.size():
		if not taken.has(BODY_PARTS[i]):
			total += PART_WEIGHTS[i]
	var roll := _rng.randf() * total
	for i in BODY_PARTS.size():
		if taken.has(BODY_PARTS[i]):
			continue
		roll -= PART_WEIGHTS[i]
		if roll <= 0.0:
			return BODY_PARTS[i]
	return BODY_PARTS[0]


## Wirft Bäume und Zäune nahe der Explosion um.
func _fell_objects(point: Vector3, tree: SceneTree) -> void:
	for group: StringName in [&"trees", &"fences"]:
		for node in tree.get_nodes_in_group(group):
			var object := node as Destructible
			if object == null:
				continue
			var away := object.global_position - point
			away.y = 0.0
			if away.length() <= DESTRUCTION_RADIUS:
				object.knock_down(away if away.length() > 0.01 else Vector3.FORWARD)
