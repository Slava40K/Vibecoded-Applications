extends "res://tests/framework/test_case.gd"
## Block F: Audio-Logik ohne Tonausgabe (Warteschlange, Schallausbreitung,
## Bibliothek, Stimmenvorrat, Ereignis-Zuordnung).

## Ereignisquelle mit nur zwei der acht erwarteten Signale.
class PartialEvents extends RefCounted:
	signal shot_fired(weapon_id: StringName, muzzle: Vector3, direction: Vector3, faction: int)
	signal order_issued(kind: StringName, faction: int, position: Vector3)


## Fassade, die Aufrufe mitschreibt statt zu spielen.
class FakeService extends AudioFacade:
	var calls: Array = []
	var ear: Vector3 = Vector3.ZERO
	var known: Array[StringName] = []

	func play_at(id: StringName, position: Vector3, _extra_db: float = 0.0) -> void:
		calls.append([&"at", id, position])

	func play_layered(near_id: StringName, far_id: StringName, position: Vector3, _extra_db: float = 0.0) -> void:
		calls.append([&"layered", near_id, far_id, position])

	func has_sound(id: StringName) -> bool:
		return known.has(id)

	func get_listener_position() -> Vector3:
		return ear


var _service: FakeService


func before_each() -> void:
	_service = FakeService.new()


func after_each() -> void:
	_service.free()


func _cue(priority: int = 0) -> SoundCue:
	var cue := SoundCue.new()
	var wav := AudioStreamWAV.new()
	wav.data = PackedByteArray()
	wav.data.resize(44100)
	wav.mix_rate = 44100
	cue.stream = wav
	cue.priority = priority
	return cue


# --- DelayedSoundQueue -------------------------------------------------------

func test_queue_starts_empty() -> void:
	var q := DelayedSoundQueue.new()
	assert_eq(q.size(), 0, "leer")
	assert_eq(q.pop_due().size(), 0, "nichts fällig")


func test_queue_pop_due_returns_only_due_in_order() -> void:
	var q := DelayedSoundQueue.new()
	var a := _cue()
	var b := _cue()
	var c := _cue()
	q.push(c, Vector3(3, 0, 0), -3.0, 60.0)
	q.push(b, Vector3(2, 0, 0), -2.0, 0.03)
	q.push(a, Vector3(1, 0, 0), -1.0, 0.0)
	assert_eq(q.size(), 3, "drei Einträge")
	OS.delay_msec(60)
	var due := q.pop_due()
	assert_eq(due.size(), 2, "zwei sind fällig")
	assert_eq(due[0].cue, a, "frühester zuerst")
	assert_eq(due[1].cue, b, "dann der zweite")
	assert_eq(due[0].position, Vector3(1, 0, 0), "Position bleibt erhalten")
	assert_almost(due[1].extra_db, -2.0, 0.001, "Pegel bleibt erhalten")
	assert_eq(q.size(), 1, "der späte wartet weiter")
	assert_eq(q.pop_due().size(), 0, "zweiter Abruf: nichts Neues")


func test_queue_same_delay_keeps_push_order() -> void:
	var q := DelayedSoundQueue.new()
	var cues: Array[SoundCue] = [_cue(), _cue(), _cue()]
	for cue in cues:
		q.push(cue, Vector3.ZERO, 0.0, 0.0)
	OS.delay_msec(5)
	var due := q.pop_due()
	assert_eq(due.size(), 3, "alle fällig")
	for i in 3:
		assert_eq(due[i].cue, cues[i], "Reihenfolge wie eingefügt (%d)" % i)


func test_queue_clear() -> void:
	var q := DelayedSoundQueue.new()
	q.push(_cue(), Vector3.ZERO, 0.0, 10.0)
	q.push(_cue(), Vector3.ZERO, 0.0, 0.0)
	q.clear()
	assert_eq(q.size(), 0, "clear leert die Schlange")
	assert_eq(q.pop_due().size(), 0, "nichts mehr fällig")


# --- Schallausbreitung -------------------------------------------------------------

