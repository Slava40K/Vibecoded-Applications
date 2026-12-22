class_name SovietFactory
extends FactionFactory
## Konkrete Fabrik für die Rote Armee.
##
## Klassischer Trupp (ohne Trupptyp): Schütze Mosin-Nagant, Truppführer
## PPSch-41, MG-Schütze DP-28.
##
## Trupptypen nach der Truppbeschreibung des Nutzers:
## - Schützentrupp (10): DP-27 (Kennung dp28), 9 × Mosin
## - Sturmtrupp (6): 5 × PPSch-41, PPS-43
## - MG-Trupp (4): DP-27, 3 × Mosin
## - Panzerabwehrtrupp (3): PTRD-41, 2 × Mosin
## - Scharfschützentrupp (2): Mosin mit PU-Zielfernrohr, Beobachter mit Mosin
## - Pioniertrupp (6): 6 × Mosin
## - Gardesturmtrupp (8): 6 × PPSch-41, 2 × Mosin
## - Aufklärungstrupp (4): Mosin und PPSch-41
## - Sanitätstrupp (4): Truppführer PPSch-41, 3 Sanitäter mit Mosin

## Waffe je Rolle im klassischen Trupp.
const LOADOUT: Dictionary = {
	SoldierRole.Id.RIFLEMAN: &"mosin",
	SoldierRole.Id.LEADER: &"ppsh41",
	SoldierRole.Id.MACHINE_GUNNER: &"dp28",
}

const R := SoldierRole.Id


## Liefert [constant Faction.Id.SOVIET].
func get_faction() -> Faction.Id:
	return Faction.Id.SOVIET


## Liefert die Waffe für [param role] aus [constant LOADOUT].
func weapon_id_for(role: SoldierRole.Id) -> StringName:
	return LOADOUT.get(role, &"mosin")


## Liefert den Truppnamen; Eliteinfanterie heißt Gardesturmtrupp.
func squad_name_for(type_id: StringName) -> String:
	return "Gardesturmtrupp" if type_id == &"elite" else super(type_id)


## Siehe [method FactionFactory.loadout_for].
func loadout_for(type_id: StringName) -> Array:
	match type_id:
		&"assault":
			return [[R.LEADER, &"ppsh41"]] + repeat(4, R.SUBMACHINE_GUNNER, &"ppsh41") + [[R.SUBMACHINE_GUNNER, &"pps43"]]
		&"mg":
			return [[R.LEADER, &"mosin"], [R.MACHINE_GUNNER, &"dp28"]] + repeat(2, R.RIFLEMAN, &"mosin")
		&"at":
			return [[R.LEADER, &"mosin"], [R.ANTI_TANK, &"ptrd41"], [R.RIFLEMAN, &"mosin"]]
		&"sniper":
			return [[R.SPOTTER, &"mosin"], [R.SNIPER, &"mosin_scope"]]
		&"pioneer":
			return [[R.LEADER, &"mosin"]] + repeat(5, R.PIONEER, &"mosin")
		&"elite":
			return [[R.LEADER, &"ppsh41"]] + repeat(5, R.SUBMACHINE_GUNNER, &"ppsh41") + repeat(2, R.RIFLEMAN, &"mosin")
		&"recon":
			return [[R.LEADER, &"ppsh41"], [R.RIFLEMAN, &"mosin"], [R.RIFLEMAN, &"mosin"], [R.SUBMACHINE_GUNNER, &"ppsh41"]]
		&"medic":
			return [[R.LEADER, &"ppsh41"]] + repeat(3, R.MEDIC, &"mosin")
		_:  # rifle
			return [[R.LEADER, &"mosin"], [R.MACHINE_GUNNER, &"dp28"]] + repeat(8, R.RIFLEMAN, &"mosin")
