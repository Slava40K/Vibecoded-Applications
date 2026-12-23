class_name WeatherType
extends Resource
## Wetterlage (Graphics-Modelling): eine Himmelsstimmung mit Namen, Häufigkeit
## und den Wetterlagen, die auf sie folgen dürfen.
##
## Reine Beschreibung ohne Verhalten. [WeatherCatalog] sammelt die Wetterlagen
## einer Karte und würfelt daraus, [WeatherDirector] lässt den Himmel zur
## gewählten Stimmung überblenden. Fertige Wetterlagen liegen als Ressourcen in
## [code]assets/environment/weather/[/code].

## Kennung der Wetterlage, etwa [code]&"leichter_regen"[/code].
@export var id: StringName = &""
## Name der Wetterlage für Anzeigen und Meldungen.
@export var title: String = ""
## Stimmung des Himmels in dieser Wetterlage. [MoodVariator] wandelt sie bei
## jeder Verwendung leicht ab.
@export var mood: SkyMood
## Häufigkeit im Verhältnis zu den anderen Wetterlagen (0 = wird nie
## gewürfelt, 2 = doppelt so oft wie eine Wetterlage mit 1).
@export_range(0.0, 10.0) var weight: float = 1.0
## Kennungen der Wetterlagen, die im Lauf einer Runde auf diese folgen dürfen.
## So schlägt heiteres Wetter nicht in wenigen Minuten in Regen um. Leer
## heißt: jede andere Wetterlage darf folgen.
@export var follow_ups: Array[StringName] = []


## Liefert, ob es in dieser Wetterlage regnet.
func is_rainy() -> bool:
	return mood != null and mood.rain > 0.0
