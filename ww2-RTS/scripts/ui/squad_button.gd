class_name SquadButton
extends Button
## Knopf für einen Spieler-Trupp in der Trupp-Leiste unten links.
##
## Zeigt statt eines Namens das Zeichen des Trupptyps (dasselbe wie über dem
## Trupp, [method SquadIcon.texture_for], ebenso blass blau) und daneben die Stärke "(8/10)".
## Klein in der linken oberen Ecke steht die Zifferntaste; rechts zeigen
## Piktogramme ([CommandIcons]) "Feuer halten", ein befohlenes Ziel und
## eigenständige Soldaten. Name und Einzelheiten stehen im Tooltip.
##
## Entwurfsmuster: [b]Observer[/b]. Der Knopf hört auf
## [signal Squad.roster_changed] und [signal Squad.selection_changed] und
## aktualisiert sich nur, wenn sich wirklich etwas ändert (kein Abfragen
## in jedem Bild).

## Der Spieler möchte diesen Trupp auswählen.
signal squad_chosen(squad: Squad)

## Mindestgröße des Knopfes in Pixeln.
const BUTTON_SIZE: Vector2 = Vector2(178, 40)
## Breite des Truppzeichens in Pixeln (Höhe im Seitenverhältnis 10:7).
const ICON_WIDTH: int = 40
## Kantenlänge der Zustands-Piktogramme rechts in Pixeln.
const STATUS_SIZE: int = 18
## Schriftgröße der Zifferntaste.
const HOTKEY_FONT_SIZE: int = 11
## Linker Innenabstand in Pixeln (Platz für die Zifferntaste vor dem Zeichen).
const LEFT_PADDING: float = 16.0
## Mindestdeckkraft des Hintergrunds (lesbar über Gelände und Hilfetext).
const MIN_BACKGROUND_ALPHA: float = 0.85
## Farben des Zeichens je Zustand des Knopfes (alle in der Farbe der Seite).
const _ICON_COLORS: Array[StringName] = [&"icon_normal_color", &"icon_hover_color", &"icon_pressed_color", &"icon_hover_pressed_color", &"icon_focus_color"]
## Hintergründe des Knopfes, deren linker Innenabstand vergrößert wird.
const _STYLES: Array[StringName] = [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]

## Dargestellter Trupp.
var _squad: Squad
## Schnelltaste (1-basiert), die in der Ecke angezeigt wird.
var _hotkey: int
## Piktogramme, die rechts gezeichnet werden (Kennungen aus [CommandIcons]).
var _status: Array[StringName] = []


## Erzeugt den Knopf für [param squad] mit der Schnelltaste [param hotkey].
func _init(squad: Squad, hotkey: int) -> void:
	_squad = squad
	_hotkey = hotkey
	toggle_mode = true
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = BUTTON_SIZE
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	icon = SquadIcon.texture_for(squad.get_type_id(), false)
	add_theme_constant_override(&"icon_max_width", ICON_WIDTH)
	add_theme_constant_override(&"h_separation", 8)


## Verbindet die Signale und zeigt den Anfangszustand.
func _ready() -> void:
	apply_hud_style(self)
	_squad.roster_changed.connect(_refresh_text)
	_squad.fire_mode_changed.connect(_refresh_text.unbind(1))
	_squad.focus_target_changed.connect(_refresh_text.unbind(1))
	_squad.focus_tank_changed.connect(_refresh_text.unbind(1))
	_squad.selection_changed.connect(set_pressed_no_signal)
	pressed.connect(func() -> void: squad_chosen.emit(_squad))
	_refresh_text()


## Gibt [param button] die Hintergründe der Trupp-Leiste: Platz links für die
## Zifferntaste und mindestens [constant MIN_BACKGROUND_ALPHA] Deckkraft; das
## Zeichen erscheint blass blau wie alle Icons des Spielers (auch
## für [TankButton], damit alle Knöpfe der Leiste gleich aussehen).
static func apply_hud_style(button: Button) -> void:
	for color_name in _ICON_COLORS:
		button.add_theme_color_override(color_name, SquadIcon.side_color(false))
	for style_name in _STYLES:
		var style := button.get_theme_stylebox(style_name).duplicate() as StyleBox
		style.content_margin_left = LEFT_PADDING
		if style is StyleBoxFlat:
			var flat := style as StyleBoxFlat
			flat.bg_color.a = maxf(flat.bg_color.a, MIN_BACKGROUND_ALPHA)
		button.add_theme_stylebox_override(style_name, style)


## Liefert den dargestellten Trupp.
func get_squad() -> Squad:
	return _squad


## Liefert die angezeigte Zifferntaste.
func get_hotkey() -> int:
	return _hotkey


## Liefert die Kennungen der Zustands-Piktogramme, die gerade gezeigt werden
## ([code]&"hold_fire"[/code], [code]&"attack"[/code], [code]&"rejoin"[/code]).
func get_status_icons() -> Array[StringName]:
	return _status.duplicate()


## Setzt die angezeigte Zifferntaste (nach dem Wegfall eines Trupps).
func set_hotkey(hotkey: int) -> void:
	_hotkey = hotkey
	_refresh_text()


## Zeigt die Stärke als einzigen Text, z. B. "(8/10)", wählt die
## Zustands-Piktogramme und schreibt alles Weitere in den Tooltip.
func _refresh_text() -> void:
	text = "(%d/%d)" % [_squad.get_alive_strength(), _squad.get_total_strength()]
	var lines: PackedStringArray = ["%s  (Taste %d)" % [_squad.get_display_name(), _hotkey]]
	_status.clear()
	var focus := _squad.get_focus_target()
	var focus_tank := _squad.get_focus_tank()
	if _squad.is_holding_fire():
		_status.append(&"hold_fire")
		lines.append("Feuer halten")
	elif focus:
		_status.append(&"attack")
		lines.append("Ziel: %s" % focus.get_display_name())
	elif focus_tank:
		_status.append(&"attack")
		lines.append("Ziel: %s" % focus_tank.get_blueprint().display_name)
	var detached := _squad.detached_soldiers().size()
	if detached > 0:
		_status.append(&"rejoin")
		lines.append("%d eigenständig" % detached)
	tooltip_text = "\n".join(lines)
	queue_redraw()


## Zeichnet die Zifferntaste in die Ecke und die Zustands-Piktogramme rechts.
func _draw() -> void:
	var font := get_theme_font(&"font")
	var color := get_theme_color(&"font_disabled_color" if disabled else &"font_color")
	draw_string_outline(font, Vector2(4, 2 + HOTKEY_FONT_SIZE), str(_hotkey), HORIZONTAL_ALIGNMENT_LEFT, -1,
		HOTKEY_FONT_SIZE, 3, Color(0, 0, 0, 0.8))
	draw_string(font, Vector2(4, 2 + HOTKEY_FONT_SIZE), str(_hotkey), HORIZONTAL_ALIGNMENT_LEFT, -1,
		HOTKEY_FONT_SIZE, color)
	var x := size.x - 6.0
	for id in _status:
		x -= STATUS_SIZE
		var spot := Vector2(x, (size.y - STATUS_SIZE) / 2.0)
		draw_texture(CommandIcons.texture(id, STATUS_SIZE), spot, color)
		x -= 3.0
