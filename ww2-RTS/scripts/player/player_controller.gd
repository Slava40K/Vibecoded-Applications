class_name PlayerController
extends Node
## Spielersteuerung: übersetzt Maus und Tastatur in Auswahl und Befehle.
##
## Entwurfsmuster: [b]Mediator[/b]. Der Controller verbindet Bausteine, die
## sich gegenseitig nicht kennen:
## - [SelectionModel]: welche Trupps und Einzelsoldaten ausgewählt sind
## - [UnitPicker]: welche Trupps oder Soldaten unter dem Mauszeiger liegen
## - [ScreenRaycaster]: wo die Maus den Boden trifft
## - [SelectionBox]: Anzeige des Auswahlrahmens
## - [CommandInvoker]: Ausführen von [UnitCommand]-Objekten (Muster Command)
## - [OrderMarker]: Rückmeldung am Zielpunkt (Muster Prototype)
## - Ansichten im HUD: [CommandBar] (Befehlsleiste) und [SquadIconLayer]
##   (Trupp-Icons); sie melden Wünsche über die öffentlichen request_*-Methoden.
##
## Steuerung:
##   Linksklick auf Soldat: dessen Trupp wählen (Shift: hinzufügen/entfernen);
##     ein eigenständiger Soldat wird dabei einzeln gewählt
##   Doppelklick oder Alt + Klick auf Soldat: nur diesen Soldaten wählen
##     (Shift: dazu/weg). Ein einzeln befehligter Soldat wird eigenständig:
##     Truppbefehle lassen ihn aus, bis er wieder eingegliedert wird (R oder
##     Befehlsleiste). Mehrere Einzelne behalten beim Bewegen ihre Aufstellung.
##   Linke Maustaste ziehen: Auswahlrahmen
##   Rechtsklick: hingehen, Deckung in der Nähe wird automatisch besetzt
##   Doppel-Rechtsklick: hinrennen
##   Rechte Maustaste ziehen: Blickrichtung festlegen
##   Alt + Rechtsklick: ohne Deckungssuche, nur Formation
##   Strg + Rechtsklick: auf der Stelle zum Punkt ausrichten (auch Taste T)
##   G, dann Linksklick: Handgranate auf den Punkt werfen
##   F, dann Linksklick: Rauchgranate auf den Punkt werfen (Sanitätstrupp)
##   Rechtsklick auf Gegner: Feuer auf diesen Trupp konzentrieren
##   Rechtsklick auf feindlichen Panzer: Panzerabwehrschützen bekämpfen ihn
##   H: Feuer halten ein/aus      Esc: Befehl aus der Leiste abbrechen
##   R: ausgewählte eigenständige Soldaten wieder eingliedern
##   V / C / X: stehen / hocken / liegen     1-4: Trupp wählen
## Befehle aus der Befehlsleiste, die ein Ziel brauchen (Bewegen, Rennen,
## Angreifen, Ausrichten, Hand- und Rauchgranate), warten auf den nächsten Linksklick in die Welt.

## Die Auswahl hat sich geändert (weitergereicht von [SelectionModel]).
signal selection_changed
## Ein Befehl aus der Befehlsleiste wartet auf ein Ziel ([code]&""[/code] = keiner).
signal pending_order_changed(kind: StringName)

## Mindestlänge in Metern, ab der ein Rechtsziehen als Blickrichtung zählt.
const FACING_DRAG_MIN_M: float = 2.0
## Befehle, die auf einen Zielklick warten können.
const PENDING_ORDERS: Array[StringName] = [&"move", &"run", &"attack", &"face", &"grenade", &"smoke"]

## Pfad zum Auswahlrahmen im HUD.
@export var selection_box_path: NodePath = ^"../HUD/SelectionBox"

## Auswahlrahmen (Ansicht).
@onready var _selection_box: SelectionBox = get_node(selection_box_path)

