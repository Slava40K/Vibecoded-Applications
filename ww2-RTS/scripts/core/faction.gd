class_name Faction
extends Object
## Namensraum für die Kriegsparteien.
##
## Die Zahlenwerte von [enum Id] sind Teil des Vertrags mit dem
## Soldatenmodell ([method SoldierModel.build]): 0 = deutsch, 1 = sowjetisch.

## Kennung einer Kriegspartei.
enum Id {
	GERMAN,  ## Wehrmacht
	SOVIET,  ## Rote Armee
}


## Liefert die gegnerische Partei zu [param faction].
static func opponent_of(faction: Id) -> Id:
	return Id.SOVIET if faction == Id.GERMAN else Id.GERMAN


## Liefert einen lesbaren deutschen Namen für die Oberfläche.
static func display_name(faction: Id) -> String:
	return "Deutsch" if faction == Id.GERMAN else "Sowjetisch"
