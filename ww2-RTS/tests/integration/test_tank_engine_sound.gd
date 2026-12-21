extends "res://tests/framework/integration_case.gd"
## Motorklang echter Panzer in der Testwelt: Motor läuft in Hörweite, folgt
## Tempo und Drehung, verstummt bei Zerstörung, Rundenende und außer Hörweite.
## Auftrag vom 21.12.2026: Panzer schlichen fast stumm über die Karte.

## Fassade mit verschiebbarem Ohr statt der Kamera.
class FakeService extends AudioFacade:
	var ear: Vector3 = Vector3.ZERO

	func get_listener_position() -> Vector3:
		return ear


## Bibliothek aller Sounds (einmal je Lauf geladen).
static var _shared_library: SoundLibrary

var _service: FakeService
var _monitor: TankEngineMonitor


func get_timeout_seconds() -> float:
	return 90.0


func before_each() -> void:
	await super.before_each()
	if _shared_library == null:
		_shared_library = SoundCuePresets.configure(SoundLibraryBuilder.new().set_root(AudioFacade.AUDIO_ROOT)).build()
	_service = FakeService.new()
	_monitor = TankEngineMonitor.new()
	_monitor.setup(_service, _shared_library)
	sandbox.add_child(_monitor)
	_monitor.set_process(false)  # Schritte gibt der Test vor


func after_each() -> void:
	_monitor.release_all()
	_service.free()
	await super.after_each()


func after_all() -> void:
	_shared_library = null


## Stellt einen Panzer des Typs [param kind] an [param at] (schaut nach −Z).
func _tank(kind: TankBlueprint.Kind, at: Vector3) -> Tank:
	var tank := Tank.create(kind, 0)
	tank.position = at
	sandbox.add_child(tank)
	return tank


## Lässt Physik und Überwachung [param seconds] lang gemeinsam laufen.
func _run(seconds: float) -> void:
	for i in int(seconds * 60.0):
		await get_tree().physics_frame
		_monitor.step(1.0 / 60.0)


func test_audio_service_runs_the_engine_monitor() -> void:
	assert_true(AudioService.has_node(^"TankEngineMonitor"), "Motorüberwachung im Audio-Dienst")


func test_idle_tank_in_range_has_a_running_engine() -> void:
	var tank := _tank(TankBlueprint.Kind.PANZER_4, Vector3(0, 0, -30))
	await wait_frames(2)
	await _run(0.6)
	var voice := _monitor.get_voice(tank)
	assert_not_null(voice, "Motor läuft")
	if voice == null:
		return
	for player: AudioStreamPlayer3D in [voice.get_idle_player(), voice.get_drive_player(), voice.get_tracks_player()]:
		assert_true(player.playing, "Schleife spielt: %s" % player.name)
		assert_eq(player.bus, AudioBuses.VEHICLES, "Fahrzeug-Bus: %s" % player.name)
	assert_true(voice.get_idle_player().volume_db > -6.0, "Leerlauf deutlich hörbar (%.1f dB)" % voice.get_idle_player().volume_db)
	assert_true(voice.get_tracks_player().volume_db < -40.0, "stehende Ketten rasseln nicht")
	assert_almost(voice.global_position, tank.global_transform * TankEngineVoice.ENGINE_OFFSET, 0.01, "Klang sitzt auf dem Motordeck")


func test_engine_sound_follows_the_tank_type() -> void:
	var t34 := _tank(TankBlueprint.Kind.T34, Vector3(-10, 0, -30))
	var p3 := _tank(TankBlueprint.Kind.PANZER_3, Vector3(10, 0, -30))
	await wait_frames(2)
	await _run(0.1)
	var v2_stream := _shared_library.get_cue(&"vehicles/engine/v2/idle").stream
	var maybach_stream := _shared_library.get_cue(&"vehicles/engine/maybach/idle").stream
	assert_eq(_monitor.get_voice(t34).get_idle_player().stream, v2_stream, "T-34 mit Diesel")
	assert_eq(_monitor.get_voice(p3).get_idle_player().stream, maybach_stream, "Panzer III mit Maybach")


