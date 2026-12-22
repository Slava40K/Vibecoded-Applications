class_name ShotResolver
extends RefCounted
## Führt einen einzelnen Schuss aus: würfelt Treffer oder Fehlschuss, bestimmt
## den Einschlagpunkt, verteilt Schaden und Niederhaltung und meldet alles
## über [code]GameEvents[/code].
##
## Kugeln fliegen sofort (Hitscan); die Leuchtspur ist reine Darstellung.
## Waffen mit Sprengkopf ([member WeaponData.is_explosive], Panzerfaust)
## explodieren am Einschlag: am ersten Hindernis, am Ziel oder bei einem
## Fehlschuss einige Meter daneben; die Wirkung rechnet [GrenadeBlast].
## Zerstörbare Objekte zwischen Schütze und Ziel können die Kugel abfangen.
## Panzerabwehrwaffen schießen auch auf Panzer ([method fire_at_tank]).
##
## Zusammenarbeit: [HitChanceModel] (Strategy) liefert die Trefferchance,
## [LineOfSight] die Strahltests, [Surface] die Oberflächenart.

## Wahrscheinlichkeit, dass ein Baum eine Kugel abfängt, die ihn kreuzt.
const TREE_STOP_CHANCE: float = 0.7
## Wahrscheinlichkeit, dass ein Zaun eine Kugel abfängt, die ihn kreuzt.
const FENCE_STOP_CHANCE: float = 0.3
## Radius in Metern, in dem eine vorbeifliegende Kugel Soldaten niederhält.
const NEAR_MISS_RADIUS: float = 3.0
## Kleinste und größte seitliche Abweichung eines Fehlschusses am Ziel (m).
const MISS_SPREAD_MIN: float = 0.4
const MISS_SPREAD_MAX: float = 2.5
## Kleinster und größter Abstand (m) eines verfehlten Sprenggeschosses vom Ziel.
const EXPLOSIVE_MISS_MIN: float = 2.0
const EXPLOSIVE_MISS_MAX: float = 7.0
## Wie weit ein Fehlschuss hinter das Ziel weiterfliegt (m).
const OVERSHOOT: float = 60.0
## Anteil der Treffer, die den Kopf erreichen, wenn die Körpermitte hinter
## Gelände oder einer Mauer verborgen und nur der Kopf frei ist (natürliche
## Deckung wie Kraterrand oder Hügelkuppe, entspricht dem Schutz eines
## Kraterdeckungspunkts).
const EXPOSED_HEAD_HIT: float = 0.5
## Radius der Körperkapsel, an der ein Fehlschuss vorbeifliegen muss (m).
const BODY_RADIUS: float = 0.35
## Halbe Körperlänge eines liegenden Soldaten (m), entlang seiner Blickrichtung.
const PRONE_HALF_LENGTH: float = 0.9
## Höhe über den Augen (m), in der ein Fehlschuss ersatzweise vorbeifliegt.
const MISS_OVER_HEAD: float = 0.6
## Versuche, einen Fehlschuss zu würfeln, der den Körper nicht streift.
const MISS_TRIES: int = 4

## Trefferchance-Strategie.
var _hit_chance: HitChanceModel
## Sichtlinien-Dienst.
var _los: LineOfSight
## Zufallsgenerator (eigener, damit Tests reproduzierbar sein können).
var _rng: RandomNumberGenerator


## Erzeugt den Dienst mit Trefferchance-Modell [param hit_chance], Sichtlinien
## [param los] und optional einem eigenen Zufallsgenerator [param rng].
func _init(hit_chance: HitChanceModel, los: LineOfSight, rng: RandomNumberGenerator = null) -> void:
	_hit_chance = hit_chance
	_los = los
	_rng = rng if rng else RandomNumberGenerator.new()
	if rng == null:
		_rng.randomize()


## Feuert einen Schuss von [param shooter] auf [param target].
## [param shot_index] zählt die Schüsse des Schützen (für Leuchtspuren).
func fire(shooter: Soldier, target: Soldier, shot_index: int) -> void:
	var weapon := shooter.get_weapon()
	var muzzle := shooter.get_muzzle_position()
	var aim := LineOfSight.aim_point_of(target)
	var direction := (aim - muzzle).normalized()
	GameEvents.shot_fired.emit(weapon.id, muzzle, direction, shooter.get_faction())
	if weapon.is_explosive:
		_fire_explosive(shooter, target, muzzle)
		return

	var hits := _rng.randf() < _hit_chance.chance(shooter, target)
	# Hindernisse ab der Augenhöhe prüfen, nicht ab der Mündung: Die Mündung
	# kann bereits in oder hinter einer Wand stecken, an der der Schütze steht.
	_fly_bullet(weapon, muzzle, LineOfSight.eye_of(shooter), LineOfSight.peek_radius_of(shooter),
			target, hits, shot_index, shooter.get_faction())


