class_name ScatterLayer
extends RefCounted
## Eine Sorte Streugut mit ihrer Regel, wo sie wächst oder liegt (Graphics-Modelling).
##
## Entwurfsmuster: [b]Strategy[/b]. [GroundScatter] kennt nur diese Schnittstelle:
## Es würfelt Kandidaten, fragt [method weight] nach der Wahrscheinlichkeit an
## dieser Stelle und setzt bei Erfolg ein Exemplar. Jede Unterklasse ist eine
## eigene Regel (Gras meidet Wege, Farn braucht Wald, Stoppeln stehen nur auf
## Feldern …). Neue Sorten: Unterklasse anlegen und in [method standard_layers] eintragen.

## Art des Modells ([enum ScatterMeshLibrary.Kind]).
var kind: int = ScatterMeshLibrary.Kind.GRASS
## Wie viele Formen des Modells gemischt werden (1 … [constant ScatterMeshLibrary.VARIANTS]).
var variants: int = 2
## Kandidaten je Quadratmeter (obere Grenze der Dichte).
var density: float = 0.1
## Kantenlänge einer Kachel in Metern (dichte Sorten klein, seltene groß).
var chunk_size: float = 32.0
## Entfernung zur Kamera in Metern, ab der die Exemplare ganz verschwunden sind;
## ab 72 % davon schrumpfen sie weich in den Boden.
var view_distance: float = 100.0
## Kleinster und größter Maßstab eines Exemplars.
var scale_min: float = 0.8
var scale_max: float = 1.3
## Ob die Exemplare Schatten werfen (Gras nicht: zu teuer für zu wenig Wirkung).
var casts_shadow: bool = true
## Reihenabstand in Metern (> 0: Exemplare stehen in Reihen entlang z, ohne Drehung).
var row_spacing: float = 0.0
## Größter Anteil dürrer Farbe je Exemplar (0 = keiner).
var dryness: float = 0.0


## Wahrscheinlichkeit 0..1, dass an der Stelle [param sample] ein Exemplar steht.
func weight(_sample: ScatterSample) -> float:
	return 0.0


## Liefert die Sorten der Standardkarte in fester Reihenfolge.
static func standard_layers() -> Array[ScatterLayer]:
	var layers: Array[ScatterLayer] = [
		Grass.new(), TallGrass.new(), Stubble.new(), Fern.new(), Bush.new(), Rock.new(),
		Stump.new(), Log.new(), Debris.new(),
	]
	return layers


## Wiese: überall, wo weder Weg, Feld, Krater noch Graben ist; im Wald lichter.
class Grass:
	extends ScatterLayer

	func _init() -> void:
		kind = ScatterMeshLibrary.Kind.GRASS
		variants = 3
		density = 0.42
		view_distance = 105.0
		scale_min = 0.8
		scale_max = 1.45
		casts_shadow = false
		dryness = 0.6

	func weight(sample: ScatterSample) -> float:
		if sample.is_bare() or sample.field > 0.3:
			return 0.0
		return (0.3 + 0.7 * sample.clump) * (1.0 - 0.5 * sample.trees)


## Hohes dürres Gras in zusammenhängenden Beständen.
class TallGrass:
	extends ScatterLayer

	func _init() -> void:
		kind = ScatterMeshLibrary.Kind.TALL_GRASS
		variants = 2
		density = 0.07
		view_distance = 150.0
		scale_min = 0.8
		scale_max = 1.3
		casts_shadow = false
		dryness = 0.3

	func weight(sample: ScatterSample) -> float:
		if sample.is_bare() or sample.field > 0.3:
			return 0.0
		return smoothstep(0.55, 0.72, sample.patch) * (0.35 + 0.65 * sample.clump)


