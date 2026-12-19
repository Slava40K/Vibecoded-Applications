extends "res://tests/framework/test_case.gd"
## Datentest für assets/audio/: Jede Audiodatei ist ladbar, importiert, nicht
## übersteuert und in assets/audio/LIZENZEN.md aufgeführt.
##
## Spezifikation: HANDOFF.md ("assets/audio/LIZENZEN.md (Quelle und Lizenz jeder
## Datei)", "Platzhalter-Sounds heißen ph_*.wav", Stil: "keine schrillen oder
## übersteuerten Sounds") und der Kopf von LIZENZEN.md ("Jede Datei unter
## assets/audio/ steht hier mit Quelle und Lizenz").

const AUDIO_ROOT: String = "res://assets/audio"
const LICENSE_FILE: String = "res://assets/audio/LIZENZEN.md"
const AUDIO_EXTENSIONS: PackedStringArray = ["wav", "ogg", "mp3"]

## Alle Audiodateien, relativ zu assets/audio (z. B. "flyby/ph_flyby_01.wav").
var files: PackedStringArray = PackedStringArray()
## Muster aus der ersten Spalte der Lizenztabelle (z. B. "**/ph_*.wav").
var patterns: PackedStringArray = PackedStringArray()


func before_all() -> void:
	_collect(AUDIO_ROOT, "")
	files.sort()
	_read_license_table()


func _collect(folder: String, rel: String) -> void:
	var dir := DirAccess.open(folder)
	if dir == null:
		return
	for file in dir.get_files():
		if file.get_extension().to_lower() in AUDIO_EXTENSIONS:
			files.append(file if rel.is_empty() else rel.path_join(file))
	for sub in dir.get_directories():
		_collect(folder.path_join(sub), sub if rel.is_empty() else rel.path_join(sub))


## Liest die Tabellenzeilen "| `muster` | Quelle | Urheber | Lizenz | Bearbeitung |".
func _read_license_table() -> void:
	var text := FileAccess.get_file_as_string(LICENSE_FILE)
	for line in text.split("\n"):
		if not line.begins_with("|"):
			continue
		var first := line.get_slice("|", 1)
		var start := first.find("`")
		var end := first.find("`", start + 1)
		if start >= 0 and end > start:
			patterns.append(first.substr(start + 1, end - start - 1))


## Passt [param rel] auf das Tabellenmuster? "**" und "*" stehen für beliebige Zeichen,
## ein Muster ohne Stern muss die Datei oder ihren Ordner genau nennen.
func _matches(rel: String, pattern: String) -> bool:
	var simple := pattern.replace("**", "*").trim_prefix("assets/audio/")
	if rel.match(simple) or ("/" + rel).match(simple):
		return true
	return not simple.contains("*") and rel.begins_with(simple.trim_suffix("/") + "/")


## Liest die 16-Bit-Samples einer WAV-Datei (PCM) direkt aus der Quelldatei.
func _pcm16(path: String) -> PackedInt32Array:
	var bytes := FileAccess.get_file_as_bytes(path)
	var result := PackedInt32Array()
	if bytes.size() < 44 or bytes.slice(0, 4).get_string_from_ascii() != "RIFF":
		return result
	var offset := 12
	var bits := 0
	var format := 0
	while offset + 8 <= bytes.size():
		var chunk := bytes.slice(offset, offset + 4).get_string_from_ascii()
		var size := bytes.decode_u32(offset + 4)
		if chunk == "fmt ":
			format = bytes.decode_u16(offset + 8)
			bits = bytes.decode_u16(offset + 22)
		elif chunk == "data":
			if format != 1 or bits != 16:
				return result
			var end := mini(offset + 8 + size, bytes.size())
			var count := (end - offset - 8) / 2
			result.resize(count)
			for i in count:
				result[i] = bytes.decode_s16(offset + 8 + i * 2)
			return result
		offset += 8 + size + (size % 2)
	return result


# ================================================================ Tests

func test_audio_files_found() -> void:
	assert_true(files.size() >= 100, "Audiodateien unter assets/audio gefunden (%d)" % files.size())
	assert_true(FileAccess.file_exists(LICENSE_FILE), "LIZENZEN.md vorhanden")
	assert_true(patterns.size() >= 1, "Lizenztabelle hat Einträge (%d)" % patterns.size())


func test_every_audio_file_is_imported() -> void:
	for rel in files:
		var path := AUDIO_ROOT.path_join(rel)
		assert_true(FileAccess.file_exists(path + ".import"), "'%s' hat eine .import-Datei (von Godot importiert)" % rel)
		assert_true(ResourceLoader.exists(path), "'%s' ist als Ressource bekannt" % rel)


