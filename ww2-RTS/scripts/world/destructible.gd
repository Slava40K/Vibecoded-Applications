class_name Destructible
extends StaticBody3D
## Objekt, das umgeworfen werden kann (Bäume, Zäune).
##
## Entwurfsmuster: [b]Template Method[/b]. [method knock_down] legt den
## festen Ablauf fest (Zustand setzen, Kollision abschalten, Fallen
## animieren, Welt benachrichtigen). Unterklassen können einzelne Schritte
## über die Hook-Methoden [method _play_fall] und [method _on_fallen]
## anpassen, ohne den Ablauf zu ändern. [b]Observer[/b]: Nach dem Fallen
## wird [signal GameEvents.world_geometry_changed_at] mit dem betroffenen
## Bereich gesendet; die Wegfindung
## reagiert darauf, ohne dass dieses Objekt sie kennt.
##
## Vertrag mit "Graphics-Modelling": Wurzelknoten ist ein [StaticBody3D]
## mit diesem Skript, der Ursprung liegt am Fuß (dort kippt das Objekt),
## öffentliche Methode ist [method knock_down].
##
## Beschuss: [method take_bullet] zählt Treffer; nach [member bullet_hits_to_fell]
## Treffern fällt das Objekt. Durchlaufen: Ist [member trampleable] gesetzt,
## drücken Soldaten das Objekt beim Dagegenlaufen um (Zäune).
## Für beide Werte gilt: -1 bzw. "automatisch" bedeutet Standardwert nach
## Szenengruppe ("fences": 10 Treffer, umlaufbar; "trees": 60 Treffer,
## nicht umlaufbar). "Graphics-Modelling" kann die Werte je Baustein setzen.

## Wird gesendet, sobald das Objekt umgeworfen wird (zu Beginn des Fallens).
signal destroyed

## Dauer der Fallbewegung in Sekunden.
@export var fall_duration: float = 0.9
## Kugeltreffer bis zum Umfallen; 0 = kugelfest, -1 = automatisch nach Gruppe.
@export var bullet_hits_to_fell: int = -1
## Ob Soldaten das Objekt umdrücken können (0 = nein, 1 = ja, -1 = automatisch nach Gruppe).
@export_enum("Automatisch:-1", "Nein:0", "Ja:1") var trampleable: int = -1

## Standard-Treffer bis zum Umfallen je Szenengruppe.
const DEFAULT_BULLET_HITS: Dictionary = { &"fences": 10, &"trees": 60 }
## Szenengruppen, deren Objekte standardmäßig umlaufbar sind.
const DEFAULT_TRAMPLEABLE_GROUPS: Array[StringName] = [&"fences"]

## Endwinkel des umgestürzten Objekts in Grad (fast flach am Boden).
const FALL_ANGLE_DEG: float = 88.0
## Halbe Kantenlänge (m) des Bereichs um den Fußpunkt, der nach dem Fallen
## als geändert gemeldet wird (deckt auch einen umgestürzten hohen Baum ab).
const FALLEN_AREA_RADIUS: float = 15.0

## [code]true[/code], sobald das Objekt umgeworfen wurde.
var is_destroyed: bool:
	get:
		return _is_destroyed

var _is_destroyed: bool = false
## Bisher erlittene Kugeltreffer.
var _bullet_hits: int = 0


## Setzt die Kollisionsebene auf "zerstörbare Objekte" (siehe [PhysicsLayers])
## und löst die automatischen Werte nach Szenengruppe auf.
func _ready() -> void:
	collision_layer = PhysicsLayers.DESTRUCTIBLE
	if bullet_hits_to_fell < 0:
		bullet_hits_to_fell = _default_bullet_hits()
	if trampleable < 0:
		trampleable = 1 if _is_in_any_group(DEFAULT_TRAMPLEABLE_GROUPS) else 0


## Verarbeitet einen Kugeltreffer aus Richtung [param direction].
func take_bullet(direction: Vector3) -> void:
	if _is_destroyed or bullet_hits_to_fell <= 0:
		return
	_bullet_hits += 1
	if _bullet_hits >= bullet_hits_to_fell:
		knock_down(direction)


## Liefert [code]true[/code], wenn Soldaten das Objekt umdrücken können.
func can_be_trampled() -> bool:
	return not _is_destroyed and trampleable == 1


## Wirft das Objekt in Richtung [param from_direction] um (Template Method).
## Mehrfache Aufrufe haben keine Wirkung.
func knock_down(from_direction: Vector3 = Vector3.FORWARD) -> void:
	if _is_destroyed:
		return
	_is_destroyed = true
	_disable_collision()
	var fall := _play_fall(_horizontal_direction(from_direction))
	fall.finished.connect(_on_fallen)
	destroyed.emit()
	GameEvents.tree_or_fence_fallen.emit(self)


## Schritt des Ablaufs: entfernt das Objekt aus allen Kollisionsebenen,
## damit Soldaten darüber laufen können und die Wegfindung es ignoriert.
func _disable_collision() -> void:
	collision_layer = 0
	for child in get_children():
		if child is CollisionShape3D:
			(child as CollisionShape3D).set_deferred("disabled", true)


## Hook: animiert das Umfallen in Richtung [param direction] und liefert den
## laufenden [Tween]. Unterklassen können eine eigene Animation liefern.
func _play_fall(direction: Vector3) -> Tween:
	# Drehachse so wählen, dass die Spitze in Richtung direction fällt.
	var axis := Vector3.UP.cross(direction).normalized()
	var start_basis := global_basis
	var end_angle := deg_to_rad(FALL_ANGLE_DEG)
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_method(
		func(t: float) -> void: global_basis = Basis(axis, t * end_angle) * start_basis,
		0.0, 1.0, fall_duration)
	return tween


## Hook: wird aufgerufen, wenn das Objekt liegt. Standard: der Welt mitteilen,
## dass sich die begehbare Fläche rund um den Fußpunkt geändert hat.
func _on_fallen() -> void:
	var r := FALLEN_AREA_RADIUS
	var area := AABB(global_position - Vector3(r, r, r), Vector3(2.0 * r, 2.0 * r, 2.0 * r))
	GameEvents.world_geometry_changed_at.emit(area)


## Liefert die Standard-Trefferzahl nach Szenengruppe (0 = kugelfest).
func _default_bullet_hits() -> int:
	for group: StringName in DEFAULT_BULLET_HITS:
		if is_in_group(group):
			return DEFAULT_BULLET_HITS[group]
	return 0


## Liefert [code]true[/code], wenn das Objekt in einer der [param groups] ist.
func _is_in_any_group(groups: Array[StringName]) -> bool:
	for group in groups:
		if is_in_group(group):
			return true
	return false


## Projiziert [param direction] auf den Boden und normiert sie.
## Eine (fast) senkrechte Richtung wird durch "vorwärts" ersetzt.
static func _horizontal_direction(direction: Vector3) -> Vector3:
	var flat := Vector3(direction.x, 0.0, direction.z)
	if flat.length_squared() < 0.0001:
		return Vector3.FORWARD
	return flat.normalized()
