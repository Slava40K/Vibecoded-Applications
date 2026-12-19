class_name SoundCue
extends Resource
## Klang-Rezept: welcher Klang auf welchem Bus mit welcher Reichweite spielt.
##
## Entwurfsmuster: [b]Flyweight[/b] und [b]Prototype[/b]. Jeder Cue existiert
## genau einmal in der [SoundLibrary] und wird von allen Abspielvorgängen
## geteilt (Flyweight; der veränderliche Zustand wie Position steckt im
## Abspieler, nicht im Cue). Voreinstellungen je Klangart sind Prototypen,
## aus denen [SoundLibraryBuilder] per [method clone_with_stream] die
## konkreten Cues kopiert.
##
## Varianten (mehrere Aufnahmen desselben Geräuschs) stecken in einem
## [AudioStreamRandomizer], der zusätzlich Tonhöhe und Lautstärke leicht
## zufällig verändert.

## Abzuspielender Klang, meist ein [AudioStreamRandomizer] mit Varianten.
@export var stream: AudioStream
## Ziel-Bus (siehe [AudioBuses]).
@export var bus: StringName = AudioBuses.WEAPONS
## Grundlautstärke in Dezibel.
@export_range(-40.0, 12.0, 0.5) var volume_db: float = 0.0
## Höchste Lautstärke in Dezibel, die der 3D-Klang auch ganz nah erreicht.
@export_range(-24.0, 6.0, 0.5) var max_db: float = 3.0
## Entfernung in Metern, ab der der Klang leiser wird (größer = weiter hörbar).
@export var unit_size: float = 10.0
## Entfernung in Metern, ab der der Klang gar nicht mehr spielt (0 = unbegrenzt).
@export var max_distance: float = 0.0
## Grenzfrequenz in Hz, auf die Godot ferne Klänge dämpft (Luft schluckt Höhen).
@export var distance_cutoff_hz: float = 20500.0
## Zufällige Tonhöhe als Faktor (1.0 = aus, 1.06 = ±6 %).
@export_range(1.0, 1.5, 0.01) var random_pitch: float = 1.04
## Zufällige Lautstärke-Abweichung in Dezibel.
@export_range(0.0, 6.0, 0.5) var random_volume_db: float = 1.0
## Vorrang im [VoicePool]: Höherer Wert verdrängt niedrigere, wenn alle Abspieler belegt sind.
@export var priority: int = 0
## Mindestabstand in Sekunden zwischen zwei Abspielvorgängen dieses Cues (gegen Klangbrei).
@export var min_interval: float = 0.0
## [code]true[/code]: spielt an einer Position in der Welt; [code]false[/code]: ohne Position (Oberfläche, Musik).
@export var positional: bool = true


## Liefert eine Kopie dieses Cues mit [param new_stream] (Prototype).
## Varianteneinstellungen ([member random_pitch], [member random_volume_db])
## werden auf einen [AudioStreamRandomizer] übertragen.
func clone_with_stream(new_stream: AudioStream) -> SoundCue:
	var copy := duplicate() as SoundCue
	copy.stream = new_stream
	var randomizer := new_stream as AudioStreamRandomizer
	if randomizer:
		randomizer.random_pitch = random_pitch
		randomizer.random_volume_offset_db = random_volume_db
	return copy


## Überträgt die Einstellungen auf einen 3D-Abspieler.
## [param extra_db] wird zur Grundlautstärke addiert (z. B. aus der Schallausbreitung).
func configure_3d(player: AudioStreamPlayer3D, extra_db: float = 0.0) -> void:
	player.stream = stream
	player.bus = bus
	player.volume_db = volume_db + extra_db
	player.max_db = max_db
	player.unit_size = unit_size
	player.max_distance = max_distance
	player.attenuation_filter_cutoff_hz = distance_cutoff_hz
	player.attenuation_filter_db = -24.0


## Überträgt die Einstellungen auf einen Abspieler ohne Position.
func configure_2d(player: AudioStreamPlayer, extra_db: float = 0.0) -> void:
	player.stream = stream
	player.bus = bus
	player.volume_db = volume_db + extra_db
