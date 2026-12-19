class_name SoldierInCoverState
extends SoldierState
## Zustand "In Deckung": Der Soldat hat einen [CoverPoint] bezogen.
##
## Automatische Haltung: am Fenster und hinter hoher Deckung (Graben) stehen,
## hinter niedriger Deckung hocken. Niedergehalten geht er eine Stufe tiefer.

## Bezogener Deckungsplatz.
var _cover: CoverPoint


## Erzeugt den Zustand für [param soldier] am Platz [param cover].
func _init(soldier: Soldier, cover: CoverPoint) -> void:
	super(soldier)
	_cover = cover


## Keine Bewegung.
func physics_update(_delta: float) -> Vector3:
	return Vector3.ZERO


## Haltung passend zur Art der Deckung.
func get_automatic_stance() -> Stance.Id:
	return Stance.Id.STAND if _cover.is_standing_cover() else Stance.Id.CROUCH


## Liefert den Zustandsnamen.
func get_state_name() -> String:
	return "In Deckung"


## Liefert den bezogenen Deckungsplatz.
func get_cover() -> CoverPoint:
	return _cover
