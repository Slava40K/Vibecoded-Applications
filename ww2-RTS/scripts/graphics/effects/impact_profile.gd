class_name ImpactProfile
extends RefCounted
## Beschreibt den Einschlag einer Kugel auf einer Oberfläche: welche Teilchen
## fliegen und welche Wolke entsteht (Graphics-Modelling).
##
## Entwurfsmuster: [b]Flyweight[/b] mit [b]Factory Method[/b]. Für jede
## Oberfläche ([Surface]) gibt es genau ein Profil ([method for_surface]),
## das alle Einschläge teilen. Unbekannte Oberflächen bekommen das Profil des
## Erdbodens. Neue Oberfläche: in [method _create] einen Zweig ergänzen.
##
## Ein Profil besteht aus Schichten ([member layers]). Jede Schicht ist ein
## Partikelstoß mit dem Pixel-Shader: zuerst die fliegenden Brocken, Splitter
## oder Tropfen, dann die Staub- oder Blutwolke, die sich in einzelne Pixel
## auflöst. Die Schlüssel einer Schicht:
## [code]name[/code], [code]amount[/code], [code]lifetime[/code] (Sekunden),
## [code]spread[/code] (Grad), [code]vel[/code] (Vector2 min/max in m/s),
## [code]gravity[/code] (Vector3), [code]damping[/code], [code]size[/code]
## (Vector2 min/max in Metern), [code]grow[/code] (Array aus [t, Faktor]),
## [code]tints[/code] (Farben, von denen jedes Teilchen zufällig eine bekommt),
## [code]fade[/code] (Array aus [t, Deckkraft]), [code]pixels[/code] (Pixel je
## Teilchen), [code]ragged[/code] (Rand 0..1), [code]glow[/code],
## [code]radius[/code] (Streuung des Ursprungs), [code]cloud[/code]
## (true = Wolke, wird auch in der Ferne gezeigt).

## Längste erlaubte Dauer eines Einschlags in Sekunden (Tests räumen nach 1 s auf).
const MAX_LIFETIME: float = 0.9

## Oberfläche dieses Profils.
var surface: StringName = Surface.GROUND
## Dauer in Sekunden, nach der der ganze Effekt entfernt wird.
var lifetime: float = 0.85
## Anteil der Sprührichtung nach oben.
var lift: float = 1.0
## Anteil der Sprührichtung zurück zum Schützen (negativ: in Schussrichtung weiter).
var back_spray: float = 0.3
## Partikelschichten (siehe Klassenbeschreibung).
var layers: Array[Dictionary] = []

## Fertige Profile: Oberfläche -> [ImpactProfile].
static var _cache: Dictionary = {}


## Liefert das Profil für [param surface_id]; unbekannte Oberflächen bekommen das des Erdbodens.
static func for_surface(surface_id: StringName) -> ImpactProfile:
	var key := surface_id if surfaces().has(surface_id) else Surface.GROUND
	if not _cache.has(key):
		_cache[key] = _create(key)
	return _cache[key]


## Alle Oberflächen mit eigenem Profil.
static func surfaces() -> Array[StringName]:
	return [Surface.GROUND, Surface.EARTH, Surface.WOOD, Surface.STONE, Surface.METAL, Surface.WATER, Surface.FLESH]


## Richtung, in die Teilchen sprühen. [param incoming] ist die Flugrichtung
## der Kugel (Nullvektor = unbekannt, dann senkrecht nach oben).
func spray_direction(incoming: Vector3) -> Vector3:
	var direction := Vector3.UP * lift
	if incoming.length_squared() > 1e-6:
		direction -= incoming.normalized() * back_spray
	if direction.length_squared() < 1e-6:
		return Vector3.UP
	direction = direction.normalized()
	if direction.y < 0.12:
		# Nie in den Boden hinein sprühen
		direction.y = 0.12
		direction = direction.normalized()
	return direction


