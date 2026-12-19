extends "res://tests/framework/test_case.gd"
## Unit-Tests für SoundCue, SoundLibrary, SoundLibraryBuilder und SoundCuePresets.
##
## Spezifikation: Doc-Kommentare der Klassen und HANDOFF.md (Audio-Dienst):
## "Kennung = Ordnerpfad unter assets/audio/ (z. B. weapons/kar98k/near,
## voices/de/move); jeder Ordner mit Audiodateien wird automatisch ein Klang
## mit Varianten."

const AUDIO_ROOT: String = "res://assets/audio"
const AUDIO_EXTENSIONS: PackedStringArray = ["wav", "ogg", "mp3"]

## Bibliothek, wie sie das Spiel baut (Voreinstellungen aus SoundCuePresets).
var library: SoundLibrary
## Ordner (relativ zu assets/audio) → Anzahl Audiodateien, direkt von der Platte gelesen.
var folders: Dictionary = {}


func before_all() -> void:
	library = SoundCuePresets.configure(SoundLibraryBuilder.new().set_root(AUDIO_ROOT)).build()
	_collect(AUDIO_ROOT, "")


## Liest die Ordnerstruktur unabhängig vom SoundLibraryBuilder (über DirAccess).
func _collect(folder: String, rel: String) -> void:
	var dir := DirAccess.open(folder)
	if dir == null:
		return
	var count := 0
	for file in dir.get_files():
		if file.get_extension().to_lower() in AUDIO_EXTENSIONS:
			count += 1
	if count > 0:
		folders[rel] = count
	for sub in dir.get_directories():
		_collect(folder.path_join(sub), sub if rel.is_empty() else rel.path_join(sub))


func _stream(length: float = 0.1) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 8000
	var data := PackedByteArray()
	data.resize(int(length * 8000.0) * 2)
	wav.data = data
	return wav


# ================================================================ SoundLibrary

func test_library_register_and_lookup() -> void:
	var lib := SoundLibrary.new()
	assert_eq(lib.size(), 0, "neu = leer")
	assert_false(lib.has_cue(&"a/b"), "unbekannt")
	assert_null(lib.get_cue(&"a/b"), "unbekannte Kennung liefert null")
	var cue := SoundCue.new()
	lib.register(&"a/b", cue)
	assert_true(lib.has_cue(&"a/b"), "eingetragen")
	assert_eq(lib.get_cue(&"a/b"), cue, "derselbe Cue (Flyweight, keine Kopie)")
	assert_eq(lib.size(), 1, "ein Eintrag")


func test_library_register_replaces() -> void:
	var lib := SoundLibrary.new()
	var first := SoundCue.new()
	var second := SoundCue.new()
	lib.register(&"x", first)
	lib.register(&"x", second)
	assert_eq(lib.size(), 1, "Ersetzen erhöht die Anzahl nicht")
	assert_eq(lib.get_cue(&"x"), second, "vorhandener Eintrag wird ersetzt")


func test_library_ids_sorted_alphabetically() -> void:
	var lib := SoundLibrary.new()
	for id: StringName in [&"world/tree_fall", &"flyby", &"voices/ru/move", &"voices/de/move", &"impacts/wood"]:
		lib.register(id, SoundCue.new())
	var ids := lib.get_ids()
	assert_eq(ids, [&"flyby", &"impacts/wood", &"voices/de/move", &"voices/ru/move", &"world/tree_fall"] as Array[StringName], "alphabetisch sortiert")


func test_library_lookup_is_exact() -> void:
	var lib := SoundLibrary.new()
	lib.register(&"weapons/kar98k/near", SoundCue.new())
	assert_false(lib.has_cue(&"weapons/kar98k"), "Teilpfad ist kein Treffer")
	assert_false(lib.has_cue(&"weapons/kar98k/near/"), "Schrägstrich am Ende ist eine andere Kennung")
	assert_false(lib.has_cue(&"Weapons/Kar98k/Near"), "Groß-/Kleinschreibung zählt")
	assert_false(lib.has_cue(&""), "leere Kennung")


# ================================================================ SoundCue

