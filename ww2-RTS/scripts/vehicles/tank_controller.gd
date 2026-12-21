class_name TankController
extends Node
## Spielersteuerung der Panzer: übersetzt Maus und Tastatur in Auswahl und Befehle.
##
## Entwurfsmuster: [b]Mediator[/b] wie der [PlayerController] der Trupps. Der
## Controller verbindet [TankSelection] (was ausgewählt ist), [TankPicker]
## (was unter dem Mauszeiger liegt), [ScreenRaycaster] (wo die Maus den Boden
## trifft), [CommandInvoker] (Ausführen der Befehle, Muster Command) und
## [OrderMarker] (Rückmeldung am Zielpunkt).
##
## Er arbeitet neben dem [PlayerController] und benutzt dieselben Gesten;
## sind Trupps und Panzer gleichzeitig ausgewählt, bekommen beide den Befehl.
##
## Steuerung:
##   Linksklick auf eigenen Panzer: auswählen (Shift: hinzufügen/entfernen)
##   Linke Maustaste ziehen: alle eigenen Panzer im Rahmen auswählen
##   Rechtsklick auf den Boden: dorthin fahren
##   Rechte Maustaste ziehen: Blickrichtung der Wanne am Ziel festlegen
##   Rechtsklick auf gegnerischen Panzer oder Trupp: angreifen (heranfahren,
##     bis die Kanone wirken kann, und dieses Ziel bevorzugen)
##   H: Feuer halten ein/aus
##
## Der Controller entsteht von selbst, sobald ein Panzer des Spielers in der
## Szene steht ([method ensure_for]); er kann auch fest in einer Szene liegen.

## Die Auswahl hat sich geändert (weitergereicht von [TankSelection]).
signal selection_changed

## Szenengruppe des Controllers (es gibt höchstens einen je Szene).
const GROUP: StringName = &"tank_controllers"
## Mindestlänge in Metern, ab der ein Rechtsziehen als Blickrichtung zählt.
const FACING_DRAG_MIN_M: float = 2.0

## Auswahl.
var _selection: TankSelection = TankSelection.new()
## Führt alle Befehle des Spielers an Panzer aus.
var _invoker: CommandInvoker = CommandInvoker.new()
## Gesten der linken (Klick oder Rahmen) und rechten Maustaste (Klick oder Blickrichtung).
var _left_gesture: DragGesture = DragGesture.new()
var _right_gesture: DragGesture = DragGesture.new()
## Bodenpunkt, an dem die rechte Maustaste gedrückt wurde.
var _right_start_world: Vector3
## Der Linksklick gehört einem wartenden Befehl der Befehlsleiste der Trupps.
var _left_is_order: bool = false
## Suche nach Panzern und Trupps unter dem Mauszeiger.
var _picker: TankPicker
## Strahltests auf den Boden.
var _raycaster: ScreenRaycaster
## Vorlage für Zielmarkierungen (Prototype).
var _marker_prototype: OrderMarker = OrderMarker.create_prototype()
## Steuerung der Trupps in derselben Szene, falls vorhanden.
var _player: PlayerController = null


## Liefert den Controller der Szene von [param tank] und legt ihn neben dem
## Panzer an, wenn es noch keinen gibt.
static func ensure_for(tank: Tank) -> TankController:
	if not is_instance_valid(tank) or not tank.is_inside_tree():
		return null
	var existing := tank.get_tree().get_first_node_in_group(GROUP) as TankController
	if existing:
		return existing
	var controller := TankController.new()
	controller.name = "TankController"
	tank.get_parent().add_child(controller)
	return controller


## Meldet den Controller in seiner Gruppe an.
func _enter_tree() -> void:
	add_to_group(GROUP)


## Erzeugt die viewport-abhängigen Dienste und reicht Auswahländerungen weiter.
func _ready() -> void:
	_picker = TankPicker.new(get_viewport())
	_raycaster = ScreenRaycaster.new(get_viewport())
	_selection.changed.connect(selection_changed.emit)


## Gibt den nie angezeigten Prototyp frei, wenn der Controller gelöscht wird.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_marker_prototype):
		_marker_prototype.free()


## Liefert die Auswahl.
func get_selection() -> TankSelection:
	return _selection


## Liefert den Befehlsausführer (z. B. für ein Befehlsprotokoll).
func get_invoker() -> CommandInvoker:
	return _invoker


# ================================================================ Befehle

## Die ausgewählten Panzer fahren nach [param target]. Ohne [param facing]
## zeigt die Wanne am Ziel in Fahrtrichtung.
func request_move(target: Vector3, facing: Vector3 = Vector3.ZERO) -> void:
	if _selection.is_empty():
		return
	var receiver := _selection.as_order_receiver()
	var direction := Vector3(facing.x, 0.0, facing.z)
	if direction.length_squared() < 0.001:
		direction = target - receiver.get_center()
		direction.y = 0.0
	if direction.length_squared() < 0.001:
		direction = receiver.get_default_facing()
	direction = direction.normalized()
	_invoker.execute(MoveCommand.new(target, direction, false, false), receiver)
	if not _squads_are_selected():  # sonst zeigt die Steuerung der Trupps die Markierung
		_marker_prototype.spawn_copy(_marker_parent(), target, direction)


## Die ausgewählten Panzer greifen den Trupp [param target] an.
func request_attack_squad(target: Squad) -> void:
	if target and not _selection.is_empty():
		_invoker.execute(AttackCommand.new(target), _selection.as_order_receiver())


