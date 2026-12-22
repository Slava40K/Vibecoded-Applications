class_name TankIcon
extends Control
## Icon über einem Panzer auf der Karte: eigener Panzer als Rechteck, Feind als
## Raute, jeweils mit dem Zeichen seines Panzertyps (Kettenoval der
## Panzertruppe), im selben Stil wie das [SquadIcon] der Trupps.
##
## Eigene Panzer sind immer blass blau, feindliche blass rot
## ([method SquadIcon.side_color]); ein ausgewählter eigener Panzer bekommt
## eine weiße Umrandung. Ein Linksklick auf ein eigenes Icon wählt den Panzer
## (Shift: dazu/weg), ein Rechtsklick auf ein Feind-Icon lässt die
## ausgewählten Panzer ihn angreifen. Alles andere geht an die Karte weiter.
##
## Grafik je Panzertyp (Sache von "Graphics-Modelling", erzeugt von
## tools/icon_gen/make_icons.py): res://assets/ui/icons/tank_<typ>_friendly.png
## bzw. _hostile.png ([constant TEXTURE_PATTERN]); fehlt sie, gilt das
## allgemeine Panzerzeichen, sonst wird die Form mit dem Kettenoval gezeichnet.

## Grafik je Panzertyp: Platzhalter sind Typkennung und "friendly"/"hostile".
const TEXTURE_PATTERN: String = "res://assets/ui/icons/tank_%s_%s.png"
## Allgemeines Panzerzeichen für eigene Panzer.
const TEXTURE_FRIENDLY: String = "res://assets/ui/icons/tank_friendly.png"
## Allgemeines Panzerzeichen für feindliche Panzer.
const TEXTURE_HOSTILE: String = "res://assets/ui/icons/tank_hostile.png"

## Dargestellter Panzer.
var _tank: Tank
## Steuerung der Trupps (ein Klick ohne Shift hebt deren Auswahl auf) oder [code]null[/code].
var _player: PlayerController
## Feindlicher Panzer (Raute) statt eigener (Rechteck)?
var _hostile: bool
## Gerade hervorgehoben (eigener Panzer ausgewählt)?
var _selected: bool = false
## Optionale Grafik oder [code]null[/code].
var _texture: Texture2D


## Erzeugt das Icon für [param tank]; [param hostile] = feindlicher Panzer,
## [param player] = Steuerung der Trupps.
func _init(tank: Tank, hostile: bool, player: PlayerController = null) -> void:
	_tank = tank
	_player = player
	_hostile = hostile
	custom_minimum_size = SquadIcon.ICON_SIZE
	size = SquadIcon.ICON_SIZE
	mouse_filter = Control.MOUSE_FILTER_PASS
	var blueprint := tank.get_blueprint() if is_instance_valid(tank) else null
	tooltip_text = blueprint.display_name if blueprint else "Panzer"
	_texture = texture_for(blueprint.id if blueprint else &"", hostile)


## Liefert die Grafik für den Panzertyp [param type_id] (eigen oder feindlich)
## oder [code]null[/code], wenn es keine gibt.
static func texture_for(type_id: StringName, hostile: bool) -> Texture2D:
	var side := "hostile" if hostile else "friendly"
	for path: String in [TEXTURE_PATTERN % [type_id, side], TEXTURE_HOSTILE if hostile else TEXTURE_FRIENDLY]:
		if ResourceLoader.exists(path):
			return load(path)
	return null


## Liefert den dargestellten Panzer.
func get_tank() -> Tank:
	return _tank


## Liefert [code]true[/code] für die Raute eines feindlichen Panzers.
func is_hostile() -> bool:
	return _hostile


## Liefert [code]true[/code], wenn das Icon gerade hervorgehoben ist.
func is_highlighted() -> bool:
	return _selected


## Liefert die Breite der weißen Umrandung (0 = nicht ausgewählt).
func get_outline_width() -> float:
	return SquadIcon.OUTLINE_FULL if _selected else 0.0


## Setzt die Hervorhebung und zeichnet neu, wenn sie sich ändert.
func set_selected(value: bool) -> void:
	if value != _selected:
		_selected = value
		queue_redraw()


## Setzt die Mitte des Icons auf den Bildschirmpunkt [param screen_pos].
func place_at(screen_pos: Vector2) -> void:
	position = (screen_pos - size / 2.0).round()


## Zeichnet Grafik oder Form (Rechteck bzw. Raute mit Kettenoval).
func _draw() -> void:
	var color := SquadIcon.side_color(_hostile)
	var rect := Rect2(Vector2.ZERO, size)
	SquadIcon.draw_selection_outline(self, rect, get_outline_width())
	if _texture:
		draw_texture_rect(_texture, rect, false, color)
		return
	var width := 1.5
	var inner := rect.grow(-3.0)
	var outline: PackedVector2Array
	if _hostile:
		var c := inner.get_center()
		var half := inner.size / 2.0
		outline = [c + Vector2(0, -half.y), c + Vector2(half.x, 0), c + Vector2(0, half.y), c + Vector2(-half.x, 0)]
	else:
		outline = [inner.position, Vector2(inner.end.x, inner.position.y), inner.end, Vector2(inner.position.x, inner.end.y)]
	draw_colored_polygon(outline, Color(color, color.a * 0.25))
	outline.append(outline[0])
	draw_polyline(outline, color, width, true)
	# Kettenoval der Panzertruppe.
	var oval := inner.grow_individual(-inner.size.x * 0.22, -inner.size.y * 0.3, -inner.size.x * 0.22, -inner.size.y * 0.3)
	var radius := oval.size.y / 2.0
	var track := PackedVector2Array()
	for i in 13:
		var a := PI / 2.0 + PI * i / 12.0
		track.append(Vector2(oval.position.x + radius, oval.get_center().y) + Vector2(cos(a), -sin(a)) * radius)
	for i in 13:
		var a := -PI / 2.0 + PI * i / 12.0
		track.append(Vector2(oval.end.x - radius, oval.get_center().y) + Vector2(cos(a), -sin(a)) * radius)
	track.append(track[0])
	draw_polyline(track, color, width, true)


## Klicks: eigenen Panzer wählen, feindlichen von den ausgewählten Panzern
## angreifen lassen. Nicht behandelte Klicks gehen an die Karte weiter.
func _gui_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button == null or not button.pressed or not is_instance_valid(_tank) or not _tank.is_alive():
		return
	var controller := get_tree().get_first_node_in_group(TankController.GROUP) as TankController
	if controller == null:
		return
	if not _hostile and button.button_index == MOUSE_BUTTON_LEFT:
		if button.shift_pressed:
			controller.get_selection().toggle(_tank)
		else:
			controller.get_selection().select_only(_tank)
			if is_instance_valid(_player):
				_player.get_selection().clear()  # wie ein Klick auf den Panzer selbst
		accept_event()
	elif _hostile and button.button_index == MOUSE_BUTTON_RIGHT and not controller.get_selection().is_empty():
		controller.request_attack_tank(_tank)
		accept_event()
