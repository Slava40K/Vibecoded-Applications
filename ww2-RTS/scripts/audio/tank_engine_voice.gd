class_name TankEngineVoice
extends Node3D
## Der laufende Motor eines Panzers: drei Dauerschleifen (Leerlauf, Fahrt,
## Ketten) an einem Punkt in der Welt.
##
## Zuständig: Agent "Audio-Design". Die Stimme kennt keinen [Tank]; der
## [TankEngineMonitor] liest den Panzer und reicht Position, Tempo und
## Drehung weiter ([method follow]). Lautstärke und Tonhöhe rechnet das
## [EngineSoundModel] aus, das [EngineSoundProfile] gibt den Klang des Typs vor.
## Die Entfernung zum Ohr dämpft Godot über [AudioStreamPlayer3D] (Werte aus
## dem [SoundCue] der Schleife).
##
## Zustände: Einblenden beim Start ([constant FADE_IN]), Laufen, Abwürgen
## ([method shut_down]): Der Motor wird über [constant FADE_OUT] leiser und
## tiefer, danach meldet [method is_finished] das Ende.

## Einblendzeit in Sekunden, damit ein Motor nicht hart einsetzt.
const FADE_IN: float = 0.4
## Auslaufzeit in Sekunden beim Abwürgen (Panzer zerstört oder außer Hörweite).
const FADE_OUT: float = 1.5
## Tonhöhe am Ende des Auslaufens (Anteil der Tonhöhe beim Abwürgen).
const STALL_PITCH: float = 0.6
## Lage des Motors im Panzer (m): hinten auf dem Motordeck. Modelle schauen nach −Z.
const ENGINE_OFFSET: Vector3 = Vector3(0.0, 1.4, 1.6)
## Leiser als das hier gilt als stumm (dB).
const SILENT_DB: float = -80.0

## Rechenmodell der Drehzahl.
var _model: EngineSoundModel = EngineSoundModel.new()
## Klangbild des Panzertyps.
var _profile: EngineSoundProfile
## Abspieler der Schichten.
var _idle: AudioStreamPlayer3D
var _drive: AudioStreamPlayer3D
var _tracks: AudioStreamPlayer3D
## Grundlautstärke (dB) jedes Abspielers aus seinem Cue.
var _base_db: Dictionary[AudioStreamPlayer3D, float] = {}
## Eigene Verstimmung dieses Motors (Faktor), damit zwei Panzer nie gleich klingen.
var _detune: float = 1.0
## Anteil der Einblendung (0 bis 1).
var _fade_in: float = 0.0
## Verbleibender Anteil beim Abwürgen (1 = gerade begonnen, 0 = aus); -1 = läuft.
var _fade_out: float = -1.0


## Richtet die Stimme ein. [param idle_cue], [param drive_cue] und
## [param tracks_cue] sind die Schleifen aus der Bibliothek, [param detune]
## die eigene Verstimmung (z. B. 0,97 bis 1,03).
func setup(profile: EngineSoundProfile, idle_cue: SoundCue, drive_cue: SoundCue, tracks_cue: SoundCue, detune: float = 1.0) -> void:
	_profile = profile
	_detune = detune
	_idle = _make_player("Idle", idle_cue)
	_drive = _make_player("Drive", drive_cue)
	_tracks = _make_player("Tracks", tracks_cue)


## Startet alle Schleifen an zufälligen Stellen (sonst laufen mehrere Panzer
## im Gleichtakt) und setzt den Motor auf [param speed_fraction].
func start(speed_fraction: float = 0.0, rng: RandomNumberGenerator = null) -> void:
	_model.reset(speed_fraction)
	for player: AudioStreamPlayer3D in [_idle, _drive, _tracks]:
		var length := player.stream.get_length() if player.stream else 0.0
		var offset := (rng.randf() if rng else randf()) * length
		player.play(offset)
	_apply()