func test_cue_defaults() -> void:
	var cue := SoundCue.new()
	assert_eq(cue.bus, AudioBuses.WEAPONS, "Standard-Bus Waffen")
	assert_true(cue.positional, "Standard: Klang in der Welt")
	assert_eq(cue.min_interval, 0.0, "kein Mindestabstand")
	assert_eq(cue.max_distance, 0.0, "unbegrenzte Reichweite")
	assert_null(cue.stream, "kein Klang")


func test_clone_with_stream_copies_settings() -> void:
	var proto := SoundCue.new()
	proto.bus = AudioBuses.VOICES
	proto.volume_db = -7.0
	proto.max_db = 1.5
	proto.unit_size = 22.0
	proto.max_distance = 300.0
	proto.distance_cutoff_hz = 5000.0
	proto.priority = 9
	proto.min_interval = 0.4
	proto.positional = false
	var stream := _stream()
	var copy := proto.clone_with_stream(stream)
	assert_ne(copy, proto, "Kopie ist ein eigenes Objekt (Prototype)")
	assert_eq(copy.stream, stream, "Kopie trägt den neuen Klang")
	assert_null(proto.stream, "Prototyp bleibt ohne Klang")
	assert_eq(copy.bus, AudioBuses.VOICES, "Bus übernommen")
	assert_eq(copy.volume_db, -7.0, "Lautstärke übernommen")
	assert_eq(copy.max_db, 1.5, "max_db übernommen")
	assert_eq(copy.unit_size, 22.0, "unit_size übernommen")
	assert_eq(copy.max_distance, 300.0, "max_distance übernommen")
	assert_eq(copy.distance_cutoff_hz, 5000.0, "Grenzfrequenz übernommen")
	assert_eq(copy.priority, 9, "Vorrang übernommen")
	assert_eq(copy.min_interval, 0.4, "Mindestabstand übernommen")
	assert_false(copy.positional, "positional übernommen")
	copy.volume_db = 0.0
	assert_eq(proto.volume_db, -7.0, "Ändern der Kopie lässt den Prototyp unberührt")


func test_clone_with_stream_configures_randomizer() -> void:
	var proto := SoundCue.new()
	proto.random_pitch = 1.08
	proto.random_volume_db = 2.5
	var randomizer := AudioStreamRandomizer.new()
	randomizer.add_stream(-1, _stream())
	var copy := proto.clone_with_stream(randomizer)
	assert_eq(copy.stream, randomizer, "Randomizer ist der Klang")
	assert_almost(randomizer.random_pitch, 1.08, 0.0001, "zufällige Tonhöhe auf den Randomizer übertragen")
	assert_almost(randomizer.random_volume_offset_db, 2.5, 0.0001, "zufällige Lautstärke auf den Randomizer übertragen")


func test_configure_3d() -> void:
	var cue := SoundCue.new()
	cue.stream = _stream()
	cue.bus = AudioBuses.AMBIENCE
	cue.volume_db = -6.0
	cue.max_db = 2.0
	cue.unit_size = 15.0
	cue.max_distance = 250.0
	cue.distance_cutoff_hz = 7000.0
	var player := AudioStreamPlayer3D.new()
	cue.configure_3d(player, -3.5)
	assert_eq(player.stream, cue.stream, "Klang")
	assert_eq(player.bus, AudioBuses.AMBIENCE, "Bus")
	assert_almost(player.volume_db, -9.5, 0.0001, "Grundlautstärke + Zusatz")
	assert_almost(player.max_db, 2.0, 0.0001, "max_db")
	assert_almost(player.unit_size, 15.0, 0.0001, "unit_size")
	assert_almost(player.max_distance, 250.0, 0.0001, "max_distance")
	assert_almost(player.attenuation_filter_cutoff_hz, 7000.0, 0.01, "Grenzfrequenz für ferne Klänge")
	cue.configure_3d(player)
	assert_almost(player.volume_db, -6.0, 0.0001, "ohne Zusatz gilt die Grundlautstärke (kein Aufsummieren)")
	player.free()