func test_driving_tank_revs_up_and_rattles() -> void:
	var tank := _tank(TankBlueprint.Kind.T34, Vector3(0, 0, -20))
	await wait_frames(2)
	await _run(0.5)
	var voice := _monitor.get_voice(tank)
	var idle_pitch := voice.get_idle_player().pitch_scale
	var idle_tracks_db := voice.get_tracks_player().volume_db
	tank.order_move(Vector3(0, 0, -120))
	await _run(5.0)
	assert_true(tank.get_drive().is_moving(), "Panzer fährt")
	assert_true(voice.get_model().get_rpm() > 0.5, "Drehzahl gestiegen (%.2f)" % voice.get_model().get_rpm())
	assert_true(voice.get_drive_player().volume_db > voice.get_idle_player().volume_db, "Fahrschicht überwiegt")
	assert_true(voice.get_drive_player().pitch_scale > EngineSoundProfile.for_kind(tank.kind).drive_pitch.x, "Fahrschicht höher")
	assert_true(voice.get_idle_player().pitch_scale > idle_pitch, "Leerlaufschicht höher gezogen")
	assert_true(voice.get_tracks_player().volume_db > idle_tracks_db + 20.0, "Ketten rasseln (%.1f dB)" % voice.get_tracks_player().volume_db)
	tank.order_stop()
	await _run(5.0)
	assert_true(voice.get_model().get_rpm() < 0.1, "nach dem Halt zurück im Leerlauf (%.2f)" % voice.get_model().get_rpm())


func test_turning_on_the_spot_is_heard() -> void:
	var tank := _tank(TankBlueprint.Kind.PANZER_3, Vector3(0, 0, -20))
	await wait_frames(2)
	await _run(0.3)
	tank.order_move(tank.global_position + Vector3(0.0, 0.0, 0.3), Vector3(0, 0, 1))  # nur umdrehen
	await _run(1.5)
	var voice := _monitor.get_voice(tank)
	assert_true(voice.get_model().get_track_motion() > 0.2, "Ketten laufen beim Drehen (%.2f)" % voice.get_model().get_track_motion())
	assert_true(voice.get_model().get_rpm() > 0.2, "Motor arbeitet beim Drehen (%.2f)" % voice.get_model().get_rpm())


func test_tank_out_of_hearing_range_is_silent() -> void:
	_monitor.hearing_range = 100.0
	var far := _tank(TankBlueprint.Kind.PANZER_4, Vector3(0, 0, -150))
	await wait_frames(2)
	await _run(0.2)
	assert_null(_monitor.get_voice(far), "zu weit weg: kein Motor")
	_service.ear = Vector3(0, 0, -100)
	await _run(0.1)
	assert_not_null(_monitor.get_voice(far), "Ohr näher: Motor setzt ein")
	_service.ear = Vector3(0, 0, -150.0 + 100.0 + TankEngineMonitor.RELEASE_MARGIN * 0.5)
	await _run(0.1)
	assert_not_null(_monitor.get_voice(far), "knapp außerhalb: Motor läuft weiter (kein Flackern)")
	_service.ear = Vector3(0, 0, 100)
	await _run(0.1)
	assert_null(_monitor.get_voice(far), "weit weg: Motor läuft aus")
	assert_eq(_monitor.get_stopping_count(), 1, "auslaufend")
	await _run(TankEngineVoice.FADE_OUT + 0.2)
	assert_eq(_monitor.get_stopping_count(), 0, "ausgelaufen und entfernt")


