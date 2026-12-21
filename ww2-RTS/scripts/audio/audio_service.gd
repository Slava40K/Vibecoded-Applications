class_name AudioFacade
extends Node
## Autoload "AudioService": zentrale Anlaufstelle für alle Klänge des Spiels.
##
## Die Klasse heißt [code]AudioFacade[/code], der Autoload [code]AudioService[/code]
## (Godot erlaubt nicht denselben Namen für beides). Aufruf von überall:
## [code]AudioService.play_at(&"impacts/wood", position)[/code].
##
## Zuständig: Agent "Audio-Design". Entwurfsmuster:
## - [b]Singleton[/b] (Autoload) und [b]Facade[/b]: Andere Systeme rufen nur
##   [method play_at], [method play_layered], [method play_ui] oder
##   [method set_bus_volume]; Pool, Bibliothek und Ausbreitung bleiben verborgen.
## - [b]Observer[/b]: Über den [GameEventSoundMapper] hört der Dienst auf
##   [code]GameEvents[/code]. Die Spiellogik muss Audio nicht kennen.
## - [b]Strategy[/b]: Die Schallausbreitung ist austauschbar
##   ([method set_propagation]).
##
## Bausteine (Kindknoten bzw. Objekte):
## [br]- [SoundLibrary] aus [code]res://assets/audio/[/code] ([SoundLibraryBuilder], [SoundCuePresets])
## [br]- [VoicePool] mit begrenzter Stimmenzahl
## [br]- [ListenerRig] als Ohr nahe dem Boden
## [br]- [FootstepMonitor] für Schritte
## [br]- [TankEngineMonitor] für Motoren und Ketten der Panzer (Dauerschleifen)
## [br]- [AmbiencePlayer] für den Umgebungsteppich
## [br]- [DelayedSoundQueue] für die Schalllaufzeit
## [br]- [OcclusionProbe]: Klänge hinter Wänden laufen über den Bus [constant AudioBuses.MUFFLED]
## [br]- [AudioTestBench] (nur in Debug-Builds): F9 Probeschüsse, F10 übrige Klänge

## Wurzelordner der Sounds.
const AUDIO_ROOT: String = "res://assets/audio"
## Cue des Umgebungsteppichs, der beim Start einblendet. Leer = kein Teppich
## (Wind am 19.12.2026 auf Wunsch des Nutzers entfernt).
const AMBIENCE_ID: StringName = &""
## Verzögerungen unter diesem Wert in Sekunden werden sofort gespielt.
const MIN_DELAY: float = 0.02

## Alle geladenen Cues.
var _library: SoundLibrary
## Abspieler-Vorrat.
var _pool: VoicePool
## Ohr des Spielers.
var _listener: ListenerRig
## Aktuelle Schallausbreitung.
var _propagation: SoundPropagation = AcousticPropagation.new()
## Übersetzer der Spielereignisse.
var _mapper: GameEventSoundMapper
## Umgebungsteppich.
var _ambience: AmbiencePlayer
## Motoren der Panzer.
var _engines: TankEngineMonitor
## Prüft, ob Gelände oder Gebäude zwischen Klang und Ohr liegen.
var _occlusion: OcclusionProbe = OcclusionProbe.new()
## Klänge, die wegen der Schalllaufzeit später starten.
var _delayed: DelayedSoundQueue = DelayedSoundQueue.new()
## Kennung → Zeitpunkt (ms) des letzten Abspielens, für [member SoundCue.min_interval].
var _last_played: Dictionary[StringName, int] = {}


## Baut Bibliothek und Bausteine auf und meldet sich am Ereignisbus an.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_library = SoundCuePresets.configure(SoundLibraryBuilder.new().set_root(AUDIO_ROOT)).build()
	_pool = _add(VoicePool.new(), "VoicePool") as VoicePool
	_listener = _add(ListenerRig.new(), "ListenerRig") as ListenerRig
	var footsteps := _add(FootstepMonitor.new(), "FootstepMonitor") as FootstepMonitor
	footsteps.setup(self)
	_engines = _add(TankEngineMonitor.new(), "TankEngineMonitor") as TankEngineMonitor
	_engines.setup(self, _library)
	_ambience = _add(AmbiencePlayer.new(), "Ambience") as AmbiencePlayer
	_mapper = GameEventSoundMapper.new(self)
	var connected := _mapper.bind(get_node(^"/root/GameEvents"))
	if OS.is_debug_build():
		var bench := _add(AudioTestBench.new(), "AudioTestBench") as AudioTestBench
		bench.setup(self)
	print("AudioService: %d Sounds geladen, Ereignisse: %s" % [_library.size(), ", ".join(connected) if not connected.is_empty() else "noch keine"])
	if not AMBIENCE_ID.is_empty():
		_ambience.start.call_deferred(_library.get_cue(AMBIENCE_ID))


## Startet jedes Bild die fälligen verzögerten Klänge.
func _process(_delta: float) -> void:
	for entry in _delayed.pop_due():
		_pool.play_3d(entry.cue, entry.position, entry.extra_db, entry.bus_override)


