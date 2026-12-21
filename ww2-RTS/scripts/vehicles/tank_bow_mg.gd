class_name TankBowMg
extends TankMachineGun
## Bug-MG in der Kugelblende der Wanne.
##
## Der Funker schwenkt es nur wenig: [member TankSpec.bow_arc] Grad nach jeder
## Seite der Fahrtrichtung und zwischen [member TankSpec.bow_elevation_min] und
## [member TankSpec.bow_elevation_max] Grad in der Höhe. In diesem Ausschnitt
## sucht es sich unabhängig vom Turm den nächsten bekannten Soldaten. Am
## Modell bewegt sich die Kugelblende nicht mit.

## Zielwahl-Strategie.
var _selector: TankTargetSelector


## Erzeugt das Bug-MG von [param tank] mit der Zielwahl [param selector].
func _init(tank: Tank, selector: TankTargetSelector) -> void:
	_selector = selector
	super(tank, tank.get_spec().bow_weapon)


## Zeigt das Mündungsfeuer an der Wanne.
func _play_muzzle_flash() -> void:
	_tank.get_visual().play_mg_fire(false)


## Liefert die Mündung des MGs in Weltkoordinaten.
func get_muzzle_position() -> Vector3:
	return _tank.get_visual().get_bow_mg_position()


## Wählt das Ziel über die Strategie (nur Soldaten im Schwenkbereich).
func _choose_target() -> Node3D:
	return _selector.select(self)


## Der kleine Schwenk braucht keine Zeit: Im Schwenkbereich liegt das MG
## sofort auf dem Ziel.
func _lay_on(target: Node3D, _delta: float) -> bool:
	return _covers(CombatTarget.aim_point_of(target))


## Liefert [code]true[/code], wenn [param aim] im Schwenkbereich der
## Kugelblende liegt.
func _covers(aim: Vector3) -> bool:
	var spec := _tank.get_spec()
	var local := _tank.global_transform.affine_inverse() * aim - _tank.to_local(get_muzzle_position())
	var flat := Vector2(local.x, local.z).length()
	if flat < 0.01 or local.z >= 0.0:
		return false  # über oder hinter der Blende
	var yaw := rad_to_deg(absf(atan2(local.x, -local.z)))
	var elevation := rad_to_deg(atan2(local.y, flat))
	return yaw <= spec.bow_arc and elevation >= spec.bow_elevation_min and elevation <= spec.bow_elevation_max
