class_name GermanFactory
extends FactionFactory
## Konkrete Fabrik für die Wehrmacht.
##
## Bewaffnung: Schütze Karabiner 98k, Truppführer MP 40, MG-Schütze MG 34.

## Waffe je Rolle.
const LOADOUT: Dictionary = {
	SoldierRole.Id.RIFLEMAN: &"kar98k",
	SoldierRole.Id.LEADER: &"mp40",
	SoldierRole.Id.MACHINE_GUNNER: &"mg34",
}


## Liefert [constant Faction.Id.GERMAN].
func get_faction() -> Faction.Id:
	return Faction.Id.GERMAN


## Liefert die Waffe für [param role] aus [constant LOADOUT].
func weapon_id_for(role: SoldierRole.Id) -> StringName:
	return LOADOUT[role]
