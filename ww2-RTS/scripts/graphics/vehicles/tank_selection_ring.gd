class_name TankSelectionRing
extends MeshInstance3D
## Auswahlring am Boden um einen ausgewählten Panzer (Graphics-Modelling).
##
## Ein flacher, selbstleuchtender Ring in der Farbe der Zielmarkierung
## ([OrderMarker]). Er wirft keinen Schatten und liegt knapp über dem Boden.

## Farbe des Rings.
const COLOR: Color = Color(0.5, 1.0, 0.5, 0.85)
## Breite des Rings in Metern und Höhe über dem Boden.
const WIDTH: float = 0.22
const GROUND_OFFSET: float = 0.12


## Erzeugt einen Ring mit dem Außenradius [param radius] Meter.
func _init(radius: float = 4.0) -> void:
	name = "SelectionRing"
	var torus := TorusMesh.new()
	torus.outer_radius = radius
	torus.inner_radius = radius - WIDTH
	torus.rings = 48
	torus.ring_segments = 6
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = COLOR
	torus.material = material
	mesh = torus
	scale = Vector3(1.0, 0.1, 1.0)
	position = Vector3.UP * GROUND_OFFSET
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
