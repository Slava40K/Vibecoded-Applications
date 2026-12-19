class_name SquadIconLayer
extends Control
## Ebene im HUD, die über jedem eigenen Trupp und über jedem entdeckten
## feindlichen Trupp ein [SquadIcon] anzeigt.
##
## Entwurfsmuster: [b]Observer[/b]. Icons entstehen und verschwinden über
## [signal SquadRegistry.squad_registered] / [signal SquadRegistry.squad_unregistered];
## die Hervorhebung folgt [signal PlayerController.selection_changed].
## Die Position wird jedes Bild aus der Kamera berechnet.
##
## Nebel des Krieges: Ein Feind-Icon erscheint nur, solange ein eigener Trupp
## mindestens einen Soldaten dieses Trupps sieht, und steht über der Mitte der
## gesehenen Soldaten (verrät also keine unentdeckten Positionen).

## Höhe des Icons über der Truppmitte in Metern.
const ICON_HEIGHT: float = 3.2

## Spielersteuerung (Auswahl, Befehle).
var _controller: PlayerController
## Trupp -> Icon.
var _icons: Dictionary = {}


## Erzeugt die Ebene für [param controller].
func _init(controller: PlayerController) -> void:
	_controller = controller
	name = "SquadIcons"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## Abonniert Trupp-Verzeichnis und Auswahl und legt Icons für vorhandene Trupps an.
func _ready() -> void:
	SquadRegistry.squad_registered.connect(_add_icon)
	SquadRegistry.squad_unregistered.connect(_remove_icon)
	_controller.selection_changed.connect(_refresh_highlights)
	for squad in SquadRegistry.get_all():
		_add_icon(squad)


## Legt das Icon für [param squad] an.
func _add_icon(squad: Squad) -> void:
	if _icons.has(squad):
		return
	var icon := SquadIcon.new(squad, _controller, not squad.is_player_controlled())
	icon.visible = false
	add_child(icon)
	_icons[squad] = icon
	_refresh_highlights()


## Entfernt das Icon von [param squad].
func _remove_icon(squad: Squad) -> void:
	if _icons.has(squad):
		(_icons[squad] as SquadIcon).queue_free()
		_icons.erase(squad)


## Setzt die Hervorhebung aller eigenen Icons nach der Auswahl.
func _refresh_highlights() -> void:
	var selection := _controller.get_selection()
	for squad: Squad in _icons:
		var icon: SquadIcon = _icons[squad]
		if not is_instance_valid(squad) or not squad.is_player_controlled():
			continue
		if selection.has(squad):
			icon.set_highlight(SquadIcon.Highlight.FULL)
		elif selection.has_members_of(squad):
			icon.set_highlight(SquadIcon.Highlight.PARTIAL)
		else:
			icon.set_highlight(SquadIcon.Highlight.NONE)


## Setzt jedes Icon über seinen Trupp oder blendet es aus.
func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	for squad: Squad in _icons:
		var icon: SquadIcon = _icons[squad]
		var anchor: Variant = _anchor_of(squad) if is_instance_valid(squad) else null
		if anchor == null or camera == null or camera.is_position_behind(anchor as Vector3):
			icon.visible = false
			continue
		icon.visible = true
		icon.place_at(camera.unproject_position(anchor as Vector3))


## Liefert den Weltpunkt für das Icon von [param squad] oder [code]null[/code],
## wenn kein Icon gezeigt werden soll (aufgerieben oder Feind unentdeckt).
func _anchor_of(squad: Squad) -> Variant:
	var members: Array[Soldier] = []
	var viewer := Faction.opponent_of(squad.get_faction())
	if squad.is_player_controlled():
		members = squad.attached_soldiers()  # eigenständige Soldaten zeigen ihren Ring
	else:
		for soldier in squad.alive_soldiers():
			if VisionService.is_known_to_faction(soldier, viewer):
				members.append(soldier)
	if members.is_empty():
		return null
	var sum := Vector3.ZERO
	for soldier: Soldier in members:
		sum += soldier.global_position
	return sum / members.size() + Vector3.UP * ICON_HEIGHT
