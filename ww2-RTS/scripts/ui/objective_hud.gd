class_name ObjectiveHud
extends VBoxContainer
## Anzeige oben in der Mitte: je Flagge ein Kästchen mit Halter, Kontrolle
## und Soldaten im Umkreis, darunter je Feldquartier eine Zeile mit dem Stand
## der Einnahme (damit man ihn auch sieht, wenn das Feldquartier nicht im
## Bild ist; der Balken dazu erscheint nur, solange die Einnahme läuft oder
## zurückgeht) und am Ende der Runde Sieg oder Niederlage mit "Neu starten".
## Siegpunkte zeigt sie nicht mehr: Die gibt es seit dem Feldquartier nicht
## mehr, den Punktestand für Verstärkung zeigt das [ReinforcementPanel].
##
## Entwurfsmuster: [b]Observer[/b]. Liest [CapturePoint]s, [FieldHQ]s und
## [ConquestRules] nur über deren Signale bzw. Abfragen; ändert nichts am
## Spiel außer dem Anhalten nach Rundenende.

## Breite der Anzeige in Pixeln.
const WIDTH: float = 460.0
## Abstand zur oberen Bildkante in Pixeln.
const TOP_MARGIN: float = 8.0
## Farbe einer neutralen Flagge.
const NEUTRAL_COLOR: Color = Color(0.85, 0.85, 0.85)

## Partei des Spielers (für "Sieg"/"Niederlage" und die Reihenfolge).
var _player_faction: Faction.Id
## Die Flaggen.
var _points: Array[CapturePoint] = []
## Die Spielregeln.
var _rules: ConquestRules
## Je Flagge: {label: Label, bar: ProgressBar}.
var _flag_rows: Array[Dictionary] = []
## Die Feldquartiere, das eigene zuerst.
var _headquarters: Array[FieldHQ] = []
## Je Feldquartier: {label: Label, bar: ProgressBar}.
var _hq_rows: Array[Dictionary] = []
## Ende-Anzeige (erst bei Rundenende sichtbar).
var _end_panel: PanelContainer
## Text der Ende-Anzeige.
var _end_label: Label


## Erzeugt die Anzeige für [param points] (eine [CapturePoint] oder ein Array
## davon), [param rules] und die Feldquartiere [param headquarters] aus Sicht
## von [param player_faction].
func _init(points: Variant, rules: ConquestRules, player_faction: Faction.Id, headquarters: Array = []) -> void:
	if points is CapturePoint:
		_points.append(points)
	else:
		for point: CapturePoint in points:
			_points.append(point)
	_rules = rules
	_player_faction = player_faction
	for hq: FieldHQ in headquarters:
		# Das eigene Feldquartier steht oben.
		if hq.faction == player_faction:
			_headquarters.push_front(hq)
		else:
			_headquarters.append(hq)
	name = "ObjectiveHud"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS


## Baut die Bedienelemente und verbindet die Signale.
func _ready() -> void:
	# Mittig oben verankert. Die Lage über die Offsets setzen, nicht über
	# position: position zählt ab der linken Bildkante und schob die Anzeige
	# um die halbe Breite aus dem Bild.
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	custom_minimum_size.x = WIDTH
	offset_left = -WIDTH / 2.0
	offset_right = WIDTH / 2.0
	offset_top = TOP_MARGIN
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 10)
	add_child(row)
	var box_width := (WIDTH - 10.0 * maxf(0.0, _points.size() - 1.0)) / maxf(1.0, _points.size())
	for point in _points:
		var cell := VBoxContainer.new()
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.custom_minimum_size.x = box_width
		row.add_child(cell)
		var label := _new_label(15)
		cell.add_child(label)
		var bar := _new_bar(-1.0, 1.0, box_width)
		cell.add_child(bar)
		_flag_rows.append({"label": label, "bar": bar})
	for hq in _headquarters:
		_hq_rows.append({"label": _add_label(14), "bar": _add_bar(0.0, 1.0)})
	_build_end_panel()
	_rules.match_ended.connect(_on_match_ended)
	_refresh()


## Aktualisiert die Anzeige jedes Bild (nur Text und Balken).
func _process(_delta: float) -> void:
	_refresh()


