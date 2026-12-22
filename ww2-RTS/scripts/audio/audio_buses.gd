class_name AudioBuses
extends Object
## Namensraum für die Audio-Busse aus [code]res://default_bus_layout.tres[/code].
##
## Zuständig: Agent "Audio-Design". Busse sind die Mischpult-Kanäle von Godot:
## Jeder Klang läuft über genau einen Bus, dort wirken Lautstärke und Effekte
## (Kompressor, Hall, Filter) auf alle Klänge dieses Kanals gemeinsam.
## Aufbau: [code]Master[/code] (Limiter) ← Waffen (Kompressor), Stimmen
## (Hochpass), Umgebung, Musik, Oberflaeche, Innenhall (nur Hall, für
## [Area3D]-Hallzonen in Häusern), Fahrzeuge (Motoren und Ketten; Tiefpass
## 2,2 kHz, Kompressor, Limiter bei −9 dB, Regler −3 dB);
## Gedaempft (Tiefpass) ← Klänge hinter Wänden, weiter an Waffen.
##
## Die Namen sind ASCII, damit sie in Dateien und Skripten eindeutig bleiben.

## Hauptausgang mit Limiter gegen Übersteuern.
const MASTER: StringName = &"Master"
## Schüsse, Einschläge, Explosionen.
const WEAPONS: StringName = &"Waffen"
## Befehle, Rufe, Schreie.
const VOICES: StringName = &"Stimmen"
## Wind, Vögel, Schritte, umfallende Bäume und Zäune.
const AMBIENCE: StringName = &"Umgebung"
## Hintergrundmusik.
const MUSIC: StringName = &"Musik"
## Klicks und Meldungen der Benutzeroberfläche.
const UI: StringName = &"Oberflaeche"
## Reiner Hallanteil für Innenräume (Ziel von [member Area3D.reverb_bus_name]).
const INTERIOR: StringName = &"Innenhall"
## Klänge, deren Weg zum Ohr durch Gelände oder Gebäude verdeckt ist (Tiefpass 900 Hz).
const MUFFLED: StringName = &"Gedaempft"
## Motoren und Ketten der Panzer (Dauerschleifen, eigener Regler). Der Tiefpass
## nimmt die schrillen Höhen heraus, Kompressor und Limiter begrenzen die
## Spitzen, auch wenn mehrere Panzer nah beieinander fahren. Der Regler steht
## auf −3 dB (Nutzerwunsch 21.12.2026: Motoren insgesamt leiser).
const VEHICLES: StringName = &"Fahrzeuge"


## Setzt die Lautstärke von [param bus] linear (0 = stumm, 1 = unverändert).
## Unbekannte Busse werden ignoriert und als Warnung gemeldet.
static func set_volume_linear(bus: StringName, value: float) -> void:
	var index := AudioServer.get_bus_index(bus)
	if index < 0:
		push_warning("AudioBuses: unbekannter Bus '%s'" % bus)
		return
	AudioServer.set_bus_volume_linear(index, clampf(value, 0.0, 2.0))


## Liefert die lineare Lautstärke von [param bus] oder 0, falls er fehlt.
static func get_volume_linear(bus: StringName) -> float:
	var index := AudioServer.get_bus_index(bus)
	return AudioServer.get_bus_volume_linear(index) if index >= 0 else 0.0


## Liefert [code]true[/code], wenn [param bus] im aktuellen Layout existiert.
static func exists(bus: StringName) -> bool:
	return AudioServer.get_bus_index(bus) >= 0