func test_configure_2d() -> void:
	var cue := SoundCue.new()
	cue.stream = _stream()
	cue.bus = AudioBuses.UI
	cue.volume_db = -4.0
	var player := AudioStreamPlayer.new()
	cue.configure_2d(player, 1.5)
	assert_eq(player.stream, cue.stream, "Klang")
	assert_eq(player.bus, AudioBuses.UI, "Bus")
	assert_almost(player.volume_db, -2.5, 0.0001, "Grundlautstärke + Zusatz")
	cue.configure_2d(player)
	assert_almost(player.volume_db, -4.0, 0.0001, "ohne Zusatz gilt die Grundlautstärke")
	player.free()


# ================================================================ SoundLibraryBuilder

func test_builder_missing_root_gives_empty_library() -> void:
	var lib := SoundLibraryBuilder.new().set_root("res://assets/gibt_es_nicht").build()
	assert_not_null(lib, "Bibliothek trotz fehlendem Ordner")
	assert_eq(lib.size(), 0, "fehlender Ordner = leere Bibliothek, kein Absturz")


func test_builder_setters_return_self() -> void:
	var builder := SoundLibraryBuilder.new()
	assert_eq(builder.set_root(AUDIO_ROOT), builder, "set_root verkettbar")
	assert_eq(builder.add_preset("weapons", SoundCue.new()), builder, "add_preset verkettbar")
	assert_eq(builder.set_default_preset(SoundCue.new()), builder, "set_default_preset verkettbar")


func test_every_audio_folder_becomes_a_cue() -> void:
	assert_true(folders.size() >= 40, "Ordner mit Audiodateien gefunden (%d)" % folders.size())
	for rel: String in folders:
		assert_true(library.has_cue(StringName(rel)), "Ordner '%s' ist als Klang '%s' geladen" % [rel, rel])
	for id in library.get_ids():
		assert_has(folders, String(id), "Klang '%s' entspricht einem Ordner mit Audiodateien" % id)
	assert_eq(library.size(), folders.size(), "genau ein Klang je Ordner")


func test_ids_are_relative_folder_paths() -> void:
	for id in library.get_ids():
		var text := String(id)
		assert_false(text.begins_with("res://") or text.begins_with("/"), "'%s' ist relativ zu assets/audio" % text)
		assert_false(text.ends_with("/"), "'%s' ohne Schrägstrich am Ende" % text)
		assert_false(text.get_extension() in AUDIO_EXTENSIONS, "'%s' ist ein Ordner, keine Datei" % text)
		assert_true(DirAccess.dir_exists_absolute(AUDIO_ROOT.path_join(text)), "Ordner zu '%s' existiert" % text)
	assert_true(library.has_cue(&"weapons/kar98k/near"), "Beispiel aus HANDOFF: weapons/kar98k/near")
	assert_true(library.has_cue(&"voices/de/move"), "Beispiel aus HANDOFF: voices/de/move")


func test_all_files_of_a_folder_are_variants() -> void:
	for rel: String in folders:
		var cue := library.get_cue(StringName(rel))
		if cue == null:
			continue
		var randomizer := cue.stream as AudioStreamRandomizer
		assert_not_null(randomizer, "'%s' spielt über einen AudioStreamRandomizer" % rel)
		if randomizer == null:
			continue
		assert_eq(randomizer.streams_count, folders[rel], "'%s': jede Datei ist eine Variante" % rel)
		assert_eq(randomizer.playback_mode, AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS, "'%s': nie dieselbe Variante zweimal hintereinander" % rel)
		for i in randomizer.streams_count:
			assert_not_null(randomizer.get_stream(i), "'%s': Variante %d geladen" % [rel, i])
		assert_almost(randomizer.random_pitch, cue.random_pitch, 0.0001, "'%s': Tonhöhen-Streuung aus dem Cue" % rel)
		assert_almost(randomizer.random_volume_offset_db, cue.random_volume_db, 0.0001, "'%s': Lautstärke-Streuung aus dem Cue" % rel)


func test_trailing_slash_in_root_is_ignored() -> void:
	var lib := SoundLibraryBuilder.new().set_root(AUDIO_ROOT + "/").build()
	assert_eq(lib.get_ids(), library.get_ids(), "gleiche Kennungen mit und ohne Schrägstrich am Wurzelordner")