## Die ausgewählten Panzer greifen den Panzer [param target] an.
func request_attack_tank(target: Tank) -> void:
	if target and not _selection.is_empty():
		_invoker.execute(AttackTankCommand.new(target), _selection.as_order_receiver())


## "Halt" für die ausgewählten Panzer.
func request_stop() -> void:
	if not _selection.is_empty():
		_invoker.execute(StopCommand.new(), _selection.as_order_receiver())


## Schaltet "Feuer halten" für die Auswahl um: Halten alle schon das Feuer,
## wird es freigegeben, sonst gehalten.
func request_toggle_hold_fire() -> void:
	if _selection.is_empty():
		return
	var receiver := _selection.as_order_receiver()
	_invoker.execute(FireModeCommand.new(not receiver.is_holding_fire()), receiver)


# ================================================================ Eingabe

## Verteilt Eingaben an die zuständigen Behandler.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		match button.button_index:
			MOUSE_BUTTON_LEFT:
				_on_left_button(button)
			MOUSE_BUTTON_RIGHT:
				_on_right_button(button)
	elif event.is_action_pressed(&"hold_fire"):
		request_toggle_hold_fire()


## Linke Taste: Klick wählt einen Panzer, Ziehen wählt per Rahmen. Wartet bei
## den Trupps ein Befehl aus der Befehlsleiste, gehört der Klick ihm.
func _on_left_button(event: InputEventMouseButton) -> void:
	if event.pressed:
		if not event.ctrl_pressed:  # Strg + Klick gehört dem Testwerkzeug
			_left_gesture.begin(event.position)
			_left_is_order = _squad_order_is_pending()
		return
	if not _left_gesture.end() or _left_is_order:
		return
	if _left_gesture.is_drag(event.position):
		_select_in_rect(_left_gesture.rect_to(event.position), event.shift_pressed)
	else:
		_select_at(event.position, event.shift_pressed)


## Wählt den eigenen Panzer unter [param screen_pos]; [param additive] =
## umschalten statt ersetzen. Ein Klick ins Leere hebt die Auswahl auf.
func _select_at(screen_pos: Vector2, additive: bool) -> void:
	var tank := _picker.player_tank_at(screen_pos)
	if tank == null:
		if not additive:
			_selection.clear()
	elif additive:
		_selection.toggle(tank)
	else:
		_selection.select_only(tank)


## Wählt die eigenen Panzer im Rahmen [param rect]; [param additive] = zur
## Auswahl hinzufügen.
func _select_in_rect(rect: Rect2, additive: bool) -> void:
	var tanks: Array[Tank] = _selection.get_tanks() if additive else ([] as Array[Tank])
	for tank in _picker.player_tanks_in_rect(rect):
		if not tanks.has(tank):
			tanks.append(tank)
	_selection.set_tanks(tanks)


## Rechte Taste: Drücken merkt den Zielpunkt, Loslassen erteilt den Befehl:
## auf einen Gegner geklickt = angreifen, sonst fahren (Ziehen = Blickrichtung).
func _on_right_button(event: InputEventMouseButton) -> void:
	if event.pressed:
		_right_gesture.cancel()
		if _squad_order_is_pending():
			return  # der Rechtsklick bricht den wartenden Befehl der Trupps ab
		var hit := _raycaster.cast(event.position, PhysicsLayers.GROUND_PICK)
		if hit.is_hit:
			_right_start_world = hit.position
			_right_gesture.begin(event.position)
		return
	if not _right_gesture.end() or _selection.is_empty():
		return
	if not _right_gesture.is_drag(event.position):
		var faction := _selection.get_tanks()[0].get_faction()
		var enemy_tank := _picker.enemy_tank_at(event.position, faction)
		if enemy_tank:
			request_attack_tank(enemy_tank)
			return
		var enemy_squad := _picker.enemy_squad_at(event.position, faction)
		if enemy_squad:
			request_attack_squad(enemy_squad)
			return
	request_move(_right_start_world, _facing_from_drag(event.position))


## Liefert die Blickrichtung aus dem Rechtsziehen bis [param screen_pos] oder
## [constant Vector3.ZERO], wenn nicht weit genug gezogen wurde.
func _facing_from_drag(screen_pos: Vector2) -> Vector3:
	var hit := _raycaster.cast(screen_pos, PhysicsLayers.GROUND_PICK)
	if not hit.is_hit:
		return Vector3.ZERO
	var drag := hit.position - _right_start_world
	drag.y = 0.0
	return drag.normalized() if drag.length() >= FACING_DRAG_MIN_M else Vector3.ZERO


# ================================================================ Zusammenspiel mit den Trupps

## Liefert die Steuerung der Trupps in derselben Szene oder [code]null[/code].
func _player_controller() -> PlayerController:
	if not is_instance_valid(_player):
		_player = null
		for node in get_tree().root.find_children("*", "PlayerController", true, false):
			_player = node as PlayerController
			break
	return _player


## Liefert [code]true[/code], wenn bei den Trupps ein Befehl aus der
## Befehlsleiste auf seinen Zielklick wartet.
func _squad_order_is_pending() -> bool:
	var player := _player_controller()
	return player != null and player.get_pending_order() != &""


## Liefert [code]true[/code], wenn auch Trupps oder Soldaten ausgewählt sind.
func _squads_are_selected() -> bool:
	var player := _player_controller()
	return player != null and not player.get_selection().is_empty()


## Liefert den Knoten, unter dem Zielmarkierungen entstehen.
func _marker_parent() -> Node:
	var scene := get_tree().current_scene
	return scene if scene else get_parent()