## Ein Schritt von [param delta] Sekunden: Der Motor sitzt bei
## [param engine_position] und läuft mit [param speed_fraction] (Anteil am
## Höchsttempo) und [param turn_fraction] (Anteil an der höchsten Drehrate).
func follow(engine_position: Vector3, speed_fraction: float, turn_fraction: float, delta: float) -> void:
	global_position = engine_position
	if _fade_out >= 0.0:
		return
	_model.update(speed_fraction, turn_fraction, delta)
	_fade_in = minf(1.0, _fade_in + delta / FADE_IN)
	_apply()


## Würgt den Motor ab: Er wird leiser und tiefer, bis [method is_finished].
func shut_down() -> void:
	if _fade_out < 0.0:
		_fade_out = 1.0


## Lässt das Abwürgen um [param delta] Sekunden fortschreiten.
func step_shut_down(delta: float) -> void:
	if _fade_out < 0.0:
		return
	_fade_out = maxf(0.0, _fade_out - delta / FADE_OUT)
	_apply()
	if _fade_out <= 0.0:
		stop()


## Stoppt alle Schleifen sofort.
func stop() -> void:
	for player: AudioStreamPlayer3D in [_idle, _drive, _tracks]:
		if player:
			player.stop()
	_fade_out = 0.0


## Liefert [code]true[/code], solange der Motor abgewürgt wird oder aus ist.
func is_shutting_down() -> bool:
	return _fade_out >= 0.0


## Liefert [code]true[/code], wenn der Motor ganz aus ist.
func is_finished() -> bool:
	return _fade_out == 0.0


## Liefert das Rechenmodell (für Tests und Fehlersuche).
func get_model() -> EngineSoundModel:
	return _model


## Liefert den Abspieler der Leerlaufschicht (für Tests).
func get_idle_player() -> AudioStreamPlayer3D:
	return _idle


## Liefert den Abspieler der Fahrschicht (für Tests).
func get_drive_player() -> AudioStreamPlayer3D:
	return _drive


## Liefert den Abspieler des Kettenrasselns (für Tests).
func get_tracks_player() -> AudioStreamPlayer3D:
	return _tracks


## Legt einen Abspieler für [param cue] an.
func _make_player(player_name: String, cue: SoundCue) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.name = player_name
	player.panning_strength = 1.0
	player.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	cue.configure_3d(player)
	_base_db[player] = cue.volume_db
	add_child(player)
	return player


## Überträgt Lautstärke und Tonhöhe des Modells auf die Abspieler.
func _apply() -> void:
	var fade := _fade_in
	var stall := 1.0
	if _fade_out >= 0.0:
		fade *= _fade_out
		stall = lerpf(STALL_PITCH, 1.0, _fade_out)
	var rpm := _model.get_rpm()
	var engine_db := _profile.engine_db + _model.get_load_db()
	_set_layer(_idle, _model.get_idle_gain() * fade, engine_db, _lerp(_profile.idle_pitch, rpm) * _detune * stall)
	_set_layer(_drive, _model.get_drive_gain() * fade, engine_db, _lerp(_profile.drive_pitch, rpm) * _detune * stall)
	_set_layer(_tracks, _model.get_tracks_gain() * fade, _profile.tracks_db, _lerp(_profile.tracks_pitch, _model.get_track_motion()))


## Setzt [param player] auf die lineare Lautstärke [param gain] plus
## [param extra_db] und die Tonhöhe [param pitch].
func _set_layer(player: AudioStreamPlayer3D, gain: float, extra_db: float, pitch: float) -> void:
	player.volume_db = maxf(SILENT_DB, _base_db[player] + extra_db + linear_to_db(maxf(gain, 0.00001)))
	player.pitch_scale = maxf(0.05, pitch)


## Liefert den Wert zwischen [code]range.x[/code] und [code]range.y[/code] bei [param weight].
static func _lerp(range_xy: Vector2, weight: float) -> float:
	return lerpf(range_xy.x, range_xy.y, weight)
