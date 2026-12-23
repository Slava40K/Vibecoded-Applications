class_name Daylight
extends Resource
## Licht einer Tageszeit (Graphics-Modelling): Stand, Farbe und Stärke der
## Sonne und was die Tageszeit an Dunst und Aufhelllicht ändert.
##
## Reine Beschreibung ohne Verhalten, das Gegenstück zu [SkyMood] beim Wetter.
## [DaytimeDirector] stellt damit die Sonne ([SunLight]) und legt über einen
## [DaylightFilter] die Faktoren auf die Stimmung des Wetters. Die Farben des
## Himmels selbst (Blau, Abendrot) stehen nicht hier: Der Himmel-Shader
## rechnet sie aus dem Sonnenstand.[br][br]
## Die Vorgaben sind der späte Nachmittag, also der Stand von
## [code]sun.tscn[/code]: Mit ihnen sieht die Karte aus wie ohne Tageszeit.
## [br][br]
## Neue Werte: hier als [code]@export[/code] anlegen (float oder Color), dann
## überblendet [method blended] sie von selbst.

@export_group("Sonne")
## Höhe der Sonne über dem Horizont in Grad.
@export_range(0.0, 89.0) var sun_elevation: float = 28.0
## Himmelsrichtung, in der die Sonne steht, in Grad wie auf dem Kompass:
## 0 = Norden (−Z, Seite des Gegners), 90 = Osten, 180 = Süden (Seite des
## Spielers), 270 = Westen.
@export_range(0.0, 360.0) var sun_azimuth: float = 230.0
## Farbe des Sonnenlichts am Boden.
@export var sun_color: Color = Color(1.0, 0.84, 0.62)
## Stärke des Sonnenlichts.
@export_range(0.0, 8.0) var sun_energy: float = 1.6
## Deckkraft der Sonnenschatten (1 = schwarz ohne Umgebungslicht).
@export_range(0.0, 1.0) var shadow_opacity: float = 0.85

@export_group("Bild")
## Faktor auf die Belichtung des ganzen Bilds ([member SkyMood.exposure]).
## Über 1 hellt bei tiefer Sonne alles auf, damit das Gefecht lesbar bleibt.
@export_range(0.25, 4.0) var exposure_scale: float = 1.0

@export_group("Luft")
## Faktor auf die Helligkeit des Himmels ([member SkyMood.sky_energy]) und
## damit auf das Umgebungslicht aus dem Himmel. Über 1 hellt bei tiefer Sonne
## die Schattenseiten auf.
@export_range(0.0, 4.0) var sky_energy_scale: float = 1.0
## Faktor auf den Dunst der Lufthülle ([member SkyMood.haze]).
@export_range(0.0, 4.0) var haze_scale: float = 1.0
## Faktor auf den Dunst dicht über dem Boden ([member SkyMood.ground_haze]).
## Über 1 gibt Morgendunst am Horizont.
@export_range(0.0, 4.0) var ground_haze_scale: float = 1.0

@export_group("Boden")
## Faktor auf die Dichte des Dunsts über dem Gelände
## ([member SkyMood.fog_density]).
@export_range(0.0, 4.0) var fog_density_scale: float = 1.0
## Farbfaktor auf den Dunst über dem Gelände ([member SkyMood.fog_color]).
## Weiß ändert nichts.
@export var fog_tint: Color = Color.WHITE
## Farbfaktor auf das feste Aufhelllicht ([member SkyMood.fill_color]). Weiß
## ändert nichts; am Abend dunkler und röter.
@export var fill_tint: Color = Color.WHITE

## Typen, die [method blended] überblenden kann.
const BLENDABLE_TYPES: Array[int] = [TYPE_FLOAT, TYPE_COLOR]
## Wert, der als Winkel auf dem kürzeren Weg überblendet wird.
const AZIMUTH: StringName = &"sun_azimuth"

## Namen der überblendbaren Werte; einmal aus der Klasse gelesen.
static var _blendable: Array[StringName] = []


## Liefert die Namen aller Werte, die [method blended] überblendet.
static func blendable_names() -> Array[StringName]:
	if _blendable.is_empty():
		for property: Dictionary in Daylight.new().get_property_list():
			var is_own: bool = property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE
			if is_own and property["type"] in BLENDABLE_TYPES:
				_blendable.append(StringName(property["name"]))
	return _blendable


## Liefert ein neues Licht zwischen diesem und [param other].
## [param weight] 0 ergibt dieses, 1 ergibt [param other]; Werte außerhalb
## werden begrenzt. Die Himmelsrichtung der Sonne dreht auf dem kürzeren Weg.
## Beide Ausgangswerte bleiben unverändert.
func blended(other: Daylight, weight: float) -> Daylight:
	var result := Daylight.new()
	var w := clampf(weight, 0.0, 1.0)
	for value_name in blendable_names():
		result.set(value_name, lerp(get(value_name), other.get(value_name), w))
	result.set(AZIMUTH, fposmod(rad_to_deg(
			lerp_angle(deg_to_rad(sun_azimuth), deg_to_rad(other.sun_azimuth), w)), 360.0))
	return result


## Liefert eine unabhängige Kopie dieses Lichts.
func copy() -> Daylight:
	return blended(self, 0.0)
