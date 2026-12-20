class_name ObjectiveHud
extends VBoxContainer
## Anzeige oben in der Mitte: Zustand der Flagge, Punktestand beider Seiten
## und am Ende der Runde Sieg oder Niederlage mit "Neu starten".
##
## Entwurfsmuster: [b]Observer[/b]. Liest [CapturePoint] und [ConquestRules]
## nur über deren Signale bzw. Abfragen; ändert nichts am Spiel außer dem
## Anhalten nach Rundenende.

## Breite der Anzeige in Pixeln.
const WIDTH: float = 420.0

## Partei des Spielers (für "Sieg"/"Niederlage" und die Reihenfolge).
var _player_faction: Faction.Id
## Die Flagge.
var _point: CapturePoint
## Die Spielregeln.
var _rules: ConquestRules
## Zeile mit dem Zustand der Flagge.
var _flag_label: Label
## Balken der Kontrolle über die Flagge.
var _control_bar: ProgressBar
## Punktebalken je Partei.
var _score_bars: Dictionary = {}
## Punktetext je Partei.
var _score_labels: Dictionary = {}
## Ende-Anzeige (erst bei Rundenende sichtbar).
var _end_panel: PanelContainer
## Text der Ende-Anzeige.
var _end_label: Label


## Erzeugt die Anzeige für [param point] und [param rules] aus Sicht von [param player_faction].
func _init(point: CapturePoint, rules: ConquestRules, player_faction: Faction.Id) -> void:
	_point = point
	_rules = rules
	_player_faction = player_faction
	name = "ObjectiveHud"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS


## Baut die Bedienelemente und verbindet die Signale.
func _ready() -> void:
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	custom_minimum_size.x = WIDTH
	position = Vector2(-WIDTH / 2.0, 8.0)
	_flag_label = _add_label(18)
	_control_bar = _add_bar(-1.0, 1.0)
	for faction: Faction.Id in [_player_faction, Faction.opponent_of(_player_faction)]:
		_score_labels[faction] = _add_label(14)
		_score_bars[faction] = _add_bar(0.0, _rules.score_to_win)
	_build_end_panel()
	_rules.match_ended.connect(_on_match_ended)
	_refresh()


## Aktualisiert die Anzeige jedes Bild (nur Text und Balken).
func _process(_delta: float) -> void:
	_refresh()


## Schreibt den aktuellen Stand in die Bedienelemente.
func _refresh() -> void:
	if not is_instance_valid(_point) or not is_instance_valid(_rules):
		return
	var holder := _point.get_owner_faction()
	var text := "%s: " % _point.display_name
	if _point.is_contested():
		text += "umkämpft!"
	elif holder == CapturePoint.NEUTRAL:
		text += "neutral"
	else:
		text += "%s hält sie" % Faction.display_name(holder)
	text += "   (%d : %d im Umkreis)" % [_point.get_present(_player_faction), _point.get_present(Faction.opponent_of(_player_faction))]
	_flag_label.text = text
	_control_bar.value = _point.get_control()
	_control_bar.modulate = _color_of(Faction.Id.GERMAN if _point.get_control() >= 0.0 else Faction.Id.SOVIET)
	for faction: Faction.Id in _score_bars:
		var score := _rules.get_score(faction)
		(_score_labels[faction] as Label).text = "%s%s: %d / %d" % [Faction.display_name(faction), " (du)" if faction == _player_faction else "", int(score), int(_rules.score_to_win)]
		(_score_bars[faction] as ProgressBar).value = score
		(_score_bars[faction] as ProgressBar).modulate = _color_of(faction)


## Rundenende: Ergebnis zeigen und das Spiel anhalten.
func _on_match_ended(winner: int, reason: StringName) -> void:
	if reason == &"draw":
		_end_label.text = "Unentschieden\nBeide Seiten haben alle Soldaten verloren"
	else:
		var won := winner == _player_faction
		var why := "Punktestand erreicht" if reason == &"score" else "alle Gegner ausgeschaltet" if won else "alle eigenen Soldaten gefallen"
		_end_label.text = "%s\n%s gewinnt (%s)" % ["Sieg!" if won else "Niederlage", Faction.display_name(winner), why]
	_end_panel.visible = true
	get_tree().paused = true


## "Neu starten": Spiel fortsetzen und die Szene neu laden.
func _on_restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


## Legt eine Textzeile an.
func _add_label(font_size: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	label.add_theme_constant_override(&"outline_size", 4)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label


## Legt einen Balken von [param low] bis [param high] an.
func _add_bar(low: float, high: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value = low
	bar.max_value = high
	bar.step = 0.0
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(WIDTH, 10.0)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	return bar


## Baut die Ende-Anzeige (Text und Knopf "Neu starten").
func _build_end_panel() -> void:
	_end_panel = PanelContainer.new()
	_end_panel.visible = false
	var box := VBoxContainer.new()
	_end_panel.add_child(box)
	_end_label = Label.new()
	_end_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_label.add_theme_font_size_override(&"font_size", 28)
	box.add_child(_end_label)
	var restart := Button.new()
	restart.text = "Neu starten"
	restart.pressed.connect(_on_restart)
	box.add_child(restart)
	add_child(_end_panel)


## Liefert die Anzeigefarbe von [param faction].
static func _color_of(faction: int) -> Color:
	return Color(0.75, 0.8, 0.65) if faction == Faction.Id.GERMAN else Color(1.0, 0.45, 0.4)
