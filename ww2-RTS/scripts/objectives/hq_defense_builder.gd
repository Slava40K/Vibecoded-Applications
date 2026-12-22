class_name HQDefenseBuilder
extends RefCounted
## Stellt die feste Verteidigung eines Feldquartiers ([FieldHQ]) auf
## (Entwurfsmuster [b]Builder[/b], Director ist [GameSetup]).
##
## Erste Stufe nach [code]konzepte/field_hq.md[/code], Abschnitt 5.2: eine
## [b]Besatzung[/b] aus einem vorhandenen Trupptyp (Vorgabe MG-Trupp), die im
## Sandsackring des Feldquartiers in Deckung sitzt. Sie ist eine feste
## Besatzung ([method Squad.is_garrison]): Weder der Spieler noch die
## Gegner-KI schickt sie weg, sie zählt nicht zur Höchstzahl der Trupps und
## kostet keine Punkte. Fällt sie, kommt sie nicht von selbst wieder.
## Sandsäcke um das Feldquartier setzt der Kartengenerator
## ([code]maps_src/<karte>/karte.json[/code]).
##
## Feste Waffen (MG-Nester, Panzerabwehrkanonen an den Markern
## [code]PlayerHQMG<n>[/code] usw.) kommen im zweiten Schritt als weitere
## Bauschritte dieses Builders dazu.
##
## Beispiel:
## [codeblock]
## var garrison := HQDefenseBuilder.new().for_headquarters(hq) \
##     .facing(Vector3.FORWARD).with_garrison(&"mg").build(units_root)
## [/codeblock]

## Name der Besatzung in Anzeigen.
const GARRISON_NAME: String = "Besatzung Feldquartier"

## Das Feldquartier, das verteidigt wird.
var _hq: FieldHQ = null
## Richtung zum Feind (waagerecht).
var _facing: Vector3 = Vector3.FORWARD
## Trupptyp der Besatzung ([code]&""[/code] = keine Besatzung).
var _garrison_type: StringName = &"mg"


## Legt das Feldquartier fest, das verteidigt wird.
func for_headquarters(hq: FieldHQ) -> HQDefenseBuilder:
	_hq = hq
	return self


## Setzt die Richtung zum Feind (dorthin schaut die Besatzung).
func facing(enemy_direction: Vector3) -> HQDefenseBuilder:
	_facing = enemy_direction
	return self


## Legt den Trupptyp der Besatzung fest (Kennung aus [SquadTypes]);
## [code]&""[/code] = keine Besatzung.
func with_garrison(type_id: StringName) -> HQDefenseBuilder:
	_garrison_type = type_id
	return self


## Stellt die Verteidigung unter [param units_root] auf und liefert die
## Besatzung ([code]null[/code] ohne Feldquartier oder ohne Besatzung).
func build(units_root: Node) -> Squad:
	if _hq == null or _garrison_type == &"" or not SquadTypes.has_type(_garrison_type):
		return null
	var squad := SquadBuilder.new().named(GARRISON_NAME).of_faction(_hq.faction) \
		.player_controlled(false).as_garrison().facing(_facing) \
		.of_type(SquadTypes.get_type(_garrison_type)).at(_hq.global_position).build(units_root)
	_occupy(squad)
	return squad


## Setzt die Besatzung sofort auf die Deckungsplätze am Feldquartier
## (Anfangsaufstellung, kein Befehl, daher ohne Meldung): Deckungssuche wie
## bei einem Marschbefehl, dann steht jeder Soldat gleich an seinem Platz.
func _occupy(squad: Squad) -> void:
	squad.execute_move(_hq.global_position, _facing, true)
	for soldier in squad.alive_soldiers():
		soldier.settle_at_destination()
