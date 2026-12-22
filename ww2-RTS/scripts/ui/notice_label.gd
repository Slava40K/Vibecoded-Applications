class_name NoticeLabel
extends Label
## Basisklasse für kurze Meldungen oben in der Mitte des Bildes.
##
## Eine Meldung steht [constant SHOW_TIME] Sekunden und blendet dann aus;
## kommen mehrere kurz nacheinander, stehen sie untereinander (höchstens
## [constant MAX_LINES]). Klicks gehen durch die Meldung hindurch.
## Unterklassen legen Lage ([member top_margin]) und Farbe
## ([member text_color]) fest, hören auf ihre Ereignisse und rufen
## [method show_message] auf ([ReinforcementNotice], [HQNotice]).

## Sekunden, die eine Meldung voll sichtbar steht.
const SHOW_TIME: float = 4.0
## Sekunden des Ausblendens am Ende.
const FADE_TIME: float = 0.8
## Höchstzahl gleichzeitig angezeigter Meldungen.
const MAX_LINES: int = 3
## Breite in Pixeln.
const WIDTH: float = 460.0

## Abstand zur oberen Bildkante in Pixeln (unter der [ObjectiveHud]).
var top_margin: float = 150.0
## Schriftfarbe.
var text_color: Color = Color(1.0, 0.92, 0.55)

## Angezeigte Meldungen: je Eintrag {text: String, time_left: float}.
var _lines: Array[Dictionary] = []


## Lage und Schrift.
func _ready() -> void:
	# Mittig oben verankert, Lage über die Offsets (siehe ObjectiveHud).
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	offset_left = -WIDTH / 2.0
	offset_right = WIDTH / 2.0
	offset_top = top_margin
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_theme_font_size_override(&"font_size", 22)
	add_theme_color_override(&"font_color", text_color)
	add_theme_color_override(&"font_outline_color", Color.BLACK)
	add_theme_constant_override(&"outline_size", 6)
	visible = false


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
