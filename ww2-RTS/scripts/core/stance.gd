class_name Stance
extends Object
## Namensraum für die Körperhaltungen eines Soldaten.
##
## Die Zahlenwerte von [enum Id] sind Teil des Vertrags mit dem
## Soldatenmodell ([method SoldierModel.update_pose]): 0 stehen, 1 hocken, 2 liegen.

## Kennung einer Haltung.
enum Id {
	STAND,   ## stehen
	CROUCH,  ## hocken
	PRONE,   ## liegen
}

## Kennzeichnet "keine Vorgabe, Haltung automatisch wählen".
const AUTOMATIC: int = -1

## Laufgeschwindigkeit je Haltung in Metern pro Sekunde.
const _SPEED: Dictionary = { Id.STAND: 3.0, Id.CROUCH: 1.6, Id.PRONE: 0.6 }


## Liefert [code]true[/code], wenn [param value] eine gültige Haltung ist.
static func is_valid(value: int) -> bool:
	return Id.values().has(value)


## Liefert einen lesbaren deutschen Namen, z. B. "hocken"; [constant AUTOMATIC]
## ergibt "automatisch", ungültige Werte "unbekannt".
static func display_name(value: int) -> String:
	if value == AUTOMATIC:
		return "automatisch"
	if not is_valid(value):
		return "unbekannt (%d)" % value
	return ["stehen", "hocken", "liegen"][value]


## Liefert die Laufgeschwindigkeit für [param stance] in m/s.
static func speed_of(stance: Id) -> float:
	return _SPEED[stance]
