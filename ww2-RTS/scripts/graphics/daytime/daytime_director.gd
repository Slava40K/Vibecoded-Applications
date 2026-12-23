class_name DaytimeDirector
extends Node
## Tageszeit der Karte (Graphics-Modelling): würfelt beim Start Morgen,
## Mittag, späten Nachmittag oder Abend und stellt Sonne und Himmel danach
## ein.
##
## Die Szene [code]res://scenes/environment/daytime.tscn[/code] trägt den
## Katalog der Tageszeiten. Eine Karte instanziert sie als Knoten
## [code]Daytime[/code] neben [code]WorldEnvironment[/code], [code]Sun[/code]
## und [code]Weather[/code]. Ohne diesen Knoten bleibt die Sonne, wie
## [code]sun.tscn[/code] sie stellt (später Nachmittag).[br][br]
## Ablauf: Beim Start wählt [TimeOfDayCatalog] eine Tageszeit nach ihrer
## Häufigkeit, und [DaylightVariator] wandelt ihr Licht leicht ab. Daraus
## folgen der Stand, die Farbe und die Stärke der Sonne ([SunLight]) und damit
## die Schatten. Die Farben des Himmels rechnet der Himmel-Shader selbst aus
## dem Sonnenstand. Dunst und Aufhelllicht der Wetterstimmung färbt ein
## [DaylightFilter] am [SkyDirector]. Die Tageszeit bleibt bis zum Ende der
## Runde; die Sonne wandert nicht.[br][br]
## Tageszeit und Wetter würfeln unabhängig voneinander und kennen einander
## nicht: Jede Tageszeit kommt mit jedem Wetter vor.[br][br]
## Entwurfsmuster: [b]Mediator[/b]. Die Klasse verbindet Katalog, Abwandlung,
## Sonne und Himmel, die einander nicht kennen. Die Klasse kennt keine
## Spiellogik; Sichtweiten und Trefferchancen ändern sich mit der Tageszeit
## nicht.

## Die Tageszeit beginnt, zu [param time] zu wechseln (oder gilt beim Start
## der Karte sofort).
signal time_of_day_changed(time: TimeOfDay)

## Gruppe, in der sich die Tageszeit anmeldet (siehe [method find_for]).
const GROUP: StringName = &"daytime_director"
## Eingabe-Aktion, die im Debug-Build zur nächsten Tageszeit wechselt (Taste
## in [code]InputSetup[/code]).
const NEXT_ACTION: StringName = &"next_daytime"

## Tageszeiten der Karte.
@export var catalog: TimeOfDayCatalog
## Abwandlung des Lichts. Ohne Angabe gelten die Vorgaben von
## [DaylightVariator].
@export var variator: DaylightVariator
## Kennung der Tageszeit beim Start. Leer heißt: würfeln.
@export var start_time: StringName = &""
## Startwert des Zufalls. 0 heißt: bei jedem Start anders. Mit einem festen
## Wert kommt immer dieselbe Tageszeit (Messläufe, Vergleichsbilder).
@export var fixed_seed: int = 0
## Dauer des Wechsels mit der Debug-Taste in Sekunden. Die Sonne wandert in
## dieser Zeit an ihren neuen Platz.
@export_range(0.0, 60.0) var debug_transition_seconds: float = 4.0

## Sonne der Karte oder [code]null[/code], solange keine gefunden ist.
var _sun: SunLight
## Himmel der Karte oder [code]null[/code] (dann wird nur die Sonne gestellt).
var _sky: SkyDirector
## Zufall für Tageszeit und Abwandlung.
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Aktuelle Tageszeit (während eines Wechsels schon die neue).
var _current: TimeOfDay
## Licht, das gerade gezeigt wird (während eines Wechsels ein Zwischenstand).
var _light: Daylight
## Ausgangslicht des laufenden Wechsels.
var _from: Daylight
## Ziellicht des laufenden Wechsels oder [code]null[/code].
var _to: Daylight
## Dauer des laufenden Wechsels in Sekunden.
var _duration: float = 0.0
## Bisher vergangene Zeit des laufenden Wechsels in Sekunden.
var _elapsed: float = 0.0
## Filter, mit dem die Tageszeit am Himmel angemeldet ist.
var _filter: DaylightFilter = DaylightFilter.new()
## Ob [method start] schon gelaufen ist.
var _started: bool = false


## Liefert die Tageszeit der Szene, in der [param node] steckt (oder
## [code]null[/code]).
static func find_for(node: Node) -> DaytimeDirector:
	if node == null or not node.is_inside_tree():
		return null
	return node.get_tree().get_first_node_in_group(GROUP) as DaytimeDirector


