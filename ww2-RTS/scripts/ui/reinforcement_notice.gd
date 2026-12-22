class_name ReinforcementNotice
extends Label
## Kurze Meldung oben in der Mitte (unter der Flaggenanzeige), wenn eine
## angeforderte Verstärkung des Spielers eingetroffen ist, z. B.
## "Verstärkung bereit: 2. Sturmtrupp" oder "Verstärkung bereit: Panzer IV".
## Die Meldung steht [constant SHOW_TIME] Sekunden und blendet dann aus;
## treffen mehrere Einheiten kurz nacheinander ein, stehen sie untereinander
## (höchstens [constant MAX_LINES]). Klicks gehen durch die Meldung hindurch.
##
## Entwurfsmuster: Ansicht im [b]Observer[/b]-Muster. Hört nur auf
## [signal GameEvents.reinforcement_arrived] und
## [signal GameEvents.tank_reinforcement_arrived] (die Starttrupps melden
## diese Signale nicht und erzeugen daher keine Meldung).

## Sekunden, die eine Meldung voll sichtbar steht.
const SHOW_TIME: float = 4.0
## Sekunden des Ausblendens am Ende.
const FADE_TIME: float = 0.8
## Höchstzahl gleichzeitig angezeigter Meldungen.
const MAX_LINES: int = 3
## Abstand zur oberen Bildkante in Pixeln (unter der [ObjectiveHud]).
const TOP_MARGIN: float = 150.0
## Breite in Pixeln.
const WIDTH: float = 460.0
## Schriftfarbe.
const COLOR: Color = Color(1.0, 0.92, 0.55)

## Partei des Spielers (nur deren Verstärkungen werden gemeldet).
var _faction: Faction.Id
## Angezeigte Meldungen: je Eintrag {text: String, time_left: float}.
var _lines: Array[Dictionary] = []


## Erzeugt die Meldung für die Partei [param faction].
func _init(faction: Faction.Id) -> void:
	_faction = faction
	name = "ReinforcementNotice"
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Lage, Schrift und Signale.
func _ready() -> void:
	# Mittig oben verankert, Lage über die Offsets (siehe ObjectiveHud).
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	offset_left = -WIDTH / 2.0
	offset_right = WIDTH / 2.0
	offset_top = TOP_MARGIN
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_theme_font_size_override(&"font_size", 22)
	add_theme_color_override(&"font_color", COLOR)
	add_theme_color_override(&"font_outline_color", Color.BLACK)
	add_theme_constant_override(&"outline_size", 6)
	visible = false
	GameEvents.reinforcement_arrived.connect(_on_squad_arrived)
	GameEvents.tank_reinforcement_arrived.connect(_on_tank_arrived)


## Zählt die Restzeit der Meldungen herunter und blendet sie aus.
func _process(delta: float) -> void:
	if _lines.is_empty():
		return
	for entry in _lines:
		entry["time_left"] -= delta
	_lines = _lines.filter(func(entry: Dictionary) -> bool: return entry["time_left"] > 0.0)
	_refresh()


## Zeigt [param message] als neue Meldung (die älteste fällt bei mehr als
## [constant MAX_LINES] weg).
func show_message(message: String) -> void:
	_lines.append({"text": message, "time_left": SHOW_TIME + FADE_TIME})
	while _lines.size() > MAX_LINES:
		_lines.pop_front()
	_refresh()


## Liefert die angezeigten Meldungen (älteste zuerst, z. B. für Tests).
func get_messages() -> PackedStringArray:
	var result: PackedStringArray = []
	for entry in _lines:
		result.append(entry["text"])
	return result


## Schreibt die Meldungen in den Text; Deckkraft nach der jüngsten Meldung.
func _refresh() -> void:
	visible = not _lines.is_empty()
	if not visible:
		return
	text = "\n".join(get_messages())
	var newest: float = _lines.back()["time_left"]
	modulate.a = clampf(newest / FADE_TIME, 0.0, 1.0)


## Ein angeforderter Trupp ist eingetroffen.
func _on_squad_arrived(squad: Squad, _position: Vector3) -> void:
	if is_instance_valid(squad) and squad.get_faction() == _faction:
		show_message("Verstärkung bereit: %s" % squad.get_display_name())


## Ein angeforderter Panzer ist eingetroffen.
func _on_tank_arrived(tank: Tank, _position: Vector3) -> void:
	if is_instance_valid(tank) and tank.get_faction() == _faction:
		show_message("Verstärkung bereit: %s" % tank_name(tank.kind))


## Liefert den Kurznamen des Panzertyps [param kind] (z. B. "Panzer IV"),
## ohne Eintrag im Katalog "Panzer".
static func tank_name(kind: TankBlueprint.Kind) -> String:
	for type in TankTypes.all():
		if type.kind == kind:
			return type.short_name
	return "Panzer"