func test_destroyed_tank_engine_dies() -> void:
	var tank := _tank(TankBlueprint.Kind.T34, Vector3(0, 0, -30))
	await wait_frames(2)
	await _run(0.3)
	var voice := _monitor.get_voice(tank)
	var pitch_before := voice.get_idle_player().pitch_scale
	tank.destroy()
	await _run(0.5)
	assert_null(_monitor.get_voice(tank), "Wrack hat keinen laufenden Motor")
	assert_true(voice.is_shutting_down(), "Motor wird abgewürgt")
	assert_true(voice.get_idle_player().pitch_scale < pitch_before, "und dabei tiefer")
	await _run(TankEngineVoice.FADE_OUT)
	assert_eq(_monitor.get_stopping_count(), 0, "danach ganz aus")
	assert_false(is_instance_valid(voice) and not voice.is_queued_for_deletion(), "Stimme entfernt")


func test_freed_tank_is_forgotten() -> void:
	var tank := _tank(TankBlueprint.Kind.PANZER_4, Vector3(0, 0, -30))
	await wait_frames(2)
	await _run(0.2)
	assert_eq(_monitor.get_voice_count(), 1, "ein Motor")
	tank.queue_free()
	await wait_frames(2)
	await _run(0.1)
	assert_eq(_monitor.get_voice_count(), 0, "gelöschter Panzer ohne Motor")


func test_voice_cap_prefers_nearest_tanks() -> void:
	_monitor.max_voices = 2
	var near := _tank(TankBlueprint.Kind.PANZER_3, Vector3(0, 0, -20))
	var middle := _tank(TankBlueprint.Kind.PANZER_4, Vector3(15, 0, -40))
	var far := _tank(TankBlueprint.Kind.T34, Vector3(-15, 0, -70))
	await wait_frames(2)
	await _run(0.1)
	assert_eq(_monitor.get_voice_count(), 2, "höchstens zwei Motoren")
	assert_not_null(_monitor.get_voice(near), "nächster Panzer hörbar")
	assert_not_null(_monitor.get_voice(middle), "zweitnächster hörbar")
	assert_null(_monitor.get_voice(far), "fernster stumm")


func test_two_tanks_do_not_run_in_lockstep() -> void:
	var a := _tank(TankBlueprint.Kind.PANZER_4, Vector3(-8, 0, -30))
	var b := _tank(TankBlueprint.Kind.PANZER_4, Vector3(8, 0, -30))
	await wait_frames(2)
	await _run(0.2)
	var pa := _monitor.get_voice(a).get_idle_player()
	var pb := _monitor.get_voice(b).get_idle_player()
	var same_spot := absf(pa.get_playback_position() - pb.get_playback_position()) < 0.01
	var same_pitch := absf(pa.pitch_scale - pb.pitch_scale) < 0.0001
	assert_false(same_spot and same_pitch, "eigene Startstelle und Verstimmung je Motor")


func test_silence_stops_engines_until_scene_changes() -> void:
	var tank := _tank(TankBlueprint.Kind.PANZER_4, Vector3(0, 0, -30))
	await wait_frames(2)
	await _run(0.2)
	_monitor.silence()
	await _run(0.3)
	assert_eq(_monitor.get_voice_count(), 0, "Rundenende: alle Motoren aus")
	assert_null(_monitor.get_voice(tank), "kein Neustart in derselben Szene")
	_monitor._silenced_scene = -12345  # wie nach einem Szenenwechsel
	await _run(0.1)
	assert_not_null(_monitor.get_voice(tank), "neue Szene: Motoren laufen wieder")


func test_monitor_without_service_is_safe() -> void:
	var bare := TankEngineMonitor.new()
	sandbox.add_child(bare)
	_tank(TankBlueprint.Kind.T34, Vector3(0, 0, -10))
	await wait_frames(2)
	bare.step(1.0 / 60.0)
	assert_eq(bare.get_voice_count(), 0, "ohne Fassade kein Motor, kein Fehler")
	var empty := TankEngineMonitor.new()
	empty.setup(_service, SoundLibrary.new())
	sandbox.add_child(empty)
	empty.step(1.0 / 60.0)
	assert_eq(empty.get_voice_count(), 0, "ohne Schleifen kein Motor, kein Fehler")