## Feuert einen Schuss einer Panzerabwehrwaffe von [param shooter] auf den
## Panzer [param target]. Trifft er ([method HitChanceModel.chance_against_tank])
## und steht nichts im Weg, entscheidet die Panzerung
## ([method Tank.receive_shell] mit [member WeaponData.penetration]). Ein
## Sprenggeschoss (Panzerfaust) explodiert am Einschlag; trifft es den Panzer,
## geht die Hohlladung in die Panzerung und streut keine Splitter, schlägt es
## daneben oder an einem Hindernis ein, wirkt es wie gegen Infanterie
## ([GrenadeBlast]). Ein Fehlschuss fliegt seitlich am Panzer vorbei.
## [param shot_index] zählt die Schüsse des Schützen (für Leuchtspuren).
func fire_at_tank(shooter: Soldier, target: Tank, shot_index: int) -> void:
	var weapon := shooter.get_weapon()
	var muzzle := shooter.get_muzzle_position()
	var aim := target.get_aim_point()
	var direction := (aim - muzzle).normalized()
	GameEvents.shot_fired.emit(weapon.id, muzzle, direction, shooter.get_faction())
	var origin := LineOfSight.eye_of(shooter)
	var hits := _rng.randf() < _hit_chance.chance_against_tank(shooter, target)
	var end_point := aim if hits else _tank_miss_point(origin, target, weapon.is_explosive)
	var impact := _los.trace_between(origin, end_point, LineOfSight.peek_radius_of(shooter),
			target.get_bounding_radius() if hits else 0.0)
	var point := end_point
	var on_tank := false
	if impact.is_hit and impact.collider == target.get_body():
		on_tank = true  # ein knapper Fehlschuss streift den Panzer doch
		point = impact.position
	elif impact.is_hit:
		point = impact.position
		if not weapon.is_explosive:
			_hit_obstacle(impact, direction)
	elif hits:
		on_tank = true
		point = _hull_point(origin, aim, target)
	if on_tank:
		target.receive_shell(weapon.penetration, direction, point)
	var tracer := weapon.is_explosive or shot_index % weapon.tracer_every == 0
	GameEvents.bullet_path.emit(muzzle, point, weapon.id, tracer)
	if not weapon.is_explosive:
		return
	var data := Grenades.get_data(weapon.blast_id)
	GameEvents.explosion.emit(point, data.power)
	if not on_tank:
		GrenadeBlast.new(shooter.get_world_3d().direct_space_state, _rng).apply(point, data, shooter.get_tree())


## Liefert den Punkt, an dem ein Schuss von [param origin] auf [param aim] die
## Wanne von [param target] trifft (ersatzweise [param aim]).
func _hull_point(origin: Vector3, aim: Vector3, target: Tank) -> Vector3:
	var hit := _los.trace(origin, aim)
	return hit.position if hit.is_hit and hit.collider == target.get_body() else aim


## Liefert das Ende eines Fehlschusses auf [param target] von [param origin]
## aus: seitlich neben dem Panzer (außerhalb seines Umrisses); ein
## Sprenggeschoss ([param explosive]) schlägt dort knapp über dem Boden ein,
## eine Kugel fliegt [constant OVERSHOOT] Meter weiter.
func _tank_miss_point(origin: Vector3, target: Tank, explosive: bool) -> Vector3:
	var aim := target.get_aim_point()
	var forward := aim - origin
	forward.y = 0.0
	var side := forward.normalized().cross(Vector3.UP) if forward.length_squared() > 0.0001 else Vector3.RIGHT
	var side_sign := 1.0 if _rng.randf() < 0.5 else -1.0
	var radius := target.get_bounding_radius()
	var passing := aim + side * side_sign * _rng.randf_range(radius, radius + 3.0)
	if explosive:
		return Vector3(passing.x, target.global_position.y + 0.2, passing.z)
	return _extend_past(origin, passing)


