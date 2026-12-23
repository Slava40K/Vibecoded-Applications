class_name PropMaterials
extends RefCounted
## Materialien der Umgebungsmodelle (Graphics-Modelling).
##
## Entwurfsmuster: [b]Flyweight[/b]. Jedes Material gibt es genau einmal, egal
## wie viele Bäume, Häuser oder Halme es benutzen; so bleiben die Draw-Calls
## bündelbar. Die Baumeister nennen nur Schlüssel (z. B. [code]&"bark_spruce"[/code]),
## diese Klasse macht daraus ein [ShaderMaterial] mit pixel_surface.gdshader
## bzw. pixel_foliage.gdshader (Laub, Halme).
##
## Neue Materialien: Eintrag in [constant DEFINITIONS] ergänzen. Erlaubte
## Schlüssel eines Eintrags sind die Uniforms des Shaders sowie
## [code]"foliage"[/code] (bool) für das Laub-Material.

## Muster des Shaders (Zahlen wie in pixel_surface.gdshaderinc).
enum Pattern {
	PLAIN = 0, PLANKS_H = 1, PLANKS_V = 2, BRICKS = 3, PLASTER = 4, ROOF_TILES = 5, THATCH = 6,
	BARK = 7, BIRCH = 8, FOLIAGE = 9, STONE = 10, CHARRED = 11, GLASS = 12, BURLAP = 13,
	RUBBLE = 14, LOGS = 15,
}

## Shader für feste Flächen.
const SURFACE_SHADER: Shader = preload("res://assets/shaders/pixel_surface.gdshader")
## Shader für Laub, Nadeln und Halme.
const FOLIAGE_SHADER: Shader = preload("res://assets/shaders/pixel_foliage.gdshader")
## Pixel pro Meter aller Umgebungsmodelle (vorher 8 im Schmutz-Shader).
const TEXEL_DENSITY: float = 24.0

## Schlüssel für unbekannte Materialien.
const FALLBACK: StringName = &"plain_grey"