## Gibt beim Beenden alle Klänge und Ressourcen frei, damit Godot keine
## festgehaltenen Streams meldet ("ObjectDB instances leaked at exit").
func _exit_tree() -> void:
	_delayed.clear()
	if _pool:
		_pool.release_all()
	if _engines:
		_engines.release_all()
	if _ambience:
		_ambience.stop()
		_ambience.stream = null
	_library = SoundLibrary.new()
	_last_played.clear()


## Spielt den Cue [param id] an [param position], verzögert nach Entfernung zum Ohr.
## [param extra_db] wird zur Lautstärke addiert. Unbekannte Kennungen werden ignoriert.
func play_at(id: StringName, position: Vector3, extra_db: float = 0.0) -> void:
	var cue := _take(id)
	if cue == null:
		return
	if not cue.positional:
		_pool.play_2d(cue, extra_db)
		return
	var distance := position.distance_to(get_listener_position())
	_schedule(cue, position, extra_db, _propagation.get_delay(distance))


## Spielt einen Klang aus naher Schicht [param near_id] und ferner Schicht
## [param far_id] an [param position]. Die Ausbreitung bestimmt, wie stark
## jede Schicht klingt und wie spät der Schall ankommt. [param extra_db]
## gilt für beide Schichten (z. B. größere Explosionen).
func play_layered(near_id: StringName, far_id: StringName, position: Vector3, extra_db: float = 0.0) -> void:
	var distance := position.distance_to(get_listener_position())
	var delay := _propagation.get_delay(distance)
	var near_db := _propagation.get_near_gain_db(distance) + extra_db
	var far_db := _propagation.get_far_gain_db(distance) + extra_db
	if near_db > SoundPropagation.SILENT_DB + extra_db:
		var near := _take(near_id)
		if near:
			_schedule(near, position, near_db, delay)
	if far_db > SoundPropagation.SILENT_DB + extra_db:
		var far := _take(far_id)
		if far:
			_schedule(far, position, far_db, delay)


## Beendet alle Klänge in der Welt und verwirft verzögerte (z. B. am Rundenende).
## Auch die Panzermotoren gehen bis zum nächsten Szenenwechsel aus.
## Klänge ohne Position (Oberfläche, Musik) laufen weiter.
func stop_combat_sounds() -> void:
	_delayed.clear()
	_pool.stop_all_3d()
	if _engines:
		_engines.silence()


## Spielt den Cue [param id] ohne Position (Oberfläche).
func play_ui(id: StringName) -> void:
	var cue := _take(id)
	if cue:
		_pool.play_2d(cue)


## Liefert [code]true[/code], wenn ein Cue mit der Kennung [param id] geladen ist.
func has_sound(id: StringName) -> bool:
	return _library.has_cue(id)


## Liefert alle geladenen Kennungen (für Tests und Fehlersuche).
func get_sound_ids() -> Array[StringName]:
	return _library.get_ids()


## Liefert die Position des Ohrs in der Welt.
func get_listener_position() -> Vector3:
	return _listener.get_hearing_position() if _listener else Vector3.ZERO


## Setzt die Lautstärke des Busses [param bus] linear (0 bis 1, siehe [AudioBuses]).
func set_bus_volume(bus: StringName, linear: float) -> void:
	AudioBuses.set_volume_linear(bus, linear)


## Tauscht die Schallausbreitung aus (Strategy), z. B. [InstantPropagation] für Tests.
func set_propagation(propagation: SoundPropagation) -> void:
	if propagation:
		_propagation = propagation


## Hängt [param node] mit Namen [param node_name] als Kind an und liefert ihn zurück.
func _add(node: Node, node_name: String) -> Node:
	node.name = node_name
	add_child(node)
	return node


## Liefert den Cue [param id], wenn er existiert und sein Mindestabstand
## abgelaufen ist; vermerkt dann den Abspielzeitpunkt. Sonst [code]null[/code].
func _take(id: StringName) -> SoundCue:
	var cue := _library.get_cue(id)
	if cue == null:
		return null
	var now := Time.get_ticks_msec()
	if cue.min_interval > 0.0 and now - _last_played.get(id, -100000) < int(cue.min_interval * 1000.0):
		return null
	_last_played[id] = now
	return cue


## Spielt [param cue] nach [param delay] Sekunden an [param position].
## Ist der Weg zum Ohr verdeckt, läuft der Klang gedämpft über [constant AudioBuses.MUFFLED].
## Die Verdeckung wird beim Auslösen geprüft, nicht erst beim verzögerten Start.
func _schedule(cue: SoundCue, position: Vector3, extra_db: float, delay: float) -> void:
	var bus := &""
	if cue.bus == AudioBuses.WEAPONS and _occlusion.is_occluded(get_viewport().world_3d, position, get_listener_position()):
		bus = AudioBuses.MUFFLED
	if delay < MIN_DELAY:
		_pool.play_3d(cue, position, extra_db, bus)
		return
	_delayed.push(cue, position, extra_db, delay, bus)
