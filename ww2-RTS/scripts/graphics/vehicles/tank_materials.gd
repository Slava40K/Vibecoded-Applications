class_name TankMaterials
extends RefCounted
## Materialien der Panzermodelle (Graphics-Modelling).
##
## Entwurfsmuster: [b]Flyweight[/b], wie [PropMaterials]. Die Panzer benutzen
## denselben Shader wie die Umgebung (pixel_surface.gdshader, 24 Pixel je
## Meter), nur mit eigenen Farben für Lack, Kette, Gummi und Stahl. Schlüssel,
## die es hier nicht gibt (Holz, Sackleinen, Glas, [code]void[/code]), holt
## [method get_material] aus [PropMaterials]; so teilen sich Werkzeugstiele,
## Balken und Planen ihr Material mit Zäunen und Sandsäcken.
##
## Das Muster wird nicht aus UVs, sondern aus der Lage im Modell gezeichnet
## ([code]use_uv = false[/code]): die Pixel laufen über alle Platten eines
## Panzers im selben Raster, egal wie die Flächen zerlegt sind.
##
## Lack gibt es doppelt: [code]…_hull[/code] mit Schlamm bis
## [constant MUD_HEIGHT] über dem Boden (Wanne, Laufwerk) und
## [code]…_top[/code] ohne Schlamm (Turm und Rohr; deren Knoten liegen höher,
## und der Shader misst den Schlamm ab dem Ursprung des Knotens).

## Höhe des Schlamms an Wanne und Laufwerk in Metern.
const MUD_HEIGHT: float = 0.6
## Angetrockneter Schlamm und Staub an Wanne und Laufwerk (heller als der nasse
## Schlamm der Häuser, damit das Laufwerk auch im Schatten Zeichnung behält).
const MUD: Color = Color(0.33, 0.27, 0.2)
## Rost und Grundierung, die unter abgeplatztem Lack sichtbar werden.
const RUST: Color = Color(0.37, 0.22, 0.14)
## Sowjetisches Schutzgrün 4BO.
const GREEN_4BO: Color = Color(0.27, 0.33, 0.19)
## Deutsches Dunkelgrau (Panzergrau).
const PANZER_GREY: Color = Color(0.29, 0.31, 0.34)

## Beschreibung aller Materialien: Schlüssel -> Shader-Parameter.
const DEFINITIONS: Dictionary = {
	# --- Lack
	&"tank_4bo_hull": {"albedo": GREEN_4BO, "accent": RUST, "accent_amount": 0.16, "dirt_height": MUD_HEIGHT, "dirt_color": MUD,
		"grime_amount": 0.55, "streak_strength": 0.45},
	&"tank_4bo_top": {"albedo": GREEN_4BO, "accent": RUST, "accent_amount": 0.12, "dirt_height": 0.0,
		"grime_amount": 0.5, "streak_strength": 0.45},
	&"tank_grey_hull": {"albedo": PANZER_GREY, "accent": RUST, "accent_amount": 0.15, "dirt_height": MUD_HEIGHT, "dirt_color": MUD,
		"grime_amount": 0.55, "streak_strength": 0.45, "saturation": 0.8},
	&"tank_grey_top": {"albedo": PANZER_GREY, "accent": RUST, "accent_amount": 0.11, "dirt_height": 0.0,
		"grime_amount": 0.5, "streak_strength": 0.45, "saturation": 0.8},
	# --- Laufwerk
	&"tank_track": {"albedo": Color(0.31, 0.28, 0.25), "accent": Color(0.45, 0.27, 0.16), "accent_amount": 0.5,
		"dirt_height": 0.3, "dirt_color": MUD, "grime_amount": 0.6, "streak_strength": 0.0},
	&"tank_rubber": {"albedo": Color(0.15, 0.15, 0.15), "accent": Color(0.3, 0.26, 0.2), "accent_amount": 0.35,
		"dirt_height": 0.25, "dirt_color": MUD, "grime_amount": 0.3, "streak_strength": 0.0},
	# --- blanker und heißer Stahl
	&"tank_steel": {"albedo": Color(0.23, 0.23, 0.24), "accent": Color(0.4, 0.4, 0.41), "accent_amount": 0.25,
		"dirt_height": 0.0, "grime_amount": 0.35, "streak_strength": 0.1, "roughness_value": 0.6},
	&"tank_exhaust": {"albedo": Color(0.36, 0.2, 0.12), "accent": Color(0.07, 0.065, 0.06), "accent_amount": 0.5,
		"dirt_height": 0.0, "grime_amount": 0.6, "streak_strength": 0.3},
	# Lüftungsgitter: das Brettermuster ergibt dunkle Lamellen
	&"tank_grille": {"albedo": Color(0.13, 0.13, 0.13), "accent": Color(0.3, 0.2, 0.14), "accent_amount": 0.2,
		"pattern": PropMaterials.Pattern.PLANKS_H, "pattern_scale": 0.5, "dirt_height": 0.0, "grime_amount": 0.5},
	# --- Abzeichen (abgeblättert: darunter die Lackfarbe)
	&"tank_mark_white": {"albedo": Color(0.8, 0.78, 0.72), "accent": PANZER_GREY, "accent_amount": 0.38,
		"dirt_height": 0.0, "grime_amount": 0.45, "streak_strength": 0.3, "vertex_tone": 0.0},
	&"tank_mark_black": {"albedo": Color(0.06, 0.06, 0.06), "accent": PANZER_GREY, "accent_amount": 0.25,
		"dirt_height": 0.0, "grime_amount": 0.3, "streak_strength": 0.0, "vertex_tone": 0.0},
	&"tank_mark_red": {"albedo": Color(0.56, 0.13, 0.1), "accent": GREEN_4BO, "accent_amount": 0.42,
		"dirt_height": 0.0, "grime_amount": 0.45, "streak_strength": 0.3, "vertex_tone": 0.0},
	# --- Wrack: ausgeglühter, verrosteter Stahl
	&"tank_burnt_hull": {"albedo": Color(0.15, 0.125, 0.11), "accent": Color(0.4, 0.21, 0.12), "accent_amount": 0.42,
		"dirt_height": MUD_HEIGHT * 0.7, "grime_amount": 0.75, "streak_strength": 0.6},
	&"tank_burnt_top": {"albedo": Color(0.15, 0.125, 0.11), "accent": Color(0.4, 0.21, 0.12), "accent_amount": 0.42,
		"dirt_height": 0.0, "grime_amount": 0.75, "streak_strength": 0.6},
	&"tank_burnt_track": {"albedo": Color(0.16, 0.12, 0.1), "accent": Color(0.36, 0.2, 0.12), "accent_amount": 0.5,
		"dirt_height": 0.3, "grime_amount": 0.7, "streak_strength": 0.0},
}

