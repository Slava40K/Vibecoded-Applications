class_name SelectionRing
extends MeshInstance3D
## Ring zu Füßen eines ausgewählten Soldaten (Rückmeldung an den Spieler):
## grün im Trupp, hellblau bei einem eigenständigen (abgesetzten) Soldaten.
##
## Baut sein Netz selbst auf, damit der Soldat nur [method set_shown] kennen muss.

## Farbe des Rings.
const COLOR: Color = Color(0.45, 1.0, 0.45)
## Farbe des Rings bei einem eigenständigen Soldaten.
const DETACHED_COLOR: Color = Color(0.45, 0.8, 1.0)

## Material des Rings (für die Farbe).
var _material: StandardMaterial3D


## Erzeugt Netz und Material; der Ring ist anfangs unsichtbar.
func _init() -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = 0.42
	torus.outer_radius = 0.52
	torus.rings = 16
	torus.ring_segments = 4
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.albedo_color = COLOR
	torus.material = _material
	mesh = torus
	scale = Vector3(1.0, 0.2, 1.0)
	position.y = 0.05
	visible = false


## Blendet den Ring ein oder aus.
func set_shown(value: bool) -> void:
	visible = value


## Färbt den Ring für einen eigenständigen ([param detached] = true) oder
## einen Soldaten im Trupp.
func set_detached(detached: bool) -> void:
	_material.albedo_color = DETACHED_COLOR if detached else COLOR
