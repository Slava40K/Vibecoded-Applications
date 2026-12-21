class_name TankButton
extends Button
## Knopf für einen Panzer des Spielers in der Trupp-Leiste unten links (unter
## den Trupps).
##
## Zeigt wie der [SquadButton] statt eines langen Namens das Zeichen des
## Panzertyps ([method texture_for]) und daneben den Kurznamen, z. B.
## "Panzer IV". Ist der Panzer durchschlagen, steht "(beschädigt)" dahinter.
## Rechts zeigt ein Piktogramm ([CommandIcons]) "Feuer halten". Name, Zustand
## und Kosten stehen im Tooltip.
##
## Jeder Panzertyp hat ein eigenes Zeichen (Sache von "Graphics-Modelling",
## erzeugt von tools/icon_gen/make_icons.py):
## res://assets/ui/icons/tank_<typ>_friendly.png bzw. _hostile.png
## ([constant TEXTURE_PATTERN]); fehlt es, gilt das allgemeine Panzerzeichen
## ([constant TEXTURE_FRIENDLY] / [constant TEXTURE_HOSTILE]).
##
## Entwurfsmuster: [b]Observer[/b]. Der Knopf hört auf
## [signal Tank.selection_changed] und [signal Tank.damaged].

## Der Spieler möchte diesen Panzer auswählen; [param additive] = mit Shift
## geklickt (zur Auswahl hinzufügen oder daraus entfernen).
signal tank_chosen(tank: Tank, additive: bool)

## Grafik je Panzertyp: Platzhalter sind Typkennung und "friendly"/"hostile".
const TEXTURE_PATTERN: String = "res://assets/ui/icons/tank_%s_%s.png"
## Allgemeines Panzerzeichen für eigene Panzer.
const TEXTURE_FRIENDLY: String = "res://assets/ui/icons/tank_friendly.png"
## Allgemeines Panzerzeichen für feindliche Panzer.
const TEXTURE_HOSTILE: String = "res://assets/ui/icons/tank_hostile.png"

## Dargestellter Panzer.
var _tank: Tank
## Wird gerade "Feuer halten" angezeigt?
var _shows_hold_fire: bool = false


## Erzeugt den Knopf für [param tank].
func _init(tank: Tank) -> void:
	_tank = tank
	toggle_mode = true
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = SquadButton.BUTTON_SIZE
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	icon = texture_for(type_id_of(tank), false)
	add_theme_constant_override(&"icon_max_width", SquadButton.ICON_WIDTH)
	add_theme_constant_override(&"h_separation", 8)


## Liefert die Grafik für den Panzertyp [param type_id] (eigen oder feindlich)
## oder [code]null[/code], wenn es keine gibt.
static func texture_for(type_id: StringName, hostile: bool) -> Texture2D:
	var side := "hostile" if hostile else "friendly"
	for path: String in [TEXTURE_PATTERN % [type_id, side], TEXTURE_HOSTILE if hostile else TEXTURE_FRIENDLY]:
		if ResourceLoader.exists(path):
			return load(path)
	return null


## Liefert die Typkennung von [param tank] (z. B. [code]&"panzer4"[/code],
## gleich [member TankType.id]).
static func type_id_of(tank: Tank) -> StringName:
	return tank.get_blueprint().id if is_instance_valid(tank) and tank.get_blueprint() else &""


## Liefert den Kurznamen von [param tank] für Knöpfe, z. B. "Panzer IV".
static func short_name_of(tank: Tank) -> String:
	var id := type_id_of(tank)
	if TankTypes.has_type(id):
		return TankTypes.get_type(id).short_name
	return tank.get_blueprint().display_name if is_instance_valid(tank) and tank.get_blueprint() else "Panzer"


## Verbindet die Signale und zeigt den Anfangszustand.
func _ready() -> void:
	SquadButton.apply_hud_style(self)
	_tank.selection_changed.connect(set_pressed_no_signal)
	_tank.damaged.connect(_refresh_text.unbind(1))
	set_pressed_no_signal(_tank.is_selected())
	_refresh_text()


## Liefert den dargestellten Panzer.
func get_tank() -> Tank:
	return _tank


## Liefert die Kennungen der Zustands-Piktogramme, die gerade gezeigt werden
## ([code]&"hold_fire"[/code] oder keine).
func get_status_icons() -> Array[StringName]:
	var result: Array[StringName] = []
	if _shows_hold_fire:
		result.append(&"hold_fire")
	return result


## Hält das Piktogramm "Feuer halten" aktuell (der Panzer meldet den Wechsel
## nicht; die Abfrage ist ein einzelner Vergleich).
func _process(_delta: float) -> void:
	var holding := is_instance_valid(_tank) and _tank.is_holding_fire()
	if holding != _shows_hold_fire:
		_shows_hold_fire = holding
		_refresh_text()


## Schreibt Kurzname, Zustand und Tooltip.
func _refresh_text() -> void:
	if not is_instance_valid(_tank):
		return
	var damaged := _tank.get_condition() == Tank.Condition.DAMAGED
	text = short_name_of(_tank) + ("  (beschädigt)" if damaged else "")
	var lines: PackedStringArray = [_tank.get_blueprint().display_name]
	if damaged:
		lines.append("Beschädigt: der nächste Durchschlag zerstört ihn")
	if _shows_hold_fire:
		lines.append("Feuer halten")
	lines.append("Klick wählt, Shift+Klick fügt hinzu")
	tooltip_text = "\n".join(lines)
	queue_redraw()


## Klicks: ohne Shift nur diesen Panzer wählen, mit Shift umschalten.
func _pressed() -> void:
	tank_chosen.emit(_tank, Input.is_key_pressed(KEY_SHIFT))
	set_pressed_no_signal(is_instance_valid(_tank) and _tank.is_selected())


## Zeichnet das Piktogramm "Feuer halten" rechts.
func _draw() -> void:
	if not _shows_hold_fire:
		return
	var color := get_theme_color(&"font_disabled_color" if disabled else &"font_color")
	var spot := Vector2(size.x - 6.0 - SquadButton.STATUS_SIZE, (size.y - SquadButton.STATUS_SIZE) / 2.0)
	draw_texture(CommandIcons.texture(&"hold_fire", SquadButton.STATUS_SIZE), spot, color)
