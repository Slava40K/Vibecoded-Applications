extends "res://tests/framework/test_case.gd"
## Motorklang der Panzer ohne Szene: Drehzahlmodell, Klangprofile je Typ,
## Voreinstellungen der Schleifen, Bus und Schleifenmarken der Dateien.
## Auftrag vom 21.12.2026: Panzer schlichen fast stumm über die Karte.


## Lässt [param model] [param seconds] lang mit festen Werten in 60 Schritten je Sekunde laufen.
func _run(model: EngineSoundModel, speed: float, turn: float, seconds: float) -> void:
	for i in int(seconds * 60.0):
		model.update(speed, turn, 1.0 / 60.0)


# ================================================================ EngineSoundModel

func test_model_starts_in_idle() -> void:
	var model := EngineSoundModel.new()
	assert_eq(model.get_rpm(), 0.0, "Leerlauf")
	assert_eq(model.get_track_motion(), 0.0, "Ketten stehen")
	assert_almost(model.get_idle_gain(), 1.0, 0.0001, "nur Leerlaufschicht")
	assert_almost(model.get_drive_gain(), 0.0, 0.0001, "keine Fahrschicht")
	assert_almost(model.get_tracks_gain(), 0.0, 0.0001, "kein Rasseln")
	assert_almost(model.get_load_db(), 0.0, 0.0001, "kein Lastzuschlag")


func test_model_standing_tank_stays_idle() -> void:
	var model := EngineSoundModel.new()
	_run(model, 0.0, 0.0, 3.0)
	assert_eq(model.get_rpm(), 0.0, "Stillstand bleibt Leerlauf")


func test_model_rpm_rises_gradually_not_instantly() -> void:
	var model := EngineSoundModel.new()
	model.update(1.0, 0.0, 1.0 / 60.0)
	assert_between(model.get_rpm(), 0.001, 0.05, "ein Bild Vollgas dreht kaum hoch")
	_run(model, 1.0, 0.0, 2.0)
	assert_almost(model.get_rpm(), 1.0, 0.001, "nach 2 s Volllast")
	assert_almost(model.get_drive_gain(), 1.0, 0.0001, "nur Fahrschicht")
	assert_almost(model.get_idle_gain(), 0.0, 0.0001, "Leerlauf ausgeblendet")
	assert_almost(model.get_load_db(), EngineSoundModel.FULL_LOAD_DB, 0.01, "voller Lastzuschlag")


func test_model_rpm_falls_slower_than_it_rises() -> void:
	var up := EngineSoundModel.new()
	_run(up, 1.0, 0.0, 0.5)
	var risen := up.get_rpm()
	var down := EngineSoundModel.new()
	down.reset(1.0)
	_run(down, 0.0, 0.0, 0.5)
	assert_true(1.0 - down.get_rpm() < risen, "Auslaufen (%.2f) langsamer als Hochdrehen (%.2f)" % [1.0 - down.get_rpm(), risen])
	_run(down, 0.0, 0.0, 3.0)
	assert_eq(down.get_rpm(), 0.0, "zurück im Leerlauf")


func test_model_accelerating_revs_above_speed() -> void:
	var model := EngineSoundModel.new()
	var speed := 0.0
	for i in 60:  # 1 s lang gleichmäßig auf 30 % beschleunigen
		speed += 0.3 / 60.0
		model.update(speed, 0.0, 1.0 / 60.0)
	var while_accelerating := model.get_rpm()
	var cruising := EngineSoundModel.new()
	cruising.reset(0.3)
	_run(cruising, 0.3, 0.0, 2.0)
	assert_almost(cruising.get_rpm(), 0.3, 0.001, "gleichmäßige Fahrt: Drehzahl = Tempo")
	assert_true(while_accelerating > 0.3, "beim Gasgeben dreht der Motor über das Tempo (%.2f)" % while_accelerating)


func test_model_turning_on_the_spot_loads_engine_and_tracks() -> void:
	var model := EngineSoundModel.new()
	_run(model, 0.0, 1.0, 3.0)
	assert_almost(model.get_rpm(), EngineSoundModel.TURN_LOAD, 0.001, "Drehen auf der Stelle ist Last")
	assert_almost(model.get_track_motion(), EngineSoundModel.TURN_MOTION, 0.001, "Ketten laufen beim Drehen")
	assert_true(model.get_tracks_gain() > 0.5, "Rasseln deutlich hörbar")


func test_model_clamps_inputs() -> void:
	var model := EngineSoundModel.new()
	_run(model, 5.0, 3.0, 3.0)
	assert_almost(model.get_rpm(), 1.0, 0.0001, "nicht über Volllast")
	assert_almost(model.get_track_motion(), 1.0, 0.0001, "nicht über Höchsttempo")
	var reverse := EngineSoundModel.new()
	_run(reverse, -0.5, 0.0, 3.0)
	assert_almost(reverse.get_rpm(), 0.5, 0.001, "Rückwärtsfahrt zählt wie Vorwärtsfahrt")


func test_model_ignores_zero_delta() -> void:
	var model := EngineSoundModel.new()
	model.update(1.0, 1.0, 0.0)
	assert_eq(model.get_rpm(), 0.0, "ohne Zeit keine Änderung")


func test_model_crossfade_keeps_power() -> void:
	var model := EngineSoundModel.new()
	for speed in [0.0, 0.2, 0.35, 0.5, 0.8, 1.0]:
		model.reset(speed)
		var power := pow(model.get_idle_gain(), 2) + pow(model.get_drive_gain(), 2)
		assert_almost(power, 1.0, 0.0001, "gleiche Leistung bei Drehzahl %.2f" % speed)


