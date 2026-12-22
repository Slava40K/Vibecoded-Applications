class_name ReinforcementPanel
extends PanelContainer
## Verstärkungsmenü oben rechts: Nachschubpunkte, Zuwachs je Sekunde, Zahl
## der Trupps, ein Knopf je Trupptyp (Name, Mannstärke, Kosten), darunter
## die Panzer der eigenen Partei ([TankTypes]: Zahl und ein Knopf je Typ mit
## Kosten) und die angeforderten Einheiten mit ihrer Restzeit bis zum
## Eintreffen.
##
## Knöpfe, die gerade nicht gehen (zu wenig Punkte, Höchstzahl erreicht),
## sind gesperrt; der Tooltip sagt warum und beschreibt den Trupp.
##
## Entwurfsmuster: Ansicht im [b]Observer[/b]-Muster. Die Leiste hört auf den
## [ReinforcementManager] und meldet nur Wünsche ([method ReinforcementManager.request]).

## Breite der Leiste in Pixeln.
const WIDTH: float = 250.0
## Abstand zum Bildschirmrand in Pixeln.
const MARGIN: float = 12.0
## Schriftgröße der Knöpfe; bestimmt ihre Höhe.
const BUTTON_FONT_SIZE: int = 13
## So oft je Sekunde werden Texte und Sperren von selbst aufgefrischt.
const REFRESH_RATE_HZ: float = 10.0

## Das Verstärkungssystem.
var _manager: ReinforcementManager
## Partei des Spielers.
var _faction: Faction.Id
## Kopfzeile mit Punkten und Zuwachs.
var _points_label: Label
## Zeile mit der Zahl der Trupps.
var _count_label: Label
## Knöpfe je Trupp- und Panzertyp (Kennung -> Button).
var _buttons: Dictionary = {}
## Zeile mit der Zahl der Panzer (fehlt, wenn die Partei keine Panzer hat).
var _tank_count_label: Label = null
## Anzeige der Warteschlange.
var _queue_label: Label
## Sekunden bis zum nächsten Auffrischen von selbst.
var _refresh_left: float = 0.0
## Sperrgrund, für den der Tooltip eines Knopfes gebaut ist: Typ-ID -> Grund.
var _shown_reason: Dictionary = {}


## Erzeugt die Leiste für [param manager] und die Partei [param faction].
func _init(manager: ReinforcementManager, faction: Faction.Id) -> void:
	_manager = manager
	_faction = faction
	name = "ReinforcementPanel"
	mouse_filter = Control.MOUSE_FILTER_STOP


## Baut die Bedienelemente.
func _ready() -> void:
	# Rechts oben verankert und nach links wachsend. Die Lage über die
	# Offsets setzen, nicht über position: position zählt ab der linken
	# Bildkante und schob die Leiste ganz aus dem Bild.
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	custom_minimum_size.x = WIDTH
	offset_left = -WIDTH - MARGIN
	offset_right = -MARGIN
	offset_top = MARGIN
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 1)
	add_child(box)
	var title := Label.new()
	title.text = "Verstärkung anfordern"
	title.add_theme_font_size_override(&"font_size", 15)
	box.add_child(title)
	_points_label = Label.new()
	box.add_child(_points_label)
	_count_label = Label.new()
	_count_label.add_theme_font_size_override(&"font_size", 12)
	box.add_child(_count_label)
	var factory := FactionFactory.for_faction(_faction)
	for type in SquadTypes.all():
		_add_request_button(box, type.id,
				"%s  (%d)   %d" % [factory.squad_name_for(type.id), factory.loadout_for(type.id).size(), type.cost])
	_build_tank_section(box)
	_queue_label = Label.new()
	_queue_label.add_theme_font_size_override(&"font_size", 12)
	box.add_child(_queue_label)
	if is_instance_valid(_manager):
		_manager.points_changed.connect(_on_manager_changed.unbind(1))
		_manager.queue_changed.connect(_on_manager_changed)
	_refresh()


## Baut den Abschnitt "Panzer" in [param box]: Überschrift, Zahl der Panzer
## und ein Knopf je Panzertyp der eigenen Partei (Name und Kosten).
func _build_tank_section(box: VBoxContainer) -> void:
	var types := TankTypes.all_for(_faction)
	if types.is_empty():
		return
	box.add_child(HSeparator.new())
	_tank_count_label = Label.new()
	_tank_count_label.add_theme_font_size_override(&"font_size", 12)
	box.add_child(_tank_count_label)
	for type in types:
		_add_request_button(box, type.id, "%s   %d" % [type.short_name, type.cost])


## Legt in [param box] den Knopf mit der Aufschrift [param text] an, der
## [param type_id] anfordert. Flach gehalten ([constant BUTTON_FONT_SIZE]),
## damit das Menü auch mit Warteschlange über der Befehlsleiste endet.
func _add_request_button(box: VBoxContainer, type_id: StringName, text: String) -> void:
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.text = text
	button.add_theme_font_size_override(&"font_size", BUTTON_FONT_SIZE)
	button.pressed.connect(_on_request.bind(type_id))
	box.add_child(button)
	_buttons[type_id] = button


## Aktualisiert Texte und Sperren [constant REFRESH_RATE_HZ]-mal je Sekunde
## (Punkte ändern sich laufend, aber nicht in jedem Bild sichtbar). Änderungen
## am Punktestand und an der Warteschlange kommen zusätzlich sofort über die
## Signale des [ReinforcementManager].
func _process(delta: float) -> void:
	_refresh_left -= delta
	if _refresh_left <= 0.0:
		_refresh()