func test_sub_root_gives_shorter_ids() -> void:
	var lib := SoundLibraryBuilder.new().set_root(AUDIO_ROOT + "/weapons/kar98k").build()
	assert_eq(lib.get_ids(), [&"far", &"near"] as Array[StringName], "Kennung relativ zum gesetzten Wurzelordner")


func test_cues_are_independent_copies_of_presets() -> void:
	var a := library.get_cue(&"weapons/kar98k/near")
	var b := library.get_cue(&"weapons/mosin/near")
	assert_not_null(a, "kar98k/near")
	assert_not_null(b, "mosin/near")
	if a and b:
		assert_ne(a, b, "eigener Cue je Ordner")
		assert_ne(a.stream, b.stream, "eigener Klang je Ordner")


## Voreinstellung: 1. "*/<letzter Ordner>", 2. längster passender Pfadanfang, 3. Standard.
func _marked(priority: int) -> SoundCue:
	var cue := SoundCue.new()
	cue.priority = priority
	return cue


func test_preset_order_leaf_then_longest_prefix_then_default() -> void:
	var lib := SoundLibraryBuilder.new().set_root(AUDIO_ROOT) \
		.set_default_preset(_marked(1)) \
		.add_preset("weapons", _marked(2)) \
		.add_preset("weapons/kar98k", _marked(3)) \
		.add_preset("*/far", _marked(4)) \
		.add_preset("voices/de", _marked(5)) \
		.add_preset("voice", _marked(6)) \
		.add_preset("kar98k", _marked(7)) \
		.build()
	assert_eq(lib.get_cue(&"weapons/mosin/near").priority, 2, "Pfadanfang 'weapons'")
	assert_eq(lib.get_cue(&"weapons/kar98k/near").priority, 3, "längster Pfadanfang 'weapons/kar98k' schlägt 'weapons'")
	assert_eq(lib.get_cue(&"weapons/kar98k/far").priority, 4, "'*/far' hat Vorrang vor jedem Pfadanfang")
	assert_eq(lib.get_cue(&"weapons/mosin/far").priority, 4, "'*/far' gilt für jeden Ordner namens far")
	assert_eq(lib.get_cue(&"voices/de/move").priority, 5, "Pfadanfang 'voices/de'")
	assert_eq(lib.get_cue(&"voices/ru/move").priority, 1, "'voice' ist kein Pfadanfang von 'voices/ru' (nur ganze Ordnernamen) → Standard")
	assert_eq(lib.get_cue(&"flyby").priority, 1, "ohne passenden Schlüssel gilt der Standard")
	assert_eq(lib.get_cue(&"impacts/wood").priority, 1, "ohne passenden Schlüssel gilt der Standard")


func test_preset_exact_folder_match() -> void:
	var lib := SoundLibraryBuilder.new().set_root(AUDIO_ROOT) \
		.set_default_preset(_marked(1)) \
		.add_preset("flyby", _marked(2)) \
		.add_preset("impacts/wood", _marked(3)) \
		.build()
	assert_eq(lib.get_cue(&"flyby").priority, 2, "Schlüssel = ganze Kennung")
	assert_eq(lib.get_cue(&"impacts/wood").priority, 3, "Schlüssel = ganze Kennung")
	assert_eq(lib.get_cue(&"impacts/stone").priority, 1, "Nachbarordner bleibt beim Standard")


func test_builder_without_presets_uses_plain_default() -> void:
	var lib := SoundLibraryBuilder.new().set_root(AUDIO_ROOT).build()
	assert_eq(lib.size(), folders.size(), "ohne Voreinstellungen werden trotzdem alle Ordner geladen")
	var cue := lib.get_cue(&"flyby")
	assert_not_null(cue, "flyby")
	if cue:
		assert_eq(cue.priority, 0, "Standard-Cue")
		assert_not_null(cue.stream, "mit Klang")


# ================================================================ SoundCuePresets (Abmischung)