func test_gain_to_db() -> void:
	assert_almost(SoundPropagation.SILENT_DB, -80.0, 0.001, "Grenzwert −80 dB")
	assert_almost(SoundPropagation.gain_to_db(1.0), 0.0, 0.001, "1,0 = 0 dB")
	assert_almost(SoundPropagation.gain_to_db(0.5), -6.0206, 0.001, "0,5 ≈ −6 dB")
	assert_almost(SoundPropagation.gain_to_db(0.0), SoundPropagation.SILENT_DB, 0.001, "0 = stumm")
	assert_almost(SoundPropagation.gain_to_db(0.001), SoundPropagation.SILENT_DB, 0.001, "an der Schwelle: stumm")
	assert_almost(SoundPropagation.gain_to_db(-1.0), SoundPropagation.SILENT_DB, 0.001, "negativ: stumm")
	assert_true(SoundPropagation.gain_to_db(0.002) > SoundPropagation.SILENT_DB, "knapp darüber: hörbar")


func test_acoustic_delay() -> void:
	var p := AcousticPropagation.new()
	assert_almost(p.get_delay(0.0), 0.0, 0.0001, "0 m: sofort")
	assert_almost(p.get_delay(25.0), 0.0, 0.0001, "bis 25 m: sofort")
	assert_almost(p.get_delay(25.1), 25.1 / 343.0, 0.0001, "darüber: Entfernung / 343 m/s")
	assert_almost(p.get_delay(343.0), 1.0, 0.0001, "343 m: 1 s")
	assert_almost(p.get_delay(500.0), 500.0 / 343.0, 0.0001, "500 m")


func test_acoustic_near_and_far_layers() -> void:
	var p := AcousticPropagation.new()
	for d: float in [0.0, 20.0, 40.0]:
		assert_almost(p.get_near_gain_db(d), 0.0, 0.001, "nahe Schicht voll bei %d m" % d)
		assert_almost(p.get_far_gain_db(d), SoundPropagation.SILENT_DB, 0.001, "ferne Schicht stumm bei %d m" % d)
	for d: float in [220.0, 300.0, 500.0]:
		assert_almost(p.get_near_gain_db(d), SoundPropagation.SILENT_DB, 0.001, "nahe Schicht stumm bei %d m" % d)
		assert_almost(p.get_far_gain_db(d), 0.0, 0.001, "ferne Schicht voll bei %d m" % d)


func test_acoustic_equal_power_between() -> void:
	var p := AcousticPropagation.new()
	for d: float in [50.0, 90.0, 130.0, 170.0, 210.0]:
		var near := db_to_linear(p.get_near_gain_db(d))
		var far := db_to_linear(p.get_far_gain_db(d))
		assert_almost(near * near + far * far, 1.0, 0.001, "nah² + fern² = 1 bei %d m" % d)
	assert_almost(p.get_near_gain_db(130.0), p.get_far_gain_db(130.0), 0.001, "in der Mitte (130 m) gleich laut")
	assert_true(p.get_near_gain_db(60.0) > p.get_near_gain_db(200.0), "nahe Schicht fällt mit der Entfernung")
	assert_true(p.get_far_gain_db(60.0) < p.get_far_gain_db(200.0), "ferne Schicht steigt mit der Entfernung")


func test_instant_propagation() -> void:
	var p := InstantPropagation.new()
	for d: float in [0.0, 100.0, 1000.0]:
		assert_almost(p.get_delay(d), 0.0, 0.0001, "keine Verzögerung")
		assert_almost(p.get_near_gain_db(d), 0.0, 0.0001, "nahe Schicht immer voll")
		assert_almost(p.get_far_gain_db(d), SoundPropagation.SILENT_DB, 0.0001, "ferne Schicht immer stumm")
	assert_true(p is SoundPropagation, "austauschbare Strategie")


# --- SoundLibrary und Builder -------------------------------------------------------