## Auswahl. Wird schon bei der Erzeugung angelegt, damit Ansichten, die vor
## diesem Knoten bereit sind (z. B. die Trupp-Leiste), sich verbinden können.
var _selection: SelectionModel = SelectionModel.new()
## Führt alle Befehle des Spielers aus.
var _invoker: CommandInvoker = CommandInvoker.new()
## Geste der linken Maustaste (Klick oder Rahmen).
var _left_gesture: DragGesture = DragGesture.new()
## Geste der rechten Maustaste (Klick oder Blickrichtung).
var _right_gesture: DragGesture = DragGesture.new()
## Bodenpunkt, an dem die rechte Maustaste gedrückt wurde.
var _right_start_world: Vector3
## Suche nach Trupps und Soldaten unter dem Mauszeiger.
var _picker: UnitPicker
## Suche nach feindlichen Panzern unter dem Mauszeiger.
var _tank_picker: TankPicker
## Strahltests auf den Boden.
var _raycaster: ScreenRaycaster
## Vorlage für Zielmarkierungen (Prototype). Lebt so lange wie der
## Controller und wird erst beim Löschen freigegeben (nicht beim
## Verlassen des Baums, damit Umhängen möglich bleibt).
var _marker_prototype: OrderMarker = OrderMarker.create_prototype()
## Letzter Bewegungsbefehl (für Doppel-Rechtsklick = Rennen zum selben Ziel).
var _last_move: MoveCommand = null
## War das letzte Drücken der linken bzw. rechten Taste ein Doppelklick?
var _left_double: bool = false
var _right_double: bool = false
## Befehl aus der Befehlsleiste, der auf ein Ziel wartet ([code]&""[/code] = keiner).
var _pending_order: StringName = &""
## Tastenaktion -> Haltungsbefehl. Befehle sind zustandslos und werden wiederverwendet.
var _stance_commands: Dictionary = {
	"stance_stand": StanceCommand.new(Stance.Id.STAND),
	"stance_crouch": StanceCommand.new(Stance.Id.CROUCH),
	"stance_prone": StanceCommand.new(Stance.Id.PRONE),
}


## Erzeugt die viewport-abhängigen Dienste, reicht Auswahländerungen weiter
## und legt die Ansichten im HUD an.
func _ready() -> void:
	_picker = UnitPicker.new(get_viewport())
	_tank_picker = TankPicker.new(get_viewport())
	_raycaster = ScreenRaycaster.new(get_viewport())
	_selection.changed.connect(selection_changed.emit)
	_install_views.call_deferred()


## Legt Trupp-Icons und Befehlsleiste im HUD an (Ebene des Auswahlrahmens).
func _install_views() -> void:
	var hud := _selection_box.get_parent()
	var icons := SquadIconLayer.new(self)
	hud.add_child(icons)
	hud.move_child(icons, 0)  # unter allen anderen Bedienelementen
	var houses := HouseMarkerLayer.new(self)
	hud.add_child(houses)
	hud.move_child(houses, 1)  # über den Trupp-Icons (klickbar), unter den Bedienelementen
	var wounded := WoundedMarkerLayer.new()
	hud.add_child(wounded)
	hud.move_child(wounded, 0)  # unter den Trupp-Icons, damit sie lesbar bleiben
	hud.add_child(CommandBar.new(self))


## Gibt den nie angezeigten Prototyp frei, wenn der Controller gelöscht wird.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_marker_prototype):
		_marker_prototype.free()


## Liefert die Auswahl (für Ansichten wie die Trupp-Leiste).
func get_selection() -> SelectionModel:
	return _selection


## Liefert den Befehlsausführer (z. B. für ein Befehlsprotokoll).
func get_invoker() -> CommandInvoker:
	return _invoker


# ================================================================ Wünsche der Ansichten

## Haltung für die Auswahl ([constant Stance.AUTOMATIC] = automatisch).
func request_stance(stance: int) -> void:
	_issue(StanceCommand.new(stance))


## "Feuer halten" für die Auswahl umschalten.
func request_toggle_hold_fire() -> void:
	_toggle_hold_fire()


## Eigenständige Soldaten der Auswahl wieder in ihren Trupp eingliedern.
func request_rejoin() -> void:
	_issue(RejoinCommand.new())