## Lässt eine Kugel von [param origin] (Strahlstart, Hindernisse näher als
## [param near_from] zählen nicht) auf [param target] fliegen; [param hits] ist
## das Ergebnis des Trefferwurfs. Die Leuchtspur beginnt an [param muzzle].
##
## Ein Treffer zielt auf die Körpermitte. Steckt die Kugel dort in Gelände oder
## Mauer (Kraterrand, Hügelkuppe, Grabenwand ohne Deckungspunkt), ist der Kopf
## aber frei, trifft sie mit [constant EXPOSED_HEAD_HIT] den Kopf. Sonst wäre ein
## Gegner, der über eine Kante schaut und selbst schießt, unverwundbar: Sicht
## und eigene Schüsse gehen vom Auge aus, die Kugeln des Gegners aber zur Brust.
## Ein Fehlschuss fliegt knapp neben, über oder unter dem Ziel vorbei, aber nie
## sichtbar durch den Körper ([method _miss_point]).
func _fly_bullet(weapon: WeaponData, muzzle: Vector3, origin: Vector3, near_from: float, target: Soldier,
		hits: bool, shot_index: int, faction: Faction.Id) -> void:
	var aim := LineOfSight.aim_point_of(target)
	var direction := (aim - muzzle).normalized()
	var near_to := LineOfSight.peek_radius_of(target) if hits else 0.0
	var end_point := aim if hits else _miss_point(origin, aim, target, muzzle)
	var impact := _first_obstacle(origin, end_point, near_from, near_to)
	if hits and impact.is_hit and not (impact.collider is Destructible):
		var head := LineOfSight.eye_of(target)
		var head_impact := _first_obstacle(origin, head, near_from, near_to)
		if not head_impact.is_hit and _rng.randf() < EXPOSED_HEAD_HIT:
			aim = head
			end_point = head
			impact = head_impact
	var tracer := shot_index % weapon.tracer_every == 0

	var passing_point := aim
	if impact.is_hit:
		_hit_obstacle(impact, direction)
		end_point = impact.position
		if impact.position.distance_to(origin) < origin.distance_to(aim) - NEAR_MISS_RADIUS:
			passing_point = impact.position  # Kugel steckt vor dem Ziel fest
	elif hits:
		GameEvents.bullet_impact.emit(aim, Surface.FLESH)
		target.receive_hit(direction)
	GameEvents.bullet_path.emit(muzzle, end_point, weapon.id, tracer)
	_suppress_near(target, passing_point, weapon.suppression_power, faction)


## Sprenggeschoss von [param shooter] auf [param target]: Einschlag am Ziel
## oder daneben, am ersten Hindernis davor; dort Explosion und Splitter.
func _fire_explosive(shooter: Soldier, target: Soldier, muzzle: Vector3) -> void:
	var weapon := shooter.get_weapon()
	var origin := LineOfSight.eye_of(shooter)
	var end_point := LineOfSight.aim_point_of(target)
	if _rng.randf() >= _hit_chance.chance(shooter, target):
		var angle := _rng.randf_range(0.0, TAU)
		var miss := _rng.randf_range(EXPLOSIVE_MISS_MIN, EXPLOSIVE_MISS_MAX)
		end_point = target.global_position + Vector3(cos(angle) * miss, 0.2, sin(angle) * miss)
	var impact := _los.trace_between(origin, end_point, LineOfSight.peek_radius_of(shooter), 0.0)
	var point := impact.position if impact.is_hit else end_point
	var data := Grenades.get_data(weapon.blast_id)
	GameEvents.bullet_path.emit(muzzle, point, weapon.id, true)
	GameEvents.explosion.emit(point, data.power)
	GrenadeBlast.new(shooter.get_world_3d().direct_space_state, _rng).apply(point, data, shooter.get_tree())


## Liefert einen Punkt, an dem eine verfehlte Kugel vorbeifliegt: seitlich
## und in der Höhe versetzt, dann weit hinter das Ziel verlängert.
## Mit [param target] wird so oft neu gewürfelt, bis weder die Bahn noch die
## sichtbare Leuchtspur ab [param tracer_from] den Körper streift
## ([method _passes_through_body]); klappt das nicht, fliegt die Kugel über
## den Kopf hinweg.
func _miss_point(from: Vector3, aim: Vector3, target: Soldier = null, tracer_from: Vector3 = Vector3.INF) -> Vector3:
	if not tracer_from.is_finite():
		tracer_from = from
	var forward := (aim - from).normalized()
	var side := forward.cross(Vector3.UP).normalized()
	for i in MISS_TRIES:
		var spread := _rng.randf_range(MISS_SPREAD_MIN, MISS_SPREAD_MAX)
		var angle := _rng.randf_range(0.0, TAU)
		var offset := side * cos(angle) * spread + Vector3.UP * sin(angle) * spread * 0.6
		var end := _extend_past(from, aim + offset)
		if target == null or not (_passes_through_body(from, end, target) or _passes_through_body(tracer_from, end, target)):
			return end
	var over := target.global_position + Vector3.UP * (float(LineOfSight.EYE_HEIGHT[target.get_stance()]) + MISS_OVER_HEAD)
	return _extend_past(from, over)


