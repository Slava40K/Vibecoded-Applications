@tool
class_name AtGunVisual
extends Node3D
## Modell einer Panzerabwehrkanone (Graphics-Modelling): reine Optik ohne
## Spiellogik, Schaden und Ton.
##
## Aufbau (entsteht beim Betreten der Szene):
## [codeblock]
## AtGunVisual
## ├─ Carriage (MeshInstance3D)    Räder, Achse, Holme; bewegt sich nicht
## └─ Traverse (Node3D)            Drehpunkt der Seitenrichtung
##    ├─ Upper (MeshInstance3D)    Schild, Lafettenwände, Zielfernrohr
##    └─ Cradle (Node3D)           Schildzapfen: hebt und senkt das Rohr
##       ├─ CradleMesh             Rohrwiege
##       ├─ Barrel                 Rohr, läuft beim Schuss zurück
##       └─ Muzzle (Marker3D)      Mündung, schaut nach −Z
## [/codeblock]
##
## Vertrag mit der Spiellogik (wie beim [TankVisual]):
## [method aim_angles_to] liefert die nötigen Winkel, die Spiellogik fährt sie
## mit ihrer Richtgeschwindigkeit über [method set_traverse] und
## [method set_elevation] an (beide begrenzt durch den [AtGunBlueprint]).
## [method play_fire] zeigt Rücklauf und Mündungsfeuer.
## [method get_muzzle_position], [method get_muzzle_direction] und
## [method get_trunnion_position] liefern Weltkoordinaten.

## Dauer des Rücklaufs und des Vorlaufs in Sekunden.
const RECOIL_BACK_TIME: float = 0.06
const RECOIL_RETURN_TIME: float = 0.7

## Geschütztyp.
@export var kind: AtGunBlueprint.Kind = AtGunBlueprint.Kind.PAK40:
	set(value):
		kind = value
		_rebuild_if_ready()
## Seitenrichtung in Grad (0 = nach vorn, positiv = nach links).
@export_range(-45.0, 45.0, 0.5) var traverse_degrees: float = 0.0:
	set(value):
		traverse_degrees = value
		_apply_pose()
## Rohrerhöhung in Grad (positiv = nach oben).
@export_range(-10.0, 40.0, 0.5) var elevation_degrees: float = 0.0:
	set(value):
		elevation_degrees = value
		_apply_pose()

## Bauteile des Typs (geteilt).
var _parts: AtGunParts
## Knoten des Modells.
var _carriage: MeshInstance3D
var _traverse: Node3D
var _upper: MeshInstance3D
var _cradle: Node3D
var _cradle_mesh: MeshInstance3D
var _barrel: MeshInstance3D
var _muzzle: Marker3D
## Laufender Rücklauf.
var _recoil: Tween


## Baut das Modell beim Betreten der Szene.
func _ready() -> void:
	rebuild()


## Stellt den Typ ein und baut das Modell neu.
func build(gun_kind: AtGunBlueprint.Kind) -> void:
	kind = gun_kind
	if not is_node_ready():
		rebuild()


## Holt die Bauteile aus der [AtGunMeshLibrary] und setzt das Geschütz zusammen.
func rebuild() -> void:
	_ensure_nodes()
	_parts = AtGunMeshLibrary.get_parts(kind)
	var bp := _parts.blueprint
	_carriage.mesh = _parts.carriage
	_traverse.position = bp.traverse_pivot
	_upper.mesh = _parts.upper
	_cradle.position = bp.trunnion
	_cradle_mesh.mesh = _parts.cradle
	_barrel.mesh = _parts.barrel
	_barrel.position = Vector3.ZERO
	_muzzle.position = Vector3(0.0, 0.0, -bp.muzzle_distance)
	_apply_pose()


## Liefert den Bauplan des gezeigten Typs.
func get_blueprint() -> AtGunBlueprint:
	return AtGunBlueprint.for_kind(kind)


## Liefert die Zahl der Dreiecke des Modells.
func get_triangle_count() -> int:
	return _parts.triangle_count if _parts else 0


## Schwenkt das Geschütz zur Seite (Bogenmaß; 0 = nach vorn, positiv = nach
## links), begrenzt auf [member AtGunBlueprint.traverse_limit].
func set_traverse(radians: float) -> void:
	var limit := get_blueprint().traverse_limit
	traverse_degrees = clampf(rad_to_deg(radians), -limit, limit)


## Liefert die Seitenrichtung im Bogenmaß.
func get_traverse() -> float:
	return deg_to_rad(traverse_degrees)


