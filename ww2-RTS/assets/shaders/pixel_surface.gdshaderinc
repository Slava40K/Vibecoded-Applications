// Feiner Pixel-Look mit Materialmustern für Umgebungsmodelle (Graphics-Modelling,
// Grafik-Überarbeitung 20.12.2026): Bäume, Büsche, Gräser, Zäune, Häuser, Trümmer.
//
// Unterschied zu grime.gdshader (bleibt für Soldaten, Waffen und alte Bausteine):
//   - dreimal so feine Pixel (Standard 24 statt 8 Pixel pro Meter),
//   - sechs statt vier Farbstufen, Schatten leicht kühl, Lichter leicht warm,
//   - gezeichnete Muster je Material (Bretter, Ziegel, Putz, Dachpfannen, Rinde ...),
//   - Schlamm von unten gemessen ab dem Ursprung des Modells (kein ground_y nötig),
//   - Vertex-Farbe: r = Helligkeit, g = Zufallston je Bauteil, b = Windgewicht,
//     a = Ausfransen des Rands (nur Laub, siehe pixel_foliage.gdshader).
//
// Eingebunden von pixel_surface.gdshader (feste Flächen) und
// pixel_foliage.gdshader (#define FOLIAGE: beidseitig, Wind, ausgefranste Ränder).

#include "res://assets/shaders/pixel_common.gdshaderinc"
#include "res://assets/shaders/cloud_shadow.gdshaderinc"
#include "res://assets/shaders/wetness.gdshaderinc"

// Kennzahlen der Muster (siehe PropMaterials.Pattern in prop_materials.gd).
const int PATTERN_PLAIN = 0;
const int PATTERN_PLANKS_H = 1;
const int PATTERN_PLANKS_V = 2;
const int PATTERN_BRICKS = 3;
const int PATTERN_PLASTER = 4;
const int PATTERN_ROOF_TILES = 5;
const int PATTERN_THATCH = 6;
const int PATTERN_BARK = 7;
const int PATTERN_BIRCH = 8;
const int PATTERN_FOLIAGE = 9;
const int PATTERN_STONE = 10;
const int PATTERN_CHARRED = 11;
const int PATTERN_GLASS = 12;
const int PATTERN_BURLAP = 13;
const int PATTERN_RUBBLE = 14;
const int PATTERN_LOGS = 15;

uniform vec3 albedo : source_color = vec3(0.5, 0.5, 0.5);
// Zweite Farbe des Musters: Fugen, freigelegte Ziegel, Moos, Asche, trockene Halme.
uniform vec3 accent : source_color = vec3(0.3, 0.3, 0.3);
// Anteil der zweiten Farbe (Bedeutung je Muster, 0 = keine).
uniform float accent_amount : hint_range(0.0, 1.0) = 0.3;
uniform int pattern : hint_range(0, 15) = 0;
// Größe der Musterelemente (1 = Bretter 17 cm, Ziegel 12 × 29 cm bei 24 Pixeln pro Meter).
uniform float pattern_scale = 1.0;
uniform float saturation : hint_range(0.0, 1.5) = 0.7;
uniform float brightness : hint_range(0.0, 2.0) = 0.85;
uniform vec3 dirt_color : source_color = vec3(0.17, 0.14, 0.1);
// Schlamm bis so hoch über dem Ursprung des Modells (Meter, 0 = keiner).
uniform float dirt_height = 0.4;
uniform float grime_amount : hint_range(0.0, 1.0) = 0.4;
uniform float grime_scale = 1.6;
uniform float streak_strength : hint_range(0.0, 1.0) = 0.2;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.95;
// Abdunkeln nach Vertex-Farbe (Rot-Kanal, 1 = hell): Ritzen, Unterseiten, Inneres.
uniform float vertex_tone : hint_range(0.0, 1.0) = 0.55;
// true = Musterkoordinaten aus den UVs des Modells (Meter), false = aus der Lage im Modell.
uniform bool use_uv = true;

group_uniforms Pixel;
uniform float texel_density = 24.0;         // Pixel pro Meter
uniform float dither_amount : hint_range(0.0, 2.0) = 1.0;
uniform int light_steps : hint_range(2, 8) = 5;