## Pionierarbeit für die Auswahl ([constant Squad.TASK_BUILD],
## [constant Squad.TASK_DIG] oder [constant Squad.TASK_CLEAR]); nur Pioniertrupps reagieren.
func request_engineering(task: StringName) -> void:
	_issue(EngineeringCommand.new(task))


## "Halt" für die Auswahl.
func request_stop() -> void:
	_issue(StopCommand.new())


## Feuer der Auswahl auf [param target] konzentrieren (z. B. Rechtsklick auf ein Icon).
func request_attack(target: Squad) -> void:
	if target and not _selection.is_empty():
		_issue(AttackCommand.new(target))


## Wartet mit dem Befehl [param kind] (move, run, attack, face, grenade, smoke) auf den nächsten
## Linksklick in die Welt. Erneutes Anfordern desselben Befehls bricht ab.
func request_pending_order(kind: StringName) -> void:
	if not PENDING_ORDERS.has(kind) or kind == _pending_order:
		cancel_pending_order()
		return
	_pending_order = kind
	pending_order_changed.emit(kind)


## Bricht einen wartenden Befehl aus der Befehlsleiste ab.
func cancel_pending_order() -> void:
	if _pending_order == &"":
		return
	_pending_order = &""
	pending_order_changed.emit(_pending_order)


## Liefert den wartenden Befehl ([code]&""[/code] = keiner).
func get_pending_order() -> StringName:
	return _pending_order


# ================================================================ Eingabe

## Verteilt Eingaben an die zuständigen Behandler.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		_on_mouse_button(event as InputEventMouseButton)
	elif event is InputEventMouseMotion:
		_on_mouse_motion(event as InputEventMouseMotion)
	else:
		_on_action(event)


## Behandelt Drücken und Loslassen der Maustasten.
func _on_mouse_button(event: InputEventMouseButton) -> void:
	match event.button_index:
		MOUSE_BUTTON_LEFT:
			_on_left_button(event)
		MOUSE_BUTTON_RIGHT:
			_on_right_button(event)


## Zeigt beim Ziehen mit der linken Taste den Auswahlrahmen.
func _on_mouse_motion(event: InputEventMouseMotion) -> void:
	if _left_gesture.is_active() and _left_gesture.is_drag(event.position):
		_selection_box.show_box(_left_gesture.rect_to(event.position))


## Behandelt Tastenaktionen (Abbrechen, Haltung, Feuermodus, Truppauswahl).
func _on_action(event: InputEvent) -> void:
	if event.is_action_pressed("cancel_order"):
		cancel_pending_order()
		return
	if event.is_action_pressed("hold_fire"):
		_toggle_hold_fire()
		return
	if event.is_action_pressed("rejoin_squad"):
		request_rejoin()
		return
	if event.is_action_pressed("face_order"):
		request_pending_order(&"face")
		return
	if event.is_action_pressed("grenade_order"):
		request_pending_order(&"grenade")
		return
	if event.is_action_pressed("smoke_order"):
		request_pending_order(&"smoke")
		return
	if event.is_action_pressed("build_fortification"):
		request_engineering(Squad.TASK_BUILD)
		return
	if event.is_action_pressed("dig_trench"):
		request_engineering(Squad.TASK_DIG)
		return
	if event.is_action_pressed("clear_obstacles"):
		request_engineering(Squad.TASK_CLEAR)
		return
	for action: String in _stance_commands:
		if event.is_action_pressed(action):
			_issue(_stance_commands[action])
			return
	for i in InputSetup.SQUAD_HOTKEY_COUNT:
		if event.is_action_pressed(InputSetup.squad_hotkey_action(i)):
			_select_by_hotkey(i)
			return


# ================================================================ Auswahl

## Linke Taste: Klick wählt einen Trupp, Doppelklick oder Alt + Klick einen
## einzelnen Soldaten, Ziehen wählt per Rahmen. Wartet ein Befehl aus der
## Befehlsleiste, ist der Klick dessen Ziel.
func _on_left_button(event: InputEventMouseButton) -> void:
	if event.pressed:
		if not event.ctrl_pressed:  # Strg + Klick gehört dem Testwerkzeug
			_left_gesture.begin(event.position)
			_left_double = event.double_click
		return
	if not _left_gesture.end():
		return
	_selection_box.hide_box()
	if _left_gesture.is_drag(event.position):
		_select_in_rect(_left_gesture.rect_to(event.position), event.shift_pressed)
	elif _pending_order != &"":
		_execute_pending_order(event.position)
	elif _left_double or event.alt_pressed:
		_select_soldier_at(event.position, event.shift_pressed)
	else:
		_select_at(event.position, event.shift_pressed)


