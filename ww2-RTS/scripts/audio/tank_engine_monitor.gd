class_name TankEngineMonitor
extends Node
## Lässt die Motoren aller fahrbereiten Panzer in Hörweite laufen.
##
## Zuständig: Agent "Audio-Design". Wie der [FootstepMonitor] fragt dieser
## Knoten jedes Bild nur lesend ab, statt Signale zu verlangen: Szenengruppe
## [constant Tank.GROUP] → [method TankDrive.get_speed],
## [method TankDrive.get_mobility] (Höchsttempo, Drehrate),
## [member Tank.kind] und die Lage des Panzers. Er ändert nichts am Panzer und
## hängt keine Knoten an ihn.
##
## Je Panzer läuft eine [TankEngineVoice] mit dem [EngineSoundProfile] seines
## Typs (Objekt-Pool im Kleinen: höchstens [member max_voices] Motoren, die
## nächsten zuerst). Verlässt ein Panzer die Hörweite, wird er zerstört
## (verlässt dann die Gruppe) oder gelöscht, läuft sein Motor aus.
## [method silence] stoppt alle Motoren bis zum nächsten Szenenwechsel
## (Rundenende).

## Hörweite für Motoren in Metern.
@export var hearing_range: float = 300.0
## Höchstzahl gleichzeitig laufender Motoren.
@export var max_voices: int = 8
## Zuschlag (m) auf die Hörweite, bevor ein laufender Motor ausläuft
## (verhindert Flackern an der Grenze).
const RELEASE_MARGIN: float = 25.0
## Verstimmung eines Motors höchstens um diesen Anteil nach oben oder unten.
const DETUNE: float = 0.03

## Fassade (liefert das Ohr).
var _service: AudioFacade
## Bibliothek mit den Schleifen.
var _library: SoundLibrary
## Instanz-ID des Panzers → laufender Motor.
var _voices: Dictionary[int, TankEngineVoice] = {}
## Instanz-ID des Panzers → Drehwinkel (Bogenmaß) im letzten Bild.
var _last_yaw: Dictionary[int, float] = {}
## Auslaufende Motoren.
var _stopping: Array[TankEngineVoice] = []
## Instanz-ID der Szene, in der [method silence] gilt (0 = keine).
var _silenced_scene: int = 0
## Zufall für Verstimmung und Startstelle der Schleifen.
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


## Setzt Fassade und Bibliothek.
func setup(service: AudioFacade, library: SoundLibrary) -> void:
	_service = service
	_library = library


## Motoren halten an, wenn das Spiel pausiert.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_rng.randomize()


## Gleicht die laufenden Motoren mit den Panzern in Hörweite ab.
func _process(delta: float) -> void:
	step(delta)


## Ein Abgleich von [param delta] Sekunden (von [method _process] gerufen,
## in Tests direkt).
func step(delta: float) -> void:
	_step_stopping(delta)
	if _service == null or _library == null or _is_silenced():
		return
	var ear := _service.get_listener_position()
	var audible := _audible_tanks(ear)
	var wanted: Dictionary[int, bool] = {}
	for tank in audible:
		wanted[tank.get_instance_id()] = true
	for id: int in _voices.keys():
		if not wanted.has(id):
			_release(id)
	for tank in audible:
		_drive_voice(tank, delta)


## Stoppt alle Motoren sofort; bis zum nächsten Szenenwechsel bleiben sie aus.
func silence() -> void:
	var scene := get_tree().current_scene if is_inside_tree() else null
	_silenced_scene = scene.get_instance_id() if scene else -1
	release_all()


## Stoppt und entfernt alle Motoren sofort (z. B. beim Beenden).
func release_all() -> void:
	for voice: TankEngineVoice in _voices.values() + _stopping:
		voice.stop()
		voice.queue_free()
	_voices.clear()
	_stopping.clear()
	_last_yaw.clear()


## Anzahl der laufenden (nicht auslaufenden) Motoren.
func get_voice_count() -> int:
	return _voices.size()


## Liefert den laufenden Motor von [param tank] oder [code]null[/code].
func get_voice(tank: Tank) -> TankEngineVoice:
	return _voices.get(tank.get_instance_id(), null)


