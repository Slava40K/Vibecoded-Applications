class_name SandboxPanel
extends PanelContainer
## Bedienleiste der Testmap oben rechts: je Partei ein Knopf je Trupptyp und
## je Panzer, darunter die Schalter Gegner-KI und Nebel des Krieges sowie
## Neustart und Rückkehr zur Hauptkarte.
##
## Einen Knopf drücken wählt die Einheit, der nächste Linksklick auf die
## Karte setzt sie ab (Shift + Klick: mehrere). Der gedrückte Knopf bleibt
## eingerastet, solange die Wahl gilt.
##
## Entwurfsmuster: Ansicht im [b]Observer[/b]-Muster. Die Leiste hört auf
## [signal SandboxSpawner.armed_changed] und meldet nur Wünsche an den
## [SandboxSpawner].

## Breite der Leiste in Pixeln.
const WIDTH: float = 300.0
## Abstand zum Bildschirmrand in Pixeln.
const MARGIN: float = 12.0
## Knöpfe je Zeile.
const COLUMNS: int = 3
## Parteien in der Reihenfolge der Leiste.
const FACTIONS: Array[Faction.Id] = [Faction.Id.GERMAN, Faction.Id.SOVIET]
## Hinweis, solange nichts gewählt ist.
const IDLE_HINT: String = "Einheit wählen, dann Linksklick auf die Karte.\nShift + Klick: mehrere absetzen. Rechtsklick / Esc: abbrechen."

## Der Spawner.
var _spawner: SandboxSpawner
## Knöpfe je Partei und Typ ("<Partei>:<Kennung>" -> Button).
var _buttons: Dictionary = {}
## Hinweiszeile.
var _hint: Label


## Erzeugt die Leiste für [param spawner].
func _init(spawner: SandboxSpawner) -> void:
	_spawner = spawner
	name = "SandboxPanel"
	mouse_filter = Control.MOUSE_FILTER_STOP


## Baut die Bedienelemente.
func _ready() -> void:
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	custom_minimum_size.x = WIDTH
	offset_left = -WIDTH - MARGIN
	offset_right = -MARGIN
	offset_top = MARGIN
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 4)
	add_child(box)
	var title := Label.new()
	title.text = "Testmap: Einheiten absetzen"
	title.add_theme_font_size_override(&"font_size", 15)
	box.add_child(title)
	for faction in FACTIONS:
		_build_faction_section(box, faction)
	box.add_child(HSeparator.new())
	_add_toggle(box, "Gegner-KI steuert die Sowjets", _spawner.is_enemy_ai_enabled(), _spawner.set_enemy_ai).disabled = not _spawner.has_enemy_ai()
	_add_toggle(box, "Nebel des Krieges", _spawner.is_fog_enabled(), _spawner.set_fog_enabled)
	var row := HBoxContainer.new()
	box.add_child(row)
	_add_action(row, "Karte zurücksetzen", _spawner.restart)
	_add_action(row, "Hauptkarte (F7)", func() -> void: GameSetup.switch_map(get_tree(), false))
	_hint = Label.new()
	_hint.add_theme_font_size_override(&"font_size", 12)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_hint)
	_spawner.armed_changed.connect(_on_armed_changed)
	_on_armed_changed(_spawner.get_armed_faction(), _spawner.get_armed_type())


## Liefert den Knopf für [param type_id] der Partei [param faction] oder
## [code]null[/code] (z. B. für Tests).
func get_button(faction: Faction.Id, type_id: StringName) -> Button:
	return _buttons.get(_key(faction, type_id))


## Kopfzeile der Partei, ein Knopf je Trupptyp, dann die Panzer der Partei.
func _build_faction_section(box: VBoxContainer, faction: Faction.Id) -> void:
	var header := Label.new()
	header.text = Faction.display_name(faction)
	header.add_theme_font_size_override(&"font_size", 13)
	box.add_child(header)
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	box.add_child(grid)
	var factory := FactionFactory.for_faction(faction)
	for type in SquadTypes.all():
		var tooltip := "%s (%d Mann)\n%s" % [factory.squad_name_for(type.id), factory.loadout_for(type.id).size(), type.description]
		_add_unit_button(grid, faction, type.id, type.short_name, tooltip)
	for tank_type in TankTypes.all_for(faction):
		_add_unit_button(grid, faction, tank_type.id, tank_type.short_name, "%s\n%s" % [tank_type.display_name, tank_type.description])


## Legt einen einrastenden Knopf an, der [param type_id] wählt.
func _add_unit_button(grid: GridContainer, faction: Faction.Id, type_id: StringName, text: String, tooltip: String) -> void:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tooltip
	button.toggle_mode = true
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.clip_text = true
	button.pressed.connect(_spawner.arm.bind(faction, type_id))
	grid.add_child(button)
	_buttons[_key(faction, type_id)] = button


## Legt einen Schalter an, der [param on_toggled] mit dem neuen Zustand ruft.
func _add_toggle(box: VBoxContainer, text: String, pressed: bool, on_toggled: Callable) -> CheckBox:
	var check := CheckBox.new()
	check.text = text
	check.focus_mode = Control.FOCUS_NONE
	check.button_pressed = pressed
	check.toggled.connect(on_toggled)
	box.add_child(check)
	return check


## Legt einen Knopf an, der [param on_pressed] ruft.
func _add_action(row: HBoxContainer, text: String, on_pressed: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(on_pressed)
	row.add_child(button)


## Rastet den Knopf der Wahl ein, löst alle anderen und zeigt den Hinweis.
func _on_armed_changed(faction: Faction.Id, type_id: StringName) -> void:
	var armed_key := _key(faction, type_id) if type_id != &"" else ""
	for key: String in _buttons:
		(_buttons[key] as Button).set_pressed_no_signal(key == armed_key)
	if type_id == &"":
		_hint.text = IDLE_HINT
	else:
		var button: Button = _buttons.get(armed_key)
		_hint.text = "%s (%s): Linksklick auf die Karte.\nShift + Klick: mehrere. Rechtsklick / Esc: abbrechen." \
			% [button.text if button else String(type_id), Faction.display_name(faction)]


## Schlüssel eines Knopfs.
static func _key(faction: Faction.Id, type_id: StringName) -> String:
	return "%d:%s" % [faction, type_id]
