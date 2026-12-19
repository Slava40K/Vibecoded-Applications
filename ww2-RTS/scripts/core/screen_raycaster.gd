class_name ScreenRaycaster
extends RefCounted
## Wirft Strahlen von einer Bildschirmposition durch die aktive Kamera in die Welt.
##
## Gemeinsamer Dienst für Spielersteuerung und Testwerkzeuge, damit die
## Strahlberechnung nur an einer Stelle steht (DRY).

## Standardlänge eines Strahls in Metern.
const DEFAULT_LENGTH: float = 3000.0

## Viewport, dessen Kamera verwendet wird.
var _viewport: Viewport


## Erzeugt den Dienst für [param viewport].
func _init(viewport: Viewport) -> void:
	_viewport = viewport


## Wirft einen Strahl von [param screen_pos] und liefert den ersten Treffer
## auf den Ebenen [param mask] (siehe [PhysicsLayers]).
func cast(screen_pos: Vector2, mask: int, length: float = DEFAULT_LENGTH) -> RayHit:
	var camera := _viewport.get_camera_3d()
	if camera == null:
		return RayHit.new()
	var origin := camera.project_ray_origin(screen_pos)
	var direction := camera.project_ray_normal(screen_pos)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * length, mask)
	var result := camera.get_world_3d().direct_space_state.intersect_ray(query)
	return RayHit.new(result, direction)