## Punktestand oder Warteschlange einer Partei haben sich geändert.
func _on_manager_changed(faction: Faction.Id) -> void:
	if faction == _faction:
		_refresh()


## Schreibt den aktuellen Stand in die Bedienelemente.
func _refresh() -> void:
	if not is_instance_valid(_manager):
		return
	_refresh_left = 1.0 / REFRESH_RATE_HZ
	_points_label.text = "%d Punkte   (+%.1f je s)" % [int(_manager.get_points(_faction)), _manager.get_income(_faction)]
	_count_label.text = "Trupps: %d / %d" % [_manager.squad_count(_faction), _manager.max_squads]
	if _tank_count_label:
		_tank_count_label.text = "Panzer: %d / %d" % [_manager.tank_count(_faction), _manager.max_tanks]
	for type_id: StringName in _buttons:
		var button: Button = _buttons[type_id]
		var reason := _manager.check_request(_faction, type_id)
		button.disabled = reason != ReinforcementManager.OK
		# Der Tooltip hängt nur vom Typ und vom Sperrgrund ab: neu bauen nur,
		# wenn sich der Sperrgrund ändert.
		if _shown_reason.get(type_id) != reason:
			_shown_reason[type_id] = reason
			button.tooltip_text = _tooltip(type_id, reason)
	var lines: PackedStringArray = []
	var factory := FactionFactory.for_faction(_faction)
	for entry in _manager.get_queue(_faction):
		lines.append("%s trifft in %d s ein" % [_queue_name(entry["type"], factory), ceili(entry["time_left"])])
	_queue_label.text = "\n".join(lines)
	_queue_label.visible = not lines.is_empty()


## Liefert den Namen eines angeforderten Trupps oder Panzers [param type]
## für die Warteschlange.
static func _queue_name(type: RefCounted, factory: FactionFactory) -> String:
	if type is TankType:
		return (type as TankType).short_name
	return factory.squad_name_for((type as SquadType).id)


## Liefert den Tooltip eines Knopfes: Beschreibung, Bewaffnung, ggf. Sperrgrund.
func _tooltip(type_id: StringName, reason: StringName) -> String:
	if TankTypes.has_type(type_id):
		return tank_tooltip(TankTypes.get_type(type_id), _manager.tank_delivery_time) + _reason_text(reason)
	var type := SquadTypes.get_type(type_id)
	var factory := FactionFactory.for_faction(_faction)
	var text := "%s – %d Punkte\n%s\nBewaffnung: %s\nHandgranaten: %d je Soldat" % [
		factory.squad_name_for(type_id), type.cost, type.description,
		weapons_summary(factory.loadout_for(type_id)), type.grenades_per_soldier]
	if type.smoke_per_soldier > 0:
		text += "\nRauchgranaten: %d je Soldat" % type.smoke_per_soldier
	return text + _reason_text(reason)


## Liefert den Sperrgrund [param reason] als Zusatz für den Tooltip (leer bei
## [constant ReinforcementManager.OK]).
static func _reason_text(reason: StringName) -> String:
	match reason:
		ReinforcementManager.NOT_ENOUGH_POINTS:
			return "\n\nZu wenig Punkte."
		ReinforcementManager.SQUAD_LIMIT:
			return "\n\nHöchstzahl der Trupps erreicht."
		ReinforcementManager.TANK_LIMIT:
			return "\n\nHöchstzahl der Panzer erreicht."
		ReinforcementManager.NO_SPAWN:
			return "\n\nKein Verstärkungspunkt auf der Karte."
	return ""


## Liefert den Tooltip eines Panzers: Name, Kosten, Rolle, Kanone,
## Reichweite, MGs, Panzerung und Lieferzeit [param delivery_time].
static func tank_tooltip(type: TankType, delivery_time: float) -> String:
	var spec := TankSpec.for_kind(type.kind)
	return "%s – %d Punkte\n%s\nKanone: %s, Reichweite %d m\nMGs: 2 × %s\nPanzerung Bug / Seite / Heck: %d / %d / %d mm\nTrifft nach %d s ein; steuern wie auf dem Übungsplatz (Rechtsklick fahren oder angreifen, H Feuer halten)" % [
		type.display_name, type.cost, type.description, spec.gun.display_name, int(TankGuns.RANGE),
		spec.coax_weapon.display_name,
		int(spec.armor(TankArmor.Facing.FRONT)), int(spec.armor(TankArmor.Facing.SIDE)), int(spec.armor(TankArmor.Facing.REAR)),
		int(delivery_time)]


## Liefert eine Zusammenfassung der Waffen einer Ausstattungsliste,
## z. B. "1 × MP 40, 9 × Karabiner 98k".
static func weapons_summary(loadout: Array) -> String:
	var counts: Dictionary = {}
	var order: Array[StringName] = []
	for entry: Array in loadout:
		var weapon_id: StringName = entry[1]
		if not counts.has(weapon_id):
			order.append(weapon_id)
		counts[weapon_id] = int(counts.get(weapon_id, 0)) + 1
	var parts: PackedStringArray = []
	for weapon_id in order:
		parts.append("%d × %s" % [counts[weapon_id], Weapons.get_weapon(weapon_id).display_name])
	return ", ".join(parts)


## Knopfdruck: Trupp anfordern.
func _on_request(type_id: StringName) -> void:
	_manager.request(_faction, type_id)
