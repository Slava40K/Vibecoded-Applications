class_name SovietFactory
extends FactionFactory
## Konkrete Fabrik für die Rote Armee.
##
## Bewaffnung: Schütze Mosin-Nagant, Truppführer PPSch-41, MG-Schütze DP-28.

## Waffe je Rolle.
const LOADOUT: Dictionary = {
	SoldierRole.Id.RIFLEMAN: &"mosin",
	SoldierRole.Id.LEADER: &"ppsh41",
	SoldierRole.Id.MACHINE_GUNNER: &"dp28",
}


## Liefert [constant Faction.Id.SOVIET].
func get_faction() -> Faction.Id:
	return Faction.Id.SOVIET


## Liefert die Waffe für [param role] aus [constant LOADOUT].
func weapon_id_for(role: SoldierRole.Id) -> StringName:
	return LOADOUT[role]