## Beschreibung aller Materialien: Schlüssel -> Shader-Parameter.
const DEFINITIONS: Dictionary = {
	&"plain_grey": {"albedo": Color(0.45, 0.44, 0.42), "pattern": Pattern.PLAIN, "accent_amount": 0.0},
	&"barbed_wire": {"albedo": Color(0.42, 0.36, 0.31), "pattern": Pattern.PLAIN, "accent_amount": 0.0, "dirt_height": 0.0},
	# --- Bäume
	&"bark_spruce": {"albedo": Color(0.33, 0.25, 0.19), "accent": Color(0.34, 0.37, 0.25), "accent_amount": 0.35,
		"pattern": Pattern.BARK, "dirt_height": 0.7, "streak_strength": 0.05},
	&"bark_pine": {"albedo": Color(0.46, 0.29, 0.2), "accent": Color(0.3, 0.24, 0.2), "accent_amount": 0.4,
		"pattern": Pattern.BARK, "dirt_height": 0.6, "streak_strength": 0.05},
	&"bark_birch": {"albedo": Color(0.78, 0.76, 0.7), "accent": Color(0.13, 0.12, 0.11), "accent_amount": 0.5,
		"pattern": Pattern.BIRCH, "dirt_height": 0.5, "streak_strength": 0.0, "grime_amount": 0.25},
	&"bark_dead": {"albedo": Color(0.42, 0.39, 0.35), "accent": Color(0.27, 0.25, 0.22), "accent_amount": 0.5,
		"pattern": Pattern.BARK, "dirt_height": 0.6, "saturation": 0.4},
	&"bark_burnt": {"albedo": Color(0.1, 0.09, 0.085), "accent": Color(0.46, 0.44, 0.41), "accent_amount": 0.35,
		"pattern": Pattern.CHARRED, "dirt_height": 0.0, "grime_amount": 0.2},
	&"wood_split": {"albedo": Color(0.66, 0.53, 0.36), "accent": Color(0.4, 0.31, 0.22), "accent_amount": 0.3,
		"pattern": Pattern.PLANKS_V, "pattern_scale": 0.5, "dirt_height": 0.0, "grime_amount": 0.2},
	&"needles_spruce": {"foliage": true, "albedo": Color(0.15, 0.25, 0.16), "accent": Color(0.25, 0.3, 0.17),
		"accent_amount": 0.3, "pattern": Pattern.FOLIAGE, "dirt_height": 0.0, "grime_amount": 0.15, "streak_strength": 0.0,
		"sway_amount": 0.07, "cutout": 0.6, "use_uv": false},
	&"needles_pine": {"foliage": true, "albedo": Color(0.22, 0.31, 0.2), "accent": Color(0.33, 0.35, 0.21),
		"accent_amount": 0.3, "pattern": Pattern.FOLIAGE, "dirt_height": 0.0, "grime_amount": 0.15, "streak_strength": 0.0,
		"sway_amount": 0.06, "cutout": 0.5, "use_uv": false},
	&"leaves_autumn": {"foliage": true, "albedo": Color(0.47, 0.37, 0.17), "accent": Color(0.38, 0.22, 0.12),
		"accent_amount": 0.4, "pattern": Pattern.FOLIAGE, "dirt_height": 0.0, "grime_amount": 0.2, "streak_strength": 0.0,
		"sway_amount": 0.09, "cutout": 0.75, "use_uv": false},
	&"leaves_bush": {"foliage": true, "albedo": Color(0.24, 0.29, 0.16), "accent": Color(0.38, 0.33, 0.18),
		"accent_amount": 0.3, "pattern": Pattern.FOLIAGE, "dirt_height": 0.0, "grime_amount": 0.2, "streak_strength": 0.0,
		"sway_amount": 0.05, "cutout": 0.6, "use_uv": false},
	&"leaves_bramble": {"foliage": true, "albedo": Color(0.3, 0.24, 0.17), "accent": Color(0.2, 0.25, 0.14),
		"accent_amount": 0.45, "pattern": Pattern.FOLIAGE, "dirt_height": 0.0, "grime_amount": 0.25, "streak_strength": 0.0,
		"sway_amount": 0.04, "cutout": 0.8, "use_uv": false},
	# --- Gräser und Kräuter
	&"grass": {"foliage": true, "albedo": Color(0.36, 0.42, 0.22), "accent": Color(0.56, 0.49, 0.28),
		"accent_amount": 0.0, "pattern": Pattern.PLAIN, "dirt_height": 0.0, "grime_amount": 0.0, "streak_strength": 0.0,
		"sway_amount": 0.12, "cutout": 0.0, "vertex_tone": 0.7, "texel_density": 32.0},
	&"grass_dry": {"foliage": true, "albedo": Color(0.58, 0.5, 0.29), "accent": Color(0.4, 0.33, 0.2),
		"accent_amount": 0.25, "pattern": Pattern.PLAIN, "dirt_height": 0.0, "grime_amount": 0.0, "streak_strength": 0.0,
		"sway_amount": 0.14, "cutout": 0.0, "vertex_tone": 0.7, "texel_density": 32.0},
	&"fern": {"foliage": true, "albedo": Color(0.26, 0.34, 0.17), "accent": Color(0.44, 0.33, 0.16),
		"accent_amount": 0.25, "pattern": Pattern.FOLIAGE, "dirt_height": 0.0, "grime_amount": 0.1, "streak_strength": 0.0,
		"sway_amount": 0.06, "cutout": 0.45, "texel_density": 32.0},
	# --- Steine, Erde, Trümmer
	&"rock": {"albedo": Color(0.44, 0.43, 0.4), "accent": Color(0.3, 0.34, 0.24), "accent_amount": 0.3,
		"pattern": Pattern.PLAIN, "dirt_height": 0.12, "use_uv": false, "streak_strength": 0.1},
	&"clod": {"albedo": Color(0.3, 0.24, 0.17), "accent": Color(0.2, 0.17, 0.13), "accent_amount": 0.4,
		"pattern": Pattern.PLAIN, "dirt_height": 0.0, "use_uv": false},
	&"rubble": {"albedo": Color(0.52, 0.46, 0.4), "accent": Color(0.5, 0.27, 0.2), "accent_amount": 0.4,
		"pattern": Pattern.RUBBLE, "dirt_height": 0.1, "use_uv": false, "grime_amount": 0.5},
	# --- Holz
	&"fence_wood": {"albedo": Color(0.41, 0.33, 0.24), "accent": Color(0.42, 0.41, 0.38), "accent_amount": 0.35,
		"pattern": Pattern.PLANKS_H, "dirt_height": 0.25, "grime_amount": 0.45},
	&"fence_post": {"albedo": Color(0.34, 0.27, 0.2), "accent": Color(0.4, 0.39, 0.36), "accent_amount": 0.3,
		"pattern": Pattern.PLANKS_V, "dirt_height": 0.3, "grime_amount": 0.45},
	&"wood_dark": {"albedo": Color(0.27, 0.2, 0.15), "accent": Color(0.36, 0.34, 0.31), "accent_amount": 0.2,
		"pattern": Pattern.PLANKS_H, "dirt_height": 0.0},
	&"wood_beam": {"albedo": Color(0.34, 0.26, 0.18), "accent": Color(0.4, 0.38, 0.34), "accent_amount": 0.25,
		"pattern": Pattern.PLANKS_H, "dirt_height": 0.0},
	&"wood_floor": {"albedo": Color(0.36, 0.29, 0.21), "accent": Color(0.3, 0.27, 0.23), "accent_amount": 0.3,
		"pattern": Pattern.PLANKS_H, "dirt_height": 0.0, "grime_amount": 0.55},
	&"wood_door": {"albedo": Color(0.3, 0.27, 0.2), "accent": Color(0.38, 0.36, 0.32), "accent_amount": 0.2,
		"pattern": Pattern.PLANKS_V, "dirt_height": 0.3},
	&"shutter_green": {"albedo": Color(0.23, 0.33, 0.26), "accent": Color(0.36, 0.36, 0.32), "accent_amount": 0.35,
		"pattern": Pattern.PLANKS_V, "dirt_height": 0.0},
	&"shutter_brown": {"albedo": Color(0.36, 0.24, 0.17), "accent": Color(0.4, 0.37, 0.33), "accent_amount": 0.35,
		"pattern": Pattern.PLANKS_V, "dirt_height": 0.0},
	&"charred": {"albedo": Color(0.17, 0.155, 0.14), "accent": Color(0.25, 0.24, 0.225), "accent_amount": 0.28,
		"pattern": Pattern.CHARRED, "dirt_height": 0.0, "grime_amount": 0.2},
	&"wall_charred": {"albedo": Color(0.18, 0.165, 0.15), "accent": Color(0.27, 0.26, 0.24), "accent_amount": 0.3,
		"pattern": Pattern.PLANKS_H, "dirt_height": 0.4, "grime_amount": 0.5, "streak_strength": 0.2},
	# --- Mauern
	&"wall_plaster_white": {"albedo": Color(0.8, 0.77, 0.68), "accent": Color(0.55, 0.3, 0.23), "accent_amount": 0.3,
		"pattern": Pattern.PLASTER, "dirt_height": 0.55, "streak_strength": 0.35, "grime_amount": 0.45},
	&"wall_plaster_ochre": {"albedo": Color(0.72, 0.6, 0.38), "accent": Color(0.52, 0.3, 0.23), "accent_amount": 0.35,
		"pattern": Pattern.PLASTER, "dirt_height": 0.55, "streak_strength": 0.35, "grime_amount": 0.45},
	&"wall_plaster_grey": {"albedo": Color(0.6, 0.6, 0.57), "accent": Color(0.5, 0.29, 0.23), "accent_amount": 0.45,
		"pattern": Pattern.PLASTER, "dirt_height": 0.6, "streak_strength": 0.4, "grime_amount": 0.5},
	&"wall_plaster_soot": {"albedo": Color(0.4, 0.38, 0.35), "accent": Color(0.36, 0.2, 0.16), "accent_amount": 0.65,
		"pattern": Pattern.PLASTER, "dirt_height": 0.7, "streak_strength": 0.6, "grime_amount": 0.7, "brightness": 0.7},
	&"wall_brick": {"albedo": Color(0.56, 0.3, 0.23), "accent": Color(0.62, 0.59, 0.53), "accent_amount": 1.0,
		"pattern": Pattern.BRICKS, "dirt_height": 0.5, "streak_strength": 0.3, "grime_amount": 0.5},
	&"wall_brick_soot": {"albedo": Color(0.33, 0.2, 0.16), "accent": Color(0.36, 0.34, 0.31), "accent_amount": 1.0,
		"pattern": Pattern.BRICKS, "dirt_height": 0.6, "streak_strength": 0.5, "grime_amount": 0.7, "brightness": 0.75},
	&"wall_logs": {"albedo": Color(0.36, 0.27, 0.19), "accent": Color(0.42, 0.4, 0.36), "accent_amount": 0.25,
		"pattern": Pattern.LOGS, "dirt_height": 0.5, "streak_strength": 0.15},
	&"wall_planks": {"albedo": Color(0.38, 0.31, 0.24), "accent": Color(0.43, 0.42, 0.39), "accent_amount": 0.4,
		"pattern": Pattern.PLANKS_V, "dirt_height": 0.5, "streak_strength": 0.2},
	&"foundation": {"albedo": Color(0.45, 0.44, 0.41), "accent": Color(0.31, 0.34, 0.25), "accent_amount": 0.4,
		"pattern": Pattern.STONE, "dirt_height": 0.3, "streak_strength": 0.2},
	&"chimney": {"albedo": Color(0.5, 0.27, 0.21), "accent": Color(0.5, 0.48, 0.44), "accent_amount": 1.0,
		"pattern": Pattern.BRICKS, "dirt_height": 0.0, "streak_strength": 0.5, "grime_amount": 0.6},
	&"interior": {"albedo": Color(0.2, 0.18, 0.16), "accent": Color(0.3, 0.19, 0.15), "accent_amount": 0.3,
		"pattern": Pattern.PLASTER, "dirt_height": 0.0, "brightness": 0.6},
	# --- Dächer
	&"roof_tile_red": {"albedo": Color(0.52, 0.27, 0.2), "accent": Color(0.3, 0.33, 0.22), "accent_amount": 0.4,
		"pattern": Pattern.ROOF_TILES, "dirt_height": 0.0, "streak_strength": 0.0, "grime_amount": 0.35},
	&"roof_tile_dark": {"albedo": Color(0.3, 0.3, 0.32), "accent": Color(0.27, 0.32, 0.22), "accent_amount": 0.45,
		"pattern": Pattern.ROOF_TILES, "dirt_height": 0.0, "streak_strength": 0.0, "grime_amount": 0.35},
	&"roof_thatch": {"albedo": Color(0.55, 0.47, 0.3), "accent": Color(0.3, 0.32, 0.2), "accent_amount": 0.45,
		"pattern": Pattern.THATCH, "dirt_height": 0.0, "streak_strength": 0.0, "grime_amount": 0.4},
	&"roof_planks": {"albedo": Color(0.33, 0.29, 0.25), "accent": Color(0.42, 0.42, 0.4), "accent_amount": 0.45,
		"pattern": Pattern.PLANKS_V, "dirt_height": 0.0, "grime_amount": 0.5},
	# --- Sonstiges
	&"glass": {"albedo": Color(0.17, 0.2, 0.23), "accent": Color(0.09, 0.09, 0.09), "accent_amount": 0.25,
		"pattern": Pattern.GLASS, "dirt_height": 0.0, "roughness_value": 0.35, "grime_amount": 0.2, "vertex_tone": 0.0},
	&"void": {"albedo": Color(0.035, 0.033, 0.03), "pattern": Pattern.PLAIN, "accent_amount": 0.0, "dirt_height": 0.0,
		"grime_amount": 0.0},
	&"burlap": {"albedo": Color(0.52, 0.46, 0.33), "accent": Color(0.37, 0.31, 0.22), "accent_amount": 0.3,
		"pattern": Pattern.BURLAP, "dirt_height": 0.18, "use_uv": false, "grime_amount": 0.5},
	&"burlap_dark": {"albedo": Color(0.42, 0.37, 0.27), "accent": Color(0.3, 0.26, 0.2), "accent_amount": 0.35,
		"pattern": Pattern.BURLAP, "dirt_height": 0.18, "use_uv": false, "grime_amount": 0.5},
}

