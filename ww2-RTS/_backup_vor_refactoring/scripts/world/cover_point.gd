class_name CoverPoint
extends Marker3D
## Eine Stelle, an der ein einzelner Soldat Deckung beziehen kann.
## Die lokale -Z-Achse (blaue Gizmo-Achse umgekehrt) zeigt zum Feind.
## Schritt 2 nutzt diese Punkte: Ein Squad, das in ein Haus oder einen
## Graben geschickt wird, verteilt sich auf die freien Punkte.

enum CoverType {
	LOW,     ## niedrige Deckung (Sandsäcke, Mauer): hocken/liegen
	HIGH,    ## hohe Deckung (Grabenwand): stehend geschützt
	WINDOW,  ## Fenster in Gebäuden
}

@export var cover_type: CoverType = CoverType.LOW
## 0 = kein Schutz, 1 = voller Schutz gegen Beschuss aus Blickrichtung.
@export_range(0.0, 1.0) var protection: float = 0.6

## Soldat, der den Punkt gerade belegt (null = frei).
var occupant: Node3D = null


func _ready() -> void:
	add_to_group(&"cover_points")


func is_free() -> bool:
	return occupant == null or not is_instance_valid(occupant)


## Richtung zum Feind in Weltkoordinaten.
func get_facing() -> Vector3:
	return -global_basis.z