func test_library_register_and_query() -> void:
	var lib := SoundLibrary.new()
	assert_eq(lib.size(), 0, "leer")
	assert_null(lib.get_cue(&"x"), "unbekannt: null")
	assert_false(lib.has_cue(&"x"), "unbekannt")
	var cue := _cue()
	lib.register(&"b/zwei", cue)
	lib.register(&"a/eins", _cue())
	assert_eq(lib.get_cue(&"b/zwei"), cue, "liefert den Cue")
	assert_true(lib.has_cue(&"a/eins"), "bekannt")
	assert_eq(lib.get_ids(), [&"a/eins", &"b/zwei"] as Array[StringName], "Kennungen sortiert")
	var other := _cue()
	lib.register(&"b/zwei", other)
	assert_eq(lib.size(), 2, "erneutes Registrieren ersetzt")
	assert_eq(lib.get_cue(&"b/zwei"), other, "neuer Cue gilt")


func test_builder_folder_path_becomes_id() -> void:
	var lib := SoundLibraryBuilder.new().set_root("res://assets/audio").build()
	for id: StringName in [&"flyby", &"weapons/kar98k/near", &"weapons/kar98k/far", &"voices/de/move", &"foley/footstep"]:
		assert_true(lib.has_cue(id), "Ordner wird zur Kennung: %s" % id)
	assert_false(lib.has_cue(&"weapons"), "Ordner ohne eigene Dateien ergibt keinen Klang")
	assert_false(lib.has_cue(&"weapons/kar98k"), "Zwischenordner ohne Dateien ergibt keinen Klang")
	assert_false(lib.has_cue(&""), "LIZENZEN.md in der Wurzel ist kein Klang")
	for id in lib.get_ids():
		assert_false(String(id).begins_with("/") or String(id).ends_with("/"), "Kennung ohne Schrägstrich am Rand: %s" % id)


func test_builder_root_with_trailing_slash_and_subroot() -> void:
	var lib := SoundLibraryBuilder.new().set_root("res://assets/audio/weapons/").build()
	assert_true(lib.has_cue(&"kar98k/near"), "Kennung relativ zur Wurzel")
	assert_false(lib.has_cue(&"weapons/kar98k/near"), "Wurzel gehört nicht zur Kennung")


func test_builder_collects_variants_per_folder() -> void:
	var lib := SoundLibraryBuilder.new().set_root("res://assets/audio").build()
	var randomizer := lib.get_cue(&"flyby").stream as AudioStreamRandomizer
	assert_not_null(randomizer, "Varianten stecken in einem Randomizer")
	var files := 0
	for entry in ResourceLoader.list_directory("res://assets/audio/flyby"):
		if entry.get_extension().to_lower() in SoundLibraryBuilder.AUDIO_EXTENSIONS:
			files += 1
	assert_eq(randomizer.streams_count, files, "eine Variante je Datei im Ordner")
	assert_true(files >= 2, "Vorbedingung: mehrere Varianten")
	assert_eq(randomizer.playback_mode, AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS, "nie dieselbe Variante zweimal")


func test_builder_extensions() -> void:
	assert_eq(Array(SoundLibraryBuilder.AUDIO_EXTENSIONS), ["wav", "ogg", "mp3"], "nur wav, ogg, mp3")


func test_builder_presets() -> void:
	var weapons := SoundCue.new()
	weapons.priority = 10
	var far := SoundCue.new()
	far.priority = 8
	var kar := SoundCue.new()
	kar.priority = 99
	var fallback := SoundCue.new()
	fallback.priority = 1
	var lib := SoundLibraryBuilder.new().set_root("res://assets/audio") \
		.set_default_preset(fallback).add_preset("weapons", weapons).add_preset("*/far", far) \
		.add_preset("weapons/kar98k/near", kar).build()
	assert_eq(lib.get_cue(&"weapons/mp40/near").priority, 10, "Preset des Oberordners gilt")
	assert_eq(lib.get_cue(&"weapons/mp40/far").priority, 8, "Preset nach Blattname (*/far) hat Vorrang")
	assert_eq(lib.get_cue(&"weapons/kar98k/near").priority, 99, "genauester Pfad gewinnt")
	assert_eq(lib.get_cue(&"flyby").priority, 1, "ohne Preset: Standard")
	assert_null(weapons.stream, "Prototyp bleibt unverändert (Kopie je Klang)")