func test_every_audio_file_loads_as_audio_stream() -> void:
	for rel in files:
		var stream := load(AUDIO_ROOT.path_join(rel)) as AudioStream
		assert_not_null(stream, "'%s' lädt als AudioStream" % rel)
		if stream == null:
			continue
		var length := stream.get_length()
		assert_true(length > 0.02, "'%s' hat hörbare Länge (%.3f s)" % [rel, length])
		assert_true(length < 30.0, "'%s' ist kein versehentlich langes Rohmaterial (%.1f s)" % [rel, length])


func test_one_shot_sounds_do_not_loop() -> void:
	# Ein Klang in Endlosschleife gäbe seinen Abspieler im VoicePool nie wieder frei.
	for rel in files:
		if rel.begins_with("ambience/") or rel.begins_with("music/"):
			continue
		var stream := load(AUDIO_ROOT.path_join(rel)) as AudioStream
		var wav := stream as AudioStreamWAV
		if wav:
			assert_eq(wav.loop_mode, AudioStreamWAV.LOOP_DISABLED, "'%s' läuft nicht in Schleife" % rel)
		var ogg := stream as AudioStreamOggVorbis
		if ogg:
			assert_false(ogg.loop, "'%s' läuft nicht in Schleife" % rel)
		var mp3 := stream as AudioStreamMP3
		if mp3:
			assert_false(mp3.loop, "'%s' läuft nicht in Schleife" % rel)


func test_every_audio_file_is_listed_in_license_file() -> void:
	var missing := PackedStringArray()
	for rel in files:
		var listed := false
		for pattern in patterns:
			if _matches(rel, pattern):
				listed = true
				break
		if not listed:
			missing.append(rel)
	assert_eq(missing.size(), 0, "Dateien ohne Eintrag in LIZENZEN.md: %s" % [missing.slice(0, 10)])


func test_every_license_entry_refers_to_existing_files() -> void:
	for pattern in patterns:
		var hits := 0
		for rel in files:
			if _matches(rel, pattern):
				hits += 1
		assert_true(hits > 0, "Lizenz-Eintrag '%s' passt auf mindestens eine vorhandene Datei (kein veralteter Eintrag)" % pattern)


func test_license_table_names_source_and_license() -> void:
	var text := FileAccess.get_file_as_string(LICENSE_FILE)
	var rows := 0
	for line in text.split("\n"):
		if not line.begins_with("| `"):
			continue
		rows += 1
		var cells := line.split("|")
		assert_true(cells.size() >= 6, "Zeile hat Ordner/Datei, Quelle, Urheber, Lizenz, Bearbeitung: %s" % line.left(60))
		if cells.size() >= 6:
			assert_false(cells[2].strip_edges().is_empty(), "Quelle angegeben: %s" % line.left(60))
			assert_false(cells[4].strip_edges().is_empty(), "Lizenz angegeben: %s" % line.left(60))
	assert_eq(rows, patterns.size(), "jede Tabellenzeile wurde ausgewertet")


func test_placeholders_follow_naming_rule() -> void:
	# HANDOFF: "Platzhalter-Sounds heißen ph_*.wav". Alles andere braucht einen eigenen Lizenz-Eintrag.
	for rel in files:
		var file := rel.get_file()
		if file.begins_with("ph_"):
			assert_eq(file.get_extension(), "wav", "Platzhalter '%s' ist eine .wav-Datei" % rel)
		else:
			var own_entry := false
			for pattern in patterns:
				if not pattern.get_file().begins_with("ph_") and _matches(rel, pattern):
					own_entry = true
			assert_true(own_entry, "'%s' ist kein Platzhalter und hat einen eigenen Lizenz-Eintrag" % rel)


func test_file_names_are_lowercase_ascii() -> void:
	for rel in files:
		assert_eq(rel, rel.to_lower(), "'%s' klein geschrieben (Linux/Export unterscheidet Groß- und Kleinschreibung)" % rel)
		assert_eq(rel.to_utf8_buffer().size(), rel.length(), "'%s' ohne Umlaute/Sonderzeichen" % rel)
		assert_false(rel.contains(" "), "'%s' ohne Leerzeichen" % rel)


func test_wav_files_are_not_clipped() -> void:
	var checked := 0
	for rel in files:
		if rel.get_extension().to_lower() != "wav":
			continue
		var samples := _pcm16(AUDIO_ROOT.path_join(rel))
		if samples.is_empty():
			continue
		checked += 1
		var clipped := 0
		var peak := 0
		for v in samples:
			var a := absi(v)
			if a > peak:
				peak = a
			if a >= 32767:
				clipped += 1
		assert_true(float(clipped) / float(samples.size()) <= 0.001,
			"'%s' ist nicht übersteuert (%d von %d Samples am Anschlag)" % [rel, clipped, samples.size()])
		assert_true(peak >= 328, "'%s' ist nicht stumm (Spitze %.1f dBFS)" % [rel, linear_to_db(maxf(peak, 1) / 32768.0)])
	assert_true(checked >= 100, "16-Bit-PCM-Dateien geprüft (%d)" % checked)
