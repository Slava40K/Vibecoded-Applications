class_name SoldierInCoverState
extends SoldierState
## Zustand "In Deckung": Der Soldat hat einen [CoverPoint] bezogen.
##
## Automatische Haltung: am Fenster und hinter hoher Deckung (Graben) stehen,
## hinter niedriger Deckung hocken. Niedergehalten geht er eine Stufe tiefer.
## Bewegt sich der Platz (Bedienung einer drehbaren Panzerabwehrkanone), geht er
## geradewegs mit.

## Ab diesem Abstand (m) folgt der Soldat seinem Platz, bis auf diesen Rest genau.
const FOLLOW_DISTANCE: float = 0.3
const FOLLOW_REST: float = 0.08

## Bezogener Deckungsplatz.
var _cover: CoverPoint
## Wo der Platz lag, als der Soldat zuletzt dort stand.
var _spot: Vector3


## Erzeugt den Zustand für [param soldier] am Platz [param cover].
func _init(soldier: Soldier, cover: CoverPoint) -> void:
	super(soldier)
	_cover = cover
	_spot = cover.global_position


## Steht still, solange der Platz sich nicht bewegt; sonst geht er ihm nach und
## übernimmt dort die neue Blickrichtung.
func physics_update(_delta: float) -> Vector3:
	if not is_instance_valid(_cover) or _cover.global_position.distance_squared_to(_spot) < FOLLOW_DISTANCE * FOLLOW_DISTANCE:
		return Vector3.ZERO
	var gap := _cover.global_position - _soldier.global_position
	gap.y = 0.0
	if gap.length() < FOLLOW_REST:
		_spot = _cover.global_position
		_soldier.face_towards(_spot + _cover.get_facing())
		return Vector3.ZERO
	return (gap * 4.0).limit_length(_soldier.get_max_speed(get_automatic_stance()))


## Haltung passend zur Art der Deckung.
func get_automatic_stance() -> Stance.Id:
	return Stance.Id.STAND if _cover.is_standing_cover() else Stance.Id.CROUCH


## Liefert den Zustandsnamen.
func get_state_name() -> String:
	return "In Deckung"


## Liefert den bezogenen Deckungsplatz.
func get_cover() -> CoverPoint:
	return _cover