## Verlängert die Bahn von [param from] über [param passing] um
## [constant OVERSHOOT] Meter.
static func _extend_past(from: Vector3, passing: Vector3) -> Vector3:
	return from + (passing - from).normalized() * (from.distance_to(passing) + OVERSHOOT)


## Liefert [code]true[/code], wenn die Strecke [param from]–[param to] den
## Körper von [param target] streift. Der Körper ist eine Kapsel mit
## [constant BODY_RADIUS]: stehend und hockend senkrecht bis über die Augen,
## liegend waagerecht entlang der Blickrichtung ([constant PRONE_HALF_LENGTH]).
static func _passes_through_body(from: Vector3, to: Vector3, target: Soldier) -> bool:
	var base := target.global_position
	var a := base + Vector3.UP * BODY_RADIUS
	var b := base + Vector3.UP * (float(LineOfSight.EYE_HEIGHT[target.get_stance()]) + 0.1)
	if target.get_stance() == Stance.Id.PRONE:
		var along := target.global_basis.z
		along.y = 0.0
		along = along.normalized() * PRONE_HALF_LENGTH if along.length_squared() > 0.0001 else Vector3.ZERO
		a = base + Vector3.UP * 0.2 - along
		b = base + Vector3.UP * 0.2 + along
	var closest := Geometry3D.get_closest_points_between_segments(from, to, a, b)
	return closest[0].distance_to(closest[1]) < BODY_RADIUS


## Liefert das erste Hindernis auf dem Weg, das die Kugel tatsächlich aufhält.
## Hindernisse nahe Schütze ([param near_from]) bzw. Ziel ([param near_to])
## in Deckung zählen nicht (siehe [constant LineOfSight.COVER_PEEK_RADIUS]).
## Bäume und Zäune halten nur mit einer gewissen Wahrscheinlichkeit auf;
## sonst fliegt die Kugel weiter (nächster Strahltest dahinter).
func _first_obstacle(from: Vector3, to: Vector3, near_from: float, near_to: float) -> RayHit:
	var start := from
	for i in 4:  # höchstens vier Bäume/Zäune durchschlagen
		var hit := _los.trace_between(start, to, maxf(0.0, near_from - start.distance_to(from)), near_to)
		if not hit.is_hit or not (hit.collider is Destructible):
			return hit
		if _rng.randf() < _stop_chance(hit.collider as Destructible):
			return hit
		start = hit.position + hit.direction * 0.3
	# Höchstens vier Bäume/Zäune durchschlagen: danach hält das nächste Hindernis auf.
	return _los.trace_between(start, to, 0.0, near_to)


## Liefert die Abfangwahrscheinlichkeit für [param object].
func _stop_chance(object: Destructible) -> float:
	return FENCE_STOP_CHANCE if object.is_in_group(&"fences") else TREE_STOP_CHANCE


## Meldet den Einschlag und beschädigt zerstörbare Objekte.
func _hit_obstacle(impact: RayHit, direction: Vector3) -> void:
	GameEvents.bullet_impact.emit(impact.position, Surface.of(impact.collider))
	if impact.collider is Destructible:
		(impact.collider as Destructible).take_bullet(direction)


## Hält alle Gegner des Schützen nieder, an denen die Kugel bei [param point]
## vorbeifliegt oder einschlägt; das Ziel voll, alle anderen halb.
## Steckt die Kugel weit vor dem Ziel fest, wird das Ziel nicht niedergehalten.
func _suppress_near(target: Soldier, point: Vector3, power: float, shooter_faction: Faction.Id) -> void:
	if target.is_alive() and LineOfSight.aim_point_of(target).distance_to(point) < NEAR_MISS_RADIUS:
		target.add_suppression(power)
	for squad in SquadRegistry.get_all():
		if squad.get_faction() == shooter_faction:
			continue
		for soldier in squad.alive_soldiers():
			if soldier != target and soldier.global_position.distance_to(point) < NEAR_MISS_RADIUS:
				soldier.add_suppression(power * 0.5)
