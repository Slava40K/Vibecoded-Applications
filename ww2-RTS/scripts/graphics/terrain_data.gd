@tool
class_name TerrainData
extends Resource
## Höhen und Farbmasken eines Geländes auf einem quadratischen Raster.
## Wird von tools/scene_gen/terrain_gen.py erzeugt (Graphics-Modelling).

## Kantenlänge in Metern; das Gelände liegt zentriert um den Ursprung.
@export var size: float = 400.0
## Punkte pro Seite (z. B. 401 bei 1 m Abstand).
@export var resolution: int = 401
## Höhen zeilenweise (Zeile = z, Spalte = x), von -size/2 bis +size/2.
@export var heights: PackedFloat32Array
## Drei Bytes pro Punkt: Weg/Schlamm, Feld, Krater (0–255).
@export var masks: PackedByteArray


## Abstand zwischen zwei Rasterpunkten in Metern.
func get_step() -> float:
	return size / float(resolution - 1)


## Höhe an der Weltposition (x, z), bilinear zwischen den Rasterpunkten.
func height_at(x: float, z: float) -> float:
	if heights.size() != resolution * resolution:
		return 0.0
	var step := get_step()
	var gx := clampf((x + size * 0.5) / step, 0.0, float(resolution - 1) - 0.001)
	var gz := clampf((z + size * 0.5) / step, 0.0, float(resolution - 1) - 0.001)
	var i := int(gx)
	var j := int(gz)
	var fx := gx - float(i)
	var fz := gz - float(j)
	var k := j * resolution + i
	var a := lerpf(heights[k], heights[k + 1], fx)
	var b := lerpf(heights[k + resolution], heights[k + resolution + 1], fx)
	return lerpf(a, b, fz)