## Erwarteter Bus je Klangart laut AudioBuses: Schüsse, Einschläge → Waffen;
## Befehle, Rufe, Schreie → Stimmen; Schritte, Bäume, Zäune → Umgebung;
## Klicks → Oberflaeche; Musik → Musik.
func _expected_bus(id: String) -> StringName:
	var top := id.get_slice("/", 0)
	match top:
		"weapons", "impacts", "flyby":
			return AudioBuses.WEAPONS
		"voices":
			return AudioBuses.VOICES
		"foley", "world", "ambience":
			return AudioBuses.AMBIENCE
		"music":
			return AudioBuses.MUSIC
		"ui":
			return AudioBuses.UI
	return &""


func test_every_cue_is_on_the_bus_of_its_kind() -> void:
	for id in library.get_ids():
		var expected := _expected_bus(String(id))
		assert_ne(expected, &"", "Klangart von '%s' ist einem Bus zugeordnet (Test kennt die Art nicht)" % id)
		assert_eq(library.get_cue(id).bus, expected, "Bus von '%s'" % id)


func test_every_cue_bus_exists_in_layout() -> void:
	for id in library.get_ids():
		var cue := library.get_cue(id)
		assert_true(AudioServer.get_bus_index(cue.bus) >= 0, "Bus '%s' von '%s' existiert im Layout" % [cue.bus, id])
		assert_ne(cue.bus, AudioBuses.MASTER, "'%s' spielt nicht direkt auf dem Master" % id)
		assert_ne(cue.bus, AudioBuses.INTERIOR, "'%s' spielt nicht direkt auf dem Hall-Bus" % id)


func test_world_sounds_are_positional_ui_and_music_are_not() -> void:
	for id in library.get_ids():
		var top := String(id).get_slice("/", 0)
		var cue := library.get_cue(id)
		if top in ["ui", "music", "ambience"]:
			assert_false(cue.positional, "'%s' spielt ohne Position" % id)
		else:
			assert_true(cue.positional, "'%s' spielt an einer Position in der Welt" % id)
			assert_true(cue.unit_size > 0.0, "'%s' hat eine Reichweite" % id)


func test_no_cue_is_boosted() -> void:
	for id in library.get_ids():
		var cue := library.get_cue(id)
		assert_true(cue.volume_db <= 0.0, "'%s': Grundlautstärke hebt nicht an (%.1f dB), keine übersteuerten Sounds" % [id, cue.volume_db])
		assert_true(cue.max_db <= 6.0, "'%s': max_db im erlaubten Bereich" % id)
		assert_between(cue.random_pitch, 1.0, 1.5, "'%s': Tonhöhen-Streuung" % id)
		assert_between(cue.random_volume_db, 0.0, 6.0, "'%s': Lautstärke-Streuung" % id)
		assert_true(cue.min_interval >= 0.0, "'%s': Mindestabstand nicht negativ" % id)
		assert_true(cue.distance_cutoff_hz > 0.0, "'%s': Grenzfrequenz positiv" % id)


func test_far_layer_carries_further_than_near_layer() -> void:
	for id in library.get_ids():
		var text := String(id)
		if not (text.begins_with("weapons/") and text.ends_with("/near")):
			continue
		var near := library.get_cue(id)
		var far := library.get_cue(StringName(text.trim_suffix("near") + "far"))
		assert_not_null(far, "zu '%s' gibt es die ferne Schicht" % id)
		if far:
			assert_true(far.unit_size > near.unit_size, "'%s': ferne Schicht trägt weiter als die nahe" % id)
			assert_eq(far.bus, AudioBuses.WEAPONS, "ferne Schicht von '%s' auf dem Waffen-Bus" % id)


func test_priorities_shots_over_voices_over_footsteps() -> void:
	var shot := library.get_cue(&"weapons/kar98k/near")
	var far := library.get_cue(&"weapons/kar98k/far")
	var voice := library.get_cue(&"voices/de/move")
	var impact := library.get_cue(&"impacts/ground")
	var step := library.get_cue(&"foley/footstep")
	for cue: SoundCue in [shot, far, voice, impact, step]:
		assert_not_null(cue, "Cue vorhanden")
	if shot and far and voice and impact and step:
		assert_true(shot.priority > voice.priority, "Schüsse verdrängen Stimmen")
		assert_true(far.priority > voice.priority, "ferne Schüsse verdrängen Stimmen")
		assert_true(voice.priority > impact.priority, "Stimmen verdrängen Einschläge")
		assert_true(impact.priority > step.priority, "Einschläge verdrängen Schritte")
		for id in library.get_ids():
			assert_true(library.get_cue(id).priority <= shot.priority, "nichts hat höheren Vorrang als ein naher Schuss ('%s')" % id)