## Längste Lebensdauer eines Teilchens in Sekunden.
func longest_particle_lifetime() -> float:
	var longest := 0.0
	for layer in layers:
		longest = maxf(longest, float(layer.get("lifetime", 0.5)))
	return longest


# ---------------------------------------------------------------- Profile

## Baut das Profil einer Oberfläche.
static func _create(surface_id: StringName) -> ImpactProfile:
	var profile := ImpactProfile.new()
	profile.surface = surface_id
	match surface_id:
		Surface.EARTH:
			# Aufgeschüttete Erde, Sandsäcke: sandiger, mehr Staub
			profile.lift = 0.9
			profile.back_spray = 0.45
			profile.layers = [
				_chunks(12, Vector2(2.2, 5.2), 40.0, Vector2(0.06, 0.13),
						[Color(0.2, 0.16, 0.11), Color(0.3, 0.24, 0.17), Color(0.4, 0.34, 0.25), Color(0.35, 0.3, 0.22)]),
				_cloud(7, Vector2(0.4, 1.7), Vector2(0.32, 0.6), Color(0.33, 0.28, 0.21), Color(0.43, 0.39, 0.32)),
			]
		Surface.WOOD:
			# Helle Splitter und Rindenstücke, kleine braune Wolke
			profile.lift = 0.45
			profile.back_spray = 0.75
			profile.layers = [
				_chunks(11, Vector2(2.0, 5.5), 42.0, Vector2(0.05, 0.12),
						[Color(0.56, 0.46, 0.3), Color(0.48, 0.38, 0.24), Color(0.24, 0.18, 0.12), Color(0.62, 0.53, 0.37)]),
				_cloud(4, Vector2(0.3, 1.1), Vector2(0.2, 0.36), Color(0.3, 0.24, 0.17), Color(0.4, 0.34, 0.26)),
			]
		Surface.STONE:
			# Mauerwerk: Steinsplitter, Ziegelbrocken, Putz; heller Staub
			profile.lift = 0.4
			profile.back_spray = 0.8
			profile.layers = [
				_chunks(13, Vector2(2.5, 6.5), 44.0, Vector2(0.05, 0.13),
						[Color(0.44, 0.43, 0.4), Color(0.3, 0.3, 0.28), Color(0.42, 0.23, 0.17), Color(0.56, 0.54, 0.49)]),
				_cloud(7, Vector2(0.4, 1.6), Vector2(0.3, 0.58), Color(0.4, 0.39, 0.37), Color(0.52, 0.51, 0.48)),
			]
		Surface.METAL:
			# Funken und ein Hauch grauer Rauch
			profile.lift = 0.35
			profile.back_spray = 0.85
			profile.layers = [
				{"name": "Funken", "amount": 9, "lifetime": 0.24, "spread": 50.0, "vel": Vector2(5.0, 11.0),
					"gravity": Vector3(0.0, -9.0, 0.0), "size": Vector2(0.04, 0.08), "grow": [[0.0, 1.0], [1.0, 0.4]],
					"tints": [Color(1.0, 0.92, 0.6), Color(1.0, 0.75, 0.35), Color(1.0, 0.55, 0.2)],
					"fade": [[0.0, 1.0], [0.7, 1.0], [1.0, 0.0]], "pixels": 2.0, "ragged": 0.2, "glow": 2.5},
				_cloud(3, Vector2(0.2, 0.8), Vector2(0.16, 0.28), Color(0.28, 0.28, 0.28), Color(0.4, 0.4, 0.4)),
			]
		Surface.WATER:
			# Spritzer senkrecht nach oben und feiner Sprühnebel
			profile.lift = 1.0
			profile.back_spray = 0.1
			profile.layers = [
				_chunks(12, Vector2(2.5, 5.5), 22.0, Vector2(0.05, 0.11),
						[Color(0.6, 0.68, 0.72), Color(0.48, 0.58, 0.63), Color(0.72, 0.77, 0.8)]),
				_cloud(5, Vector2(0.4, 1.2), Vector2(0.22, 0.4), Color(0.5, 0.58, 0.63), Color(0.66, 0.72, 0.76)),
			]
		Surface.FLESH:
			# Blut: Tropfen in Schussrichtung (Austritt), dazu eine pixelige Blutwolke
			profile.lift = 0.4
			profile.back_spray = -0.75
			profile.layers = [
				_chunks(13, Vector2(1.6, 4.8), 34.0, Vector2(0.05, 0.11),
						[Color(0.3, 0.018, 0.016), Color(0.4, 0.03, 0.025), Color(0.48, 0.045, 0.035), Color(0.2, 0.012, 0.012)]),
				{"name": "Wolke", "cloud": true, "amount": 6, "lifetime": 0.55, "spread": 60.0, "vel": Vector2(0.4, 1.5),
					"gravity": Vector3(0.0, -1.4, 0.0), "damping": 2.2, "size": Vector2(0.2, 0.38), "radius": 0.05,
					"grow": [[0.0, 0.45], [0.35, 1.0], [1.0, 1.45]],
					"tints": [Color(0.34, 0.028, 0.022), Color(0.26, 0.018, 0.016), Color(0.4, 0.04, 0.032)],
					"fade": [[0.0, 0.9], [0.35, 0.62], [1.0, 0.0]], "pixels": 5.0, "ragged": 0.85},
			]
		_:
			# Erdboden: Erdbrocken, Grasnarbe und kleine Steine; graubraune Staubwolke
			profile.lift = 1.0
			profile.back_spray = 0.35
			profile.layers = [
				_chunks(13, Vector2(2.4, 6.0), 38.0, Vector2(0.06, 0.14),
						[Color(0.17, 0.13, 0.09), Color(0.27, 0.21, 0.15), Color(0.24, 0.27, 0.16), Color(0.4, 0.39, 0.36)]),
				_cloud(6, Vector2(0.4, 1.6), Vector2(0.3, 0.55), Color(0.3, 0.26, 0.2), Color(0.4, 0.36, 0.3)),
			]
	# Der Effekt bleibt, bis das letzte Teilchen verschwunden ist, aber nie länger als erlaubt
	profile.lifetime = minf(maxf(profile.lifetime, profile.longest_particle_lifetime() + 0.05), MAX_LIFETIME)
	return profile