## Bereits gebaute Materialien: Schlüssel -> [ShaderMaterial].
static var _cache: Dictionary = {}


## Liefert [code]true[/code], wenn es das Material [param key] gibt.
static func has_material(key: StringName) -> bool:
	return DEFINITIONS.has(key)


## Liefert das gemeinsame Material [param key]; unbekannte Schlüssel ergeben
## ein neutrales Grau (mit Warnung), damit kein Modell unsichtbar bleibt.
static func get_material(key: StringName) -> ShaderMaterial:
	if _cache.has(key):
		return _cache[key]
	if not DEFINITIONS.has(key):
		push_warning("PropMaterials: unbekanntes Material '%s', nehme '%s'." % [key, FALLBACK])
		# Das Ersatzmaterial wird wie jedes andere geteilt, nicht je Schlüssel neu gebaut
		var fallback := get_material(FALLBACK)
		_cache[key] = fallback
		return fallback
	var material := _build(DEFINITIONS[key])
	material.resource_name = String(key)
	_cache[key] = material
	return material


## Liefert [code]true[/code], wenn [param key] das Laub-Material benutzt.
static func is_foliage(key: StringName) -> bool:
	return DEFINITIONS.has(key) and bool((DEFINITIONS[key] as Dictionary).get("foliage", false))


## Baut ein Material aus seiner Beschreibung.
static func _build(definition: Dictionary) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = FOLIAGE_SHADER if definition.get("foliage", false) else SURFACE_SHADER
	material.set_shader_parameter(&"texel_density", TEXEL_DENSITY)
	for parameter: String in definition:
		if parameter == "foliage":
			continue
		var value: Variant = definition[parameter]
		if value is Color:
			value = Color((value as Color).r, (value as Color).g, (value as Color).b)
		material.set_shader_parameter(StringName(parameter), value)
	return material