## Schreibt den aktuellen Stand in die Bedienelemente.
func _refresh() -> void:
	if not is_instance_valid(_rules):
		return
	for i in _points.size():
		var point := _points[i]
		if not is_instance_valid(point):
			continue
		var label: Label = _flag_rows[i]["label"]
		var bar: ProgressBar = _flag_rows[i]["bar"]
		var holder := point.get_owner_faction()
		var state := "umkämpft!" if point.is_contested() else "neutral" if holder == CapturePoint.NEUTRAL \
			else ("eigene" if holder == _player_faction else "Feind")
		label.text = "%s: %s  %d:%d" % [point.display_name, state,
			point.get_present(_player_faction), point.get_present(Faction.opponent_of(_player_faction))]
		label.modulate = NEUTRAL_COLOR if holder == CapturePoint.NEUTRAL else _color_of(holder)
		bar.value = point.get_control()
		bar.modulate = _color_of(Faction.Id.GERMAN if point.get_control() >= 0.0 else Faction.Id.SOVIET)
	for i in _headquarters.size():
		var hq := _headquarters[i]
		if not is_instance_valid(hq):
			continue
		var hq_label: Label = _hq_rows[i]["label"]
		var hq_bar: ProgressBar = _hq_rows[i]["bar"]
		hq_label.text = hq_text(hq, _player_faction)
		hq_label.modulate = _color_of(hq.faction)
		hq_bar.value = hq.get_progress()
		# In Ruhe kein leerer Balken: Er sähe aus wie die frühere Punkteleiste.
		hq_bar.visible = hq.get_progress() > 0.0
		# Die Füllung hat die Farbe des Angreifers.
		hq_bar.modulate = _color_of(hq.get_attacker_faction())


## Liefert die Zeile für [param hq] aus Sicht von [param player_faction], z. B.
## "Eigenes Feldquartier: wird eingenommen 34 %  2:3" (Verteidiger:Angreifer).
static func hq_text(hq: FieldHQ, player_faction: Faction.Id) -> String:
	var own := hq.faction == player_faction
	var percent := int(round(hq.get_progress() * 100.0))
	var state := "sicher"
	if hq.is_captured():
		state = "gefallen"
	elif hq.is_contested():
		state = "umkämpft! %d %%" % percent
	elif hq.get_progress() > 0.0:
		state = "%s %d %%" % ["wird eingenommen" if hq.get_present(hq.get_attacker_faction()) > 0 else "erholt sich", percent]
	return "%s Feldquartier: %s  %d:%d" % ["Eigenes" if own else "Feindliches", state,
		hq.get_present(hq.faction), hq.get_present(hq.get_attacker_faction())]


## Rundenende: Ergebnis zeigen und das Spiel anhalten.
func _on_match_ended(winner: int, reason: StringName) -> void:
	_end_label.text = end_text(winner, reason, _player_faction)
	_end_panel.visible = true
	get_tree().paused = true


## Liefert den Text der Ende-Anzeige für [param winner] und [param reason]
## (siehe [signal GameEvents.match_ended]) aus Sicht von [param player_faction].
static func end_text(winner: int, reason: StringName, player_faction: Faction.Id) -> String:
	if reason == ConquestRules.REASON_DRAW:
		return "Unentschieden\nBeide Seiten haben alle Soldaten verloren"
	if reason == ConquestRules.REASON_HQ_DRAW:
		return "Unentschieden\nBeide Feldquartiere sind zugleich gefallen"
	var won := winner == player_faction
	var why := ""
	if reason == ConquestRules.REASON_HQ_CAPTURED:
		why = "feindliches Feldquartier eingenommen" if won else "eigenes Feldquartier verloren"
	else:
		why = "Gegner ausgeschaltet" if won else "alle Soldaten gefallen, keine Verstärkung mehr bezahlbar"
	return "%s\n%s gewinnt (%s)" % ["Sieg!" if won else "Niederlage", Faction.display_name(winner), why]


## "Neu starten": Spiel fortsetzen und die Szene neu laden.
func _on_restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


## Legt eine Textzeile an und hängt sie an.
func _add_label(font_size: int) -> Label:
	var label := _new_label(font_size)
	add_child(label)
	return label


## Erzeugt eine Textzeile (nicht eingefügt).
func _new_label(font_size: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	label.add_theme_constant_override(&"outline_size", 4)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## Legt einen Balken von [param low] bis [param high] an und hängt ihn an.
func _add_bar(low: float, high: float) -> ProgressBar:
	var bar := _new_bar(low, high, WIDTH)
	add_child(bar)
	return bar


## Erzeugt einen Balken der Breite [param width] (nicht eingefügt).
func _new_bar(low: float, high: float, width: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value = low
	bar.max_value = high
	bar.step = 0.0
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(width, 10.0)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