## Was aus einem Material wird, wenn der Panzer ausgebrannt ist. Gummi, Holz
## und Planen verbrennen, Lack und Abzeichen blättern ab.
const WRECKED: Dictionary = {
	&"tank_4bo_hull": &"tank_burnt_hull", &"tank_grey_hull": &"tank_burnt_hull",
	&"tank_4bo_top": &"tank_burnt_top", &"tank_grey_top": &"tank_burnt_top",
	&"tank_track": &"tank_burnt_track", &"tank_rubber": &"tank_burnt_track",
	&"tank_steel": &"tank_burnt_top", &"tank_exhaust": &"tank_burnt_top", &"tank_grille": &"tank_burnt_top",
	&"tank_mark_white": &"tank_burnt_top", &"tank_mark_black": &"tank_burnt_top", &"tank_mark_red": &"tank_burnt_top",
	&"wood_beam": &"charred", &"fence_post": &"charred", &"bark_dead": &"bark_burnt",
	&"burlap": &"charred", &"burlap_dark": &"charred", &"glass": &"void",
}

## Bereits gebaute Materialien: Schlüssel -> [ShaderMaterial].
static var _cache: Dictionary = {}


## Liefert [code]true[/code], wenn es das Material [param key] hier oder in
## [PropMaterials] gibt.
static func has_material(key: StringName) -> bool:
	return DEFINITIONS.has(key) or PropMaterials.has_material(key)


## Liefert das gemeinsame Material [param key]. Unbekannte Schlüssel gehen an
## [PropMaterials] (dort gibt es ein neutrales Grau mit Warnung).
static func get_material(key: StringName) -> ShaderMaterial:
	if _cache.has(key):
		return _cache[key]
	if not DEFINITIONS.has(key):
		return PropMaterials.get_material(key)
	var material := _build(DEFINITIONS[key])
	material.resource_name = String(key)
	_cache[key] = material
	return material


## Liefert das Material [param key] für einen ausgebrannten Panzer.
static func get_wrecked_material(key: StringName) -> ShaderMaterial:
	return get_material(wrecked_key(key))


## Liefert den Schlüssel, der [param key] an einem Wrack ersetzt (unbekannte
## Schlüssel bleiben, z. B. [code]void[/code]).
static func wrecked_key(key: StringName) -> StringName:
	return WRECKED.get(key, key)


## Baut ein Material aus seiner Beschreibung (fehlende Angaben: einfarbig,
## Muster aus der Lage im Modell).
static func _build(definition: Dictionary) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = PropMaterials.SURFACE_SHADER
	material.set_shader_parameter(&"texel_density", PropMaterials.TEXEL_DENSITY)
	material.set_shader_parameter(&"pattern", PropMaterials.Pattern.PLAIN)
	material.set_shader_parameter(&"use_uv", false)
	for parameter: String in definition:
		var value: Variant = definition[parameter]
		if value is Color:
			value = Color((value as Color).r, (value as Color).g, (value as Color).b)
		material.set_shader_parameter(StringName(parameter), value)
	return material
