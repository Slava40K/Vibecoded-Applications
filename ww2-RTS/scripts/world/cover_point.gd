class_name CoverPoint
extends Marker3D
## Eine Stelle, an der genau ein Soldat Deckung beziehen kann.
##
## Die lokale -Z-Achse zeigt zum Feind. "Graphics-Modelling" platziert die
## Punkte in den Bausteinen (Haus, Graben, Sandsäcke), "Gameplay-Logic"
## wertet sie aus (siehe [CoverSelectionStrategy]).
##
## Kapselung: Die Belegung ist privat und wird nur über [method claim] und
## [method release] verändert. So kann ein Soldat nie versehentlich den
## Platz eines anderen freigeben.

## Art der Deckung; bestimmt die automatische Haltung des Soldaten.
enum CoverType {
	LOW,     ## niedrige Deckung (Sandsäcke, Mauer): hocken/liegen
	HIGH,    ## hohe Deckung (Grabenwand): stehend geschützt
	WINDOW,  ## Fenster in Gebäuden: stehend schießen
}

## Art der Deckung (Vertrag mit "Graphics-Modelling").
@export var cover_type: CoverType = CoverType.LOW
## Schutzwirkung gegen Beschuss aus Blickrichtung: 0 = keiner, 1 = voll
## (Vertrag mit "Graphics-Modelling").
@export_range(0.0, 1.0) var protection: float = 0.6

## Soldat, der den Punkt belegt oder auf dem Weg dorthin ist (null = frei).
var _occupant: Node3D = null


## Meldet den Punkt in der Gruppe "cover_points" an, damit Trupps ihn finden.
func _ready() -> void:
	add_to_group(&"cover_points")


## Liefert [code]true[/code], wenn niemand den Punkt belegt.
func is_free() -> bool:
	return _occupant == null or not is_instance_valid(_occupant)


## Liefert [code]true[/code], wenn [param who] den Punkt belegt.
func is_held_by(who: Node3D) -> bool:
	return not is_free() and _occupant == who


## Belegt den Punkt für [param who]. Liefert [code]false[/code], wenn er
## bereits von jemand anderem belegt ist.
func claim(who: Node3D) -> bool:
	if not is_free() and _occupant != who:
		return false
	_occupant = who
	return true


## Gibt den Punkt frei, aber nur wenn [param who] ihn belegt hat.
func release(who: Node3D) -> void:
	if is_held_by(who):
		_occupant = null


## Liefert die Richtung zum Feind in Weltkoordinaten (normiert).
func get_facing() -> Vector3:
	return -global_basis.z


## Liefert [code]true[/code], wenn ein Soldat hier stehend kämpft
## (Fenster und hohe Deckung wie Grabenwände).
func is_standing_cover() -> bool:
	return cover_type == CoverType.WINDOW or cover_type == CoverType.HIGH
