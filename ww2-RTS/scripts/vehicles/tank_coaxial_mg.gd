class_name TankCoaxialMg
extends TankMachineGun
## Achsparalleles MG neben der Kanone.
##
## Es sitzt in der Blende und zeigt immer dorthin, wohin die Kanone zeigt.
## Deshalb sucht es kein eigenes Ziel: Es bekämpft das Ziel der Kanone, wenn
## das ein Soldat ist, und feuert, sobald der Turm ungefähr auf ihm liegt. So
## schießt es auch, während die Kanone lädt oder aus Sicherheitsgründen keine
## Sprenggranate abgeben darf.

## So genau (Grad) muss der Turm auf dem Ziel liegen, bevor das MG feuert.
## Großzügiger als bei der Kanone: Der Schütze streut seinen Feuerstoß ohnehin.
const ON_TARGET_TOLERANCE: float = 2.0


## Erzeugt das achsparallele MG von [param tank].
func _init(tank: Tank) -> void:
	super(tank, tank.get_spec().coax_weapon)


## Zeigt das Mündungsfeuer neben der Kanone.
func _play_muzzle_flash() -> void:
	_tank.get_visual().play_mg_fire(true)


## Liefert die Mündung des MGs in Weltkoordinaten.
func get_muzzle_position() -> Vector3:
	return _tank.get_visual().get_coax_muzzle_position()


## Übernimmt das Ziel der Kanone, wenn es ein Soldat in Reichweite ist.
func _choose_target() -> Node3D:
	var target := _tank.get_main_gun().get_target()
	return target if target is Soldier and can_engage(target) else null


## Richtet nicht selbst: wartet, bis der Turm auf dem Ziel liegt.
func _lay_on(target: Node3D, _delta: float) -> bool:
	return _tank.get_turret().is_on(CombatTarget.aim_point_of(target), ON_TARGET_TOLERANCE)


## Schwenkbereich wie die Kanone.
func _covers(aim: Vector3) -> bool:
	return _tank.get_turret().can_reach(aim)
