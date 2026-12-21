class_name SquadPanel
extends HBoxContainer
## Leiste unten links mit einem [SquadButton] pro Spieler-Trupp.
##
## Entwurfsmuster: [b]Observer[/b]. Neue Trupps erscheinen über
## [signal SquadRegistry.squad_registered], entfernte verschwinden über
## [signal SquadRegistry.squad_unregistered]. Ein Klick auf einen Knopf
## wählt den Trupp über das [SelectionModel] des [PlayerController].

## Pfad zur Spielersteuerung.
@export var controller_path: NodePath = ^"../../PlayerController"

## Spielersteuerung (liefert die Auswahl).
@onready var _controller: PlayerController = get_node(controller_path)

## Trupp -> Knopf.
var _buttons: Dictionary = {}


## Abonniert das Trupp-Verzeichnis und legt Knöpfe für bereits vorhandene Trupps an.
func _ready() -> void:
	SquadRegistry.squad_registered.connect(_on_squad_registered)
	SquadRegistry.squad_unregistered.connect(_on_squad_unregistered)
	for squad in SquadRegistry.get_player_squads():
		_on_squad_registered(squad)


## Legt für einen neuen Spieler-Trupp einen Knopf an.
func _on_squad_registered(squad: Squad) -> void:
	if not squad.is_player_controlled() or _buttons.has(squad):
		return
	var button := SquadButton.new(squad, SquadRegistry.get_player_squads().find(squad) + 1)
	button.squad_chosen.connect(_controller.get_selection().select_only)
	add_child(button)
	_buttons[squad] = button


## Entfernt den Knopf eines abgemeldeten Trupps.
func _on_squad_unregistered(squad: Squad) -> void:
	if _buttons.has(squad):
		var button: SquadButton = _buttons[squad]
		button.queue_free()
		_buttons.erase(squad)
		_renumber()


## Nummeriert die Knöpfe neu, passend zu den Zifferntasten (Reihenfolge der
## Spieler-Trupps im [code]SquadRegistry[/code]).
func _renumber() -> void:
	var index := 1
	for squad in SquadRegistry.get_player_squads():
		if _buttons.has(squad):
			(_buttons[squad] as SquadButton).set_hotkey(index)
		index += 1
