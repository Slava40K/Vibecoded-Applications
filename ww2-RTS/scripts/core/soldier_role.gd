class_name SoldierRole
extends Object
## Namensraum für die Rollen eines Soldaten im Trupp.
##
## Die Rolle ist die Aufgabe im Trupp (Anzeige, Rufe). Die Waffe bestimmt die
## [FactionFactory]: im klassischen Trupp über die Rolle
## ([method FactionFactory.weapon_id_for]), bei Trupptypen über die
## Ausstattungsliste ([method FactionFactory.loadout_for]).
##
## Die Zahlenwerte der ersten drei Rollen bleiben stabil (Tests, Verträge);
## neue Rollen kommen hinten dazu.

## Kennung einer Rolle.
enum Id {
	RIFLEMAN,           ## Schütze mit Gewehr
	LEADER,             ## Truppführer
	MACHINE_GUNNER,     ## MG-Schütze
	SUBMACHINE_GUNNER,  ## Schütze mit Maschinenpistole
	SNIPER,             ## Scharfschütze mit Zielfernrohr
	SPOTTER,            ## Beobachter des Scharfschützen
	ANTI_TANK,          ## Panzerabwehrschütze (Panzerfaust, Panzerbüchse)
	PIONEER,            ## Pionier
	MEDIC,              ## Sanitäter, versorgt schwer Verwundete ([SoldierMedic])
}

## Deutsche Bezeichnungen der Rollen für die Oberfläche.
const DISPLAY_NAMES: Dictionary = {
	Id.RIFLEMAN: "Schütze",
	Id.LEADER: "Truppführer",
	Id.MACHINE_GUNNER: "MG-Schütze",
	Id.SUBMACHINE_GUNNER: "MP-Schütze",
	Id.SNIPER: "Scharfschütze",
	Id.SPOTTER: "Beobachter",
	Id.ANTI_TANK: "Panzerabwehrschütze",
	Id.PIONEER: "Pionier",
	Id.MEDIC: "Sanitäter",
}


## Liefert die deutsche Bezeichnung von [param role], z. B. "MG-Schütze".
static func display_name(role: int) -> String:
	return DISPLAY_NAMES.get(role, "Soldat")