## Wählt den Trupp unter [param screen_pos]; [param additive] = umschalten statt
## ersetzen. Ein eigenständiger Soldat unter dem Mauszeiger wird einzeln gewählt.
func _select_at(screen_pos: Vector2, additive: bool) -> void:
	var soldier := _picker.soldier_at(screen_pos)
	if soldier and soldier.is_detached():
		_select_soldier_at(screen_pos, additive)
		return
	var squad := _picker.squad_at(screen_pos)
	if squad == null:
		if not additive:
			_selection.clear()
	elif additive:
		_selection.toggle(squad)
	else:
		_selection.select_only(squad)


## Wählt den einzelnen Soldaten unter [param screen_pos]; [param additive] = umschalten.
func _select_soldier_at(screen_pos: Vector2, additive: bool) -> void:
	var soldier := _picker.soldier_at(screen_pos)
	if soldier == null:
		return
	if additive:
		_selection.toggle_soldier(soldier)
	else:
		_selection.select_soldier_only(soldier)


## Wählt genau die Soldaten im Rahmen [param rect]: Liegen alle nicht
## eigenständigen Soldaten eines Trupps darin, wird der Trupp gewählt, sonst
## werden die Soldaten im Rahmen einzeln gewählt; eigenständige Soldaten im
## Rahmen immer einzeln. [param additive] = zur Auswahl hinzufügen.
func _select_in_rect(rect: Rect2, additive: bool) -> void:
	var squads: Array[Squad] = []
	var soldiers: Array[Soldier] = []
	if additive:
		squads = _selection.get_squads()
		soldiers = _selection.get_soldiers()
	for squad in SquadRegistry.get_player_squads():
		var attached := squad.attached_soldiers()
		var inside := _picker.soldiers_in_rect(attached, rect)
		if not attached.is_empty() and inside.size() == attached.size():
			if not squads.has(squad):
				squads.append(squad)
		else:
			_append_missing(soldiers, inside)
		_append_missing(soldiers, _picker.soldiers_in_rect(squad.detached_soldiers(), rect))
	_selection.set_selection(squads, soldiers)


## Hängt die Soldaten aus [param extra] an [param list] an, die dort fehlen.
func _append_missing(list: Array[Soldier], extra: Array[Soldier]) -> void:
	for soldier in extra:
		if not list.has(soldier):
			list.append(soldier)


## Wählt den [param index]-ten Spieler-Trupp (Schnelltasten 1 bis 4).
func _select_by_hotkey(index: int) -> void:
	var squads := SquadRegistry.get_player_squads()
	if index < squads.size():
		_selection.select_only(squads[index])


# ================================================================ Befehle

## Rechte Taste: Drücken merkt den Zielpunkt, Loslassen erteilt den Befehl:
## auf einen Gegner geklickt = Feuer konzentrieren, sonst Bewegen; der zweite
## Klick eines Doppelklicks macht aus dem letzten Marsch ein Rennen.
## Mit Strg wird nur ausgerichtet ([FaceCommand]), nicht gegangen.
## Wartet ein Befehl aus der Befehlsleiste, bricht der Rechtsklick ihn ab.
func _on_right_button(event: InputEventMouseButton) -> void:
	if event.pressed:
		if _pending_order != &"":
			cancel_pending_order()
			_right_gesture.cancel()
			return
		var hit := _raycaster.cast(event.position, PhysicsLayers.GROUND_PICK)
		if hit.is_hit:
			_right_start_world = hit.position
			_right_gesture.begin(event.position)
			_right_double = event.double_click
		else:
			_right_gesture.cancel()
		return
	if not _right_gesture.end() or _selection.is_empty():
		return
	if event.ctrl_pressed:
		# Strg + Rechtsklick: nur ausrichten, nicht gehen.
		_issue(FaceCommand.new(_right_start_world))
		return
	if not _right_gesture.is_drag(event.position):
		var enemy_tank := _enemy_tank_at(event.position)
		if enemy_tank:
			_issue(AttackTankCommand.new(enemy_tank))
			return
		var enemy := _picker.enemy_squad_at(event.position)
		if enemy:
			_issue(AttackCommand.new(enemy))
			return
		if _right_double and _last_move and not _last_move.run:
			# Doppelklick: dasselbe Ziel, jetzt rennend (ohne zweite Markierung).
			_issue(MoveCommand.new(_last_move.target, _last_move.facing, _last_move.use_cover, true))
			_last_move = null
			return
	_issue_move(MoveCommand.new(_right_start_world, _facing_from_drag(event.position), not event.alt_pressed))


