class_name SkyDirector
extends WorldEnvironment
## Himmel der Karte (Graphics-Modelling): hält die aktuelle Stimmung, blendet
## zu einer neuen über und lässt die Wolken mit dem Wind ziehen.
##
## Die Szene [code]res://scenes/environment/sky.tscn[/code] trägt Umgebung,
## Himmel-Shader und Startstimmung; alle Karten und Vorschauszenen
## instanzieren sie als Knoten [code]WorldEnvironment[/code]. Die Richtung der
## Sonne kommt weiter aus [code]sun.tscn[/code]; der Shader liest sie selbst.
## [br][br]
## Entwurfsmuster: [b]Facade[/b] nach außen (ein Wettersystem ruft nur
## [method transition_to] oder [method set_mood] auf und kennt weder Shader
## noch Nebel) und [b]Observer[/b] nach innen (jede Änderung geht an alle
## [SkyMoodReceiver]).[br][br]
## Das Wetter der Karte ([WeatherDirector]) nutzt genau diese Schnittstelle:
## [codeblock]
## var sky := SkyDirector.find_for(self)
## sky.transition_to(load("res://assets/environment/moods/bedeckt.tres"), 120.0)
## [/codeblock]
## Die Klasse kennt keine Spiellogik. Sie arbeitet auf einer eigenen Kopie der
## Umgebung, die Ressource auf der Platte bleibt unverändert.

## Eine Überblendung hat ihre Zielstimmung [param mood] erreicht.
signal transition_finished(mood: SkyMood)

## Gruppe, in der sich der Himmel anmeldet (siehe [method find_for]).
const GROUP: StringName = &"sky_director"

## Stimmung beim Start der Karte. Ohne Angabe gelten die Vorgaben von
## [SkyMood].
@export var mood: SkyMood

## Stimmung, die gerade gezeigt wird (während einer Überblendung ein
## Zwischenstand).
var _current: SkyMood = SkyMood.new()
## Ausgangsstimmung der laufenden Überblendung.
var _from: SkyMood
## Zielstimmung der laufenden Überblendung oder [code]null[/code].
var _to: SkyMood
## Dauer der laufenden Überblendung in Sekunden.
var _duration: float = 0.0
## Bisher vergangene Zeit der laufenden Überblendung in Sekunden.
var _elapsed: float = 0.0
## Abnehmer, die jede Änderung der Stimmung bekommen.
var _receivers: Array[SkyMoodReceiver] = []
## Wolkenzug durch den Wind.
var _drift: CloudDrift = CloudDrift.new()


## Liefert den Himmel der Szene, in der [param node] steckt (oder
## [code]null[/code]).
static func find_for(node: Node) -> SkyDirector:
	if node == null or not node.is_inside_tree():
		return null
	return node.get_tree().get_first_node_in_group(GROUP) as SkyDirector


## Meldet sich an, übernimmt die Umgebung und zeigt die Startstimmung.
func _ready() -> void:
	add_to_group(GROUP)
	_adopt_environment()
	set_mood(mood if mood != null else SkyMood.new())


## Führt Überblendung und Wolkenzug weiter. Steht das Spiel auf Pause, stehen
## auch die Wolken.
func _process(delta: float) -> void:
	advance(delta)


## Rechnet [param delta] Sekunden weiter: Überblendung und Wolkenzug.
## [method _process] ruft das je Bild auf.
func advance(delta: float) -> void:
	if _to != null:
		_advance_transition(delta)
	_drift.advance(_current.wind, delta)
	_drift.publish()


## Liefert eine Kopie der Stimmung, die gerade gezeigt wird.
func get_mood() -> SkyMood:
	return _current.copy()


## Zeigt [param new_mood] sofort und bricht eine laufende Überblendung ab.
func set_mood(new_mood: SkyMood) -> void:
	_to = null
	_current = new_mood.copy()
	_notify()


## Blendet in [param seconds] Sekunden weich zu [param target] über. Eine
## laufende Überblendung wird vom aktuellen Zwischenstand aus fortgesetzt.
## Mit [param seconds] 0 oder weniger wechselt die Stimmung sofort.
func transition_to(target: SkyMood, seconds: float) -> void:
	if seconds <= 0.0:
		set_mood(target)
		transition_finished.emit(get_mood())
		return
	_from = _current.copy()
	_to = target.copy()
	_duration = seconds
	_elapsed = 0.0


## Liefert, ob gerade eine Überblendung läuft.
func is_transitioning() -> bool:
	return _to != null


## Liefert, wie weit der Wind die Wolken bisher verschoben hat (Meter).
func get_cloud_offset() -> Vector2:
	return _drift.get_offset()


## Versetzt Wolken und Wolkenschatten auf einen Schlag um [param offset]
## Meter (x nach Osten, y nach Süden). Das Wetter nutzt das beim Start der
## Karte, damit nicht jedes Mal dasselbe Wolkenbild am Himmel steht.
func shift_clouds(offset: Vector2) -> void:
	_drift.shift(offset)
	_drift.publish()


## Meldet einen weiteren Abnehmer an. Er bekommt sofort die aktuelle Stimmung
## und danach jede Änderung.
func add_receiver(receiver: SkyMoodReceiver) -> void:
	_receivers.append(receiver)
	receiver.apply(_current)


## Meldet einen Abnehmer wieder ab.
func remove_receiver(receiver: SkyMoodReceiver) -> void:
	_receivers.erase(receiver)


## Führt die laufende Überblendung um [param delta] Sekunden weiter.
func _advance_transition(delta: float) -> void:
	_elapsed += delta
	var weight := smoothstep(0.0, 1.0, clampf(_elapsed / _duration, 0.0, 1.0))
	_current = _from.blended(_to, weight)
	_notify()
	if _elapsed >= _duration:
		_to = null
		transition_finished.emit(get_mood())


## Gibt die aktuelle Stimmung an alle Abnehmer weiter.
func _notify() -> void:
	for receiver in _receivers:
		receiver.apply(_current)


## Legt eine eigene Kopie von Umgebung, Himmel und Himmelsmaterial an und
## meldet die Abnehmer dafür an. Fehlt die Umgebung oder ist der Himmel kein
## Shader-Material, bleiben nur die Wolkenschatten am Boden.
func _adopt_environment() -> void:
	_receivers.clear()
	_receivers.append(CloudShadowReceiver.new())
	if environment == null:
		return
	environment = environment.duplicate()
	_receivers.append(FogReceiver.new(environment))
	_receivers.append(AmbientReceiver.new(environment))
	if environment.sky == null:
		return
	environment.sky = environment.sky.duplicate()
	var material := environment.sky.sky_material as ShaderMaterial
	if material == null:
		return
	material = material.duplicate()
	environment.sky.sky_material = material
	_receivers.append(SkyShaderReceiver.new(material))
