class_name SoundCuePresets
extends Object
## Voreinstellungen (Prototypen) je Klangart für den [SoundLibraryBuilder].
##
## Entwurfsmuster: Director des [b]Builder[/b]s. Hier stehen alle Zahlen,
## die die Abmischung bestimmen: Reichweite, Vorrang, Lautstärke. Beim
## Feinschliff wird vor allem diese Datei angepasst.
##
## Reichweiten-Faustregel bei [member SoundCue.unit_size]: Lautstärke halbiert
## sich ungefähr bei jeder Verdopplung der Entfernung über unit_size hinaus.


## Lautstärke des Umgebungsteppichs in dB. -14 dB = 20 % der Amplitude
## (Wunsch des Nutzers vom 19.12.2026: Wind um 80 % leiser).
const AMBIENCE_VOLUME_DB: float = -14.0
## Grundlautstärke der Panzermotoren in dB (Wunsch des Nutzers vom 21.12.2026:
## Panzer sollen nicht mehr fast stumm über die Karte schleichen). Zusammen mit
## [member SoundCue.unit_size] 22 m bestimmt sie, wie laut ein Motor in der
## Ferne ist: bei 100 m etwa −11 dB, bei 300 m etwa −21 dB (Leerlauf).
const ENGINE_VOLUME_DB: float = 2.0
## Grundlautstärke des Kettenrasselns in dB.
const TRACKS_VOLUME_DB: float = 0.0
## Obergrenze eines Motors in dB, auch direkt unter der Kamera (Wunsch des
## Nutzers vom 21.12.2026: aus der Nähe war der Motor schrill und tat in den
## Ohren weh). Die Ferne bleibt unverändert; näher als etwa 55 m (Leerlauf)
## bis 90 m (Volllast) wird der Motor nicht mehr lauter. Vorher lag die
## Grenze bei +3 dB je Schicht und der Master-Limiter griff ständig.
## Zweite Absenkung (Nutzerwunsch 21.12.2026, abends: immer noch viel zu laut):
## von −6 auf −12 dB. Zusammen mit −3 dB am Bus [constant AudioBuses.VEHICLES]
## ist ein naher Motor jetzt etwa 9 dB leiser (rund ein Drittel der Amplitude);
## ein Panzer in 300 m Entfernung nur 3 dB leiser, bleibt also hörbar.
const ENGINE_MAX_DB: float = -12.0
## Obergrenze des Kettenrasselns in dB, auch direkt unter der Kamera
## (zweite Absenkung vom 21.12.2026: von −8 auf −14 dB).
const TRACKS_MAX_DB: float = -14.0


## Trägt alle Voreinstellungen in [param builder] ein und liefert ihn zurück.
static func configure(builder: SoundLibraryBuilder) -> SoundLibraryBuilder:
	return builder \
		.set_default_preset(_cue(AudioBuses.AMBIENCE, 0.0, 8.0, 0, 0.0, 20500.0)) \
		.add_preset("weapons", _cue(AudioBuses.WEAPONS, 0.0, 30.0, 10, 0.0, 8000.0)) \
		.add_preset("*/far", _cue(AudioBuses.WEAPONS, -2.0, 150.0, 8, 0.0, 20500.0)) \
		.add_preset("explosions", _cue(AudioBuses.WEAPONS, 0.0, 50.0, 20, 0.0, 7000.0)) \
		.add_preset("explosions/grenade/far", _cue(AudioBuses.WEAPONS, 0.0, 200.0, 18, 0.0, 20500.0)) \
		.add_preset("impacts", _cue(AudioBuses.WEAPONS, -6.0, 6.0, 4, 0.03, 9000.0)) \
		.add_preset("flyby", _cue(AudioBuses.WEAPONS, -3.0, 4.0, 3, 0.05, 20500.0)) \
		.add_preset("voices", _voice_cue()) \
		.add_preset("foley", _cue(AudioBuses.AMBIENCE, -10.0, 3.0, 1, 0.0, 6000.0)) \
		.add_preset("world", _cue(AudioBuses.AMBIENCE, 0.0, 15.0, 6, 0.0, 7000.0)) \
		.add_preset("ambience", _flat_cue(AudioBuses.AMBIENCE, AMBIENCE_VOLUME_DB)) \
		.add_preset("music", _flat_cue(AudioBuses.MUSIC)) \
		.add_preset("ui", _flat_cue(AudioBuses.UI)) \
		.add_preset("radio", _flat_cue(AudioBuses.VOICES)) \
		.add_preset("vehicles", _loop_cue(ENGINE_VOLUME_DB, ENGINE_MAX_DB, 22.0, 5000.0)) \
		.add_preset("vehicles/tracks", _loop_cue(TRACKS_VOLUME_DB, TRACKS_MAX_DB, 14.0, 6000.0))


## Baut einen 3D-Cue mit den wichtigsten Werten.
static func _cue(bus: StringName, volume_db: float, unit_size: float, priority: int, min_interval: float, cutoff_hz: float) -> SoundCue:
	var cue := SoundCue.new()
	cue.bus = bus
	cue.volume_db = volume_db
	cue.unit_size = unit_size
	cue.priority = priority
	cue.min_interval = min_interval
	cue.distance_cutoff_hz = cutoff_hz
	return cue


## Stimmen: gut hörbar, aber begrenzt, damit nicht zehn Soldaten gleichzeitig rufen.
static func _voice_cue() -> SoundCue:
	var cue := _cue(AudioBuses.VOICES, 0.0, 20.0, 7, 0.6, 12000.0)
	cue.random_pitch = 1.06
	return cue


## Dauerschleife eines Fahrzeugs auf dem Bus [constant AudioBuses.VEHICLES]:
## ohne Zufall in Tonhöhe und Lautstärke, weil [TankEngineVoice] beides
## selbst führt. [param max_db] begrenzt die Lautstärke aus der Nähe,
## [param unit_size] bestimmt die Reichweite, [param cutoff_hz] die Höhen in
## der Ferne; hörbar bis 350 m. Die Höhen aus der Nähe nimmt der Tiefpass des
## Busses [constant AudioBuses.VEHICLES] heraus (siehe [code]default_bus_layout.tres[/code]).
static func _loop_cue(volume_db: float, max_db: float, unit_size: float, cutoff_hz: float) -> SoundCue:
	var cue := _cue(AudioBuses.VEHICLES, volume_db, unit_size, 0, 0.0, cutoff_hz)
	cue.max_db = max_db
	cue.max_distance = 350.0
	cue.random_pitch = 1.0
	cue.random_volume_db = 0.0
	return cue


## Klang ohne Position (Oberfläche, Musik, Umgebungsteppich).
## [param volume_db] ist die Grundlautstärke in Dezibel.
static func _flat_cue(bus: StringName, volume_db: float = 0.0) -> SoundCue:
	var cue := SoundCue.new()
	cue.bus = bus
	cue.volume_db = volume_db
	cue.positional = false
	cue.random_pitch = 1.0
	cue.random_volume_db = 0.0
	return cue
