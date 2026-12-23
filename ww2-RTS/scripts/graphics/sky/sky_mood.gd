class_name SkyMood
extends Resource
## Stimmung des Himmels (Graphics-Modelling): alle Werte, die sich mit dem
## Wetter ändern.
##
## Eine Stimmung ist reine Beschreibung ohne Verhalten. [SkyDirector] liest
## sie und verteilt die Werte an den Himmel-Shader
## ([code]assets/shaders/sky.gdshader[/code]), an die Wolkenschatten am Boden,
## an den Nebel und an das Umgebungslicht. Fertige Stimmungen liegen als
## Ressourcen in [code]assets/environment/moods/[/code].[br][br]
## Ein künftiges Wettersystem braucht nur diese Klasse und
## [method SkyDirector.transition_to]: Es wählt eine Stimmung (oder mischt
## zwei mit [method blended]) und lässt den Himmel dorthin überblenden.[br][br]
## Neue Werte: hier als [code]@export[/code] anlegen (float, Vector2 oder
## Color), dann überblendet [method blended] sie von selbst. Wer sie auswertet,
## steht in den Unterklassen von [SkyMoodReceiver].

@export_group("Wolken")
## Anteil des Himmels, den Haufenwolken bedecken (0 = wolkenlos,
## 0,5 = aufgelockert, 1 = geschlossene Decke). Steuert auch, wie viel Boden
## im Wolkenschatten liegt.
@export_range(0.0, 1.0) var cloud_coverage: float = 0.5
## Dichte der Wolken (0 = dünn und hell, 1 = schwer und dunkel).
@export_range(0.0, 1.0) var cloud_density: float = 0.55
## Wie stark die Wolkenränder ausfransen (0 = glatte Ballen, 1 = zerrissen).
@export_range(0.0, 1.0) var cloud_erosion: float = 0.55
## Höhe der Wolkenunterseite über dem Boden in Metern.
@export_range(300.0, 6000.0) var cloud_base: float = 1300.0
## Dicke der Wolkenschicht in Metern.
@export_range(200.0, 6000.0) var cloud_thickness: float = 2000.0
## Schleierwolken in großer Höhe (0 = keine, 1 = dichter Schleier).
@export_range(0.0, 1.0) var cirrus_amount: float = 0.35

@export_group("Luft")
## Dunst in der ganzen Lufthülle (1 = klare Luft, 4 = diesig).
@export_range(0.0, 12.0) var haze: float = 1.6
## Dichter Dunst dicht über dem Boden, der den Horizont weich macht.
@export_range(0.0, 2.0) var ground_haze: float = 0.35
## Helligkeit des ganzen Himmels (1 = wie gerechnet). Wirkt auch auf das
## Umgebungslicht der Karte, weil es aus dem Himmel kommt.
@export_range(0.0, 4.0) var sky_energy: float = 1.0
## Belichtung des ganzen Bilds als Faktor auf den Wert der Umgebung (1 = wie
## eingestellt, darüber heller). Hellt anders als [member sky_energy] auch das
## Sonnenlicht und alles Beleuchtete auf, wie ein Auge, das sich an wenig
## Licht gewöhnt hat.
@export_range(0.25, 4.0) var exposure: float = 1.0

@export_group("Niederschlag")
## Stärke des Regens (0 = trocken, rund 0,35 = leichter Regen, 1 = Wolkenbruch).
## Der Himmel selbst wertet den Wert nicht aus; ihn lesen die Wettereffekte
## ([RainEffect] für die Tropfen, [GroundWetness] für den nassen Boden).
@export_range(0.0, 1.0) var rain: float = 0.0

@export_group("Wind")
## Wind in Wolkenhöhe in Metern je Sekunde (x nach Osten, y nach Süden, also
## die z-Achse der Karte). Wolken und Wolkenschatten ziehen mit ihm.
@export var wind: Vector2 = Vector2(-2.8, -1.0)

@export_group("Boden")
## Wie dunkel die Wolkenschatten am Boden sind (0 = keine, 1 = ganz ohne
## Sonnenlicht).
@export_range(0.0, 1.0) var cloud_shadow_strength: float = 0.55
## Farbe des Dunsts über dem Gelände. Mit der Entfernung geht sie in die
## Farbe des Himmels über ([member Environment.fog_aerial_perspective]).
@export var fog_color: Color = Color(0.52, 0.48, 0.42)
## Dichte des Dunsts über dem Gelände.
@export_range(0.0, 0.05, 0.0001) var fog_density: float = 0.0025
## Wie stark der Dunst auch den Himmel selbst zudeckt (0 = gar nicht,
## 1 = der Himmel verschwindet im Nebel).
@export_range(0.0, 1.0) var fog_sky_affect: float = 0.0
## Farbe des festen Aufhelllichts. Es steht für das Licht, das vom
## sonnenbeschienenen Boden zurückkommt, und hält Schattenseiten warm. Unter
## geschlossener Decke grauer und dunkler wählen.
@export var fill_color: Color = Color(0.75, 0.6, 0.38)
## Anteil des Aufhelllichts am Umgebungslicht (0 = alles Umgebungslicht kommt
## aus dem Himmel, 1 = nur Aufhelllicht).
@export_range(0.0, 1.0) var fill_amount: float = 0.4

## Typen, die [method blended] überblenden kann.
const BLENDABLE_TYPES: Array[int] = [TYPE_FLOAT, TYPE_VECTOR2, TYPE_COLOR]

## Namen der überblendbaren Werte; einmal aus der Klasse gelesen.
static var _blendable: Array[StringName] = []


## Liefert die Namen aller Werte, die [method blended] überblendet.
static func blendable_names() -> Array[StringName]:
	if _blendable.is_empty():
		for property: Dictionary in SkyMood.new().get_property_list():
			var is_own: bool = property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE
			if is_own and property["type"] in BLENDABLE_TYPES:
				_blendable.append(StringName(property["name"]))
	return _blendable


## Liefert eine neue Stimmung zwischen dieser und [param other].
## [param weight] 0 ergibt diese, 1 ergibt [param other]; Werte außerhalb
## werden begrenzt. Beide Ausgangsstimmungen bleiben unverändert.
func blended(other: SkyMood, weight: float) -> SkyMood:
	var result := SkyMood.new()
	var w := clampf(weight, 0.0, 1.0)
	for value_name in blendable_names():
		result.set(value_name, lerp(get(value_name), other.get(value_name), w))
	return result


## Liefert eine unabhängige Kopie dieser Stimmung.
func copy() -> SkyMood:
	return blended(self, 0.0)