func test_builder_missing_root_gives_empty_library() -> void:
	allow_errors()
	var lib := SoundLibraryBuilder.new().set_root("res://gibt/es/nicht").build()
	assert_eq(lib.size(), 0, "fehlender Ordner: leere Bibliothek")


func test_cue_clone_with_stream() -> void:
	var proto := SoundCue.new()
	proto.random_pitch = 1.2
	proto.random_volume_db = 3.0
	proto.volume_db = -5.0
	var randomizer := AudioStreamRandomizer.new()
	var copy := proto.clone_with_stream(randomizer)
	assert_ne(copy, proto, "Kopie")
	assert_eq(copy.stream, randomizer, "mit Stream")
	assert_almost(copy.volume_db, -5.0, 0.001, "Werte übernommen")
	assert_almost(randomizer.random_pitch, 1.2, 0.001, "Tonhöhenstreuung am Randomizer")
	assert_almost(randomizer.random_volume_offset_db, 3.0, 0.001, "Lautstärkestreuung am Randomizer")


# --- VoicePool ---------------------------------------------------------------------

func _pool() -> VoicePool:
	var pool := VoicePool.new()
	add_child(pool)
	return pool


func test_pool_limits() -> void:
	var pool := _pool()
	assert_eq(pool.max_3d_voices, 48, "48 Stimmen 3D")
	assert_eq(pool.max_2d_voices, 8, "8 Stimmen 2D")
	assert_eq(pool._players_3d.size(), 48, "48 Abspieler 3D angelegt")
	assert_eq(pool._players_2d.size(), 8, "8 Abspieler 2D angelegt")
	assert_eq(pool.get_active_3d_count(), 0, "anfangs spielt nichts")
	pool.free()


func test_pool_3d_cap_and_release_all() -> void:
	var pool := _pool()
	var cue := _cue(5)
	for i in 48:
		assert_true(pool.play_3d(cue, Vector3(i, 0, 0)), "Stimme %d startet" % i)
	assert_eq(pool.get_active_3d_count(), 48, "48 aktiv")
	assert_true(pool.play_3d(cue, Vector3.ZERO), "gleich wichtiger Klang verdrängt den ältesten")
	assert_eq(pool.get_active_3d_count(), 48, "Obergrenze bleibt 48")
	assert_true(pool.play_3d(_cue(9), Vector3.ZERO), "wichtigerer Klang verdrängt")
	assert_false(pool.play_3d(_cue(1), Vector3.ZERO), "unwichtigerer Klang wird abgewiesen")
	assert_eq(pool.get_active_3d_count(), 48, "weiter 48")
	pool.release_all()
	assert_eq(pool.get_active_3d_count(), 0, "release_all stoppt alles")
	assert_true(pool.play_3d(_cue(1), Vector3.ZERO), "danach ist wieder Platz")
	pool.free()


func test_pool_2d_cap() -> void:
	var pool := _pool()
	var cue := _cue(5)
	for i in 8:
		assert_true(pool.play_2d(cue), "2D-Stimme %d startet" % i)
	assert_false(pool.play_2d(_cue(1)), "neunte, unwichtigere 2D-Stimme wird abgewiesen")
	assert_true(pool.play_2d(_cue(5)), "gleich wichtige verdrängt")
	pool.release_all()
	assert_true(pool.play_2d(_cue(1)), "nach release_all wieder Platz")
	pool.free()


func test_pool_applies_cue_and_position() -> void:
	var pool := _pool()
	var cue := _cue()
	cue.volume_db = -4.0
	cue.unit_size = 30.0
	assert_true(pool.play_3d(cue, Vector3(7, 1, -3), -2.0), "spielt")
	var player: AudioStreamPlayer3D = pool._players_3d[0]
	assert_eq(player.global_position, Vector3(7, 1, -3), "Position gesetzt")
	assert_almost(player.volume_db, -6.0, 0.001, "Pegel = Cue + Zusatz")
	assert_almost(player.unit_size, 30.0, 0.001, "Reichweite aus dem Cue")
	assert_eq(player.stream, cue.stream, "Stream aus dem Cue")
	pool.free()


