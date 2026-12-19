class_name SoldierRole
extends Object
## Namensraum für die Rollen eines Soldaten im Trupp.
##
## Die Rolle bestimmt über die [FactionFactory] die Bewaffnung.

## Kennung einer Rolle.
enum Id {
	RIFLEMAN,        ## Schütze mit Gewehr
	LEADER,          ## Truppführer mit Maschinenpistole
	MACHINE_GUNNER,  ## MG-Schütze
}

## Deutsche Bezeichnungen der Rollen für die Oberfläche.
const DISPLAY_NAMES: Dictionary = {
	Id.RIFLEMAN: "Schütze",
	Id.LEADER: "Truppführer",
	Id.MACHINE_GUNNER: "MG-Schütze",
}


## Liefert die deutsche Bezeichnung von [param role], z. B. "MG-Schütze".
static func display_name(role: int) -> String:
	return DISPLAY_NAMES.get(role, "Soldat")