## Stoppeln in den Reihen abgeernteter Felder.
class Stubble:
	extends ScatterLayer

	func _init() -> void:
		kind = ScatterMeshLibrary.Kind.STUBBLE
		variants = 2
		density = 0.3
		view_distance = 90.0
		scale_min = 0.85
		scale_max = 1.2
		casts_shadow = false
		row_spacing = 0.9

	func weight(sample: ScatterSample) -> float:
		if sample.field < 0.55 or sample.road > 0.25 or sample.crater > 0.2:
			return 0.0
		return 0.45 + 0.55 * sample.clump


## Farn als Unterwuchs, nur wo Bäume stehen.
class Fern:
	extends ScatterLayer

	func _init() -> void:
		kind = ScatterMeshLibrary.Kind.FERN
		variants = 2
		density = 0.12
		view_distance = 125.0
		scale_min = 0.8
		scale_max = 1.5
		casts_shadow = false
		dryness = 0.5

	func weight(sample: ScatterSample) -> float:
		if sample.is_bare() or sample.field > 0.3:
			return 0.0
		return sample.trees * (0.3 + 0.7 * sample.clump)


## Büsche am Waldrand und in lockeren Hecken über die Flur.
class Bush:
	extends ScatterLayer

	func _init() -> void:
		kind = ScatterMeshLibrary.Kind.BUSH
		variants = 3
		density = 0.012
		chunk_size = 96.0
		view_distance = 340.0
		scale_min = 0.8
		scale_max = 1.5
		dryness = 0.4

	func weight(sample: ScatterSample) -> float:
		if sample.is_bare() or sample.field > 0.2:
			return 0.0
		var edge := clampf(1.0 - absf(sample.trees - 0.35) / 0.35, 0.0, 1.0) * 0.9
		var hedge := smoothstep(0.6, 0.8, sample.patch) * 0.45
		return maxf(edge, hedge)


## Feldsteine, verstreut; auf Wegen und in Gräben keine.
class Rock:
	extends ScatterLayer

	func _init() -> void:
		kind = ScatterMeshLibrary.Kind.ROCK
		variants = 3
		density = 0.007
		chunk_size = 96.0
		view_distance = 280.0
		scale_min = 0.7
		scale_max = 1.9

	func weight(sample: ScatterSample) -> float:
		if sample.road > 0.25 or sample.wall > 0.05:
			return 0.0
		return (0.35 + 0.65 * sample.clump) * (0.3 if sample.field > 0.3 else 1.0)


## Baumstümpfe im Wald (gefällt oder zerschossen).
class Stump:
	extends ScatterLayer

	func _init() -> void:
		kind = ScatterMeshLibrary.Kind.STUMP
		variants = 3
		density = 0.009
		chunk_size = 96.0
		view_distance = 280.0
		scale_min = 0.8
		scale_max = 1.3

	func weight(sample: ScatterSample) -> float:
		if sample.road > 0.25 or sample.wall > 0.05 or sample.crater > 0.6:
			return 0.0
		return sample.trees * 0.9


## Liegende Stämme und Asthaufen im Wald.
class Log:
	extends ScatterLayer

	func _init() -> void:
		kind = ScatterMeshLibrary.Kind.LOG
		variants = 3
		density = 0.006
		chunk_size = 96.0
		view_distance = 300.0
		scale_min = 0.8
		scale_max = 1.2

	func weight(sample: ScatterSample) -> float:
		if sample.is_bare() or sample.field > 0.2:
			return 0.0
		return sample.trees * 0.9


## Auswurf rund um Krater: Erdbrocken, Steine, Holzsplitter.
class Debris:
	extends ScatterLayer

	func _init() -> void:
		kind = ScatterMeshLibrary.Kind.DEBRIS
		variants = 3
		density = 0.3
		view_distance = 115.0
		scale_min = 0.7
		scale_max = 1.5

	func weight(sample: ScatterSample) -> float:
		if sample.wall > 0.05 or sample.crater < 0.06:
			return 0.0
		return 0.3 if sample.crater > 0.75 else 0.85
