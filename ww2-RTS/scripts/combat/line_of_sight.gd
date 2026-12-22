class_name LineOfSight
extends RefCounted
## Sichtlinien und Trefferpunkte am Körper.
##
## Liefert Augen- und Zielhöhen je Haltung und prüft per Strahl, ob zwischen
## zwei Punkten Gelände, Gebäude oder zerstörbare Objekte liegen. Soldaten
## selbst blockieren die Sicht nicht (Ebene [constant PhysicsLayers.UNITS]
## wird nicht abgefragt).
##
## Rauch ([SmokeCloud]) sperrt nur die Sicht ([method visibility_between],
## [method can_see], [method is_smoke_between]), nicht die Kugeln ([method trace]).

## Augenhöhe über dem Boden je Haltung in Metern.
const EYE_HEIGHT: Dictionary = { Stance.Id.STAND: 1.6, Stance.Id.CROUCH: 1.1, Stance.Id.PRONE: 0.35 }
## Höhe des Körpermittelpunkts (Zielpunkt) je Haltung in Metern.
const CHEST_HEIGHT: Dictionary = { Stance.Id.STAND: 1.3, Stance.Id.CROUCH: 0.85, Stance.Id.PRONE: 0.25 }
## Ebenen, die Sicht und Kugeln aufhalten.
const BLOCKING_MASK: int = PhysicsLayers.WORLD | PhysicsLayers.DESTRUCTIBLE
## Unteres Ende der Körperachse über dem Boden (m), siehe [method distance_to_body].
const BODY_AXIS_BOTTOM: float = 0.35
## Halbe Länge der Körperachse eines Liegenden (m), entlang seiner Blickrichtung.
const PRONE_HALF_LENGTH: float = 0.9
## Radius um einen Soldaten in Deckung, in dem Hindernisse ignoriert werden (m).
## Die Deckung selbst (Grabenwand, Sandsäcke, Fensterbrüstung) wird nicht
## geometrisch, sondern über [member CoverPoint.protection] in der
## Trefferchance berücksichtigt; der Soldat späht bzw. schießt darüber hinweg.
const COVER_PEEK_RADIUS: float = 2.5
## Höchstzahl ignorierter Hindernisse je Strahl.
const MAX_SKIPS: int = 4

## Physikraum der Welt.
var _space: PhysicsDirectSpaceState3D


## Erzeugt den Dienst für den Physikraum [param space].
func _init(space: PhysicsDirectSpaceState3D) -> void:
	_space = space


## Liefert die Augenposition von [param soldier] in Weltkoordinaten.
static func eye_of(soldier: Soldier) -> Vector3:
	return soldier.global_position + Vector3.UP * float(EYE_HEIGHT[soldier.get_stance()])


## Liefert den Zielpunkt (Körpermitte) von [param soldier] in Weltkoordinaten.
static func aim_point_of(soldier: Soldier) -> Vector3:
	return soldier.global_position + Vector3.UP * float(CHEST_HEIGHT[soldier.get_stance()])


## Liefert den kleinsten Abstand (m) der Strecke [param from]–[param to] zur
## Körperachse von [param soldier] (für einen Punkt: beide Enden gleich). Die
## Achse steht senkrecht bis über die Augen; im Liegen liegt sie waagerecht
## entlang der Blickrichtung ([constant PRONE_HALF_LENGTH]).
static func distance_to_body(from: Vector3, to: Vector3, soldier: Soldier) -> float:
	var base := soldier.global_position
	var a := base + Vector3.UP * BODY_AXIS_BOTTOM
	var b := base + Vector3.UP * (float(EYE_HEIGHT[soldier.get_stance()]) + 0.1)
	if soldier.get_stance() == Stance.Id.PRONE:
		var along := soldier.global_basis.z
		along.y = 0.0
		along = along.normalized() * PRONE_HALF_LENGTH if along.length_squared() > 0.0001 else Vector3.ZERO
		a = base + Vector3.UP * 0.2 - along
		b = base + Vector3.UP * 0.2 + along
	var closest := Geometry3D.get_closest_points_between_segments(from, to, a, b)
	return closest[0].distance_to(closest[1])


## Wirft einen Strahl von [param from] nach [param to] und liefert das erste
## Hindernis (leeres Ergebnis = freie Linie).
func trace(from: Vector3, to: Vector3) -> RayHit:
	var query := PhysicsRayQueryParameters3D.create(from, to, BLOCKING_MASK)
	return RayHit.new(_space.intersect_ray(query), (to - from).normalized())