# --- GameEventSoundMapper ------------------------------------------------------------

func test_mapper_bind_skips_missing_signals() -> void:
	var mapper := GameEventSoundMapper.new(_service)
	var partial := PartialEvents.new()
	var connected := mapper.bind(partial)
	assert_eq(connected.size(), 2, "nur vorhandene Signale verbunden")
	assert_true(connected.has("shot_fired") and connected.has("order_issued"), "Namen der verbundenen Signale")
	assert_eq(mapper.bind(RefCounted.new()).size(), 0, "Quelle ohne Signale: nichts verbunden, kein Fehler")
	partial.order_issued.emit(&"move", Faction.Id.GERMAN, Vector3(1, 0, 2))
	assert_eq(_service.calls, [[&"at", &"voices/de/move", Vector3(1, 0, 2)]], "verbundenes Signal spielt")


func test_mapper_binds_all_game_events() -> void:
	var mapper := GameEventSoundMapper.new(_service)
	var connected := mapper.bind(GameEvents)
	for name: String in ["shot_fired", "bullet_path", "bullet_impact", "soldier_hit", "soldier_died",
			"soldier_suppressed", "order_issued", "tree_or_fence_fallen"]:
		assert_true(connected.has(name), "GameEvents.%s ist verbunden" % name)
	for signal_name: StringName in GameEventSoundMapper._BINDINGS:
		GameEvents.disconnect(signal_name, Callable(mapper, GameEventSoundMapper._BINDINGS[signal_name]))


func test_mapper_language_of() -> void:
	assert_eq(GameEventSoundMapper.language_of(Faction.Id.GERMAN), "de", "Deutsche sprechen deutsch")
	assert_eq(GameEventSoundMapper.language_of(Faction.Id.SOVIET), "ru", "Sowjets sprechen russisch")


func test_mapper_shot_plays_layered() -> void:
	var mapper := GameEventSoundMapper.new(_service)
	mapper._on_shot_fired(&"mg34", Vector3(5, 1, 5), Vector3.FORWARD, Faction.Id.GERMAN)
	assert_eq(_service.calls, [[&"layered", &"weapons/mg34/near", &"weapons/mg34/far", Vector3(5, 1, 5)]], "Schuss: nah und fern")


func test_mapper_impact_with_fallback() -> void:
	var mapper := GameEventSoundMapper.new(_service)
	_service.known = [&"impacts/wood", &"impacts/ground"]
	mapper._on_bullet_impact(Vector3(1, 0, 0), &"wood")
	mapper._on_bullet_impact(Vector3(2, 0, 0), &"marmor")
	assert_eq(_service.calls[0][1], &"impacts/wood", "bekannte Oberfläche")
	assert_eq(_service.calls[1][1], &"impacts/ground", "unbekannte Oberfläche: Ersatz ground")


func test_mapper_flyby() -> void:
	var mapper := GameEventSoundMapper.new(_service)
	_service.ear = Vector3.ZERO
	mapper._on_bullet_path(Vector3(-100, 1, 5), Vector3(100, 1, 5), &"kar98k", false)
	assert_eq(_service.calls.size(), 1, "Kugel in 5 m Abstand: Vorbeiflug")
	assert_eq(_service.calls[0][1], GameEventSoundMapper.FLYBY_ID, "Kennung flyby")
	assert_almost((_service.calls[0][2] as Vector3).distance_to(Vector3(0, 1, 5)), 0.0, 0.01, "am nächsten Punkt der Bahn")
	_service.calls.clear()
	mapper._on_bullet_path(Vector3(-100, 1, 30), Vector3(100, 1, 30), &"kar98k", false)
	assert_eq(_service.calls.size(), 0, "30 m entfernt (über 15 m): kein Vorbeiflug")
	mapper._on_bullet_path(Vector3(3, 1, 0), Vector3(3, 1, -200), &"kar98k", false)
	assert_eq(_service.calls.size(), 0, "eigener Schuss (Mündung näher als 10 m): kein Vorbeiflug")