#ifdef FOLIAGE
group_uniforms Laub;
// Ausschlag im Wind in Metern (mal Windgewicht aus der Vertex-Farbe).
uniform float sway_amount = 0.08;
uniform float sway_speed = 1.1;
// Anteil der Pixel, die am Rand (Vertex-Alpha 1) weggelassen werden.
uniform float cutout : hint_range(0.0, 1.0) = 0.55;
#endif

varying vec3 wp;
varying vec3 np;
varying vec3 pn;
varying float ground_level;
varying vec4 inst;
varying float light_dither;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
#ifdef FOLIAGE
	// Wind: weiche Welle über die Karte, Spitzen (Windgewicht 1) schwingen am meisten.
	float phase = TIME * sway_speed + world.x * 0.31 + world.z * 0.23;
	vec2 push = vec2(sin(phase) + 0.4 * sin(phase * 2.7 + 1.3), cos(phase * 0.8) * 0.6);
	vec3 offset = vec3(push.x, 0.0, push.y) * sway_amount * COLOR.b;
	// Welt -> Modell ohne inverse(): Drehung transponieren, durch das Quadrat der Skalierung teilen
	VERTEX += (vec4(offset, 0.0) * MODEL_MATRIX).xyz / max(dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz), 1e-4);
#endif
	wp = world;
	np = VERTEX;
	pn = NORMAL;
	ground_level = MODEL_MATRIX[3].y;
	inst = INSTANCE_CUSTOM;
	// Gestreute Instanzen (Kennung a = 1) schrumpfen zum Rand ihrer Sichtweite
	// (b · 400 m) in den Boden, statt schlagartig zu erscheinen.
	if (INSTANCE_CUSTOM.a > 0.5 && INSTANCE_CUSTOM.b > 0.0) {
		float fade_end = INSTANCE_CUSTOM.b * 400.0;
		float fade_dist = distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD);
		VERTEX *= 1.0 - smoothstep(fade_end * 0.72, fade_end, fade_dist);
	}
}

// Sechs Farbstufen aus einer Grundfarbe: Schatten kühl und satt, Lichter warm und blass.
vec3 px_shade6(vec3 base, float tone, float dither, float amount) {
	float idx = clamp(floor(tone * 6.0 + (dither - 0.5) * amount * 0.6), 0.0, 5.0);
	float k = idx < 0.5 ? 0.46 : (idx < 1.5 ? 0.62 : (idx < 2.5 ? 0.79 : (idx < 3.5 ? 0.95 : (idx < 4.5 ? 1.1 : 1.27))));
	vec3 cool = vec3(0.93, 0.97, 1.06);
	vec3 warm = vec3(1.05, 1.02, 0.93);
	vec3 tint = mix(cool, warm, clamp(idx / 5.0, 0.0, 1.0));
	return base * k * tint;
}

// Ziegel im Läuferverband: liefert die Tonänderung, mortar = 1 auf den Fugen.
float px_bricks(vec2 t, float course, float len, out float mortar) {
	float row = floor(t.y / course);
	float xo = t.x + mod(row, 2.0) * floor(len * 0.5);
	float col = floor(xo / len);
	mortar = max(step(mod(t.y, course), 0.5), step(mod(xo, len), 0.5));
	return (px_hash2(vec2(col, row) + 3.7) - 0.5) * 0.34;
}

