@tool
class_name TerrainData
extends Resource
## Höhen und Farbmasken eines Geländes auf einem quadratischen Raster.
## Wird von tools/scene_gen/terrain_gen.py erzeugt (Graphics-Modelling).

## Kantenlänge in Metern.
@export var size: float = 400.0
## Punkte pro Seite (z. B. 501 bei 2 m Abstand und 1000 m Kantenlänge).
@export var resolution: int = 401
## Mitte des Rasters in Weltkoordinaten (x, z) relativ zum Terrain-Knoten.
@export var origin: Vector2 = Vector2.ZERO
## Bereiche (x, z, Breite, Tiefe), die hier ausgespart sind, weil eine feinere Kachel sie abdeckt.
@export var holes: Array[Rect2] = []
## Höhen zeilenweise (Zeile = z, Spalte = x).
@export var heights: PackedFloat32Array
## Drei Bytes pro Punkt: Weg/Schlamm, Feld, Krater (0–255).
@export var masks: PackedByteArray


## Abstand zwischen zwei Rasterpunkten in Metern.
func get_step() -> float:
	return size / float(resolution - 1)


## Liegt (x, z) im Bereich dieses Rasters?
func contains(x: float, z: float) -> bool:
	var half := size * 0.5
	return absf(x - origin.x) <= half and absf(z - origin.y) <= half


## Höhe an der Position (x, z) relativ zum Terrain-Knoten, bilinear.
func height_at(x: float, z: float) -> float:
	if heights.size() != resolution * resolution:
		return 0.0
	var step := get_step()
	var gx := clampf((x - origin.x + size * 0.5) / step, 0.0, float(resolution - 1) - 0.001)
	var gz := clampf((z - origin.y + size * 0.5) / step, 0.0, float(resolution - 1) - 0.001)
	var i := int(gx)
	var j := int(gz)
	var fx := gx - float(i)
	var fz := gz - float(j)
	var k := j * resolution + i
	var a := lerpf(heights[k], heights[k + 1], fx)
	var b := lerpf(heights[k + resolution], heights[k + resolution + 1], fx)
	return lerpf(a, b, fz)
