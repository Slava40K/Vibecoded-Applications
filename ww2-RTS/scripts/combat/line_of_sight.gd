class_name LineOfSight
extends RefCounted
## Sichtlinien und Trefferpunkte am Körper.
##
## Liefert Augen- und Zielhöhen je Haltung und prüft per Strahl, ob zwischen
## zwei Punkten Gelände, Gebäude oder zerstörbare Objekte liegen. Soldaten
## selbst blockieren die Sicht nicht (Ebene [constant PhysicsLayers.UNITS]
## wird nicht abgefragt).

## Augenhöhe über dem Boden je Haltung in Metern.
const EYE_HEIGHT: Dictionary = { Stance.Id.STAND: 1.6, Stance.Id.CROUCH: 1.1, Stance.Id.PRONE: 0.35 }
## Höhe des Körpermittelpunkts (Zielpunkt) je Haltung in Metern.
const CHEST_HEIGHT: Dictionary = { Stance.Id.STAND: 1.3, Stance.Id.CROUCH: 0.85, Stance.Id.PRONE: 0.25 }
## Ebenen, die Sicht und Kugeln aufhalten.
const BLOCKING_MASK: int = PhysicsLayers.WORLD | PhysicsLayers.DESTRUCTIBLE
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
## anteilig, mehrere hintereinander multiplizieren sich
## ([constant VisionConfig.FOLIAGE_VISIBILITY],
## [constant VisionConfig.FENCE_VISIBILITY]). Hindernisse im Umkreis
## [param near_from] bzw. [param near_to] um die Endpunkte (eigene Deckung)
## werden wie bei [method trace_between] übersprungen. Der Strahl durchläuft
## höchstens [constant VisionConfig.MAX_OBSTACLES] Hindernisse; liegt danach
## noch eines auf der Linie, ist sie gesperrt (0).
func visibility_between(from: Vector3, to: Vector3, near_from: float, near_to: float) -> float:
	var visibility := 1.0
	var start := from
	var exclude: Array[RID] = []
	# Ein Durchlauf mehr als Hindernisse erlaubt sind: Der letzte prüft nur noch,
	# ob hinter dem MAX_OBSTACLES-ten Hindernis frei ist.
	for i in VisionConfig.MAX_OBSTACLES + 1:
		var query := PhysicsRayQueryParameters3D.create(start, to, BLOCKING_MASK, exclude)
		var hit := RayHit.new(_space.intersect_ray(query), (to - start).normalized())
		if not hit.is_hit or hit.position.distance_to(to) < near_to:
			return visibility
		if i == VisionConfig.MAX_OBSTACLES:
			return 0.0  # ein Hindernis mehr als erlaubt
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
	return 0.0  # nie erreicht: der letzte Durchlauf liefert immer


## Liefert [code]true[/code], wenn [param viewer] den Soldaten [param target]
## sehen kann. Zerstörbare Objekte (Bäume, Zäune) verdecken nur teilweise und
## zählen hier als durchsichtig; Gelände und Gebäude blockieren.
func can_see(viewer: Soldier, target: Soldier) -> bool:
	var hit := trace_between(eye_of(viewer), eye_of(target), peek_radius_of(viewer), peek_radius_of(target))
	return not hit.is_hit or hit.collider is Destructible


## Liefert den Radius, in dem Hindernisse um [param soldier] ignoriert werden:
## [constant COVER_PEEK_RADIUS] in Deckung, sonst 0.
static func peek_radius_of(soldier: Soldier) -> float:
	return COVER_PEEK_RADIUS if soldier.get_current_cover() else 0.0
