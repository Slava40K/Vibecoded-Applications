class_name GermanFactory
extends FactionFactory
## Konkrete Fabrik für die Wehrmacht.
##
## Klassischer Trupp (ohne Trupptyp): Schütze Karabiner 98k, Truppführer
## MP 40, MG-Schütze MG 34.
##
## Trupptypen nach der Truppbeschreibung des Nutzers:
## - Schützentrupp (10): Truppführer MP 40, 9 × Kar98k
## - Sturmtrupp (6): 4 × MP 40, 2 × Kar98k
## - MG-Trupp (4): MG 42, 3 × Kar98k
## - Panzerabwehrtrupp (3): Panzerfaust, 2 × Kar98k
## - Scharfschützentrupp (2): Kar98k mit Zielfernrohr, Beobachter mit Kar98k
## - Pioniertrupp (6): 6 × Kar98k
## - Fallschirmjägertrupp (8): FG 42, MP 40, Kar98k
## - Aufklärungstrupp (4): Kar98k und MP 40
## - Sanitätstrupp (4): Truppführer MP 40, 3 Sanitäter mit Kar98k

## Waffe je Rolle im klassischen Trupp.
const LOADOUT: Dictionary = {
	SoldierRole.Id.RIFLEMAN: &"kar98k",
	SoldierRole.Id.LEADER: &"mp40",
	SoldierRole.Id.MACHINE_GUNNER: &"mg34",
}

const R := SoldierRole.Id


## Liefert [constant Faction.Id.GERMAN].
func get_faction() -> Faction.Id:
	return Faction.Id.GERMAN


## Liefert die Waffe für [param role] aus [constant LOADOUT].
func weapon_id_for(role: SoldierRole.Id) -> StringName:
	return LOADOUT.get(role, &"kar98k")


## Liefert den Truppnamen; Eliteinfanterie heißt Fallschirmjägertrupp.
func squad_name_for(type_id: StringName) -> String:
	return "Fallschirmjägertrupp" if type_id == &"elite" else super(type_id)


## Siehe [method FactionFactory.loadout_for].
func loadout_for(type_id: StringName) -> Array:
	match type_id:
		&"assault":
			return [[R.LEADER, &"mp40"]] + repeat(3, R.SUBMACHINE_GUNNER, &"mp40") + repeat(2, R.RIFLEMAN, &"kar98k")
		&"mg":
			return [[R.LEADER, &"kar98k"], [R.MACHINE_GUNNER, &"mg42"]] + repeat(2, R.RIFLEMAN, &"kar98k")
		&"at":
			return [[R.LEADER, &"kar98k"], [R.ANTI_TANK, &"panzerfaust"], [R.RIFLEMAN, &"kar98k"]]
		&"sniper":
			return [[R.SPOTTER, &"kar98k"], [R.SNIPER, &"kar98k_scope"]]
		&"pioneer":
			return [[R.LEADER, &"kar98k"]] + repeat(5, R.PIONEER, &"kar98k")
		&"elite":
			# Fallschirmjäger: FG 42 als Hauptwaffe, dazu drei MP 40 (Wunsch des Nutzers, 22.12.2026)
			return [[R.LEADER, &"fg42"]] + repeat(4, R.RIFLEMAN, &"fg42") + repeat(3, R.SUBMACHINE_GUNNER, &"mp40")
		&"recon":
			return [[R.LEADER, &"mp40"], [R.RIFLEMAN, &"kar98k"], [R.RIFLEMAN, &"kar98k"], [R.SUBMACHINE_GUNNER, &"mp40"]]
		&"medic":
			return [[R.LEADER, &"mp40"]] + repeat(3, R.MEDIC, &"kar98k")
		_:  # rifle
			return [[R.LEADER, &"mp40"]] + repeat(9, R.RIFLEMAN, &"kar98k")