## Schicht aus fliegenden Brocken, Splittern oder Tropfen, die unter Schwerkraft fallen.
static func _chunks(amount: int, velocity: Vector2, spread: float, size: Vector2, tints: Array) -> Dictionary:
	return {"name": "Brocken", "amount": amount, "lifetime": 0.62, "spread": spread, "vel": velocity,
		"gravity": Vector3(0.0, -13.0, 0.0), "size": size, "grow": [[0.0, 1.0], [1.0, 0.7]], "tints": tints,
		"fade": [[0.0, 1.0], [0.75, 1.0], [1.0, 0.0]], "pixels": 2.0, "ragged": 0.3}


## Schicht aus einer aufquellenden Wolke von [param dark] nach [param light],
## die sich in einzelne Pixel auflöst.
static func _cloud(amount: int, velocity: Vector2, size: Vector2, dark: Color, light: Color) -> Dictionary:
	return {"name": "Wolke", "cloud": true, "amount": amount, "lifetime": 0.7, "spread": 55.0, "vel": velocity,
		"gravity": Vector3(0.0, 0.5, 0.0), "damping": 2.4, "size": size, "radius": 0.08,
		"grow": [[0.0, 0.35], [0.3, 1.0], [1.0, 1.5]], "tints": [dark, dark.lerp(light, 0.5), light],
		"fade": [[0.0, 0.9], [0.4, 0.6], [1.0, 0.0]], "pixels": 6.0, "ragged": 0.8}
