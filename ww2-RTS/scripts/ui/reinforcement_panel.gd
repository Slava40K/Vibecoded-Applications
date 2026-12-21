class_name ReinforcementPanel
extends PanelContainer
## Verstärkungsmenü oben rechts: Nachschubpunkte, Zuwachs je Sekunde, Zahl
## der Trupps, ein Knopf je Trupptyp (Name, Mannstärke, Kosten) und die
## angeforderten Trupps mit ihrer Restzeit bis zum Eintreffen.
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

## Das Verstärkungssystem.
var _manager: ReinforcementManager
## Partei des Spielers.
var _faction: Faction.Id
## Kopfzeile mit Punkten und Zuwachs.
var _points_label: Label
## Zeile mit der Zahl der Trupps.
var _count_label: Label
## Knöpfe je Trupptyp (Kennung -> Button).
var _buttons: Dictionary = {}
## Anzeige der Warteschlange.
var _queue_label: Label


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
	box.add_theme_constant_override(&"separation", 3)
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
		var button := Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.text = "%s  (%d)   %d" % [factory.squad_name_for(type.id), factory.loadout_for(type.id).size(), type.cost]
		button.pressed.connect(_on_request.bind(type.id))
		box.add_child(button)
		_buttons[type.id] = button
	_queue_label = Label.new()
	_queue_label.add_theme_font_size_override(&"font_size", 12)
	box.add_child(_queue_label)
	_refresh()


## Aktualisiert Texte und Sperren (Punkte ändern sich laufend).
func _process(_delta: float) -> void:
	_refresh()


## Schreibt den aktuellen Stand in die Bedienelemente.
func _refresh() -> void:
	if not is_instance_valid(_manager):
		return
	_points_label.text = "%d Punkte   (+%.1f je s)" % [int(_manager.get_points(_faction)), _manager.get_income(_faction)]
	_count_label.text = "Trupps: %d / %d" % [_manager.squad_count(_faction), _manager.max_squads]
	for type_id: StringName in _buttons:
		var button: Button = _buttons[type_id]
		var reason := _manager.check_request(_faction, type_id)
		button.disabled = reason != ReinforcementManager.OK
		button.tooltip_text = _tooltip(type_id, reason)
	var lines: PackedStringArray = []
	var factory := FactionFactory.for_faction(_faction)
	for entry in _manager.get_queue(_faction):
		lines.append("%s trifft in %d s ein" % [factory.squad_name_for((entry["type"] as SquadType).id), ceili(entry["time_left"])])
	_queue_label.text = "\n".join(lines)
	_queue_label.visible = not lines.is_empty()


## Liefert den Tooltip eines Knopfes: Beschreibung, Bewaffnung, ggf. Sperrgrund.
func _tooltip(type_id: StringName, reason: StringName) -> String:
	var type := SquadTypes.get_type(type_id)
	var factory := FactionFactory.for_faction(_faction)
	var text := "%s – %d Punkte\n%s\nBewaffnung: %s\nHandgranaten: %d je Soldat" % [
		factory.squad_name_for(type_id), type.cost, type.description,
		weapons_summary(factory.loadout_for(type_id)), type.grenades_per_soldier]
	match reason:
		ReinforcementManager.NOT_ENOUGH_POINTS:
			text += "\n\nZu wenig Punkte."
		ReinforcementManager.SQUAD_LIMIT:
			text += "\n\nHöchstzahl der Trupps erreicht."
		ReinforcementManager.NO_SPAWN:
			text += "\n\nKein Verstärkungspunkt auf der Karte."
	return text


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