## Hebt oder senkt das Rohr (Bogenmaß, positiv = nach oben), begrenzt auf den
## Höhenrichtbereich des Bauplans.
func set_elevation(radians: float) -> void:
	var bp := get_blueprint()
	elevation_degrees = clampf(rad_to_deg(radians), bp.elevation_min, bp.elevation_max)


## Liefert die Rohrerhöhung im Bogenmaß.
func get_elevation() -> float:
	return deg_to_rad(elevation_degrees)


## Liefert, wie Seitenrichtung und Rohr stehen müssten, um auf den Punkt
## [param target] (Weltkoordinaten) zu zeigen: [code]x[/code] = Seitenrichtung,
## [code]y[/code] = Rohrerhöhung, beide im Bogenmaß und unbegrenzt.
func aim_angles_to(target: Vector3) -> Vector2:
	var bp := get_blueprint()
	var local := to_local(target) - bp.traverse_pivot
	var reach := maxf(Vector2(local.x, local.z).length() + bp.trunnion.z, 0.01)
	return Vector2(atan2(-local.x, -local.z), atan2(local.y - bp.trunnion.y, reach))


## Liefert [code]true[/code], wenn der Punkt [param target] (Weltkoordinaten)
## im Seiten- und Höhenrichtbereich des Geschützes liegt.
func can_reach(target: Vector3) -> bool:
	var bp := get_blueprint()
	var angles := aim_angles_to(target)
	var elevation := rad_to_deg(angles.y)
	return absf(rad_to_deg(angles.x)) <= bp.traverse_limit and elevation >= bp.elevation_min and elevation <= bp.elevation_max


## Spielt den Schuss: Rücklauf des Rohrs und Mündungsfeuer (kein Ton).
func play_fire() -> void:
	if _barrel == null:
		return
	var bp := get_blueprint()
	if is_inside_tree():
		_muzzle.add_child(TankMuzzleBlast.for_cannon(bp.caliber, bp.muzzle_brake))
		if _recoil and _recoil.is_valid():
			_recoil.kill()
		_recoil = create_tween()
		_recoil.tween_property(_barrel, ^"position:z", bp.recoil, RECOIL_BACK_TIME)
		_recoil.tween_property(_barrel, ^"position:z", 0.0, RECOIL_RETURN_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## Liefert die Mündung in Weltkoordinaten.
func get_muzzle_position() -> Vector3:
	if _muzzle and _muzzle.is_inside_tree():
		return _muzzle.global_position
	return to_global(get_blueprint().muzzle_local()) if is_inside_tree() else get_blueprint().muzzle_local()


## Liefert die Schussrichtung des Rohrs in Weltkoordinaten (normiert).
func get_muzzle_direction() -> Vector3:
	if _muzzle and _muzzle.is_inside_tree():
		return -_muzzle.global_basis.z.normalized()
	return Vector3.FORWARD


## Liefert den Schildzapfen in Weltkoordinaten (von dort prüft die Spiellogik
## die freie Schussbahn).
func get_trunnion_position() -> Vector3:
	if _cradle and _cradle.is_inside_tree():
		return _cradle.global_position
	return get_blueprint().trunnion_local()


## Baut das Modell neu, wenn es schon in der Szene steht.
func _rebuild_if_ready() -> void:
	if is_node_ready():
		rebuild()


## Legt die Knoten des Modells an (einmal).
func _ensure_nodes() -> void:
	if _carriage:
		return
	_carriage = _add_mesh(self, "Carriage")
	_traverse = Node3D.new()
	_traverse.name = "Traverse"
	add_child(_traverse)
	_upper = _add_mesh(_traverse, "Upper")
	_cradle = Node3D.new()
	_cradle.name = "Cradle"
	_traverse.add_child(_cradle)
	_cradle_mesh = _add_mesh(_cradle, "CradleMesh")
	_barrel = _add_mesh(_cradle, "Barrel")
	_muzzle = Marker3D.new()
	_muzzle.name = "Muzzle"
	_cradle.add_child(_muzzle)


## Hängt ein leeres Mesh [param node_name] unter [param parent].
func _add_mesh(parent: Node, node_name: String) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	parent.add_child(instance)
	return instance


## Überträgt Seitenrichtung und Rohrerhöhung auf die Knoten.
func _apply_pose() -> void:
	if _traverse == null:
		return
	var bp := get_blueprint()
	_traverse.rotation.y = deg_to_rad(clampf(traverse_degrees, -bp.traverse_limit, bp.traverse_limit))
	_cradle.rotation.x = deg_to_rad(clampf(elevation_degrees, bp.elevation_min, bp.elevation_max))
