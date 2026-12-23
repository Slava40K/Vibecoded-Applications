class_name TimeOfDay
extends Resource
## Tageszeit (Graphics-Modelling): ein Licht mit Namen und Häufigkeit.
##
## Reine Beschreibung ohne Verhalten, das Gegenstück zu [WeatherType] beim
## Wetter. [TimeOfDayCatalog] sammelt die Tageszeiten einer Karte und würfelt
## daraus, [DaytimeDirector] stellt Sonne und Himmel danach ein. Fertige
## Tageszeiten liegen als Ressourcen in
## [code]assets/environment/daytime/[/code].

## Kennung der Tageszeit, etwa [code]&"abend"[/code].
@export var id: StringName = &""
## Name der Tageszeit für Anzeigen und Meldungen.
@export var title: String = ""
## Licht dieser Tageszeit. [DaylightVariator] wandelt es bei jeder Verwendung
## leicht ab.
@export var light: Daylight
## Häufigkeit im Verhältnis zu den anderen Tageszeiten (0 = wird nie
## gewürfelt, 2 = doppelt so oft wie eine Tageszeit mit 1).
@export_range(0.0, 10.0) var weight: float = 1.0


## Liefert, ob die Tageszeit gewürfelt werden kann: mit Licht und mit
## Häufigkeit über 0.
func is_pickable() -> bool:
	return light != null and weight > 0.0