## Meldet sich an und stellt die Tageszeit ein, sobald die ganze Szene steht
## (Sonne und Himmel können in der Szene auch nach diesem Knoten kommen).
func _ready() -> void:
	add_to_group(GROUP)
	if fixed_seed != 0:
		_rng.seed = fixed_seed
	else:
		_rng.randomize()
	if variator == null:
		variator = DaylightVariator.new()
	start.call_deferred()


## Führt einen laufenden Wechsel weiter. Steht das Spiel auf Pause, steht
## auch die Sonne.
func _process(delta: float) -> void:
	advance(delta)


## Meldet den Filter beim Himmel wieder ab.
func _exit_tree() -> void:
	if is_instance_valid(_sky):
		_sky.remove_filter(_filter)
	_sky = null


## Wechselt im Debug-Build auf Tastendruck zur nächsten Tageszeit.
func _unhandled_input(event: InputEvent) -> void:
	if OS.is_debug_build() and InputMap.has_action(NEXT_ACTION) and event.is_action_pressed(NEXT_ACTION):
		skip_to_next(debug_transition_seconds)


## Sucht Sonne und Himmel und zeigt die Tageszeit des Starts. [method _ready]
## ruft das auf, sobald die Szene steht; ein zweiter Aufruf tut nichts. Ohne
## Sonne oder ohne Tageszeiten geschieht nichts.
func start() -> void:
	if _started:
		return
	_sun = SunLight.find_for(self)
	if _sun == null or catalog == null:
		return
	var first := catalog.find(start_time) if start_time != &"" else null
	if first == null or first.light == null:
		first = catalog.pick_start(_rng)
	if first == null:
		return
	_started = true
	_sky = SkyDirector.find_for(self)
	if _sky != null:
		_sky.add_filter(_filter)
	_show(first, 0.0)


## Rechnet [param delta] Sekunden weiter: Ein laufender Wechsel der Tageszeit
## rückt vor. [method _process] ruft das je Bild auf.
func advance(delta: float) -> void:
	if _to == null:
		return
	_elapsed += delta
	var weight := smoothstep(0.0, 1.0, clampf(_elapsed / _duration, 0.0, 1.0))
	_apply(_from.blended(_to, weight))
	if _elapsed >= _duration:
		_to = null


## Liefert die aktuelle Tageszeit (während eines Wechsels schon die neue)
## oder [code]null[/code] vor dem Start.
func get_time_of_day() -> TimeOfDay:
	return _current


## Liefert eine Kopie des Lichts, das gerade gezeigt wird, oder
## [code]null[/code] vor dem Start.
func get_light() -> Daylight:
	return _light.copy() if _light != null else null


## Liefert, ob gerade ein Wechsel der Tageszeit läuft.
func is_transitioning() -> bool:
	return _to != null


## Wechselt in [param seconds] Sekunden zur Tageszeit mit der Kennung
## [param id]. Liefert [code]false[/code], wenn es sie im Katalog nicht gibt
## oder die Tageszeit noch nicht gestartet ist.
func change_to(id: StringName, seconds: float) -> bool:
	if not _started:
		return false
	var time := catalog.find(id)
	if time == null or time.light == null:
		return false
	_show(time, seconds)
	return true


## Wechselt in [param seconds] Sekunden zur Tageszeit, die im Lauf des Tages
## auf die aktuelle folgt (nach dem Abend wieder der Morgen).
func skip_to_next(seconds: float) -> void:
	if not _started:
		return
	_show(catalog.next_after(_current), seconds)


## Macht [param time] zur aktuellen Tageszeit und lässt ihr abgewandeltes
## Licht in [param seconds] Sekunden einblenden (0 oder weniger: sofort).
func _show(time: TimeOfDay, seconds: float) -> void:
	_current = time
	var target := variator.varied(time.light, _rng)
	if seconds <= 0.0 or _light == null:
		_to = null
		_apply(target)
	else:
		_from = _light.copy()
		_to = target
		_duration = seconds
		_elapsed = 0.0
	time_of_day_changed.emit(time)


## Zeigt [param light]: stellt die Sonne und gibt die Faktoren für Dunst und
## Aufhelllicht an den Himmel.
func _apply(light: Daylight) -> void:
	_light = light
	if is_instance_valid(_sun):
		_sun.set_sky_position(light.sun_elevation, light.sun_azimuth)
		_sun.light_color = light.sun_color
		_sun.light_energy = light.sun_energy
		_sun.shadow_opacity = light.shadow_opacity
	_filter.set_light(light)
	if is_instance_valid(_sky):
		_sky.refresh()
