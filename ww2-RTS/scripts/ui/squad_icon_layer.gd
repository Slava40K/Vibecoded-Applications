class_name SquadIconLayer
extends Control
## Ebene im HUD, die über jedem eigenen Trupp und über jedem entdeckten
## feindlichen Trupp ein [SquadIcon] anzeigt, dazu über jedem eigenständigen
## eigenen Soldaten ein kleines [SoldierIcon] (liegt über den Trupp-Icons,
## damit es klickbar bleibt). Über jedem Panzer, eigen wie feindlich, steht
## ein [TankIcon].
##
## Entwurfsmuster: [b]Observer[/b]. Icons entstehen und verschwinden über
## [signal SquadRegistry.squad_registered] / [signal SquadRegistry.squad_unregistered];
## die Hervorhebung folgt [signal PlayerController.selection_changed].
## Die Position wird jedes Bild aus der Kamera berechnet.
##
## Nebel des Krieges: Ein Feind-Icon erscheint nur, solange ein eigener Trupp
## mindestens einen Soldaten dieses Trupps sieht, und steht über der Mitte der
## gesehenen Soldaten (verrät also keine unentdeckten Positionen). Ein
## Panzer-Icon folgt der Sichtbarkeit seines Panzers.

## Höhe des Icons über der Truppmitte in Metern.
const ICON_HEIGHT: float = 3.2
## Höhe des Icons über einem eigenständigen Soldaten in Metern.
const SOLDIER_ICON_HEIGHT: float = 2.4
## Höhe des Icons über dem Ursprung eines Panzers in Metern (über dem Turm).
const TANK_ICON_HEIGHT: float = 4.2

## Spielersteuerung (Auswahl, Befehle).
var _controller: PlayerController
## Trupp -> Icon.
var _icons: Dictionary = {}
## Eigenständiger Soldat -> Icon.
var _soldier_icons: Dictionary = {}
## Panzer -> Icon.
var _tank_icons: Dictionary = {}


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
	var chosen := selection.get_soldiers()
	for soldier: Soldier in _soldier_icons:
		(_soldier_icons[soldier] as SoldierIcon).set_selected(chosen.has(soldier))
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
	_update_soldier_icons(camera)
	_update_tank_icons(camera)


## Legt Icons für neu eigenständige Soldaten an, entfernt die von
## eingegliederten oder gefallenen und setzt alle über ihren Soldaten.
func _update_soldier_icons(camera: Camera3D) -> void:
	var detached: Array[Soldier] = []
	for squad: Squad in _icons:
		if is_instance_valid(squad) and squad.is_player_controlled():
			detached.append_array(squad.detached_soldiers())
	for soldier: Variant in _soldier_icons.keys():
		if not is_instance_valid(soldier) or not detached.has(soldier):
			(_soldier_icons[soldier] as SoldierIcon).queue_free()
			_soldier_icons.erase(soldier)
	var added := false
	for soldier in detached:
		if not _soldier_icons.has(soldier):
			var created := SoldierIcon.new(soldier, _controller)
			add_child(created)  # zuletzt angelegt = oben, bekommt Klicks zuerst
			_soldier_icons[soldier] = created
			added = true
	if added:
		_refresh_highlights()
	for soldier: Soldier in _soldier_icons:
		var icon: SoldierIcon = _soldier_icons[soldier]
		var point := soldier.global_position + Vector3.UP * SOLDIER_ICON_HEIGHT
		if camera == null or camera.is_position_behind(point):
			icon.visible = false
			continue
		icon.visible = true
		icon.place_at(camera.unproject_position(point))


## Legt Icons für neue Panzer an (Panzer sind keine Trupps und stehen nicht
## im [SquadRegistry], sondern in der Gruppe [constant Tank.GROUP]), entfernt
## die von zerstörten und setzt alle über ihren Panzer.
func _update_tank_icons(camera: Camera3D) -> void:
	var tanks: Array[Tank] = []
	for node in get_tree().get_nodes_in_group(Tank.GROUP):
		var tank := node as Tank
		if tank and tank.is_alive():
			tanks.append(tank)
	for tank: Variant in _tank_icons.keys():
		if not is_instance_valid(tank) or not tanks.has(tank):
			(_tank_icons[tank] as TankIcon).queue_free()
			_tank_icons.erase(tank)
	for tank in tanks:
		var icon: TankIcon = _tank_icons.get(tank)
		if icon == null:
			icon = TankIcon.new(tank, not tank.is_player_controlled(), _controller)
			add_child(icon)
			_tank_icons[tank] = icon
		icon.set_selected(tank.is_player_controlled() and tank.is_selected())
		var point := tank.global_position + Vector3.UP * TANK_ICON_HEIGHT
		if camera == null or not tank.is_visible_in_tree() or camera.is_position_behind(point):
			icon.visible = false
			continue
		icon.visible = true
		icon.place_at(camera.unproject_position(point))


## Liefert das Icon über [param tank] oder [code]null[/code].
func get_tank_icon(tank: Tank) -> TankIcon:
	return _tank_icons.get(tank)


## Liefert den Weltpunkt für das Icon von [param squad] oder [code]null[/code],
## wenn kein Icon gezeigt werden soll (aufgerieben oder Feind unentdeckt).
func _anchor_of(squad: Squad) -> Variant:
	var members: Array[Soldier] = []
	var viewer := Faction.opponent_of(squad.get_faction())
	if _is_own_garrison(squad):
		return null  # eigene feste Besatzung: nicht steuerbar, kein Icon
	if squad.is_player_controlled():
		members = squad.attached_soldiers()  # eigenständige Soldaten zeigen ihren Ring
	else:
		var knowledge := VisionService.knowledge_of_faction(viewer)
		for soldier in squad.alive_soldiers():
			if VisionService.is_known_in(soldier, knowledge):
				members.append(soldier)
	if members.is_empty():
		return null
	var sum := Vector3.ZERO
	for soldier: Soldier in members:
		sum += soldier.global_position
	return sum / members.size() + Vector3.UP * ICON_HEIGHT


## Liefert [code]true[/code], wenn [param squad] eine feste Besatzung der
## Partei des Spielers ist (z. B. am eigenen Feldquartier). Sie ist nicht
## vom Spieler gesteuert, darf aber kein Feind-Icon bekommen.
static func _is_own_garrison(squad: Squad) -> bool:
	if not squad.is_garrison() or squad.is_player_controlled():
		return false
	var own := SquadRegistry.get_player_squads()
	return not own.is_empty() and own[0].get_faction() == squad.get_faction()