## Wie [method trace], ignoriert aber Hindernisse im Umkreis von
## [param near_from] Metern um [param from] und [param near_to] Metern um
## [param to] (Deckung der beteiligten Soldaten, siehe [constant COVER_PEEK_RADIUS]).
func trace_between(from: Vector3, to: Vector3, near_from: float, near_to: float) -> RayHit:
	var start := from
	for i in MAX_SKIPS:
		var hit := trace(start, to)
		if not hit.is_hit:
			return hit
		if hit.position.distance_to(to) < near_to:
			return RayHit.new()
		if hit.position.distance_to(from) >= near_from:
			return hit
		start = hit.position + hit.direction * 0.3
	# Zu viele Hindernisse im Deckungsradius: ab hier ohne Überspringen prüfen,
	# damit eine Wand weiter hinten nicht durchsichtig wird.
	var rest := trace(start, to)
	if rest.is_hit and rest.position.distance_to(to) < near_to:
		return RayHit.new()
	return rest


## Liefert die Restsicht (0–1) von [param from] nach [param to] für das
## Sichtsystem: Gelände und Gebäude sperren ganz (0), Bäume und Zäune dämpfen
## anteilig und summieren sich ([constant VisionConfig.FOLIAGE_VISIBILITY],
## [constant VisionConfig.FENCE_VISIBILITY]). Hindernisse im Umkreis
## [param near_from] bzw. [param near_to] um die Endpunkte (eigene Deckung)
## werden wie bei [method trace_between] übersprungen. Rauch sperrt ganz.
func visibility_between(from: Vector3, to: Vector3, near_from: float, near_to: float) -> float:
	if is_smoke_between(from, to):
		return 0.0
	var visibility := 1.0
	var start := from
	var exclude: Array[RID] = []
	# Ein Durchlauf mehr als die Höchstzahl: Nach dem letzten erlaubten Hindernis
	# wird noch geprüft, ob die Linie dahinter frei ist.
	for i in VisionConfig.MAX_OBSTACLES + 1:
		var query := PhysicsRayQueryParameters3D.create(start, to, BLOCKING_MASK, exclude)
		var hit := RayHit.new(_space.intersect_ray(query), (to - start).normalized())
		if not hit.is_hit or hit.position.distance_to(to) < near_to:
			return visibility
		if i == VisionConfig.MAX_OBSTACLES:
			break  # ein weiteres Hindernis über der Höchstzahl
		var obstacle := hit.collider as Destructible
		if obstacle:
			# Bewuchs dämpft nur; dasselbe Objekt nicht doppelt zählen.
			visibility *= VisionConfig.FENCE_VISIBILITY if obstacle.can_be_trampled() else VisionConfig.FOLIAGE_VISIBILITY
			if visibility < VisionConfig.MIN_VISIBILITY:
				return 0.0
			exclude.append(obstacle.get_rid())
		elif hit.position.distance_to(from) < near_from:
			start = hit.position + hit.direction * 0.3  # eigene Deckung: darüber hinwegspähen
		else:
			return 0.0  # Gelände oder Gebäude
	return 0.0  # zu viele Hindernisse


## Liefert [code]true[/code], wenn [param viewer] den Soldaten [param target]
## sehen kann. Zerstörbare Objekte (Bäume, Zäune) verdecken nur teilweise und
## zählen hier als durchsichtig; Gelände, Gebäude und Rauch blockieren.
func can_see(viewer: Soldier, target: Soldier) -> bool:
	if is_smoke_between(eye_of(viewer), eye_of(target)):
		return false
	var hit := trace_between(eye_of(viewer), eye_of(target), peek_radius_of(viewer), peek_radius_of(target))
	return not hit.is_hit or hit.collider is Destructible


## Liefert [code]true[/code], wenn Rauch die Sicht von [param from] nach
## [param to] sperrt (siehe [method SmokeCloud.blocks]).
static func is_smoke_between(from: Vector3, to: Vector3) -> bool:
	return SmokeCloud.blocks(from, to)


## Liefert den Radius, in dem Hindernisse um [param soldier] ignoriert werden:
## [constant COVER_PEEK_RADIUS] in Deckung, sonst 0.
static func peek_radius_of(soldier: Soldier) -> float:
	return COVER_PEEK_RADIUS if soldier.get_current_cover() else 0.0
