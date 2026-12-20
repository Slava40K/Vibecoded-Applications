class_name SoundLibraryBuilder
extends RefCounted
## Baut eine [SoundLibrary] aus der Ordnerstruktur unter [code]res://assets/audio/[/code].
##
## Entwurfsmuster: [b]Builder[/b] (Director: [method SoundCuePresets.configure]
## bzw. [AudioFacade]) mit [b]Prototype[/b] für die Voreinstellungen.
##
## Regel: Jeder Ordner, der Audiodateien (wav, ogg, mp3) enthält, wird ein
## Cue. Alle Dateien darin sind Varianten desselben Geräuschs und landen in
## einem [AudioStreamRandomizer]. Die Kennung ist der relative Ordnerpfad,
## z. B. [code]weapons/kar98k/near[/code]. Neue Sounds brauchen daher keinen
## Code: Datei in den passenden Ordner legen, Godot importiert sie.
##
## Welche Voreinstellung (Bus, Reichweite, Vorrang …) ein Cue bekommt,
## bestimmen Schlüssel, die mit [method add_preset] eingetragen werden:
## [br]1. der vollständige Pfad, z. B. [code]explosions/grenade/far[/code],
## [br]2. [code]*/<letzter Ordner>[/code], z. B. [code]*/far[/code],
## [br]3. der längste passende Pfadanfang, z. B. [code]weapons[/code],
## [br]4. sonst der Standard-Cue ([method set_default_preset]).

## Dateiendungen, die als Audiodatei gelten.
const AUDIO_EXTENSIONS: PackedStringArray = ["wav", "ogg", "mp3"]

## Wurzelordner, der durchsucht wird.
var _root: String = "res://assets/audio"
## Schlüssel → Prototyp-Cue.
var _presets: Dictionary[String, SoundCue] = {}
## Prototyp für Ordner ohne passenden Schlüssel.
var _default_preset: SoundCue = SoundCue.new()


## Setzt den Wurzelordner (ohne abschließenden Schrägstrich). Gibt sich selbst zurück.
func set_root(path: String) -> SoundLibraryBuilder:
	_root = path.trim_suffix("/")
	return self


## Trägt den Prototyp [param prototype] unter [param key] ein. Gibt sich selbst zurück.
func add_preset(key: String, prototype: SoundCue) -> SoundLibraryBuilder:
	_presets[key] = prototype
	return self


## Setzt den Prototyp für Ordner ohne passenden Schlüssel. Gibt sich selbst zurück.
func set_default_preset(prototype: SoundCue) -> SoundLibraryBuilder:
	_default_preset = prototype
	return self


## Durchsucht den Wurzelordner und liefert die fertige Bibliothek.
## Fehlt der Ordner, ist die Bibliothek leer (das Spiel bleibt dann stumm).
func build() -> SoundLibrary:
	var library := SoundLibrary.new()
	if not DirAccess.dir_exists_absolute(_root):
		push_warning("SoundLibraryBuilder: Ordner '%s' fehlt, keine Sounds geladen" % _root)
		return library
	_scan(_root, "", library)
	return library


## Durchsucht [param folder] rekursiv; [param rel] ist der Pfad relativ zur Wurzel.
func _scan(folder: String, rel: String, library: SoundLibrary) -> void:
	var streams: Array[AudioStream] = []
	for entry in ResourceLoader.list_directory(folder):
		if entry.ends_with("/"):
			var sub := entry.trim_suffix("/")
			_scan(folder.path_join(sub), sub if rel.is_empty() else rel.path_join(sub), library)
		elif entry.get_extension().to_lower() in AUDIO_EXTENSIONS:
			var stream := load(folder.path_join(entry)) as AudioStream
			if stream:
				streams.append(stream)
	if not streams.is_empty():
		library.register(StringName(rel), _find_preset(rel).clone_with_stream(_make_randomizer(streams)))


## Fasst [param streams] zu einem Randomizer zusammen, der nie dieselbe Variante zweimal hintereinander spielt.
func _make_randomizer(streams: Array[AudioStream]) -> AudioStreamRandomizer:
	var randomizer := AudioStreamRandomizer.new()
	randomizer.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	for stream in streams:
		randomizer.add_stream(-1, stream)
	return randomizer


## Sucht den passenden Prototyp für die Kennung [param rel] (Reihenfolge siehe Klassenbeschreibung).
func _find_preset(rel: String) -> SoundCue:
	if _presets.has(rel):
		return _presets[rel]
	var by_leaf := "*/" + rel.get_file()
	if _presets.has(by_leaf):
		return _presets[by_leaf]
	var path := rel
	while not path.is_empty():
		if _presets.has(path):
			return _presets[path]
		path = path.get_base_dir()
	return _default_preset