// Muster: Tonänderung des Pixels t (ganzzahlig) an der Stelle p (Meter).
// alt = 1 schaltet auf die zweite Farbe um.
float px_pattern(vec2 t_in, vec2 p, out float alt) {
	alt = 0.0;
	float tone = 0.0;
	vec2 t = floor(t_in / max(pattern_scale, 0.05) + 0.001);
	if (pattern == PATTERN_PLANKS_H || pattern == PATTERN_PLANKS_V || pattern == PATTERN_LOGS) {
		vec2 q = pattern == PATTERN_PLANKS_V ? t.yx : t;
		float bh = pattern == PATTERN_LOGS ? 6.0 : 4.0;
		float row = floor(q.y / bh);
		float h = px_hash2(vec2(row, 3.1));
		float in_row = mod(q.y, bh);
		tone += (h - 0.5) * 0.24;
		// Stoßfugen an zufälligen Stellen, je Brett versetzt
		float len = 22.0 + floor(h * 18.0);
		float off = floor(px_hash2(vec2(row, 9.7)) * len);
		float joint = step(mod(q.x + off, len), 0.5);
		tone -= joint * 0.3;
		// Maserung entlang des Bretts, einzelne Astlöcher
		tone += (px_hash2(vec2(floor((q.x + off) / 6.0), q.y)) - 0.5) * 0.14;
		tone -= step(0.992, px_hash2(vec2(floor(q.x / 2.0), floor(q.y / 2.0)) + 21.0)) * 0.35;
		if (pattern == PATTERN_LOGS) {
			// Rundholz: unten dunkel, in der Mitte hell
			tone += in_row < 0.5 ? -0.5 : (in_row < 1.5 ? -0.16 : (in_row > 4.5 ? -0.08 : 0.1));
		} else {
			tone -= step(in_row, 0.5) * 0.42;   // Fuge zwischen zwei Brettern
			tone += step(bh - 1.5, in_row) * 0.06;
		}
		// Verwitterte, graue Bretter in der zweiten Farbe
		alt = step(1.0 - accent_amount, px_hash2(vec2(row, 14.2 + floor((q.x + off) / len))));
	} else if (pattern == PATTERN_BRICKS) {
		float mortar;
		tone += px_bricks(t, 3.0, 7.0, mortar);
		alt = mortar;
		tone += mortar * 0.08;
	} else if (pattern == PATTERN_PLASTER) {
		// Putz mit Rissen; wo er abgefallen ist, liegen Ziegel frei (zweite Farbe)
		float n = px_noise(p * 0.85 + 2.0) * 0.6 + px_noise(p * 2.9 + 5.0) * 0.28 + px_hash2(floor(t / 2.0)) * 0.12;
		float edge = 1.0 - accent_amount * 0.75;
		if (n > edge) {
			float mortar;
			tone += px_bricks(t, 3.0, 7.0, mortar) - mortar * 0.3 - 0.06;
			alt = 1.0;
		} else {
			tone -= smoothstep(edge - 0.035, edge, n) * 0.22;           // Schatten am Putzrand
			float crack = abs(px_noise(p * 1.9 + 11.0) - 0.5);
			tone -= step(crack, 0.011) * 0.3;                          // feine Risse
			vec2 cell = floor(t / 4.0);
			float pock = step(0.975, px_hash2(cell + 31.0));           // Einschusslöcher
			tone -= pock * step(distance(mod(t, 4.0), vec2(1.5)), 0.9) * 0.4;
		}
	} else if (pattern == PATTERN_ROOF_TILES) {
		float rh = 5.0;
		float tw = 4.0;
		float row = floor(t.y / rh);
		float xo = t.x + mod(row, 2.0) * 2.0;
		float col = floor(xo / tw);
		float h = px_hash2(vec2(col, row) + 17.0);
		float iy = mod(t.y, rh);
		tone += (h - 0.5) * 0.36;
		tone += iy < 0.5 ? -0.42 : (iy > rh - 1.5 ? 0.12 : 0.0);         // Schatten der Reihe darüber
		tone -= step(mod(xo, tw), 0.5) * 0.2;
		// Moos und Flechten in Flecken, einzelne fehlende Pfannen
		float moss = px_noise(p * 1.3 + 4.0) * 0.7 + px_hash2(vec2(col, row)) * 0.3;
		alt = step(1.0 - accent_amount * 0.6, moss);
		tone -= step(0.955, h) * 0.5;
	} else if (pattern == PATTERN_THATCH) {
		float lane = t.x;
		float wob = px_hash2(vec2(lane, 1.0));
		float strand = px_hash2(vec2(lane, floor((t.y + wob * 7.0) / 7.0)));
		tone += (strand - 0.5) * 0.42;
		float layer = floor(t.y / 10.0);
		float ragged = floor(px_hash2(vec2(floor(lane / 2.0), layer)) * 3.0);
		tone -= step(mod(t.y + ragged, 10.0), 0.5) * 0.38;
		alt = step(1.0 - accent_amount * 0.5, px_noise(p * 1.1 + 8.0));
	} else if (pattern == PATTERN_BARK) {
		float sx = t.x + floor(px_noise(vec2(t.y * 0.12, 3.0)) * 3.0);
		float lane = floor(sx / 2.0);
		float ridge = px_hash2(vec2(lane, floor((t.y + px_hash2(vec2(lane, 7.0)) * 9.0) / 9.0)));
		tone += (ridge - 0.5) * 0.5;
		tone -= step(mod(sx, 2.0), 0.5) * step(ridge, 0.55) * 0.22;
		alt = step(1.0 - accent_amount * 0.5, px_noise(p * vec2(2.0, 0.7) + 6.0));   // Flechten, Moos
	} else if (pattern == PATTERN_BIRCH) {
		float dash = px_hash2(vec2(floor(t.x / 4.0), t.y) + 2.0);
		float blotch = px_noise(p * vec2(4.5, 1.6) + 9.0);
		alt = max(step(0.9 - accent_amount * 0.25, dash), step(0.74, blotch));
		tone += (px_hash2(t) - 0.5) * 0.12;
	} else if (pattern == PATTERN_FOLIAGE) {
		tone += (px_hash2(floor(t / 3.0) + 5.0) - 0.5) * 0.42 + (px_hash2(t) - 0.5) * 0.3;
		alt = step(1.0 - accent_amount, px_noise(p * 2.4 + 3.0) * 0.6 + px_hash2(floor(t / 2.0)) * 0.4);
	} else if (pattern == PATTERN_STONE) {
		float rowh = 6.0;
		float row = floor(t.y / rowh);
		float len = 8.0 + floor(px_hash2(vec2(row, 2.0)) * 6.0);
		float xo = t.x + floor(px_hash2(vec2(row, 5.0)) * 11.0);
		float col = floor(xo / len);
		float gap = max(step(mod(t.y, rowh), 0.5), step(mod(xo, len), 0.5));
		tone += (px_hash2(vec2(col, row) + 1.3) - 0.5) * 0.4 + (px_hash2(t) - 0.5) * 0.1;
		tone -= gap * 0.42;
		alt = step(1.0 - accent_amount * 0.6, px_noise(p * 1.4 + 12.0));
	} else if (pattern == PATTERN_CHARRED) {
		// Verkohltes Holz: Schuppen mit hellgrauer Asche in den Rissen
		vec2 cell = floor(vec2(t.x / 3.0, (t.y + mod(floor(t.x / 3.0), 2.0) * 2.0) / 4.0));
		tone += (px_hash2(cell + 8.0) - 0.5) * 0.36;
		float crack = max(step(mod(t.x, 3.0), 0.5), step(mod(t.y + mod(floor(t.x / 3.0), 2.0) * 2.0, 4.0), 0.5));
		alt = crack * step(1.0 - accent_amount, px_hash2(cell + 2.0));
		tone += alt * 0.2 - crack * (1.0 - alt) * 0.15;
	} else if (pattern == PATTERN_GLASS) {
		tone += step(mod(t.x + t.y, 11.0), 1.5) * 0.45 + (px_hash2(floor(t / 5.0)) - 0.5) * 0.16;
		alt = step(1.0 - accent_amount, px_hash2(floor(t / 3.0) + 4.0));   // blinde, verrußte Scheiben
	} else if (pattern == PATTERN_BURLAP) {
		tone += (mod(t.x + t.y, 2.0) - 0.5) * 0.16 + (px_hash2(floor(t / 5.0) + 6.0) - 0.5) * 0.2;
		alt = step(1.0 - accent_amount, px_noise(p * 2.2 + 1.0));
	} else if (pattern == PATTERN_RUBBLE) {
		vec2 cell = floor((t + vec2(floor(px_hash2(vec2(floor(t.y / 3.0), 1.0)) * 4.0), 0.0)) / vec2(4.0, 3.0));
		float h = px_hash2(cell + 9.0);
		tone += (h - 0.5) * 0.55;
		tone -= max(step(mod(t.y, 3.0), 0.5), step(px_hash2(t + 13.0), 0.12)) * 0.3;
		alt = step(1.0 - accent_amount, px_hash2(cell + 4.0));
	} else {
		alt = step(1.0 - accent_amount, px_noise(p * 1.7 + 3.0) * 0.7 + px_hash2(floor(t / 2.0)) * 0.3) * step(0.001, accent_amount);
	}
	return tone;
}