## Anzahl der auslaufenden Motoren.
func get_stopping_count() -> int:
	return _stopping.size()


## [code]true[/code], solange [method silence] für die aktuelle Szene gilt.
func _is_silenced() -> bool:
	if _silenced_scene == 0:
		return false
	var scene := get_tree().current_scene if is_inside_tree() else null
	var current := scene.get_instance_id() if scene else -1
	if current != _silenced_scene:
		_silenced_scene = 0
		return false
	return true


## Liefert die fahrbereiten Panzer in Hörweite von [param ear], die nächsten
## zuerst, höchstens [member max_voices]. Laufende Motoren dürfen bis
## [constant RELEASE_MARGIN] weiter weg sein.
func _audible_tanks(ear: Vector3) -> Array[Tank]:
	var found: Array[Tank] = []
	var distance: Dictionary[Tank, float] = {}
	if not is_inside_tree():
		return found
	for node in get_tree().get_nodes_in_group(Tank.GROUP):
		var tank := node as Tank
		if tank == null or not tank.is_alive() or tank.get_drive() == null or tank.is_queued_for_deletion():
			continue
		var d := tank.global_position.distance_to(ear)
		var limit := hearing_range + (RELEASE_MARGIN if _voices.has(tank.get_instance_id()) else 0.0)
		if d <= limit:
			found.append(tank)
			distance[tank] = d
	found.sort_custom(func(a: Tank, b: Tank) -> bool: return distance[a] < distance[b])
	return found.slice(0, max_voices)


## Lässt den Motor von [param tank] einen Schritt laufen; legt ihn bei Bedarf an.
func _drive_voice(tank: Tank, delta: float) -> void:
	var id := tank.get_instance_id()
	var drive := tank.get_drive()
	var mobility := drive.get_mobility()
	var speed_fraction := absf(drive.get_speed()) / maxf(mobility.max_speed, 0.1)
	var yaw := tank.global_rotation.y
	var turn_fraction := 0.0
	if _last_yaw.has(id) and delta > 0.0:
		var yaw_rate := absf(wrapf(yaw - _last_yaw[id], -PI, PI)) / delta
		turn_fraction = yaw_rate / maxf(deg_to_rad(mobility.turn_rate), 0.01)
	_last_yaw[id] = yaw
	var engine_position := tank.global_transform * TankEngineVoice.ENGINE_OFFSET
	var voice: TankEngineVoice = _voices.get(id, null)
	if voice == null:
		voice = _create_voice(tank)
		if voice == null:
			return
		_voices[id] = voice
		voice.global_position = engine_position
		voice.start(speed_fraction, _rng)
	voice.follow(engine_position, speed_fraction, turn_fraction, delta)


## Legt den Motor für [param tank] an. [code]null[/code], wenn eine Schleife fehlt.
func _create_voice(tank: Tank) -> TankEngineVoice:
	var profile := EngineSoundProfile.for_kind(tank.kind)
	var cues: Array[SoundCue] = []
	for id in profile.get_cue_ids():
		var cue := _library.get_cue(id)
		if cue == null:
			return null
		cues.append(cue)
	var voice := TankEngineVoice.new()
	voice.name = "Engine_%s" % tank.name
	add_child(voice)
	voice.setup(profile, cues[0], cues[1], cues[2], 1.0 + _rng.randf_range(-DETUNE, DETUNE))
	return voice


## Lässt den Motor des Panzers mit der Instanz-ID [param id] auslaufen.
func _release(id: int) -> void:
	var voice: TankEngineVoice = _voices[id]
	_voices.erase(id)
	_last_yaw.erase(id)
	voice.shut_down()
	_stopping.append(voice)


## Lässt die auslaufenden Motoren um [param delta] Sekunden weiterlaufen und
## entfernt die fertigen.
func _step_stopping(delta: float) -> void:
	for voice in _stopping.duplicate():
		voice.step_shut_down(delta)
		if voice.is_finished():
			_stopping.erase(voice)
			voice.queue_free()
