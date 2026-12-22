class_name HouseMarkerLayer
extends Control
## Ebene im HUD mit einem [HouseMarker] für jedes Haus, in dem Soldaten
## eines eigenen Trupps stecken, sobald der Trupp verteilt ist: auf mehrere
## Häuser oder teils im Haus, teils draußen. Steckt der ganze Trupp in einem
## Haus, reicht das Trupp-Icon und es gibt kein Zeichen.
##
## Gezählt werden nur die Soldaten, die Truppbefehlen folgen; eigenständige
## Soldaten haben ihr eigenes [SoldierIcon]. Wird ein Soldat eingegliedert
## (Taste R, „Eingliedern“), zählt er ab dann hier mit.
##
## Die Zuordnung zu Häusern ([BuildingLocator]) wird nur alle
## [constant UPDATE_INTERVAL] Sekunden neu berechnet, die Lage auf dem
## Bildschirm jedes Bild. Mehrere Trupps im selben Haus stehen nebeneinander.

## Sekunden zwischen zwei Neuberechnungen der Häuser.
const UPDATE_INTERVAL: float = 0.25
## Höhe des Zeichens über den Mauern in Metern (über dem Dachfirst).
const MARKER_HEIGHT: float = 3.0
## Abstand zwischen Zeichen am selben Haus in Pixeln.
const SPACING: float = 3.0

## Spielersteuerung (Auswahl).
var _controller: PlayerController
## [Trupp, Haus] -> Zeichen.
var _markers: Dictionary = {}
## Sekunden seit der letzten Neuberechnung.
var _since_update: float = INF


## Erzeugt die Ebene für [param controller].
func _init(controller: PlayerController) -> void:
	_controller = controller
	name = "HouseMarkers"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## Abonniert die Auswahl für die Hervorhebung.
func _ready() -> void:
	_controller.selection_changed.connect(_refresh_highlights)


## Berechnet die Häuser in Abständen neu und setzt die Zeichen jedes Bild.
func _process(delta: float) -> void:
	_since_update += delta
	if _since_update >= UPDATE_INTERVAL:
		_since_update = 0.0
		update_markers()
	_place_markers(get_viewport().get_camera_3d())


## Liefert alle aktuellen Zeichen.
func get_markers() -> Array[HouseMarker]:
	var result: Array[HouseMarker] = []
	for marker: HouseMarker in _markers.values():
		result.append(marker)
	return result


## Legt Zeichen für verteilte Trupps an, aktualisiert ihre Soldaten und
## entfernt die, deren Haus leer ist oder deren Trupp nicht mehr verteilt ist.
func update_markers() -> void:
	var wanted: Dictionary = {}
	for squad in SquadRegistry.get_player_squads():
		if not is_instance_valid(squad):
			continue
		var members := squad.attached_soldiers()
		var groups := BuildingLocator.group_by_building(members)
		if not _is_spread(groups, members.size()):
			continue
		for building: Node3D in groups:
			var key := [squad, building]
			wanted[key] = true
			var marker: HouseMarker = _markers.get(key)
			if marker == null:
				marker = HouseMarker.new(squad, building, _controller)
				marker.visible = false
				add_child(marker)
				_markers[key] = marker
			marker.set_soldiers(groups[building], BuildingLocator.house_name(building))
	for key: Array in _markers.keys():
		if not wanted.has(key):
			(_markers[key] as HouseMarker).queue_free()
			_markers.erase(key)
	_refresh_highlights()


## Liefert [code]true[/code], wenn ein Trupp mit [param total] Soldaten und
## der Hausaufteilung [param groups] verteilt ist (mehrere Häuser oder teils
## draußen).
static func _is_spread(groups: Dictionary, total: int) -> bool:
	if groups.size() >= 2:
		return true
	if groups.size() == 1:
		return (groups.values()[0] as Array).size() < total
	return false


## Hebt die Zeichen hervor, deren Soldaten alle ausgewählt sind.
func _refresh_highlights() -> void:
	var selection := _controller.get_selection()
	for marker: HouseMarker in _markers.values():
		marker.set_selected(marker.covered_by(selection))


## Setzt jedes Zeichen über sein Haus; mehrere am selben Haus nebeneinander.
func _place_markers(camera: Camera3D) -> void:
	var by_building: Dictionary = {}
	for key: Array in _markers:
		var building: Node3D = key[1]
		var marker: HouseMarker = _markers[key]
		if not is_instance_valid(building) or camera == null:
			marker.visible = false
			continue
		if not by_building.has(building):
			by_building[building] = []
		(by_building[building] as Array).append(marker)
	for building: Node3D in by_building:
		var point := BuildingLocator.marker_point(building, MARKER_HEIGHT)
		var markers: Array = by_building[building]
		if camera.is_position_behind(point):
			for marker: HouseMarker in markers:
				marker.visible = false
			continue
		var center := camera.unproject_position(point)
		var step := HouseMarker.ICON_SIZE.x + SPACING
		for i in markers.size():
			var marker: HouseMarker = markers[i]
			marker.visible = true
			marker.place_at(center + Vector2((i - (markers.size() - 1) / 2.0) * step, 0.0))