func test_voices_are_rate_limited() -> void:
	for id in library.get_ids():
		if String(id).begins_with("voices/"):
			assert_true(library.get_cue(id).min_interval > 0.0, "'%s' hat einen Mindestabstand (nicht zehn Soldaten rufen gleichzeitig)" % id)


func test_ambience_volume_constant() -> void:
	assert_almost(SoundCuePresets.AMBIENCE_VOLUME_DB, -14.0, 0.0001, "Umgebungsteppich -14 dB (Wunsch des Nutzers: 80 % leiser)")
	assert_almost(db_to_linear(SoundCuePresets.AMBIENCE_VOLUME_DB), 0.2, 0.005, "-14 dB = 20 % der Amplitude")


# ================================================================ Vertrag: benötigte Klänge vorhanden

func test_every_weapon_has_near_and_far_sound() -> void:
	for weapon: StringName in [&"kar98k", &"mp40", &"mg34", &"mosin", &"ppsh41", &"dp28"]:
		assert_true(Weapons.has_weapon(weapon), "Waffe '%s' gibt es in Weapons" % weapon)
		assert_true(library.has_cue(StringName("weapons/%s/near" % weapon)), "naher Schuss für '%s'" % weapon)
		assert_true(library.has_cue(StringName("weapons/%s/far" % weapon)), "ferner Schuss für '%s'" % weapon)


func test_every_surface_has_impact_sound() -> void:
	for surface: String in ["ground", "earth", "wood", "stone", "metal", "water", "flesh"]:
		assert_true(library.has_cue(StringName("impacts/%s" % surface)), "Einschlag auf '%s'" % surface)


func test_both_languages_have_the_same_voice_lines() -> void:
	var de: Array[String] = []
	var ru: Array[String] = []
	for id in library.get_ids():
		var text := String(id)
		if text.begins_with("voices/de/"):
			de.append(text.trim_prefix("voices/de/"))
		elif text.begins_with("voices/ru/"):
			ru.append(text.trim_prefix("voices/ru/"))
	assert_true(de.size() >= 8, "deutsche Stimmen vorhanden (%d)" % de.size())
	assert_eq(ru, de, "sowjetische und deutsche Stimmen decken dieselben Ereignisse ab")
	for line: String in ["hit", "death", "suppressed"]:
		assert_has(de, line, "deutsche Stimme '%s'" % line)
		assert_has(ru, line, "sowjetische Stimme '%s'" % line)


func test_voice_exists_for_agreed_order_kinds() -> void:
	# HANDOFF, Abschnitt Audio: order_kind move, stance, attack, hold_fire, fire_at_will, später retreat.
	for lang: String in ["de", "ru"]:
		for kind: String in ["move", "stance", "attack", "hold_fire", "fire_at_will", "retreat"]:
			assert_true(library.has_cue(StringName("voices/%s/%s" % [lang, kind])), "Bestätigung '%s' auf '%s'" % [kind, lang])


func test_voice_exists_for_new_order_kinds_run_stop_rejoin() -> void:
	# HANDOFF (19.12.2026 abends): order_issued kennt zusätzlich run, stop, rejoin.
	# GameEventSoundMapper: "Befehl: Bestätigung des Truppführers in der Sprache der Partei."
	for lang: String in ["de", "ru"]:
		for kind: String in ["run", "stop", "rejoin"]:
			assert_true(library.has_cue(StringName("voices/%s/%s" % [lang, kind])), "Bestätigung '%s' auf '%s' (sonst bleibt dieser Befehl stumm)" % [kind, lang])


func test_foley_world_and_ui_sounds_exist() -> void:
	for id: StringName in [FootstepMonitor.STEP_ID, FootstepMonitor.CRAWL_ID, GameEventSoundMapper.FLYBY_ID,
			&"world/tree_fall", &"world/fence_break", &"ui/click"]:
		assert_true(library.has_cue(id), "Klang '%s' vorhanden" % id)