void fragment() {
	// Grundfarben entsättigen und abdunkeln
	vec3 base = albedo;
	float l = dot(base, vec3(0.299, 0.587, 0.114));
	base = mix(vec3(l), base, saturation) * brightness;
	vec3 second = accent;
	float l2 = dot(second, vec3(0.299, 0.587, 0.114));
	second = mix(vec3(l2), second, saturation) * brightness;

	// Musterkoordinaten in Metern
	vec3 an = abs(pn);
	vec2 uv = use_uv ? UV : (an.y > max(an.x, an.z) ? np.xz : (an.x > an.z ? np.zy : np.xy));
	vec2 texel = floor(uv * texel_density);
	vec2 p = (texel + 0.5) / texel_density;
	float d = bayer4(texel);

#ifdef FOLIAGE
	// Ausgefranster Rand: je näher an der Spitze, desto mehr Pixel fehlen.
	float hole = px_hash2(floor(texel / 2.0) + 0.37);
	if (hole < COLOR.a * cutout) {
		discard;
	}
#endif

	float alt;
	float tone = 0.52 + px_pattern(texel, p, alt);
	tone += (px_noise(p * 0.9) - 0.5) * 0.2 + (px_hash2(texel) - 0.5) * 0.08;
	tone -= (1.0 - COLOR.r) * vertex_tone;
	tone += (COLOR.g - 0.5) * 0.25 + (inst.r - 0.5) * 0.3 * step(0.001, inst.a);
	// Dreckflecken und Schlieren auf Seitenflächen
	float g = px_noise(p * grime_scale) * 0.6 + px_noise(p * grime_scale * 4.0) * 0.4;
	tone -= smoothstep(1.0 - grime_amount - 0.1, 1.0 - grime_amount + 0.1, g) * 0.3;
	float streak = px_noise(vec2(p.x * 7.0, p.y * 0.45));
	tone -= streak_strength * step(0.68, streak) * (1.0 - an.y) * 0.5;
	// Exemplare einer Streuung (MultiMesh): g = Anteil der zweiten Farbe (trockene Halme)
	alt = max(alt, step(1.0 - inst.g, px_hash2(floor(texel / 3.0) + 7.7)) * step(0.001, inst.a));

	vec3 col = px_shade6(mix(base, second, alt), tone, d, dither_amount);

	// Schlamm von unten, Grenze ausgefranst
	float h = wp.y - ground_level + (g - 0.5) * dirt_height * 0.8 + (d - 0.5) * 0.06;
	float mud = step(h, dirt_height) * step(0.001, dirt_height);
	col = mix(col, px_shade6(dirt_color, tone, d, dither_amount), mud);

	// Weit weg werden die Pixel kleiner als ein Bildschirmpixel und flimmern:
	// dann zur mittleren Farbe überblenden und das Licht nicht mehr dithern.
	float mpp = length(fwidth(uv));
	float far_fade = smoothstep(0.5, 1.1, mpp * texel_density);
	vec3 flat_col = mix(mix(base, second, alt * 0.5) * 0.9, dirt_color * 0.85, mud);
	flat_col *= 1.0 - (1.0 - COLOR.r) * vertex_tone * 0.9;
	col = mix(col, flat_col, far_fade);
	light_dither = mix(d, 0.5, far_fade);

	ALBEDO = wet_albedo(col, 0.75);   // Regen: nasse Flächen sind dunkler
	ROUGHNESS = wet_roughness(roughness_value, 0.75);
	SPECULAR = 0.2;
#ifdef FOLIAGE
	// Blätter und Halme von hinten nicht schwarz: Normale zur Kamera drehen
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
#endif
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
#ifdef FOLIAGE
	ndl = ndl * 0.75 + 0.25;   // Laub lässt Licht durch
#endif
	ndl *= ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL) {
		ndl *= cloud_shade(wp.xz);   // ziehende Wolkenschatten
	}
	float steps = float(light_steps);
	float q = clamp(floor(ndl * steps + mix(0.5, light_dither, dither_amount * 0.4)), 0.0, steps) / steps;
	DIFFUSE_LIGHT += q * LIGHT_COLOR / PI;
}