func test_model_reset_sets_running_state() -> void:
	var model := EngineSoundModel.new()
	model.reset(0.7)
	assert_almost(model.get_rpm(), 0.7, 0.0001, "Drehzahl übernommen")
	assert_almost(model.get_track_motion(), 0.7, 0.0001, "Kettenlauf übernommen")
	model.update(0.7, 0.0, 1.0 / 60.0)
	assert_almost(model.get_rpm(), 0.7, 0.0001, "kein Gasstoß nach dem Übernehmen")


# ================================================================ EngineSoundProfile

func test_profile_engine_per_tank_kind() -> void:
	var t34 := EngineSoundProfile.for_kind(TankBlueprint.Kind.T34)
	assert_eq(t34.idle_id, &"vehicles/engine/v2/idle", "T-34: Diesel V-2")
	assert_eq(t34.drive_id, &"vehicles/engine/v2/drive", "T-34: Diesel V-2")
	for kind: TankBlueprint.Kind in [TankBlueprint.Kind.PANZER_3, TankBlueprint.Kind.PANZER_4]:
		var profile := EngineSoundProfile.for_kind(kind)
		assert_eq(profile.idle_id, &"vehicles/engine/maybach/idle", "Panzer III/IV: Maybach")
		assert_eq(profile.drive_id, &"vehicles/engine/maybach/drive", "Panzer III/IV: Maybach")
		assert_eq(profile.tracks_id, &"vehicles/tracks", "Ketten")


func test_profile_is_shared_flyweight() -> void:
	assert_true(EngineSoundProfile.for_kind(TankBlueprint.Kind.T34) == EngineSoundProfile.for_kind(TankBlueprint.Kind.T34), "dasselbe Objekt")
	assert_true(EngineSoundProfile.for_kind(TankBlueprint.Kind.T34) != EngineSoundProfile.for_kind(TankBlueprint.Kind.PANZER_4), "je Typ eigenes Profil")


func test_profile_pitch_ranges_are_sane() -> void:
	for kind: TankBlueprint.Kind in TankBlueprint.Kind.values():
		var p := EngineSoundProfile.for_kind(kind)
		for range_xy: Vector2 in [p.idle_pitch, p.drive_pitch, p.tracks_pitch]:
			assert_between(range_xy.x, 0.3, 1.2, "Tonhöhe unten (Typ %d)" % kind)
			assert_between(range_xy.y, 1.0, 2.0, "Tonhöhe oben (Typ %d)" % kind)
			assert_true(range_xy.y > range_xy.x, "höher mit mehr Drehzahl (Typ %d)" % kind)
		assert_eq(p.get_cue_ids().size(), 3, "drei Schichten")


func test_profile_cues_exist_in_the_library() -> void:
	for kind: TankBlueprint.Kind in TankBlueprint.Kind.values():
		for id in EngineSoundProfile.for_kind(kind).get_cue_ids():
			assert_true(AudioService.has_sound(id), "Schleife geladen: %s" % id)


# ================================================================ Voreinstellungen, Bus, Dateien

func _library() -> SoundLibrary:
	return SoundCuePresets.configure(SoundLibraryBuilder.new().set_root("res://assets/audio/vehicles")).build()


func test_vehicle_bus_exists() -> void:
	assert_eq(AudioBuses.VEHICLES, &"Fahrzeuge", "Name des Busses")
	assert_true(AudioBuses.exists(AudioBuses.VEHICLES), "Bus im Layout")
	var index := AudioServer.get_bus_index(AudioBuses.VEHICLES)
	assert_eq(AudioServer.get_bus_send(index), AudioBuses.MASTER, "geht direkt an Master (nicht durch den Waffen-Kompressor)")


func test_vehicle_presets() -> void:
	var builder := SoundCuePresets.configure(SoundLibraryBuilder.new())
	var engine: SoundCue = builder._find_preset("vehicles/engine/v2/idle")
	var tracks: SoundCue = builder._find_preset("vehicles/tracks")
	for cue: SoundCue in [engine, tracks]:
		assert_eq(cue.bus, AudioBuses.VEHICLES, "Fahrzeug-Bus")
		assert_true(cue.positional, "räumlich")
		assert_eq(cue.random_pitch, 1.0, "kein Zufall in der Tonhöhe (führt die Motorstimme)")
		assert_eq(cue.random_volume_db, 0.0, "kein Zufall in der Lautstärke")
		assert_true(cue.max_distance >= 300.0, "weit hörbar")
	assert_true(engine.unit_size >= 15.0, "Motor trägt weit (unit_size %.0f)" % engine.unit_size)
	assert_true(engine.volume_db >= 0.0, "Motor nicht leiser als 0 dB")
	assert_true(engine.distance_cutoff_hz < 20000.0, "Ferne dämpft die Höhen")


func test_engine_loops_are_looping_streams() -> void:
	var library := _library()
	assert_eq(library.size(), 5, "4 Motorschleifen und Ketten: %s" % [library.get_ids()])
	for id in library.get_ids():
		var randomizer := library.get_cue(id).stream as AudioStreamRandomizer
		assert_not_null(randomizer, "Varianten-Hülle: %s" % id)
		if randomizer == null:
			continue
		for i in randomizer.streams_count:
			var wav := randomizer.get_stream(i) as AudioStreamWAV
			assert_not_null(wav, "WAV: %s" % id)
			if wav:
				assert_ne(wav.loop_mode, AudioStreamWAV.LOOP_DISABLED, "Schleife gesetzt: %s" % id)
				assert_between(wav.get_length(), 2.0, 10.0, "Länge der Schleife: %s" % id)
