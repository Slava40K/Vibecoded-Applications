class_name WeatherDirector
extends Node
## Wetter der Karte (Graphics-Modelling): würfelt beim Start eine Wetterlage
## und lässt das Wetter im Lauf der Runde langsam wechseln.
##
## Die Szene [code]res://scenes/environment/weather.tscn[/code] trägt den
## Katalog der Wetterlagen und die Wettereffekte (Regen, nasser Boden) als
## Kinder. Eine Karte instanziert sie als Knoten [code]Weather[/code] neben
## [code]WorldEnvironment[/code] und [code]Sun[/code]. Ohne diesen Knoten
## bleibt es bei der festen Startstimmung des Himmels.[br][br]
## Ablauf: Beim Start wählt [WeatherCatalog] eine Wetterlage nach ihrer
## Häufigkeit, [MoodVariator] wandelt ihre Stimmung leicht ab, und das
## Wolkenbild wird zufällig verschoben. Deshalb sieht jeder Kartenstart etwas
## anders aus. Danach hält das Wetter [member min_hold_seconds] bis
## [member max_hold_seconds] an und geht dann in [member transition_seconds]
## in eine der Nachfolgerinnen der Wetterlage über.[br][br]
## Entwurfsmuster: [b]Mediator[/b]. Die Klasse verbindet Katalog, Abwandlung,
## Himmel und Wettereffekte, die einander nicht kennen. Den Himmel ändert sie
## nur über [method SkyDirector.set_mood] und
## [method SkyDirector.transition_to]. Die Klasse kennt keine Spiellogik;
## Sichtweiten und Trefferchancen ändern sich mit dem Wetter nicht.

## Das Wetter beginnt, zu [param weather] zu wechseln (oder zeigt es beim
## Start der Karte sofort).
signal weather_changed(weather: WeatherType)

## Gruppe, in der sich das Wetter anmeldet (siehe [method find_for]).
const GROUP: StringName = &"weather_director"
## Eingabe-Aktion, die im Debug-Build sofort zur nächsten Wetterlage wechselt
## (Taste in [code]InputSetup[/code]).
const NEXT_ACTION: StringName = &"next_weather"
## Um so viele Meter wird das Wolkenbild beim Start höchstens verschoben.
const CLOUD_SHIFT_RANGE: float = 8000.0

## Wetterlagen der Karte.
@export var catalog: WeatherCatalog
## Abwandlung der Stimmungen. Ohne Angabe gelten die Vorgaben von
## [MoodVariator].
@export var variator: MoodVariator
## Kennung der Wetterlage beim Start. Leer heißt: würfeln.
@export var start_weather: StringName = &""
## Startwert des Zufalls. 0 heißt: bei jedem Start anders. Mit einem festen
## Wert kommt immer dasselbe Wetter (Messläufe, Vergleichsbilder).
@export var fixed_seed: int = 0
## Ob das Wetter im Lauf der Runde wechselt. Aus heißt: Das Startwetter
## bleibt bis zum Ende.
@export var changes_during_match: bool = true
## Kürzeste Dauer einer Wetterlage in Sekunden (ohne die Überblendung).
@export_range(0.0, 3600.0) var min_hold_seconds: float = 240.0
## Längste Dauer einer Wetterlage in Sekunden (ohne die Überblendung).
@export_range(0.0, 3600.0) var max_hold_seconds: float = 540.0
## Dauer der Überblendung zur nächsten Wetterlage in Sekunden.
@export_range(0.0, 1200.0) var transition_seconds: float = 150.0
## Dauer der Überblendung beim Wechsel mit der Debug-Taste in Sekunden.
@export_range(0.0, 60.0) var debug_transition_seconds: float = 6.0

## Himmel der Karte oder [code]null[/code], solange keiner gefunden ist.
var _sky: SkyDirector
## Zufall für Wetterwahl, Abwandlung und Dauer.
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Aktuelle Wetterlage (während einer Überblendung schon die neue).
var _current: WeatherType
## Sekunden bis zum nächsten Wetterwechsel.
var _time_left: float = 0.0
## Abnehmer, mit denen die Wettereffekte beim Himmel angemeldet sind.
var _effect_receivers: Array[SkyMoodReceiver] = []


## Liefert das Wetter der Szene, in der [param node] steckt (oder
## [code]null[/code]).
static func find_for(node: Node) -> WeatherDirector:
	if node == null or not node.is_inside_tree():
		return null
	return node.get_tree().get_first_node_in_group(GROUP) as WeatherDirector


