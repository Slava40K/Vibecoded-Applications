class_name SquadPanel
extends VBoxContainer
## Leiste unten links mit einem [SquadButton] pro Spieler-Trupp, übereinander
## gestapelt (erster Trupp oben), darunter ein [TankButton] pro fahrbereitem
## Panzer des Spielers. Die Leiste wächst vom unteren Bildrand nach oben,
## damit auch der sechste Trupp nicht abgeschnitten wird.
##
## Entwurfsmuster: [b]Observer[/b]. Neue Trupps erscheinen über
## [signal SquadRegistry.squad_registered], entfernte verschwinden über
## [signal SquadRegistry.squad_unregistered]. Neue Panzer erscheinen, sobald
## sie in der Szene bereit sind ([signal SceneTree.node_added]), zerstörte
## verschwinden über [signal Tank.destroyed]. Ein Klick auf einen Knopf
## wählt den Trupp über das [SelectionModel] des [PlayerController] bzw. den
## Panzer über die [TankSelection] des [TankController].

## Abstand zum Bildschirmrand in Pixeln.
const MARGIN: float = 12.0
## Abstand zwischen den Knöpfen in Pixeln.
const SPACING: int = 4

## Pfad zur Spielersteuerung.
@export var controller_path: NodePath = ^"../../PlayerController"

## Spielersteuerung (liefert die Auswahl).
@onready var _controller: PlayerController = get_node(controller_path)

## Trupp -> Knopf.
var _buttons: Dictionary = {}
## Panzer -> Knopf.
var _tank_buttons: Dictionary = {}


## Abonniert das Trupp-Verzeichnis und legt Knöpfe für bereits vorhandene Trupps an.
func _ready() -> void:
	_place()
	SquadRegistry.squad_registered.connect(_on_squad_registered)
	SquadRegistry.squad_unregistered.connect(_on_squad_unregistered)
	for squad in SquadRegistry.get_player_squads():
		_on_squad_registered(squad)
	get_tree().node_added.connect(_on_node_added)
	# Panzer, die schon in der Szene stehen, sind erst nach ihrem _ready in
	# ihrer Gruppe; deshalb erst nach diesem Bild nachsehen.
	_add_existing_tanks.call_deferred()


## Verankert die Leiste links unten und lässt sie nach oben und rechts
## wachsen. Die Lage steht hier und nicht in der Karte, die der
## Kartengenerator neu schreiben kann.
func _place() -> void:
	set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	grow_horizontal = Control.GROW_DIRECTION_END
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_left = MARGIN
	offset_right = MARGIN + SquadButton.BUTTON_SIZE.x
	offset_bottom = -MARGIN
	offset_top = -MARGIN
	alignment = BoxContainer.ALIGNMENT_END
	add_theme_constant_override(&"separation", SPACING)


## Legt für einen neuen Spieler-Trupp einen Knopf an.
func _on_squad_registered(squad: Squad) -> void:
	if not squad.is_player_controlled() or _buttons.has(squad):
		return
	var button := SquadButton.new(squad, SquadRegistry.get_player_squads().find(squad) + 1)
	button.squad_chosen.connect(_controller.get_selection().select_only)
	add_child(button)
	_buttons[squad] = button
	# Trupps stehen über den Panzern.
	for tank_button: TankButton in _tank_buttons.values():
		move_child(button, mini(button.get_index(), tank_button.get_index()))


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


# ================================================================ Panzer

## Legt Knöpfe für die Panzer des Spielers an, die schon in der Szene stehen.
func _add_existing_tanks() -> void:
	for node in get_tree().get_nodes_in_group(Tank.GROUP):
		_add_tank(node as Tank)


## Neue Knoten: ein Panzer bekommt seinen Knopf, sobald er bereit ist
## (erst dann stehen Partei und Bauplan fest).
func _on_node_added(node: Node) -> void:
	if node is Tank and not node.is_node_ready():
		node.ready.connect(_add_tank.bind(node), CONNECT_ONE_SHOT)


## Legt für einen fahrbereiten Panzer des Spielers einen Knopf an.
func _add_tank(tank: Tank) -> void:
	if not is_instance_valid(tank) or not tank.is_player_controlled() or not tank.is_alive() or _tank_buttons.has(tank):
		return
	var button := TankButton.new(tank)
	button.tank_chosen.connect(_on_tank_chosen)
	add_child(button)
	_tank_buttons[tank] = button
	tank.destroyed.connect(_remove_tank)
	tank.tree_exiting.connect(_remove_tank.bind(tank))


## Entfernt den Knopf eines zerstörten oder entfernten Panzers.
func _remove_tank(tank: Tank) -> void:
	if _tank_buttons.has(tank):
		(_tank_buttons[tank] as TankButton).queue_free()
		_tank_buttons.erase(tank)


## Wählt [param tank] wie ein Klick auf das Fahrzeug: ohne Shift nur diesen
## Panzer (die Trupp-Auswahl wird aufgehoben), mit Shift umschalten.
func _on_tank_chosen(tank: Tank, additive: bool) -> void:
	var tanks := TankController.ensure_for(tank)
	if tanks == null:
		return
	if additive:
		tanks.get_selection().toggle(tank)
	else:
		_controller.get_selection().clear()
		tanks.get_selection().select_only(tank)


## Liefert den Knopf von [param tank] oder [code]null[/code].
func get_tank_button(tank: Tank) -> TankButton:
	return _tank_buttons.get(tank)
