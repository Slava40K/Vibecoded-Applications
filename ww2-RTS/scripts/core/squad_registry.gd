extends Node
## Autoload "SquadRegistry": Verzeichnis aller Trupps im Spiel.
##
## Entwurfsmuster: [b]Singleton[/b] (Autoload) und [b]Observer[/b]
## (Signale bei An- und Abmeldung). Ersetzt die frühere Suche über
## Szenengruppen, damit Oberfläche, Auswahl und später die KI eine
## einzige, typisierte Quelle für Trupps haben.
##
## Trupps melden sich selbst an und ab ([method Squad._enter_tree]).

## Ein Trupp wurde angemeldet.
signal squad_registered(squad: Squad)
## Ein Trupp wurde abgemeldet (z. B. aus der Szene entfernt).
signal squad_unregistered(squad: Squad)

## Alle angemeldeten Trupps in Anmeldereihenfolge.
var _squads: Array[Squad] = []


## Meldet [param squad] an. Doppelte Anmeldungen werden ignoriert.
func register(squad: Squad) -> void:
	if _squads.has(squad):
		return
	_squads.append(squad)
	squad_registered.emit(squad)


## Meldet [param squad] ab. Unbekannte Trupps werden ignoriert.
func unregister(squad: Squad) -> void:
	if not _squads.has(squad):
		return
	_squads.erase(squad)
	squad_unregistered.emit(squad)


## Liefert eine Kopie der Liste aller Trupps.
func get_all() -> Array[Squad]:
	return _squads.duplicate()


## Liefert alle vom Spieler gesteuerten Trupps in Anmeldereihenfolge.
## Die Reihenfolge bestimmt die Schnelltasten 1 bis 4.
func get_player_squads() -> Array[Squad]:
	var result: Array[Squad] = []
	for squad in _squads:
		if squad.is_player_controlled():
			result.append(squad)
	return result


## Liefert alle Trupps der Partei [param faction].
func get_squads_of(faction: Faction.Id) -> Array[Squad]:
	var result: Array[Squad] = []
	for squad in _squads:
		if squad.get_faction() == faction:
			result.append(squad)
	return result