## Führt den wartenden Befehl aus der Befehlsleiste mit dem Ziel unter
## [param screen_pos] aus. Ohne gültiges Ziel bleibt der Befehl wartend.
func _execute_pending_order(screen_pos: Vector2) -> void:
	if _selection.is_empty():
		cancel_pending_order()
		return
	if _pending_order == &"attack":
		var enemy_tank := _enemy_tank_at(screen_pos)
		var enemy := _picker.enemy_squad_at(screen_pos) if enemy_tank == null else null
		if enemy_tank:
			_issue(AttackTankCommand.new(enemy_tank))
		elif enemy:
			_issue(AttackCommand.new(enemy))
		else:
			return
	else:
		var hit := _raycaster.cast(screen_pos, PhysicsLayers.GROUND_PICK)
		if not hit.is_hit:
			return
		match _pending_order:
			&"face":
				_issue(FaceCommand.new(hit.position))
			&"grenade":
				_issue(GrenadeCommand.new(hit.position))
			&"smoke":
				_issue(SmokeGrenadeCommand.new(hit.position))
			_:
				_issue_move(MoveCommand.new(hit.position, Vector3.ZERO, true, _pending_order == &"run"))
	cancel_pending_order()


## Liefert den feindlichen Panzer (aus Sicht der Auswahl) unter
## [param screen_pos] oder [code]null[/code].
func _enemy_tank_at(screen_pos: Vector2) -> Tank:
	return _tank_picker.enemy_tank_at(screen_pos, _selection.as_order_receiver().get_faction())


## Führt den Bewegungsbefehl [param command] aus, merkt ihn für einen
## Doppelklick und zeigt die Zielmarkierung.
func _issue_move(command: MoveCommand) -> void:
	_issue(command)
	_last_move = command
	var shown_facing := command.facing if command.facing != Vector3.ZERO else _selection.as_order_receiver().get_default_facing()
	_marker_prototype.spawn_copy(get_tree().current_scene, command.target, shown_facing)


## Liefert die Blickrichtung aus dem Rechtsziehen bis [param screen_pos] oder
## [constant Vector3.ZERO], wenn nicht weit genug gezogen wurde.
func _facing_from_drag(screen_pos: Vector2) -> Vector3:
	var hit := _raycaster.cast(screen_pos, PhysicsLayers.GROUND_PICK)
	if not hit.is_hit:
		return Vector3.ZERO
	var drag := hit.position - _right_start_world
	drag.y = 0.0
	return drag.normalized() if drag.length() >= FACING_DRAG_MIN_M else Vector3.ZERO


## Schaltet "Feuer halten" für die Auswahl um. Haben alle Ausgewählten
## schon Feuer halten, wird das Feuer freigegeben, sonst gehalten.
func _toggle_hold_fire() -> void:
	if _selection.is_empty():
		return
	_issue(FireModeCommand.new(not _selection.as_order_receiver().is_holding_fire()))


## Führt [param command] für die ganze Auswahl aus. Eigenständige Soldaten,
## deren Trupp mit ausgewählt ist, werden vorher wieder eingegliedert und
## bekommen den Befehl mit dem Trupp.
func _issue(command: UnitCommand) -> void:
	_selection.rejoin_members_of_selected_squads()
	_invoker.execute(command, _selection.as_order_receiver())