## Meldet sich an und beginnt mit dem Wetter, sobald die ganze Szene steht
## (der Himmel kann in der Szene auch nach diesem Knoten kommen).
func _ready() -> void:
	add_to_group(GROUP)
	if fixed_seed != 0:
		_rng.seed = fixed_seed
	else:
		_rng.randomize()
	if variator == null:
		variator = MoodVariator.new()
	start.call_deferred()


## Zählt die Zeit bis zum nächsten Wetterwechsel. Steht das Spiel auf Pause,
## steht auch das Wetter.
func _process(delta: float) -> void:
	advance(delta)


## Meldet die Wettereffekte beim Himmel wieder ab.
func _exit_tree() -> void:
	if is_instance_valid(_sky):
		for receiver in _effect_receivers:
			_sky.remove_receiver(receiver)
	_effect_receivers.clear()


## Wechselt im Debug-Build auf Tastendruck sofort zur nächsten Wetterlage.
func _unhandled_input(event: InputEvent) -> void:
	if OS.is_debug_build() and InputMap.has_action(NEXT_ACTION) and event.is_action_pressed(NEXT_ACTION):
		skip_to_next(debug_transition_seconds)


## Sucht den Himmel, meldet die Wettereffekte an und zeigt das Startwetter.
## [method _ready] ruft das auf, sobald die Szene steht; ein zweiter Aufruf
## tut nichts. Ohne Himmel oder ohne Wetterlagen geschieht nichts.
func start() -> void:
	if _sky != null:
		return
	_sky = SkyDirector.find_for(self)
	if _sky == null or catalog == null:
		return
	var first := catalog.find(start_weather) if start_weather != &"" else null
	if first == null:
		first = catalog.pick_start(_rng)
	if first == null:
		return
	_sky.shift_clouds(Vector2(_rng.randf_range(-CLOUD_SHIFT_RANGE, CLOUD_SHIFT_RANGE),
			_rng.randf_range(-CLOUD_SHIFT_RANGE, CLOUD_SHIFT_RANGE)))
	_show(first, 0.0)
	_connect_effects()


## Rechnet [param delta] Sekunden weiter und wechselt das Wetter, wenn seine
## Zeit um ist. [method _process] ruft das je Bild auf.
func advance(delta: float) -> void:
	if not changes_during_match or _current == null:
		return
	_time_left -= delta
	if _time_left <= 0.0:
		skip_to_next(transition_seconds)


## Liefert die aktuelle Wetterlage (während einer Überblendung schon die
## neue) oder [code]null[/code] vor dem Start.
func get_weather() -> WeatherType:
	return _current


## Liefert die Sekunden bis zum nächsten Wetterwechsel.
func get_time_left() -> float:
	return _time_left


## Wechselt in [param seconds] Sekunden zur Wetterlage mit der Kennung
## [param id]. Liefert [code]false[/code], wenn es sie im Katalog nicht gibt
## oder das Wetter noch nicht gestartet ist.
func change_to(id: StringName, seconds: float) -> bool:
	if _sky == null or catalog == null:
		return false
	var weather := catalog.find(id)
	if weather == null or weather.mood == null:
		return false
	_show(weather, seconds)
	return true


## Wechselt in [param seconds] Sekunden zu einer gewürfelten Nachfolgerin der
## aktuellen Wetterlage.
func skip_to_next(seconds: float) -> void:
	if _sky == null or catalog == null or _current == null:
		return
	_show(catalog.pick_next(_current, _rng), seconds)


## Lässt den Himmel in [param seconds] Sekunden zur abgewandelten Stimmung von
## [param weather] überblenden und würfelt, wie lange das Wetter dann hält.
func _show(weather: WeatherType, seconds: float) -> void:
	_current = weather
	var blend := maxf(seconds, 0.0)
	_sky.transition_to(variator.varied(weather.mood, _rng), blend)
	var low := minf(min_hold_seconds, max_hold_seconds)
	var high := maxf(min_hold_seconds, max_hold_seconds)
	_time_left = blend + _rng.randf_range(low, high)
	weather_changed.emit(weather)


## Meldet alle Wettereffekte unter diesem Knoten beim Himmel an und stellt sie
## so ein, als herrschte das Startwetter schon lange.
func _connect_effects() -> void:
	for child in get_children():
		var effect := child as WeatherEffect
		if effect == null:
			continue
		var receiver := WeatherEffectReceiver.new(effect)
		_effect_receivers.append(receiver)
		_sky.add_receiver(receiver)
		effect.settle()
